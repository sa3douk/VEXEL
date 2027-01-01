import SwiftUI

@main
struct VEXELApp: App {
    @ObservedObject private var loc = Loc.shared
    @StateObject private var store = AppStore()

    init() { Fonts.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, loc.layout)
            .preferredColorScheme(.dark)
            // the app draws its own chrome: no clock, wifi or battery strip
            .statusBar(hidden: true)
        }
    }
}
