import SwiftUI

struct PlaylistView: View {
    let playlistID: UUID
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppStore

    private var playlist: LocalPlaylist? { store.playlists.first { $0.id == playlistID } }

    private var demoVideos: [PipedVideoItem] { Demo.isOn ? Array(Demo.videos.prefix(10)) : [] }

    var body: some View {
        VStack(spacing: 0) {
            NXTopBar(style: .titled(TR("قائمة التشغيل")), onBack: { dismiss() })
            ScrollView {
                VStack(spacing: 0) {
                    if let p = playlist, !p.videos.isEmpty {
                        hero(title: p.name, by: TR("قائمة خاصة بيك"),
                             stats: Loc.shared.videoCount(p.videos.count), count: p.videos.count,
                             a: videoThumb(p.videos.first?.id ?? ""), b: nil)
                        actions(first: p.videos.first?.id)
                        SecHead(title: TR("الفيديوهات"), small: true)
                        LazyVStack(spacing: 0) {
                            ForEach(Array(p.videos.enumerated()), id: \.element.id) { i, v in
                                NavigationLink(value: Route.watch(v.id)) {
                                    trackRow(videoID: v.id, index: i + 1, title: v.title, channel: v.channelName,
                                             thumb: videoThumb(v.id), duration: v.duration, playing: false)
                                }
                                .buttonStyle(Pressable())
                            }
                        }
                        deleteRow
                    } else if Demo.isOn {
                        hero(title: TR("فيزياء — مراجعة ليلة الامتحان"),
                             by: TR("دروس الفيزياء — م. كريم · قائمة عامة"),
                             stats: TR("12 فيديو · 4 س 12 د · محدّثة اليوم"), count: 12,
                             a: Demo.videos[0].thumbURL, b: nil)
                        actions(first: Demo.videos[0].videoID)
                        SecHead(title: TR("الفيديوهات"), small: true)
                        LazyVStack(spacing: 0) {
                            ForEach(Array(demoVideos.enumerated()), id: \.element.id) { i, v in
                                NavigationLink(value: Route.watch(v.videoID ?? "")) {
                                    trackRow(videoID: v.videoID ?? "", index: i + 1, title: v.displayTitle, channel: shortChannel(v.uploaderName),
                                             thumb: v.thumbURL, duration: v.duration, playing: i == 1)
                                }
                                .buttonStyle(Pressable())
                            }
                        }
                    } else {
                        EmptyBox(icon: "playlist", title: TR("القائمة مش موجودة")).padding(.top, 40)
                    }
                }
                .padding(.bottom, NX.bottomPad + 24)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func hero(title: String, by: String, stats: String, count: Int, a: URL?, b: URL?) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(NX.ar(20, .bold))
                    .tracking(-0.3)
                    .foregroundStyle(NX.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(by).font(NX.ar(12)).foregroundStyle(NX.text3).lineLimit(2)
                Text(stats).font(NX.ar(12)).foregroundStyle(NX.text3).lineLimit(2)
            }
            Spacer(minLength: 0)
            ZStack(alignment: .bottomLeading) {
                HStack(spacing: 1) {
                    RemoteImage(url: a, radius: 0).frame(width: 55, height: 76).clipped()
                    if let b = b { RemoteImage(url: b, radius: 0).frame(width: 55, height: 76).clipped() }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                Text("\(count)")
                    .font(NX.latin(15, .bold))
                    .foregroundStyle(.white)
                    .padding(8)
            }
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        }
        .padding(.horizontal, NX.hpad)
        .padding(.top, 10)
    }

    private func actions(first: String?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if let f = first {
                    NavigationLink(value: Route.watch(f)) {
                        HStack(spacing: 8) {
                            NXIcon(name: "play", size: 15, color: NX.ink)
                            Text(TR("تشغيل الكل")).font(NX.ar(13.5, .semibold)).foregroundStyle(NX.ink)
                        }
                        .frame(height: 38)
                        .padding(.horizontal, NX.hpad)
                        .background(Capsule().fill(NX.accent))
                    }
                    .buttonStyle(Pressable())
                }
            }
            .padding(.horizontal, NX.hpad)
        }
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    private func trackRow(videoID: String, index: Int, title: String, channel: String, thumb: URL?, duration: Int?, playing: Bool) -> some View {
        HStack(spacing: 12) {
            Group {
                if playing {
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { i in
                            Capsule().fill(NX.accent)
                                .frame(width: 2.5, height: i == 1 ? 12 : 7)
                        }
                    }
                } else {
                    Text("\(index)").font(NX.latin(12)).foregroundStyle(NX.text3)
                }
            }
            .frame(width: 20)

            ZStack(alignment: .bottomTrailing) {
                RemoteImage(url: thumb, radius: NX.rSmallThumb)
                    .frame(width: 130, height: 73)
                    .clipped()
                if let d = duration, d > 0 {
                    Text(durationText(d))
                        .font(NX.latin(10.5, .semibold)).monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color(hex: 0x0A0B0D).opacity(0.62)))
                        .padding(6)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(NX.ar(13.5, .semibold)).foregroundStyle(NX.text).lineLimit(2)
                Text(channel).font(NX.ar(12)).foregroundStyle(NX.text3).lineLimit(1)
            }
            Spacer(minLength: 0)
            Menu {
                Button(TR("شيله من القائمة")) { store.removeVideo(videoID, from: playlistID) }
                if index > 1 {
                    Button(TR("طلّعه لفوق")) { store.moveVideo(in: playlistID, from: index - 1, to: index - 2) }
                }
            } label: {
                NXIcon(name: "more", size: 16, color: NX.text3)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, NX.hpad)
        .padding(.vertical, 9)
        .background {
            if playing {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                    .padding(.horizontal, 12)
            }
        }
    }

    private var deleteRow: some View {
        NXButton(title: TR("امسح القائمة"), wide: true) {
            store.deletePlaylist(playlistID)
            dismiss()
        }
            .padding(.horizontal, NX.hpad)
            .padding(.top, 18)
    }
}
