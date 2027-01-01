import SwiftUI
import CoreText
import UIKit

// MARK: - Design tokens, taken 1:1 from the approved prototype's DESIGN-TOKENS.md
enum NX {
    // color
    static let bg       = Color(hex: 0x05060A)
    static let mark     = Color(hex: 0xCED3FB)          // the VEXEL mark
    static let ink      = Color(hex: 0xFFFFFF)          // text on the accent (YouTube red)
    static let text     = Color(hex: 0xF6F7FA)
    static let text2    = Color(hex: 0xF6F7FA).opacity(0.72)
    static let text3    = Color(hex: 0xF6F7FA).opacity(0.48)
    static let danger   = Color(hex: 0xE5484D)
    /// The accent is the user's choice; red is the default.
    static var accent: Color { NXTheme.shared.accent }
    static let chipBg   = Color(hex: 0x272727)          // YouTube chip surface
    static let chipInk  = Color(hex: 0x0F0F0F)          // text on the active chip
    static let edge     = Color.white.opacity(0.16)
    static let edgeSoft = Color.white.opacity(0.09)
    static let ink66    = Color(hex: 0xF6F7FA).opacity(0.66)

    // radii
    static let rChip: CGFloat      = 999
    static let rThumb: CGFloat     = 24
    static let rTopBar: CGFloat    = 24
    static let rRail: CGFloat      = 30
    static let rDock: CGFloat      = 34
    static let rDockItem: CGFloat  = 25
    static let rSmallThumb: CGFloat = 18
    static let rDesc: CGFloat      = 22
    static let rBanner: CGFloat    = 26
    static let rLogo: CGFloat      = 11
    static let rLogoRail: CGFloat  = 13

    // layout
    static let hpad: CGFloat      = 16
    static let feedGap: CGFloat   = 26
    static let bottomPad: CGFloat = 206
    static let topBarH: CGFloat   = 58
    static let dockH: CGFloat     = 66
    static let dockItemH: CGFloat = 49
    static let iconBtn: CGFloat   = 38

    // motion
    static let curve = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5)
    static let dockCurve = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.28)

    // type — Arabic family for Arabic, Latin family for the wordmark and numbers
    static func ar(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(arabicName(weight), size: size)
    }
    static func latin(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(latinName(weight), size: size)
    }
    static func arabicName(_ w: Font.Weight) -> String {
        switch w {
        case .medium: return "IBMPlexSansArabic-Medium"
        case .semibold: return "IBMPlexSansArabic-SemiBold"
        case .bold, .heavy, .black: return "IBMPlexSansArabic-Bold"
        default: return "IBMPlexSansArabic-Regular"
        }
    }
    static func latinName(_ w: Font.Weight) -> String {
        switch w {
        case .medium: return "VexelLatin-Medium"
        case .semibold: return "VexelLatin-SemiBold"
        case .bold, .heavy, .black: return "VexelLatin-Bold"
        default: return "VexelLatin-Regular"
        }
    }
}

extension Color {
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(cleaned, radix: 16) ?? 0xA8C6F0)
    }

    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

