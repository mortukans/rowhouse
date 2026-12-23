import SpriteKit
import SwiftUI

/// SCREENS.md rows 02 to 04: three real boards, played not read. Mayor Mittens speaks, one gap, a hand shows
/// the drag, Skip in the corner. Step 1 fills a row, step 2 lights a row and a column with one drop,
/// step 3 fills a one-colour street for a Street Party, then "Open my town".
/// Also used for Settings → "How to play". `onFinish` runs after "Open my town" or Skip.
struct OnboardingView: View {
    @EnvironmentObject private var services: GameServices
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var model: OnboardingModel
    private let onFinish: () -> Void

    /// `step` other than 1 only for -preview screenshots (PreviewRouter).
    init(onFinish: @escaping () -> Void, step: Int = 1) {
        self.onFinish = onFinish
        _model = StateObject(wrappedValue: OnboardingModel(step: step))
    }

    var body: some View {
        // The picture is a background, not a ZStack sibling: a scaledToFill image as a sibling grows the
        // stack past the safe area and pushes the bubble under the Dynamic Island and Skip onto the home bar.
        VStack(spacing: 0) {
            coach
                .frame(height: 132)
                .padding(.horizontal, 10)
                .padding(.top, 2)
                // The bubble hangs over the string of bulbs at the top of the board, as in the mockup.
                // -44: the bubble covers most of the bulbs and ends about 12 points above the board (02-04 mockups).
                .padding(.bottom, -44)
                .zIndex(1)
            board
            bottomBar
                .frame(height: 72)
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { backdrop }
        .onAppear { model.start(services: services) }
        .onDisappear { model.stop() }
    }

    // MARK: Parts

    private var backdrop: some View {
        RH.sky(world: model.step, night: false)
            .overlay {
                Image("bg_play_\(model.step)_day")
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }

    /// `#coach` in the prototype: the mayor at the left, the speech bubble beside her.
    private var coach: some View {
        HStack(alignment: .center, spacing: 0) {
            Image(model.isSolved ? "mittens_happy" : "mittens_wave")
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 118)
                .shadow(color: RH.hex("#140828").opacity(0.4), radius: 5, x: 0, y: 5)
                .padding(.trailing, -8)
                .zIndex(1)
                .accessibilityHidden(true)
            OnboardingBubble(
                stepText: OnboardingWords.step(model.step),
                text: OnboardingWords.line(step: model.step, isSolved: model.isSolved))
                .animation(.easeOut(duration: 0.25), value: model.isSolved)
        }
    }

    private var board: some View {
        SpriteView(scene: model.scene, options: [.allowsTransparency, .ignoresSiblingOrder])
            .id(model.sceneID)
            .overlay { OnboardingHandLayer(model: model).allowsHitTesting(false) }
            .overlay { partySign }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(OnboardingWords.boardLabel)
    }

    @ViewBuilder
    private var bottomBar: some View {
        ZStack {
            if model.isFinished {
                GlossyButton(OnboardingWords.start, icon: "ic_play") {
                    model.playButton()
                    model.stop()
                    onFinish()
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            } else {
                HStack {
                    Spacer(minLength: 0)
                    GlossyButton(OnboardingWords.skip, color: .cream, height: .short) {
                        model.playButton()
                        model.stop()
                        onFinish()
                    }
                    .frame(width: 76)
                }
                // Gone at once, so "Open my town" never fades in under it (R01 B-025).
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.62), value: model.isFinished)
    }

    /// The same red sign the play screen shows: overshoot in, gone after 2.1 s.
    private var partySign: some View {
        ZStack {
            if model.isPartyShown {
                VStack(spacing: 6) {
                    StreetSign(OnboardingWords.party, color: .red, size: 38)
                    Text(OnboardingWords.partySub)
                        .font(RH.font(21, .heavy))
                        .foregroundStyle(Color.white)
                        .shadow(color: RH.bg.opacity(0.9), radius: 0, x: 0, y: 2)
                        .shadow(color: RH.bg.opacity(0.6), radius: 4, x: 0, y: 0)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .offset(y: -40)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.55), value: model.isPartyShown)
        .allowsHitTesting(false)
    }
}

// MARK: - Words (strings.en.json "tut" and "play")

enum OnboardingWords {
    static let skip = "Skip"
    static let start = "Open my town"
    static let party = "Street Party"
    static let partySub = "One color, five times the points"
    static let boardLabel = "Practice board"

    static func step(_ n: Int) -> String {
        return "Step \(n) of 3"
    }

    static func line(step: Int, isSolved: Bool) -> String {
        switch (step, isSolved) {
        case (1, false): return "Hello, I am Mayor Mittens. Drag these houses into the gap to fill the row."
        case (2, false): return "Columns count too. One drop can light a row and a column together."
        case (3, false): return "Now a street in one color. Fill it and see what the neighbors do."
        case (1, true): return "Every window lights up. Lovely."
        case (2, true): return "Two at once. You have an eye for this."
        default: return isSolved ? "A Street Party! One color pays five times the points." : ""
        }
    }
}

// MARK: - Speech bubble

private struct OnboardingBubble: View {
    let stepText: String
    let text: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            Text(stepText)
                .font(RH.font(13, .heavy))
                .foregroundStyle(RH.hex("#8A3F2A"))
            Text(text)
                .font(RH.font(18, .bold))
                .foregroundStyle(RH.ink)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
                .id(text)
                .transition(.opacity)
        }
        .padding(EdgeInsets(top: 13, leading: 20, bottom: 11, trailing: 15))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            shape.fill(LinearGradient(colors: [RH.creamTop, RH.creamDeep], startPoint: .top, endPoint: .bottom))
        )
        .background(shape.fill(RH.creamLip).offset(y: 5))
        .shadow(color: RH.bg.opacity(0.3), radius: 8, x: 0, y: 8)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The pointing hand

/// `#hand` in the prototype: 1.5 s from the tray to the gap, ease in-out between 15% and 75%,
/// fade in over the first 10%, out over the last 15%, then 0.25 s rest. Hidden while a piece is in the hand.
private struct OnboardingHandLayer: View {
    @ObservedObject var model: OnboardingModel

    /// Fingertip inside the 62 point picture (the SVG tip is at 26, 6 of 64).
    private static let size: CGFloat = 62
    private static let tip = CGPoint(x: 25, y: 6)

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            TimelineView(.animation) { context in
                hand(at: context.date, height: geo.size.height)
            }
        }
    }

