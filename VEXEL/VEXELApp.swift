import SwiftUI

/// Portrait everywhere, landscape only while a video is full screen.
final class OrientationGate: UIResponder, UIApplicationDelegate {
    static var allowLandscape = false

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationGate.allowLandscape ? .allButUpsideDown : .portrait
    }
}

@main
struct VEXELApp: App {
    @UIApplicationDelegateAdaptor(OrientationGate.self) private var gate
    @ObservedObject private var loc = Loc.shared
    @StateObject private var store = AppStore()

    init() { Fonts.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, loc.layout)
            .preferredColorScheme(.dark)
            // readable at larger system text sizes, but capped so layouts hold
            .dynamicTypeSize(.xSmall ... .xxLarge)
            // the app draws its own chrome: no clock, wifi or battery strip
            .statusBar(hidden: true)
        }
    }
}
