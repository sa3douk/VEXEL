import SwiftUI

@main
struct VEXELApp: App {
    @ObservedObject private var loc = Loc.shared
    @StateObject private var store = AppStore()
    @State private var booted = Demo.isOn   // demo mode skips the splash so CI shots are direct

    init() { Fonts.register() }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environmentObject(store)
                    .environment(\.layoutDirection, loc.layout)
                    .opacity(booted ? 1 : 0)

                if !booted {
                    SplashView()
                        .transition(.opacity)
                }
            }
            .preferredColorScheme(.dark)
            // the app draws its own chrome: no clock, wifi or battery strip
            .statusBar(hidden: true)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
                    withAnimation(.easeOut(duration: 0.55)) { booted = true }
                }
            }
        }
    }
}