    private func hand(at date: Date, height: CGFloat) -> some View {
        let tips: OnboardingHandTips? = model.handTips()
        // Give the board 0.6 s to build before the first sweep.
        let elapsed: Double = max(0, date.timeIntervalSince(model.startedAt) - 0.6)
        let u: Double = elapsed.truncatingRemainder(dividingBy: 1.75) / 1.5
        let fade: Double = u > 1 ? 0 : (u < 0.1 ? u * 10 : (u > 0.85 ? (1 - u) / 0.15 : 1))
        let k: CGFloat = CGFloat(Self.easeInOut(min(1, max(0, (u - 0.15) / 0.6))))
        let start: CGPoint = tips?.start ?? .zero
        let end: CGPoint = tips?.end ?? .zero
        // Scene points have y up; SwiftUI has y down.
        let x: CGFloat = start.x + (end.x - start.x) * k
        let y: CGFloat = height - (start.y + (end.y - start.y) * k)
        return OnboardingHand()
            .frame(width: Self.size, height: Self.size)
            .position(x: x - Self.tip.x + Self.size / 2, y: y - Self.tip.y + Self.size / 2)
            .opacity(tips == nil || elapsed <= 0 ? 0 : fade)
    }

    private static func easeInOut(_ t: Double) -> Double {
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
}

private struct OnboardingHand: View {
    var body: some View {
        ZStack {
            OnboardingHandShape().fill(Color.white)
            OnboardingHandShape().stroke(RH.ink, style: StrokeStyle(lineWidth: 3.4, lineJoin: .round))
        }
        .shadow(color: RH.hex("#140828").opacity(0.45), radius: 5, x: 0, y: 6)
        .accessibilityHidden(true)
    }
}

/// The prototype's hand, path for path, in its 64 x 64 box.
private struct OnboardingHandShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx: CGFloat = rect.width / 64
        let sy: CGFloat = rect.height / 64
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            return CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        path.move(to: p(22, 30))
        path.addLine(to: p(22, 11))
        path.addCurve(to: p(32, 11), control1: p(22, 4.33), control2: p(32, 4.33)) // the fingertip, a half circle
        path.addLine(to: p(32, 26))
        path.addLine(to: p(46, 29))
        path.addCurve(to: p(53, 39), control1: p(51, 30), control2: p(54, 33))
        path.addLine(to: p(51, 49))
        path.addCurve(to: p(40, 59), control1: p(50, 55), control2: p(46, 59))
        path.addLine(to: p(30, 59))
        path.addCurve(to: p(21, 54), control1: p(26, 59), control2: p(23, 57))
        path.addLine(to: p(10, 39))
        path.addCurve(to: p(17, 33), control1: p(7, 34), control2: p(13, 30))
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("Onboarding") {
    OnboardingView(onFinish: {})
        .environmentObject(GameServices(mode: .preview))
}
#endif
