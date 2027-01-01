import Foundation
import AVFoundation
import Combine

/// One video the user has downloaded, or is downloading, to this device.
struct DownloadItem: Codable, Identifiable, Hashable {
    enum State: String, Codable {
        case queued, downloading, paused, merging, completed, failed
    }

    var id: String                 // YouTube video id
    var title: String
    var channel: String
    var thumb: String?
    var duration: Int?
    var quality: String?
    var state: State = .queued
    var progress: Double = 0       // 0...1
    var bytes: Int64 = 0
    var total: Int64 = 0
    var fileName: String?
    var error: String?
    var createdAt: Date = Date()

    var isActive: Bool { state == .downloading || state == .merging || state == .queued }
    var isDone: Bool { state == .completed }
}

/// A quality the video can actually be downloaded in.
struct DownloadOption: Identifiable {
    let id: String              // "720"
    let height: Int
    let label: String           // "720p"
    let bytes: Int64            // best estimate, 0 when unknown
    let muxed: PipedStream?     // one file with picture and sound
    let video: PipedStream?     // picture only
    let audio: PipedStream?     // sound only (needed with `video`)
}

/// Downloads videos to the device and plays them back without a network.
///
/// One file per video whenever YouTube offers a muxed stream. When only
/// separate video and audio streams exist, both are downloaded and muxed into
/// a single mp4 with AVMutableComposition.
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var items: [DownloadItem] = []
    /// Live transfer speed per video id, in bytes per second.
    @Published private(set) var speeds: [String: Double] = [:]

    private var session: URLSession!
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private var resumeData: [String: Data] = [:]
    private var jobs: [String: Job] = [:]
    private var lastSample: [String: (bytes: Int64, at: Date)] = [:]

    private struct Job {
        var videoTemp: URL?
        var audioTemp: URL?
        var audioRemote: URL?
        var needsAudio: Bool = false
    }

    private let storeKey = "nx.downloads.v1"

    private override init() {
        super.init()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForResource = 60 * 60
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        load()
        normalizeAfterLaunch()
        cleanupTemps()
    }

    // MARK: - locations

    var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("VEXEL/Downloads", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var tempFolder: URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("vexel-dl", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// A playable local file for a finished download, if there is one.
    func localURL(for videoID: String) -> URL? {
        guard let it = items.first(where: { $0.id == videoID }),
              it.state == .completed, let name = it.fileName else { return nil }
        let url = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func item(_ videoID: String) -> DownloadItem? { items.first { $0.id == videoID } }

    var totalBytes: Int64 { items.filter { $0.isDone }.reduce(0) { $0 + $1.bytes } }

    // MARK: - what can be downloaded

    /// Every height the video offers, highest first, with a size estimate.
    ///
    /// YouTube's player hands out no ready-made file: picture and sound arrive
    /// as two separate streams. Only mp4 can be put back together on the
    /// device, so the list is built from H.264 mp4 video plus AAC audio, and
    /// heights YouTube only offers in VP9/AV1 are left out instead of failing
    /// halfway through the download.
    static func options(for info: PipedStreamInfo) -> [DownloadOption] {
        let duration = Double(info.duration ?? 0)

        func isMp4(_ s: PipedStream) -> Bool {
            let m = (s.mimeType ?? "").lowercased()
            return m.isEmpty || m.contains("mp4")
        }
        func isH264(_ s: PipedStream) -> Bool {
            let m = (s.mimeType ?? "").lowercased()
            return m.isEmpty || m.contains("avc1")
        }

        // the best video stream for each height. H.264 is the only codec this
        // device can put back together with sound, so those win; a video that
        // offers nothing but AV1/VP9 falls back to whatever mp4 exists.
        var h264: [Int: PipedStream] = [:]
        var anyMp4: [Int: PipedStream] = [:]
        for s in info.videoStreams ?? [] {
            guard let u = s.url, !u.isEmpty else { continue }
            let h = StreamResolver.heightOf(s.quality)
            guard h > 0 else { continue }
            if s.videoOnly == false, (s.mimeType ?? "").contains("mp4a") {
                h264[h] = s          // a muxed file: no audio pass needed
                anyMp4[h] = s
                continue
            }
            guard isMp4(s) else { continue }
            if anyMp4[h] == nil { anyMp4[h] = s }
            if isH264(s) { h264[h] = s }
        }
        let best = h264.isEmpty ? anyMp4 : h264

        let bestAudio = (info.audioStreams ?? [])
            .filter { ($0.url ?? "").isEmpty == false && isMp4($0) }
            .max { ($0.bitrate ?? 0) < ($1.bitrate ?? 0) }
        let audioBytes = bestAudio.map { s -> Int64 in
            s.contentLength.map { Int64($0) } ?? estimate(bitrate: s.bitrate, duration: duration)
        } ?? 0

        return best.map { pair -> DownloadOption in
            let (h, s) = pair
            let videoBytes = s.contentLength.map { Int64($0) } ?? estimate(bitrate: s.bitrate, duration: duration)
            let muxed = (s.mimeType ?? "").contains("mp4a")
            return DownloadOption(id: "\(h)", height: h, label: "\(h)p",
                                  bytes: videoBytes + (muxed ? 0 : audioBytes),
                                  muxed: muxed ? s : nil,
                                  video: muxed ? nil : s,
                                  audio: muxed ? nil : bestAudio)
        }
        .sorted { $0.height > $1.height }
    }

    private static func estimate(bitrate: Int?, duration: Double) -> Int64 {
        guard let bitrate, bitrate > 0, duration > 0 else { return 0 }
        return Int64(Double(bitrate) * duration / 8)
    }

    // MARK: - starting

    func start(videoID: String, info: PipedStreamInfo, option: DownloadOption) {
        guard item(videoID)?.state != .downloading else { return }
        var record = item(videoID) ?? DownloadItem(id: videoID,
                                                   title: info.title ?? "",
                                                   channel: info.uploader ?? "",
                                                   thumb: info.thumbnailUrl,
                                                   duration: info.duration)
        record.title = info.title ?? record.title
        record.channel = info.uploader ?? record.channel
        record.thumb = info.thumbnailUrl ?? record.thumb
        record.duration = info.duration ?? record.duration
        record.quality = option.label
        record.state = .queued
        record.progress = 0
        record.bytes = 0
        record.total = option.bytes
        record.error = nil
        record.fileName = nil
        upsert(record)

        if let muxed = option.muxed, let s = muxed.url, let url = URL(string: s) {
            jobs[videoID] = Job(needsAudio: false)
            enqueue(videoID, url: url, key: videoID)
            return
        }
        guard let v = option.video?.url, let videoURL = URL(string: v),
              let a = option.audio?.url, let audioURL = URL(string: a) else {
            fail(videoID, TR("مفيش صيغة قابلة للتنزيل للفيديو ده"))
            return
        }
        jobs[videoID] = Job(audioRemote: audioURL, needsAudio: true)
        enqueue(videoID, url: videoURL, key: videoID)
    }

    private func enqueue(_ videoID: String, url: URL, key: String) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 60 * 60
        // YouTube's file servers stall on a plain GET and answer a ranged one
        // at full speed; asking for "bytes=0-" gets the whole file the fast way
        request.setValue("bytes=0-", forHTTPHeaderField: "Range")
        let task = session.downloadTask(with: request)
        task.taskDescription = key
        tasks[key] = task
        update(videoID) { if $0.state != .merging { $0.state = .downloading } }
        task.resume()
    }

    // MARK: - controls

    func pause(_ videoID: String) {
        for (key, task) in tasks where key == videoID || key == videoID + "|audio" {
            task.cancel { [weak self] data in
                guard let self else { return }
                if let data { self.resumeData[key] = data }
                self.tasks[key] = nil
            }
        }
        update(videoID) { if $0.state == .downloading { $0.state = .paused } }
    }

    func resume(_ videoID: String) {
        guard let record = item(videoID), record.state == .paused else { return }
        let key = videoID
        if let data = resumeData[key] {
            let task = session.downloadTask(withResumeData: data)
            task.taskDescription = key
            tasks[key] = task
            update(videoID) { $0.state = .downloading }
            task.resume()
            return
        }
        if let job = jobs[videoID], job.videoTemp == nil {
            // the app lost the transfer; ask the watch screen to start over
            update(videoID) { $0.state = .failed; $0.error = TR("مش قادر أكمّل التنزيل، جرّب تاني") }
        }
    }

    func delete(_ videoID: String) {
        for (key, task) in tasks where key == videoID || key == videoID + "|audio" {
            task.cancel()
            tasks[key] = nil
        }
        resumeData[videoID] = nil
        resumeData[videoID + "|audio"] = nil
        if let it = item(videoID), let name = it.fileName {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        if let job = jobs[videoID] {
            if let v = job.videoTemp { try? FileManager.default.removeItem(at: v) }
            if let a = job.audioTemp { try? FileManager.default.removeItem(at: a) }
        }
        jobs[videoID] = nil
        speeds[videoID] = nil
        items.removeAll { $0.id == videoID }
        save()
    }

    /// Demo-only rows so the downloads screen can be reviewed in the simulator.
    func seedDemoIfNeeded() {
        guard Demo.isOn, items.isEmpty else { return }
        let rows = Demo.videos.prefix(4).map { $0 }
        guard rows.count >= 4 else { return }
        func make(_ i: Int, _ state: DownloadItem.State, _ progress: Double, _ quality: String, _ bytes: Int64, _ error: String?) -> DownloadItem {
            let v = rows[i]
            return DownloadItem(id: v.videoID ?? "demo\(i)", title: v.title ?? "", channel: v.uploaderName ?? "",
                                thumb: v.thumbnail, duration: v.duration, quality: quality, state: state,
                                progress: progress, bytes: bytes, total: bytes, fileName: nil, error: error)
        }
        items = [
            make(0, .downloading, 0.62, "1080p", 254_000_000, nil),
            make(1, .completed, 1.0, "720p", 96_000_000, nil),
            make(2, .paused, 0.18, "2160p", 252_000_000, nil),
            make(3, .failed, 0.0, "1440p", 0, TR("الاتصال اتقطع — جرّب تنزيله تاني من شاشة المشاهدة"))
        ]
        speeds[items[0].id] = 3_400_000
    }

    func deleteAll() {
        for it in items { delete(it.id) }
    }

    // MARK: - state helpers

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }

    private func upsert(_ item: DownloadItem) {
        onMain { [weak self] in
            guard let self else { return }
            if let i = self.items.firstIndex(where: { $0.id == item.id }) { self.items[i] = item } else { self.items.insert(item, at: 0) }
            self.save()
        }
    }

    private func update(_ id: String, _ change: @escaping (inout DownloadItem) -> Void) {
        onMain { [weak self] in
            guard let self, let i = self.items.firstIndex(where: { $0.id == id }) else { return }
            change(&self.items[i])
            self.save()
        }
    }

    private func fail(_ id: String, _ message: String) {
        update(id) { $0.state = .failed; $0.error = message }
        tasks[id] = nil
        tasks[id + "|audio"] = nil
        speeds[id] = nil
    }

    // MARK: - persistence

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let decoded = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storeKey)
    }

    /// Anything mid-flight when the app closed comes back as paused, and records
    /// whose file disappeared are dropped.
    private func normalizeAfterLaunch() {
        for i in items.indices where items[i].state == .downloading || items[i].state == .merging || items[i].state == .queued {
            items[i].state = .paused
        }
        items.removeAll { it in
            guard it.state == .completed, let name = it.fileName else { return false }
            return !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
        }
        save()
    }

    private func cleanupTemps() {
        try? FileManager.default.removeItem(at: tempFolder)
    }
}

