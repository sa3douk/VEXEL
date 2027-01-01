import SwiftUI
import ImageIO

// MARK: - Logo
//
// The official VEXEL mark: a bold V, no frame and no sparkle, drawn as a path
// so it stays sharp at every size. Proportions come straight from the artwork
// (596 x 500 box), and the notch is cut with the even-odd rule.
struct LogoMark: View {
    var size: CGFloat = 32
    var body: some View { VexelMark(height: size) }
}

struct VexelMark: View {
    var height: CGFloat = 28
    var color: Color = NX.mark
    private var width: CGFloat { height * VexelV.aspect }

    var body: some View {
        VexelV()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: width, height: height)
    }
}

struct VexelV: Shape {
    static let aspect: CGFloat = 596.0 / 500.0

    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        // outer edge
        path.move(to: p(0.0000, 0.0000))
        path.addLine(to: p(1.0000, 0.0000))
        path.addLine(to: p(0.4128, 1.0000))
        path.addLine(to: p(0.0000, 1.0000))
        path.closeSubpath()
        // the V opening
        path.move(to: p(0.1141, 0.1200))
        path.addLine(to: p(0.2852, 0.1200))
        path.addLine(to: p(0.2886, 0.6120))
        path.addLine(to: p(0.6107, 0.1200))
        path.addLine(to: p(0.8020, 0.1200))
        path.addLine(to: p(0.3557, 0.8480))
        path.addLine(to: p(0.1141, 0.8480))
        path.closeSubpath()
        return path
    }
}

// MARK: - Image: bundled asset ("asset:name") or remote

// MARK: - Images: one shared cache, decoded off the main thread
//
// The old AsyncImage path re-downloaded and re-decoded every picture each time
// a row came back on screen, on the main thread. This keeps one memory cache,
// one disk cache and does the decoding on a background queue, sized to what is
// actually drawn.
final class ImageLoader {
    static let shared = ImageLoader()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.urlCache = URLCache(memoryCapacity: 24 * 1024 * 1024,
                                diskCapacity: 192 * 1024 * 1024,
                                diskPath: "vexel.images")
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        cfg.timeoutIntervalForRequest = 20
        session = URLSession(configuration: cfg)
        memory.countLimit = 220
        memory.totalCostLimit = 56 * 1024 * 1024
    }

    private func key(_ url: URL, _ px: CGFloat) -> NSString { "\(url.absoluteString)#\(Int(px))" as NSString }

    func cached(_ url: URL, _ px: CGFloat) -> UIImage? { memory.object(forKey: key(url, px)) }

    func image(_ url: URL, _ px: CGFloat) async -> UIImage? {
        let k = key(url, px)
        if let hit = memory.object(forKey: k) { return hit }
        guard let (data, _) = try? await session.data(from: url) else { return nil }
        let img = await Task.detached(priority: .utility) { ImageLoader.downsample(data, px) }.value
        if let img { memory.setObject(img, forKey: k, cost: Int(img.size.width * img.size.height) * 4) }
        return img
    }

    static func downsample(_ data: Data, _ px: CGFloat) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(48, px)
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A picture from the shared loader: never a spinner, never a re-decode.
struct CachedImage: View {
    let url: URL?
    var maxPixel: CGFloat = 900
    var contentMode: ContentMode = .fill
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else {
                Color.white.opacity(0.05)
            }
        }
        .task(id: url?.absoluteString) {
            guard let url else { image = nil; return }
            if let hit = ImageLoader.shared.cached(url, maxPixel) { image = hit; return }
            let loaded = await ImageLoader.shared.image(url, maxPixel)
            if !Task.isCancelled { image = loaded }
        }
    }
}

struct RemoteImage: View {
    let url: URL?
    var radius: CGFloat = NX.rThumb
    var contentMode: ContentMode = .fill

    private var assetName: String? {
        guard let s = url?.absoluteString, s.hasPrefix("asset:") else { return nil }
        return String(s.dropFirst(6))
    }

