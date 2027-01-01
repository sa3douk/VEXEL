import SwiftUI

// MARK: - Liquid Glass
//
// iOS 26 ships the real thing: `glassEffect`, `GlassEffectContainer` and the
// `.glass` button style. Everything here is native SwiftUI — no drawn layers,
// no imitation. On older systems each helper falls back to the flat dark
// surface the app used before, so the build still runs everywhere.

enum NXGlass {
    static var available: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

// MARK: capsule surface (the tab bar, floating pills)

private struct GlassCapsule: ViewModifier {
    var tint: Color?
    var interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if let tint = tint {
                content.glassEffect(.regular.tint(tint).interactive(interactive), in: Capsule(style: .continuous))
            } else {
                content.glassEffect(.regular.interactive(interactive), in: Capsule(style: .continuous))
            }
        } else {
            content.background {
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule(style: .continuous).fill(Color(hex: 0x14161C).opacity(0.50)))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.55), radius: 24, y: 12)
            }
        }
    }
}

// MARK: rounded surface (highlight behind a selected tab, floating cards)

private struct GlassRounded: ViewModifier {
    var radius: CGFloat
    var tint: Color?
    var interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            if let tint = tint {
                content.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
            } else {
                content.glassEffect(.regular.interactive(interactive), in: shape)
            }
        } else {
            content.background {
                let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color(hex: 0x0E1016).opacity(0.86)))
                    .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.5), radius: 22, y: 10)
            }
        }
    }
}

extension View {
    /// Liquid Glass capsule. `tint` keeps the glass but warms it with a colour.
    func nxGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassCapsule(tint: tint, interactive: interactive))
    }

    func nxGlassRounded(_ radius: CGFloat, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassRounded(radius: radius, tint: tint, interactive: interactive))
    }

    /// The emphasised variant, for the one call to action on a screen.
    @ViewBuilder
    func nxGlassProminent() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(Pressable(scale: 0.96))
        }
    }

    /// Floating icon buttons: the system glass button on iOS 26, the app's own
    /// press feedback elsewhere.
    @ViewBuilder
    func nxGlassButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(Pressable(scale: 0.94))
        }
    }
}

// MARK: container

/// Groups floating glass elements so the system can merge and morph them.
struct NXGlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

extension View {
    /// Real Liquid Glass on the shape itself. The effect is attached to the
    /// shape, so nothing is ever drawn behind it as a rectangle.
    @ViewBuilder
    func nxGlassShape<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if let tint = tint {
                self.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
            } else {
                self.glassEffect(.regular.interactive(interactive), in: shape)
            }
        } else {
            self.background {
                shape.fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color(hex: 0x14161C).opacity(0.50)))
                    .overlay(shape.strokeBorder(Color.white.opacity(0.20), lineWidth: 1))
            }
        }
    }
}