// MARK: - URLSession

extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard let key = downloadTask.taskDescription else { return }
        let id = key.replacingOccurrences(of: "|audio", with: "")
        if key.hasSuffix("|audio") {
            // the picture is already down: keep the bar where it is while the
            // sound arrives, so it never jumps back
            update(id) { if $0.state != .merging { $0.state = .merging } }
            return
        }
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : 0

        let now = Date()
        if let last = lastSample[id], now.timeIntervalSince(last.at) > 0.4 {
            let speed = Double(totalBytesWritten - last.bytes) / now.timeIntervalSince(last.at)
            let measured = max(0, speed)
            onMain { [weak self] in self?.speeds[id] = measured }
            lastSample[id] = (totalBytesWritten, now)
        } else if lastSample[id] == nil {
            lastSample[id] = (totalBytesWritten, now)
        }

        update(id) {
            $0.bytes = totalBytesWritten
            if total > 0 { $0.total = total }
            if $0.total > 0 {
                // the server often sends no length: the picker's estimate is
                // then the yardstick, held just under 100% until the file lands
                $0.progress = min(0.99, Double(totalBytesWritten) / Double($0.total))
            }
            if $0.state != .downloading && $0.state != .merging { $0.state = .downloading }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let key = downloadTask.taskDescription else { return }
        let isAudio = key.hasSuffix("|audio")
        let id = key.replacingOccurrences(of: "|audio", with: "")
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            fail(id, TR("السيرفر رفض التنزيل (\(http.statusCode))"))
            return
        }
        let temp = tempFolder.appendingPathComponent(UUID().uuidString + (isAudio ? ".m4a" : ".mp4"))
        do {
            try FileManager.default.moveItem(at: location, to: temp)
        } catch {
            fail(id, TR("فشل التنزيل"))
            return
        }
        tasks[key] = nil

        if isAudio {
            jobs[id]?.audioTemp = temp
            merge(id)
            return
        }

        if jobs[id]?.needsAudio == true {
            jobs[id]?.videoTemp = temp
            update(id) { $0.state = .merging; $0.progress = max($0.progress, 0.99) }
            if let audio = jobs[id]?.audioRemote {
                enqueue(id, url: audio, key: id + "|audio")
            } else {
                fail(id, TR("فشل التنزيل"))
            }
            return
        }

        finish(id, from: temp)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let key = task.taskDescription else { return }
        let id = key.replacingOccurrences(of: "|audio", with: "")
        if (error as NSError).code == NSURLErrorCancelled { return }
        if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            resumeData[key] = data
            update(id) { $0.state = .paused }
        } else {
            fail(id, error.localizedDescription)
        }
    }
}