// MARK: - Fonts (bundled IBM Plex Sans Arabic / Latin, registered at launch)
enum Fonts {
    static let files = [
        "plex-arabic-400", "plex-arabic-500", "plex-arabic-600", "plex-arabic-700",
        "vexel-latin-400", "vexel-latin-500", "vexel-latin-600", "vexel-latin-700"
    ]
    static func register() {
        for name in files {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

// MARK: - Ambient light behind the glass (4 radial gradients from the prototype)
struct AmbientBackground: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                NX.bg
                blob(cx: 0.82, cy: 0.08, w: 0.42, h: 0.32, color: Color(hex: 0x78A8F0).opacity(0.30), geo: geo)
                blob(cx: 0.12, cy: 0.22, w: 0.38, h: 0.30, color: Color(hex: 0x9678F0).opacity(0.20), geo: geo)
                blob(cx: 0.68, cy: 0.92, w: 0.46, h: 0.34, color: Color(hex: 0x5AC8DC).opacity(0.16), geo: geo)
                blob(cx: 0.08, cy: 0.88, w: 0.40, h: 0.30, color: Color(hex: 0xF0A0BE).opacity(0.13), geo: geo)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func blob(cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat, color: Color, geo: GeometryProxy) -> some View {
        let bw = geo.size.width * w
        let bh = geo.size.height * h
        return Ellipse()
            .fill(RadialGradient(colors: [color, color.opacity(0)], center: .center,
                                 startRadius: 0, endRadius: max(bw, bh) / 2))
            .frame(width: bw, height: bh)
            .blur(radius: 40)
            .position(x: geo.size.width * cx, y: geo.size.height * cy)
    }
}

// MARK: - Glass recipes
enum GlassKind {
    case standard   // top bar, rail, panels
    case soft       // chips, small buttons
    case dock       // floating tab bar
    case desc       // description card / player controls

    var topAlpha: Double {
        switch self {
        case .standard: return 0.20
        case .soft: return 0.14
        case .dock: return 0.22
        case .desc: return 0.11
        }
    }
    var base: Color {
        switch self {
        case .standard: return Color(hex: 0x0E1016).opacity(0.55)
        case .soft: return Color(hex: 0x12141B).opacity(0.46)
        case .dock: return Color(hex: 0x0E1016).opacity(0.62)
        case .desc: return Color(hex: 0x10121A).opacity(0.42)
        }
    }
    var edge: Color {
        switch self {
        case .dock: return Color.white.opacity(0.20)
        case .soft, .desc: return Color.white.opacity(0.10)
        default: return Color.white.opacity(0.16)
        }
    }
    var topHighlight: Double {
        switch self {
        case .dock: return 0.42
        case .standard: return 0.32
        case .soft: return 0.22
        case .desc: return 0.18
        }
    }
    var shadow: (Color, CGFloat, CGFloat, CGFloat) {
        switch self {
        case .dock: return (Color.black.opacity(0.6), 22, 0, 60)
        case .standard: return (Color.black.opacity(0.42), 14, 0, 36)
        case .soft: return (Color.black.opacity(0.25), 6, 0, 16)
        case .desc: return (Color.black.opacity(0.30), 10, 0, 24)
        }
    }
}

struct GlassBackground: View {
    var radius: CGFloat
    var kind: GlassKind = .standard

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(kind.base)
            shape.fill(.ultraThinMaterial)
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(kind.topAlpha), location: 0),
                        .init(color: .white.opacity(kind.topAlpha * 0.22), location: 0.45),
                        .init(color: .white.opacity(0.03), location: 1)
                    ],
                    startPoint: UnitPoint(x: 0.42, y: 0),
                    endPoint: UnitPoint(x: 0.58, y: 1)
                )
            )
        }
        .overlay(
            shape.strokeBorder(kind.edge, lineWidth: 1)
        )
        .overlay(
            // inset top highlight + faint bottom edge
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(kind.topHighlight), location: 0),
                        .init(color: .white.opacity(0.04), location: 0.5),
                        .init(color: .white.opacity(0.06), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                ),
                lineWidth: 1
            )
        )
        .shadow(color: kind.shadow.0, radius: kind.shadow.3, x: 0, y: kind.shadow.2)
    }
}

extension View {
    func glass(_ radius: CGFloat = NX.rThumb, kind: GlassKind = .standard) -> some View {
        background(GlassBackground(radius: radius, kind: kind))
    }
}

// MARK: - Icon (exact SVG paths from the prototype)
struct NXIcon: View {
    let name: String
    var size: CGFloat = 22
    var color: Color = NX.text

    var body: some View {
        SVGPathShape(path: NXIcons.path(name))
            .fill(color)
            .frame(width: size, height: size)
    }
}

struct SVGPathShape: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24.0
        return path.applying(CGAffineTransform(scaleX: s, y: s))
    }
}