    var body: some View {
        Group {
            if let name = assetName {
                Image(name).resizable().aspectRatio(contentMode: contentMode)
            } else {
                CachedImage(url: url, maxPixel: 900, contentMode: contentMode)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct Avatar: View {
    let url: URL?
    var size: CGFloat = 32
    var body: some View {
        RemoteImage(url: url, radius: size / 2)
            .frame(width: size, height: size)
            .clipped()
    }
}


// MARK: - Channel avatar ("letter:<char>:<hexFrom>:<hexTo>" in demo, image otherwise)
struct ChannelAvatar: View {
    let spec: String?
    var size: CGFloat = 36
    var initial: String = ""

    private var fallbackLetter: String {
        if !initial.isEmpty { return String(initial.prefix(1)).uppercased() }
        return Loc.shared.isRTL ? "ق" : "C"
    }

    private var fallbackCircle: some View {
        Circle()
            .fill(LinearGradient(colors: [Color(hex: 0xA8C6F0), Color(hex: 0x6E93C8)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(
                Text(fallbackLetter)
                    .font(NX.ar(size * 0.42, .semibold))
                    .foregroundStyle(Color(hex: 0x0C0E12))
                    .lineLimit(1)
            )
    }

    var body: some View {
        if let s = spec, s.hasPrefix("letter:") {
            let p = s.split(separator: ":", omittingEmptySubsequences: false)
            let letter = p.count > 1 ? String(p[1]) : (Loc.shared.isRTL ? "ن" : "V")
            let c0 = p.count > 2 ? Color(hexString: String(p[2])) : NX.accent
            let c1 = p.count > 3 ? Color(hexString: String(p[3])) : NX.accent
            Circle()
                .fill(LinearGradient(colors: [c0, c1], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size, height: size)
                .overlay(
                    Text(letter)
                        .font(NX.ar(size * 0.42, .semibold))
                        .foregroundStyle(Color(hex: 0x0C0E12))
                        .lineLimit(1)
                )
        } else if let raw = spec, !raw.isEmpty, let u = URL(string: raw) {
            // a letter sits behind the image, so a slow or failed load is never
            // an endless spinner
            fallbackCircle
                .overlay(
                    CachedImage(url: u, maxPixel: size * 3, contentMode: .fill)
                )
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            fallbackCircle.frame(width: size, height: size)
        }
    }
}

// MARK: - Flat header (reference layout: logo + search + bell + avatar)
struct NXTopBar: View {
    enum Style { case home, titled(String) }
    var style: Style = .home
    var onBack: (() -> Void)? = nil
    var onSearch: (() -> Void)? = nil
    var onMore: (() -> Void)? = nil
    var onBell: (() -> Void)? = nil
    var onSettings: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 4) {
            switch style {
            case .home:
                brand
                Spacer(minLength: 8)
                iconButton("search", action: onSearch)
            case .titled(let title):
                // no back arrow on a screen that has nothing behind it
                if let onBack {
                    Button { onBack() } label: {
                        NXIcon(name: "back", size: 22, color: NX.text)
                            .rotationEffect(.degrees(Loc.shared.isRTL ? 180 : 0))
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(Pressable(scale: 0.92))
                } else {
                    Color.clear.frame(width: 40, height: 40)
                }
                Spacer(minLength: 0)
                Text(title)
                    .font(NX.ar(15, .semibold))
                    .foregroundStyle(NX.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if onMore != nil {
                    iconButton("more", action: onMore)
                } else {
                    Color.clear.frame(width: 40, height: 40)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    private var brand: some View {
        HStack(spacing: 8) {
            LogoMark(size: 28)
            Text("VEXEL")
                .font(NX.latin(19, .bold))
                .tracking(0.2)
                .foregroundStyle(NX.text)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func iconButton(_ name: String, action: (() -> Void)?, dot: Bool = false) -> some View {
        Button { action?() } label: {
            ZStack(alignment: .topTrailing) {
                NXIcon(name: name, size: 21, color: NX.text)
                    .frame(width: 40, height: 40)
                if dot {
                    Circle().fill(NX.accent).frame(width: 6, height: 6)
                        .padding(.top, 9).padding(.trailing, 9)
                }
            }
        }
        .buttonStyle(Pressable(scale: 0.92))
    }
}

// MARK: - Section head (prototype: .sec-head)
struct SecHead: View {
    let title: String
    var small: Bool = false
    var link: String? = nil
    var onLink: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title)
                .font(NX.ar(small ? 14 : 19, .bold))
                .tracking(-0.19)
                .foregroundStyle(NX.text)
            Spacer(minLength: 0)
            if let l = link {
                Button { onLink?() } label: {
                    Text(l).font(NX.ar(12.5, .semibold)).foregroundStyle(NX.accent)
                }
                .buttonStyle(Pressable(scale: 0.94))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, small ? 6 : 12)
        .padding(.bottom, 12)
    }
}

// MARK: - Feed card (YouTube: 16:9 thumb, avatar + 2-line title + grey meta + ⋮)
struct VideoCard: View {
    let item: PipedVideoItem
    var index: Int = 0
    var showAvatar: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                Color.clear
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay { RemoteImage(url: item.thumbURL, radius: 12) }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if let d = item.duration, d > 0 {
                    Text(durationText(d))
                        .font(NX.latin(11.5, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.black.opacity(0.78))
                        )
                        .padding(7)
                }

                if let p = item.progress, p > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.30))
                            Capsule().fill(NX.accent)
                                .frame(width: geo.size.width * p)
                        }
                    }
                    .frame(height: 3)
                    .padding(.horizontal, 0)
                    .padding(.bottom, 0)
                }
            }
            .overlay(alignment: .topLeading) {
                if item.isLive == true {
                    Text("LIVE")
                        .font(NX.latin(10.5, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(NX.accent))
                        .padding(8)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                if showAvatar { ChannelAvatar(spec: item.uploaderAvatar, size: 36, initial: item.uploaderName ?? "") }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.displayTitle)
                        .font(NX.ar(14.5, .medium))
                        .lineSpacing(2)
                        .foregroundStyle(NX.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 0) {
                        Text(shortChannel(item.uploaderName))
                        MetaDot()
                        Text(item.views.map { Loc.shared.viewsShort($0) } ?? "")
                        MetaDot()
                        Text(item.uploadedDate ?? "")
                    }
                    .font(NX.ar(12))
                    .foregroundStyle(NX.text3)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                NXIcon(name: "more", size: 16, color: NX.text3)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .padding(.top, -10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .riseIn(index)
    }
}

// MARK: - List row (prototype: .result)
struct VideoRow: View {
    let item: PipedVideoItem
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack(alignment: .bottomTrailing) {
                RemoteImage(url: item.thumbURL, radius: 10)
                    .frame(width: 160, height: 90)
                    .clipped()
                if let d = item.duration, d > 0 {
                    Text(durationText(d))
                        .font(NX.latin(10.5, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color(hex: 0x0A0B0D).opacity(0.62)))
                        .padding(6)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(item.displayTitle)
                    .font(NX.ar(15, .semibold))
                    .foregroundStyle(NX.text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Avatar(url: URL(string: item.uploaderAvatar ?? ""), size: 18)
                    Text(item.uploaderName ?? "")
                        .font(NX.ar(12))
                        .foregroundStyle(NX.text3)
                        .lineLimit(1)
                }
                HStack(spacing: 0) {
                    Text(item.views.map { Loc.shared.viewsShort($0) } ?? "")
                        .foregroundStyle(NX.text3)
                    MetaDot()
                    Text(item.uploadedDate ?? "")
                        .foregroundStyle(NX.text3)
                }
                .font(NX.ar(12))
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            NXIcon(name: "more", size: 18, color: NX.text3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
    }
}

// MARK: - Chip (YouTube: #272727 surface, active = white with dark text)
struct Chip: View {
    let text: String
    var selected: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(NX.ar(15, selected ? .semibold : .medium))
                .foregroundStyle(selected ? NX.chipInk : NX.text)
                .lineLimit(1)
                .frame(height: 36)
                .padding(.horizontal, 16)
                .nxGlassCapsule(tint: selected ? Color.white.opacity(0.62) : nil, interactive: true)
        }
        .buttonStyle(Pressable(scale: 0.96))
    }
}

// MARK: - Section head (h2 19 bold, padding 6 18 12)
struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack {
            Text(title)
                .font(NX.ar(19, .bold))
                .tracking(-0.19)
                .foregroundStyle(NX.text)
            Spacer()
            if let a = actionTitle, let act = action {
                Button(a, action: act)
                    .font(NX.ar(12.5, .semibold))
                    .foregroundStyle(NX.accent)
            }
        }
        .padding(.top, 6)
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }
}

// MARK: - Buttons (.btn / .btn.primary / .btn.tonal / .act)
struct NXButton: View {
    enum Kind { case normal, primary, tonal }
    let title: String
    var icon: String? = nil
    var kind: Kind = .normal
    var small: Bool = false
    var wide: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let i = icon { NXIcon(name: i, size: small ? 15 : 16, color: kind == .primary ? NX.ink : NX.text) }
                Text(title).font(NX.ar(small ? 12.5 : 13.5, .semibold))
            }
            .foregroundStyle(kind == .primary ? NX.ink : NX.text)
            .frame(maxWidth: wide ? .infinity : nil)
            .frame(height: small ? 32 : 38)
            .padding(.horizontal, small ? 14 : 18)
            .nxGlassCapsule(tint: kind == .primary ? NX.accent.opacity(0.55) : nil, interactive: true)
        }
        .buttonStyle(Pressable())
    }
}

// action pill on the watch screen (.act / .act.on)
struct ActionPill: View {
    let icon: String
    let title: String
    var on: Bool = false
    var compact: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                NXIcon(name: icon, size: 16, color: on ? NX.accent : NX.text)
                if !compact {
                    Text(title).font(NX.ar(12.5, .semibold)).lineLimit(1)
                        .foregroundStyle(on ? NX.accent : NX.text)
                }
            }
            .frame(height: 38)
            .padding(.horizontal, compact ? 13 : 16)
            .nxGlassCapsule(tint: on ? NX.accent.opacity(0.22) : nil)
        }
        .buttonStyle(Pressable())
    }
}