// MARK: - muxing

extension DownloadManager {
    private func merge(_ id: String) {
        guard let job = jobs[id], let videoURL = job.videoTemp, let audioURL = job.audioTemp else { return }
        update(id) { $0.state = .merging }
        Task {
            do {
                let out = try await Self.mux(video: videoURL, audio: audioURL)
                try? FileManager.default.removeItem(at: videoURL)
                try? FileManager.default.removeItem(at: audioURL)
                finish(id, from: out)
            } catch {
                // merging failed: take YouTube's own single file with sound
                if let u = await InnerTube.muxedURL(id) {
                    jobs[id] = Job(needsAudio: false)
                    enqueue(id, url: u, key: id)
                    return
                }
                fail(id, TR("فشل التنزيل"))
            }
        }
    }

    /// Puts a video-only file and an audio-only file into one mp4.
    static func mux(video: URL, audio: URL) async throws -> URL {
        let composition = AVMutableComposition()
        let vAsset = AVURLAsset(url: video)
        let aAsset = AVURLAsset(url: audio)
        let vTracks = try await vAsset.loadTracks(withMediaType: .video)
        let aTracks = try await aAsset.loadTracks(withMediaType: .audio)
        guard let vTrack = vTracks.first, let aTrack = aTracks.first else {
            throw NSError(domain: "VEXEL", code: 1, userInfo: [NSLocalizedDescriptionKey: "no tracks"])
        }
        let vDuration = try await vAsset.load(.duration)
        let aDuration = try await aAsset.load(.duration)
        let duration = CMTimeMinimum(vDuration, aDuration)

        if let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: vTrack, at: .zero)
            target.preferredTransform = try await vTrack.load(.preferredTransform)
        }
        if let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: aTrack, at: .zero)
        }

        // passthrough keeps the original H.264 and AAC untouched, which is
        // fast and cannot fail on a codec the device will not re-encode
        if let out = try? await export(composition, preset: AVAssetExportPresetPassthrough) {
            return out
        }
        return try await export(composition, preset: AVAssetExportPresetHighestQuality)
    }

    private static func export(_ composition: AVMutableComposition,
                               preset: String) async throws -> URL {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        guard let export = AVAssetExportSession(asset: composition, presetName: preset) else {
            throw NSError(domain: "VEXEL", code: 2, userInfo: [NSLocalizedDescriptionKey: "no exporter"])
        }
        export.outputURL = out
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = preset != AVAssetExportPresetPassthrough
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            export.exportAsynchronously {
                if export.status == .completed {
                    cont.resume()
                } else {
                    try? FileManager.default.removeItem(at: out)
                    cont.resume(throwing: export.error ?? NSError(domain: "VEXEL", code: 3,
                                                                  userInfo: [NSLocalizedDescriptionKey: "export failed"]))
                }
            }
        }
        return out
    }

    /// Moves a finished file into the downloads folder and records it, but only
    /// after checking the file really plays: a half-written or unplayable file
    /// would otherwise sit in Downloads as a video that does nothing.
    private func finish(_ id: String, from temp: URL) {
        let name = id + ".mp4"
        let dest = folder.appendingPathComponent(name)
        Task {
            let asset = AVURLAsset(url: temp)
            let playable = (try? await asset.load(.isPlayable)) ?? false
            let seconds = ((try? await asset.load(.duration))?.seconds) ?? 0
            let size = (try? FileManager.default.attributesOfItem(atPath: temp.path))?[.size] as? Int64 ?? 0
            guard playable, seconds > 0.5, size > 4096 else {
                try? FileManager.default.removeItem(at: temp)
                fail(id, TR("الملف اللي نزل مش صالح — جرّب جودة أقل"))
                return
            }
            try? FileManager.default.removeItem(at: dest)
            do {
                try FileManager.default.moveItem(at: temp, to: dest)
            } catch {
                fail(id, TR("فشل التنزيل"))
                return
            }
            update(id) {
                $0.state = .completed
                $0.progress = 1
                $0.fileName = name
                $0.bytes = size
                $0.total = size
                $0.error = nil
            }
            jobs[id] = nil
            speeds[id] = nil
            resumeData[id] = nil
            resumeData[id + "|audio"] = nil
        }
    }

    private func cleanupTemps() {
        try? FileManager.default.removeItem(at: tempFolder)
    }
}