// MARK: - Press feedback (tap only)
struct Pressable: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

// MARK: - Card entrance: opacity 0→1, y +14→0, 0.5s, stagger 40ms
struct RiseIn: ViewModifier {
    let index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 14)
            .onAppear {
                withAnimation(NX.curve.delay(Double(min(index, 6)) * 0.04)) { shown = true }
            }
    }
}

extension View {
    func riseIn(_ index: Int) -> some View { modifier(RiseIn(index: index)) }
}

// MARK: - Helpers
struct Hairline: View {
    var color: Color = Color.white.opacity(0.08)
    var body: some View { Rectangle().fill(color).frame(height: 1) }
}

/// Language-aware number and unit formatting lives in `Loc`.
func compactNumber(_ n: Int) -> String { Loc.shared.compact(n) }
func compactCount(_ n: Int) -> String { Loc.shared.views(n) }

/// Local artwork in demo mode, otherwise the public YouTube thumbnail.
func videoThumb(_ id: String) -> URL? {
    if let asset = Demo.thumbAsset(for: id) { return URL(string: "asset:\(asset)") }
    return URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
}

func durationText(_ seconds: Int?) -> String { Loc.shared.duration(seconds) }

func relativeDate(_ ts: Int?) -> String { Loc.shared.ago(ts) }


// MARK: - Top inset
/// The device's own top inset (status bar / island). Screens pin their header
/// to this so no navigation container can add a second, empty strip above it.
var nxTopInset: CGFloat {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes {
        if let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first,
           window.safeAreaInsets.top > 0 {
            return window.safeAreaInsets.top
        }
    }
    return 47
}

struct RootHeaderInset: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.top, nxTopInset)
            .ignoresSafeArea(edges: .top)
    }
}

extension View {
    /// Applied only to the four tab roots, never to pushed screens.
    func rootHeaderInset() -> some View { modifier(RootHeaderInset()) }
}


// MARK: - Accent colour (chosen in Settings, remembered)
final class NXTheme: ObservableObject {
    static let shared = NXTheme()

    struct Choice: Identifiable, Hashable {
        let id: String
        let hex: UInt32
        var color: Color { Color(hex: hex) }
    }

    static let palette: [Choice] = [
        Choice(id: "red", hex: 0xFF0000),
        Choice(id: "blue", hex: 0x3B82F6),
        Choice(id: "green", hex: 0x22C55E),
        Choice(id: "purple", hex: 0xA855F7),
        Choice(id: "orange", hex: 0xF97316),
        Choice(id: "pink", hex: 0xEC4899),
        Choice(id: "white", hex: 0xE5E7EB)
    ]

    private static let key = "nx.accent"
    private static let migrateKey = "nx.accent.greenDefault"
    static let defaultHex: UInt32 = 0x22C55E      // green

    @Published private(set) var accentHex: UInt32

    private init() {
        let stored = UserDefaults.standard.integer(forKey: NXTheme.key)
        // one-time: builds before this one shipped pink as the stored default
        if UserDefaults.standard.bool(forKey: NXTheme.migrateKey) == false {
            if stored == 0 || UInt32(stored) == 0xEC4899 {
                UserDefaults.standard.set(Int(NXTheme.defaultHex), forKey: NXTheme.key)
            }
            UserDefaults.standard.set(true, forKey: NXTheme.migrateKey)
            accentHex = UInt32(UserDefaults.standard.integer(forKey: NXTheme.key))
            return
        }
        accentHex = stored == 0 ? NXTheme.defaultHex : UInt32(stored)
    }

    var accent: Color { Color(hex: accentHex) }

    var choice: Choice {
        NXTheme.palette.first { $0.hex == accentHex } ?? NXTheme.palette[0]
    }

    func select(_ choice: Choice) {
        accentHex = choice.hex
        UserDefaults.standard.set(Int(choice.hex), forKey: NXTheme.key)
    }
}