// MARK: - Mini player (reference: floating card above the dock)
struct MiniPlayer: View {
    let item: PipedVideoItem
    var onClose: () -> Void = {}
    var onPlay: () -> Void = {}

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RemoteImage(url: item.thumbURL, radius: 12)
                    .frame(width: 78, height: 45)
                    .clipped()
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayTitle)
                    .font(NX.ar(12.5, .semibold))
                    .foregroundStyle(NX.text)
                    .lineLimit(2)
                HStack(spacing: 5) {
                    Circle().fill(NX.accent).frame(width: 5, height: 5)
                    Text(shortChannel(item.uploaderName))
                        .font(NX.ar(10.5))
                        .foregroundStyle(NX.text3)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            NXIcon(name: "play", size: 20, color: NX.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .onTapGesture { onPlay() }
            NXIcon(name: "plus", size: 18, color: NX.text)
                .rotationEffect(.degrees(45))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .onTapGesture { onClose() }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .nxGlassRounded(18)
        .padding(.horizontal, 16)
    }
}

// MARK: - Vertical action item (reference: icon above label, with counts)
struct VAction: View {
    let icon: String
    let title: String
    var on: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) { VActionLabel(icon: icon, title: title, on: on) }
            .buttonStyle(Pressable(scale: 0.94))
    }
}

