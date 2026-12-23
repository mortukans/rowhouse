import SwiftUI

/// 01_splash. Logo, "Block Puzzle" sign, the mayor waving, eight houses lighting up one by one as the
/// loading bar, "Lighting the lamps". Calls onDone once, after at most 1.5 s. Never an ad here.
/// Named RHSplashScreen because GameKitLite's AppShell already declares SplashScreen in this target.
struct RHSplashScreen: View {
    let onDone: () -> Void

    @State private var litCount: Int = 0
    @State private var waving: Bool = false
    @State private var appeared: Bool = false
    @State private var finished: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    /// House colours 1...7 then 1 again, like the splash picture.
    private let houseColors: [Int] = [1, 2, 3, 4, 5, 6, 7, 1]
    /// 8 houses x 0.14 s = 1.12 s, then a short beat, then onDone at about 1.35 s.
    private let stepNanos: UInt64 = 140_000_000
    private let holdNanos: UInt64 = 200_000_000

    init(onDone: @escaping () -> Void) {
        self.onDone = onDone
    }

    var body: some View {
        ZStack {
            MetaBackdrop(image: "bg_splash")

            VStack(spacing: 0) {
                Image("logo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 370)
                    .padding(.horizontal, 10)
                    .scaleEffect((appeared || reduceMotion) ? 1.0 : 0.92)
                    .opacity(appeared ? 1.0 : 0.0)
                    .accessibilityLabel("Rowhouse") // app.name
                    .padding(.top, 30)

                MetaSign("Block Puzzle") // app.sub
                    .padding(.top, 10)

                Spacer(minLength: 16)

                Image("mittens_wave")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 240)
                    .rotationEffect(.degrees(reduceMotion ? 0 : (waving ? 2.5 : -2.5)), anchor: .bottom)
                    .shadow(color: RH.hex("#140828").opacity(0.4), radius: 10, x: 0, y: 8)
                    .padding(.bottom, 28)

                HStack(spacing: 0) {
                    ForEach(0..<houseColors.count, id: \.self) { (index: Int) in
                        let lit: Bool = index < litCount
                        Image("h\(houseColors[index])S\(lit ? 1 : 0)")
                            .resizable()
                            .scaledToFit()
                            .shadow(color: lit ? RH.bulbOn.opacity(0.45) : Color.clear, radius: lit ? 4 : 0)
                            .scaleEffect((lit || reduceMotion) ? 1.0 : 0.96, anchor: .bottom)
                    }
                }
                .frame(maxWidth: 345)
                .padding(.horizontal, 22)

                Text("Lighting the lamps") // app.loading
                    .font(RH.font(20, .bold))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.4), radius: 3, x: 0, y: 2)
                    .padding(.top, 18)

                // Fixed, so the one flexible spacer (sign → mayor) takes all the slack, as in the mockup.
                Color.clear.frame(height: 44)
            }
        }
        .task {
            await run()
        }
    }

    private func run() async {
        withAnimation(.easeOut(duration: 0.3)) {
            appeared = true
        }
        // Reduce Motion: no wave loop; the mayor stands still (rotation stays at the resting angle).
        if !reduceMotion {
            withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) {
                waving = true
            }
        }
        for step in 1...houseColors.count {
            try? await Task.sleep(nanoseconds: stepNanos)
            withAnimation(.easeOut(duration: 0.12)) {
                litCount = step
            }
        }
        try? await Task.sleep(nanoseconds: holdNanos)
        finish()
    }

    private func finish() {
        if finished { return }
        finished = true
        onDone()
    }
}

#if DEBUG
#Preview("Splash") {
    RHSplashScreen(onDone: {})
}
#endif