// MARK: - URLSession

extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard let key = downloadTask.taskDescription else { return }
        let id = key.replacingOccurrences(of: "|audio", with: "")
        if key.hasSuffix("|audio") {
            // the picture is already down: keep the bar where it is while the
            // sound arrives, so it never jumps back
            update(id) { if $0.state != .merging { $0.state = .merging } }
            return
        }
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : 0

        let now = Date()
        if let last = lastSample[id], now.timeIntervalSince(last.at) > 0.4 {
            let speed = Double(totalBytesWritten - last.bytes) / now.timeIntervalSince(last.at)
            let measured = max(0, speed)
            onMain { [weak self] in self?.speeds[id] = measured }
            lastSample[id] = (totalBytesWritten, now)
        } else if lastSample[id] == nil {
            lastSample[id] = (totalBytesWritten, now)
        }

        update(id) {
            $0.bytes = totalBytesWritten
            if total > 0 { $0.total = total }
            if $0.total > 0 {
                // the server often sends no length: the picker's estimate is
                // then the yardstick, held just under 100% until the file lands
                $0.progress = min(0.99, Double(totalBytesWritten) / Double($0.total))
            }
            if $0.state != .downloading && $0.state != .merging { $0.state = .downloading }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let key = downloadTask.taskDescription else { return }
        let isAudio = key.hasSuffix("|audio")
        let id = key.replacingOccurrences(of: "|audio", with: "")
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            fail(id, TR("السيرفر رفض التنزيل (\(http.statusCode))"))
            return
        }
        let temp = tempFolder.appendingPathComponent(UUID().uuidString + (isAudio ? ".m4a" : ".mp4"))
        do {
            try FileManager.default.moveItem(at: location, to: temp)
        } catch {
            fail(id, TR("فشل التنزيل"))
            return
        }
        tasks[key] = nil

        if isAudio {
            jobs[id]?.audioTemp = temp
            merge(id)
            return
        }

        if jobs[id]?.needsAudio == true {
            jobs[id]?.videoTemp = temp
            update(id) { $0.state = .merging; $0.progress = max($0.progress, 0.99) }
            if let audio = jobs[id]?.audioRemote {
                enqueue(id, url: audio, key: id + "|audio")
            } else {
                fail(id, TR("فشل التنزيل"))
            }
            return
        }

        finish(id, from: temp)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let key = task.taskDescription else { return }
        let id = key.replacingOccurrences(of: "|audio", with: "")
        if (error as NSError).code == NSURLErrorCancelled { return }
        if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            resumeData[key] = data
            update(id) { $0.state = .paused }
        } else {
            fail(id, error.localizedDescription)
        }
    }
}