struct VActionLabel: View {
    let icon: String
    let title: String
    var on: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            NXIcon(name: icon, size: 20, color: on ? NX.accent : NX.text)
            Text(title)
                .font(NX.ar(11, .medium))
                .foregroundStyle(on ? NX.accent : NX.text2)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}

/// Visual half of ActionPill, for ShareLink and other non-Button containers.
struct ActionLabel: View {
    let icon: String
    let title: String
    var on: Bool = false
    var body: some View {
        HStack(spacing: 7) {
            NXIcon(name: icon, size: 16, color: on ? NX.accent : NX.text)
            if !title.isEmpty {
                Text(title).font(NX.ar(12.5, .semibold)).lineLimit(1)
                    .foregroundStyle(on ? NX.accent : NX.text)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: 38)
        .padding(.horizontal, title.isEmpty ? 13 : 16)
        .nxGlassShape(Capsule(style: .continuous), tint: on ? NX.accent.opacity(0.22) : nil, interactive: true)
    }
}

// MARK: - Back button (custom, so it sits inside the safe area)
struct NXBackButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: {
            NXIcon(name: "back", size: 20, color: NX.text)
                .rotationEffect(.degrees(Loc.shared.isRTL ? 180 : 0))
                .frame(width: 40, height: 40)
                .nxGlassCapsule(interactive: true)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - States
struct EmptyBox: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            NXIcon(name: icon, size: 30, color: NX.accent.opacity(0.85))
            Text(title).font(NX.ar(15.5, .semibold)).foregroundStyle(NX.text).multilineTextAlignment(.center)
            if let s = subtitle {
                Text(s).font(NX.ar(13)).foregroundStyle(NX.text3).multilineTextAlignment(.center)
            }
            if let r = retry {
                NXButton(title: TR("جرّب تاني"), kind: .primary, small: true, action: r)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .glass(NX.rDesc, kind: .soft)
        .padding(.horizontal, NX.hpad)
    }
}

struct LoadingBox: View {
    var body: some View {
        VStack(spacing: 10) {
            ProgressView().tint(NX.accent)
            Text(TR("بنجيب البيانات…")).font(NX.ar(12.5)).foregroundStyle(NX.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}


struct MetaDot: View {
    var body: some View {
        Circle().fill(NX.text3).frame(width: 3, height: 3).padding(.horizontal, 6)
    }
}

/// The prototype shows the short channel name (before the " — " suffix).
func shortChannel(_ name: String?) -> String {
    guard let n = name else { return "" }
    return n.components(separatedBy: " — ").first ?? n
}


// MARK: - Loading placeholders
struct Shimmer: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.10), .clear],
                        startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.7)
                    .offset(x: phase * geo.size.width * 1.7)
                }
                .allowsHitTesting(false)
            )
            .clipped()

    }
}

