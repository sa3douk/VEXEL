import SwiftUI

struct SplashView: View {

    var body: some View {
        ZStack {
            AmbientBackground()
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 20) {
                LogoMark(size: 96)

                VStack(spacing: 8) {
                    Text("VEXEL")
                        .font(NX.latin(22, .semibold))
                        .tracking(5.2)
                        .foregroundStyle(NX.text)
                    Text(TR("يوتيوب بدون إعلانات"))
                        .font(NX.ar(13.5))
                        .foregroundStyle(NX.text2)
                }
                HStack(spacing: 7) {
                    ForEach(0..<3) { i in
                        Circle().fill(NX.accent.opacity(0.85)).frame(width: 6, height: 6)
                            .opacity(0.85)
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}