// MARK: - muxing

extension DownloadManager {
    private func merge(_ id: String) {
        guard let job = jobs[id], let videoURL = job.videoTemp, let audioURL = job.audioTemp else { return }
        update(id) { $0.state = .merging }
        Task {
            do {
                let out = try await Self.mux(video: videoURL, audio: audioURL)
                try? FileManager.default.removeItem(at: videoURL)
                try? FileManager.default.removeItem(at: audioURL)
                finish(id, from: out)
            } catch {
                // merging failed: take YouTube's own single file with sound
                if let u = await InnerTube.muxedURL(id) {
                    jobs[id] = Job(needsAudio: false)
                    enqueue(id, url: u, key: id)
                    return
                }
                fail(id, TR("فشل التنزيل"))
            }
        }
    }

    /// Puts a video-only file and an audio-only file into one mp4.
    static func mux(video: URL, audio: URL) async throws -> URL {
        let composition = AVMutableComposition()
        let vAsset = AVURLAsset(url: video)
        let aAsset = AVURLAsset(url: audio)
        let vTracks = try await vAsset.loadTracks(withMediaType: .video)
        let aTracks = try await aAsset.loadTracks(withMediaType: .audio)
        guard let vTrack = vTracks.first, let aTrack = aTracks.first else {
            throw NSError(domain: "VEXEL", code: 1, userInfo: [NSLocalizedDescriptionKey: "no tracks"])
        }
        let vDuration = try await vAsset.load(.duration)
        let aDuration = try await aAsset.load(.duration)
        let duration = CMTimeMinimum(vDuration, aDuration)

        if let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: vTrack, at: .zero)
            target.preferredTransform = try await vTrack.load(.preferredTransform)
        }
        if let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: aTrack, at: .zero)
        }

        // passthrough keeps the original H.264 and AAC untouched, which is
        // fast and cannot fail on a codec the device will not re-encode
        if let out = try? await export(composition, preset: AVAssetExportPresetPassthrough) {
            return out
        }
        return try await export(composition, preset: AVAssetExportPresetHighestQuality)
    }

    private static func export(_ composition: AVMutableComposition,
                               preset: String) async throws -> URL {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        guard let export = AVAssetExportSession(asset: composition, presetName: preset) else {
            throw NSError(domain: "VEXEL", code: 2, userInfo: [NSLocalizedDescriptionKey: "no exporter"])
        }
        export.outputURL = out
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = preset != AVAssetExportPresetPassthrough
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            export.exportAsynchronously {
                if export.status == .completed {
                    cont.resume()
                } else {
                    try? FileManager.default.removeItem(at: out)
                    cont.resume(throwing: export.error ?? NSError(domain: "VEXEL", code: 3,
                                                                  userInfo: [NSLocalizedDescriptionKey: "export failed"]))
                }
            }
        }
        return out
    }

    /// Moves a finished file into the downloads folder and records it.
    private func finish(_ id: String, from temp: URL) {
        let name = id + ".mp4"
        let dest = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: temp, to: dest)
        } catch {
            fail(id, TR("فشل التنزيل"))
            return
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: dest.path))?[.size] as? Int64 ?? 0
        update(id) {
            $0.state = .completed
            $0.progress = 1
            $0.fileName = name
            $0.bytes = size
            $0.total = size
            $0.error = nil
        }
        jobs[id] = nil
        speeds[id] = nil
        resumeData[id] = nil
        resumeData[id + "|audio"] = nil
    }
}