extension View {
    func shimmer() -> some View { modifier(Shimmer()) }
}

struct SkeletonBar: View {
    var width: CGFloat = 0.6      // fraction of the row
    var height: CGFloat = 12
    var body: some View {
        GeometryReader { geo in
            RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .frame(width: max(12, geo.size.width * width), height: height)
                .shimmer()
        }
        .frame(height: height)
    }
}

struct SkeletonCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .aspectRatio(16 / 9, contentMode: .fit)
                .shimmer()
            HStack(alignment: .top, spacing: 12) {
                Circle().fill(Color.white.opacity(0.07)).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 7) {
                    SkeletonBar(width: 0.92, height: 12)
                    SkeletonBar(width: 0.62, height: 12)
                    SkeletonBar(width: 0.4, height: 9)
                }
            }
        }
    }
}

// MARK: - Download progress (a filling bar inside the pill)
struct DownloadProgressLabel: View {
    let progress: Double
    let text: String
    var paused: Bool = false
    var failed: Bool = false

    private var tint: Color { failed ? NX.danger : NX.accent }

    var body: some View {
        HStack(spacing: 7) {
            NXIcon(name: failed ? "download" : (paused ? "play" : "download"),
                   size: 15, color: failed ? tint : NX.text)
            Text(text)
                .font(NX.ar(12.5, .semibold))
                .foregroundStyle(failed ? tint : NX.text)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(height: 38)
        .padding(.horizontal, 16)
        .fixedSize(horizontal: true, vertical: false)
        .nxGlassShape(Capsule(style: .continuous),
                      tint: failed ? tint.opacity(0.18) : NX.accent.opacity(0.16),
                      interactive: true)
        .overlay(alignment: .leading) {
            GeometryReader { g in
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.30))
                    .frame(width: max(0, min(1, progress)) * g.size.width)
            }
            .clipShape(Capsule(style: .continuous))
            .allowsHitTesting(false)
        }
    }
}
