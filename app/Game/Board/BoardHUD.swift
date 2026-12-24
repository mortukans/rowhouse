import SwiftUI
import UIKit

// The SwiftUI parts around the board: top bar (07_play_cobble.png, 16_classic.png), helper bar, bunting, flying icons.

/// Phones without a notch have no safe area at the top once the status bar is hidden. The tags on the goal card
/// reach 7 points above the bar, so everything at the top moves down a little there (R01 B-012, B-033).
@MainActor
enum PlayTopGap {
    static var extra: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let top: CGFloat = scenes.flatMap { $0.windows }.map { $0.safeAreaInsets.top }.max() ?? 0
        return top < 20 ? 10 : 0
    }
}

/// Phones with a 667-point screen (iPhone SE / 8). Their 20-point status bar is not under 20, so
/// `PlayTopGap.extra` never fires there; size checks for the SE use this instead (N-R02-1).
enum SmallPhone {
    static var isSmall: Bool { UIScreen.main.bounds.height < 700 }
}

// MARK: - Top bar

/// Empty 56 points for the shell's pause button, the cream card with the level sign, stars and goals
/// (or Classic, best and score), and Mayor Mittens peeking on the right.
struct BoardTopBar: View {
    @ObservedObject var model: RowhouseBoardModel
    let isClassic: Bool
    let onTarget: (String, CGRect) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: RowhouseBoardModel, isClassic: Bool, onTarget: @escaping (String, CGRect) -> Void) {
        _model = ObservedObject(wrappedValue: model)
        self.isClassic = isClassic
        self.onTarget = onTarget
    }

    /// Dynamic Type, at most 130% on the play screen.
    private var big: CGFloat { return BoardType.scale(typeSize) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            Color.clear.frame(width: 56, height: 44) // pause, drawn by the play screen
            card
            MayorView(mood, size: 66)
                .frame(width: 66, height: 66)
                .onGeometryChange(for: CGRect.self) { (proxy: GeometryProxy) -> CGRect in
                    proxy.frame(in: .named(BoardSpace.name))
                } action: { (rect: CGRect) in
                    onTarget("mayor", rect)
                }
                .modifier(BoardBump(trigger: model.bumps["mayor"] ?? 0))
        }
        .padding(.top, 4)
        .padding(.trailing, 8)
    }

    /// Happy while a drop would light a street, during a Street Party and at night; worried when the board is tight.
    private var mood: MayorView.Mood {
        if model.mood == "happy" || model.isLinePreview || model.isBunting || model.isNight { return .happy }
        if model.mood == "worried" { return .worried }
        return .idle
    }

    private var card: some View {
        ZStack {
            if isClassic {
                classicContent
            } else {
                goalsContent
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .rhCard(radius: 20)
        .overlay(alignment: .topLeading) {
            // A small plain tag on the card's top left edge, clear of the goals.
            StreetSign(model.title, color: model.isHard ? .red : .blue, size: 14 * big, rivets: false)
                .fixedSize()
                .offset(x: 12, y: -11)
        }
        .overlay(alignment: .topTrailing) {
            Group {
                if isClassic {
                    bestTag
                } else {
                    starsTag
                }
            }
            .offset(x: -10, y: -11)
        }
        .overlay(alignment: .bottomTrailing) {
            if isClassic && model.isNight {
                // A small badge in the corner (15_night.png), not a second number next to the score.
                Text("x2")
                    .font(RH.font(17 * big, .heavy))
                    .foregroundStyle(RH.cream)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 0)
                    .background(Capsule().fill(RH.bg))
                    .fixedSize()
                    .offset(x: -10, y: -9)
                    .accessibilityHidden(true)
            }
        }
        .padding(.bottom, 4)
    }

    // MARK: Journey and Daily

    /// Three goals with large text on a narrow phone: tighter until they fit (R01 B-016).
    private var goalsContent: some View {
        ViewThatFits(in: .horizontal) {
            goalsRow(spacing: 18, icon: 34, number: 30 * big)
            goalsRow(spacing: 10, icon: 30, number: 30)
            goalsRow(spacing: 6, icon: 26, number: 24)
        }
        .padding(.top, 12)
    }

    private func goalsRow(spacing: CGFloat, icon: CGFloat, number: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(Array(model.goals.enumerated()), id: \.offset) { _, goal in
                goalView(goal, icon: icon, number: number)
            }
        }
    }

    private func goalView(_ goal: RowhouseGoal, icon: CGFloat, number: CGFloat) -> some View {
        let left: Int = model.left(goal)
        let key: String = RowhouseBoardModel.goalKey(goal)
        let spoken: String = goalName(goal) + (left > 0 ? ", \(left) to go" : ", done")
        return HStack(spacing: 5) {
            goalIcon(goal)
                .frame(width: icon, height: icon)
                .onGeometryChange(for: CGRect.self) { (proxy: GeometryProxy) -> CGRect in
                    proxy.frame(in: .named(BoardSpace.name))
                } action: { (rect: CGRect) in
                    onTarget(key, rect)
                }
            if left > 0 {
                Text("\(left)")
                    .font(RH.font(number, .heavy))
                    .foregroundStyle(RH.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            } else {
                RHIcon("ic_done", fallback: "checkmark.circle.fill")
                    .foregroundStyle(RH.success)
                    .frame(width: 24, height: 24)
            }
        }
        .modifier(BoardBump(trigger: model.bumps[goal.t] ?? 0))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// Goal words for VoiceOver, read as a task: "Bring the cats home, 3 to go".
    private func goalName(_ goal: RowhouseGoal) -> String {
        switch goal.t {
        case "line": return "Light up streets"
        case "cat": return "Bring the cats home"
        case "lantern": return "Collect the lanterns"
        case "mail": return "Deliver the letters"
        case "snow": return "Clear the snow"
        case "party": return "Throw Street Parties"
        case "colour": return "Light up " + BoardAccessText.colourName(goal.k).lowercased() + " houses"
        default: return "Goal"
        }
    }

    @ViewBuilder
    private func goalIcon(_ goal: RowhouseGoal) -> some View {
        if goal.t == "snow" {
            ZStack {
                RHIcon("h1S0")
                RHIcon("snow_cell")
            }
        } else {
            let name: String = model.goalImage(goal)
            if UIImage(named: name) != nil {
                // The picture as drawn: no tint, no opacity (the letter looked washed out through RHIcon).
                Image(name)
                    .resizable()
                    .scaledToFit()
            } else {
                RHIcon(name, fallback: "square.fill")
            }
        }
    }

    /// Three stars and the houses left before the next one is lost.
    private var starsTag: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { (i: Int) in
                RHIcon(i < model.stars ? "star_won" : "star_empty", fallback: "star.fill")
                    .foregroundStyle(i < model.stars ? RH.gold : RH.bulbOff)
                    .frame(width: 17, height: 17)
            }
            if model.starsLeft > 0 {
                Text("\(model.starsLeft)")
                    .font(RH.font(14 * big, .heavy))
                    .foregroundStyle(Color.white)
                    .monospacedDigit()
                    .padding(.leading, 4)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 24)
        .background(Capsule().fill(RH.bg))
        .overlay(Capsule().strokeBorder(RH.creamDeep.opacity(0.55), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.stars) stars, \(model.starsLeft) houses left for this star")
    }

    // MARK: Classic

    private var classicContent: some View {
        // Centred under the tags; the x2 badge sits on the card's bottom right corner (see card).
        Text(BoardWords.number(model.score))
            .font(RH.font(40 * big, .heavy))
            .foregroundStyle(RH.ink)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.42), value: model.score)
            .padding(.horizontal, 46)
            .padding(.top, 12)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.isNight ? "Score \(model.score), double points" : "Score \(model.score)")
    }

    /// "Best 12,430" on a brown tag.
    private var bestTag: some View {
        Text("Best \(BoardWords.number(max(model.best, model.score)))") // play.best
            .font(RH.font(14 * big, .heavy))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 24)
            // Saddle brown with a darker rim, as the mockup (16_classic.png).
            .background(Capsule().fill(RH.hex("#8A4A16")))
            .overlay(Capsule().strokeBorder(RH.hex("#5A2C0A"), lineWidth: 2))
            .fixedSize()
    }
}

// MARK: - Helper bar

/// Undo, Hint, Crane, New set: cream buttons on a lip, with a count badge (or a green plus when empty).
struct BoardHelperBar: View {
    let undo: Int
    let hint: Int
    let crane: Int
    let van: Int
    let isCraneOn: Bool
    /// Goes up when the shell added a helper (RowhousePlayBridge), so the counts are drawn again.
    let refresh: Int
    let action: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    init(undo: Int, hint: Int, crane: Int, van: Int, isCraneOn: Bool, refresh: Int, action: @escaping (String) -> Void) {
        self.undo = undo
        self.hint = hint
        self.crane = crane
        self.van = van
        self.isCraneOn = isCraneOn
        self.refresh = refresh
        self.action = action
    }

    var body: some View {
        HStack(spacing: 9) {
            button("undo", "undo", "arrow.uturn.backward", "Undo", undo, isOn: false)
            button("hint", "bulb", "lightbulb.fill", "Hint", hint, isOn: false)
            button("crane", "crane", "wrench.fill", "Crane", crane, isOn: isCraneOn)
            button("van", "van", "truck.box.fill", "New set", van, isOn: false)
        }
    }

    private func button(_ id: String, _ image: String, _ fallback: String, _ name: String, _ number: Int, isOn: Bool) -> some View {
        let spokenCount: String = number > 0 ? "\(number) left" : "None left, get more"
        return Button {
            action(id)
        } label: {
            RHIcon(image, fallback: fallback)
                .foregroundStyle(RH.ink)
                .frame(width: 40, height: 36)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(BoardHelperStyle(isOn: isOn))
        .overlay(alignment: .topTrailing) {
            badge(number)
                .offset(x: 6, y: -12)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(name)
        .accessibilityValue(spokenCount)
        .accessibilityIdentifier("helper." + (id == "van" ? "truck" : id))
    }

    private func badge(_ number: Int) -> some View {
        let isEmpty: Bool = number <= 0
        let big: CGFloat = BoardType.scale(typeSize)
        return Text(isEmpty ? "+" : "\(number)")
            .font(RH.font(17 * big, .heavy))
            .foregroundStyle(Color.white)
            .monospacedDigit()
            .frame(minWidth: 28 * big, minHeight: 28 * big)
            .background(Circle().fill(isEmpty ? RH.button(.green).bottom : RH.sign(.blue).lip))
            .overlay(Circle().strokeBorder(RH.cream, lineWidth: 2.5))
    }
}

/// 90 ms, 4 points down onto the lip. Gold rim while the crane waits for a tap.
private struct BoardHelperStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let pressed: Bool = configuration.isPressed
        return configuration.label
            .frame(height: 44)
            .background(shape.fill(RH.creamGradient))
            .overlay(shape.strokeBorder(isOn ? RH.gold : Color.white.opacity(0.7), lineWidth: isOn ? 3 : 2))
            .offset(y: pressed ? 4 : 0)
            .background(shape.fill(RH.creamLip).offset(y: 5))
            .compositingGroup()
            .shadow(color: RH.bg.opacity(0.35), radius: 6, x: 0, y: 6)
            .animation(.easeOut(duration: 0.09), value: pressed)
            .contentShape(shape)
    }
}

// MARK: - Bump

/// The counter bumps when an icon arrives: 135%, 92%, back, 300 ms.
struct BoardBump: ViewModifier {
    let trigger: Int
    @State private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onChange(of: trigger) { _, _ in
                withAnimation(.easeOut(duration: 0.1)) { scale = 1.35 }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { scale = 1 }
                }
            }
    }
}

// MARK: - Bunting

/// The flags of a Street Party, over the top of the board, 2.4 s.
struct BoardBunting: View {
    let isShown: Bool
    let reduceMotion: Bool

    private static let colours: [Color] = ["#E2443F", "#FFC23E", "#3FB6A8", "#FFF0D8", "#5A8DF0", "#FF9DBB"].map { (hex: String) -> Color in RH.hex(hex) }

    var body: some View {
        Canvas { context, size in
            let flag: CGFloat = 17
            let count: Int = Int(size.width / flag) + 1
            var string = Path()
            string.move(to: CGPoint(x: 0, y: 4))
            string.addQuadCurve(to: CGPoint(x: size.width, y: 4), control: CGPoint(x: size.width / 2, y: 12))
            context.stroke(string, with: .color(RH.ink), lineWidth: 1.5)
            for i in 0..<count {
                let x: CGFloat = CGFloat(i) * flag
                let t: CGFloat = size.width > 0 ? x / size.width : 0
                let sag: CGFloat = 4 + 8 * 2 * t * (1 - t) // follows the string
                var triangle = Path()
                triangle.move(to: CGPoint(x: x + 1.5, y: sag))
                triangle.addLine(to: CGPoint(x: x + flag - 1.5, y: sag))
                triangle.addLine(to: CGPoint(x: x + flag / 2, y: sag + 15))
                triangle.closeSubpath()
                context.fill(triangle, with: .color(BoardBunting.colours[i % BoardBunting.colours.count]))
            }
        }
        .frame(height: 32)
        .opacity(isShown ? 1 : 0)
        .offset(y: isShown || reduceMotion ? 0 : -24)
        .animation(isShown ? .spring(response: 0.4, dampingFraction: 0.6) : .easeIn(duration: 0.3), value: isShown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Sky confetti

/// Street Party confetti over the sky, the top bar and the string of bulbs (14_street_party.png), where the
/// scene's own confetti cannot reach. Falls in a loop while shown; fades out towards the bottom of its band.
struct BoardSkyConfetti: View {
    let isShown: Bool
    let reduceMotion: Bool

    private static let colours: [Color] = ["#E2443F", "#FFC23E", "#3FB6A8", "#FFF0D8", "#5A8DF0", "#FF9DBB", "#7B4BC4"]
        .map { (hex: String) -> Color in RH.hex(hex) }

    /// One fixed piece: x in 0...1, speed in points per second, start phase, size, spin.
    private struct Piece {
        let x: CGFloat
        let speed: CGFloat
        let phase: CGFloat
        let width: CGFloat
        let height: CGFloat
        let spin: CGFloat
        let sway: CGFloat
        let colour: Int
    }

    /// A fixed spread (no random numbers), so every frame and every screenshot is the same picture.
    private static let pieces: [Piece] = (0..<54).map { (i: Int) -> Piece in
        let a: CGFloat = CGFloat((i * 37) % 54) / 54
        let b: CGFloat = CGFloat((i * 23 + 11) % 54) / 54
        let c: CGFloat = CGFloat((i * 13 + 5) % 54) / 54
        return Piece(
            x: (CGFloat(i) + 0.5) / 54 * 0.92 + a * 0.08,
            speed: 46 + b * 58,
            phase: c * 900,
            width: 9 + a * 7,
            height: 5 + b * 4,
            spin: 1.2 + c * 2.6,
            sway: 6 + a * 10,
            colour: i % 7)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !isShown || reduceMotion)) { context in
            Canvas { canvas, size in
                let t: CGFloat = CGFloat(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000))
                let span: CGFloat = size.height + 40
                guard span > 40 else { return }
                for piece in BoardSkyConfetti.pieces {
                    let travel: CGFloat = reduceMotion ? piece.phase : piece.phase + t * piece.speed
                    let y: CGFloat = travel.truncatingRemainder(dividingBy: span) - 20
                    let x: CGFloat = piece.x * size.width + sin(t * 0.9 + piece.phase) * piece.sway
                    let fade: CGFloat = min(1, max(0, (size.height - y) / (size.height * 0.3)))
                    guard fade > 0 else { continue }
                    let angle: CGFloat = t * piece.spin + piece.phase
                    // Flip like paper: the short side breathes with the spin.
                    let squash: CGFloat = max(0.25, abs(cos(angle * 1.3)))
                    let rect = CGRect(x: -piece.width / 2, y: -piece.height * squash / 2,
                                      width: piece.width, height: piece.height * squash)
                    let move = CGAffineTransform(translationX: x, y: y).rotated(by: angle)
                    let path = Path(roundedRect: rect, cornerRadius: 1.5).applying(move)
                    canvas.fill(path, with: .color(BoardSkyConfetti.colours[piece.colour].opacity(Double(fade))))
                }
            }
        }
        .opacity(isShown ? 1 : 0)
        .animation(.easeOut(duration: 0.3), value: isShown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Flying icons

/// flyIcon and coinFly of game.js: 620 ms on an arc (easeInOutCubic, 60 points high), growing in the middle and wobbling.
struct BoardFlightLayer: View {
    @ObservedObject var model: RowhouseBoardModel
    let spriteOrigin: CGPoint
    let targets: [String: CGRect]

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: model.flights.isEmpty)) { context in
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(model.flights) { (flight: BoardFlight) in
                    icon(flight, now: context.date)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func target(_ key: String) -> CGPoint {
        if let rect = targets[key] { return CGPoint(x: rect.midX, y: rect.midY) }
        if let rect = targets["mayor"] { return CGPoint(x: rect.midX, y: rect.midY) }
        return CGPoint(x: 340, y: 30)
    }

    private func icon(_ flight: BoardFlight, now: Date) -> some View {
        let raw: CGFloat = CGFloat(now.timeIntervalSince(flight.start) / flight.duration)
        let u: CGFloat = BoardEase.clamp01(raw)
        let start = CGPoint(x: spriteOrigin.x + flight.from.x, y: spriteOrigin.y + flight.from.y)
        let end: CGPoint = target(flight.target)
        let x: CGFloat
        let y: CGFloat
        let side: CGFloat
        var turn: CGFloat = 0
        if flight.isCoin {
            let middle = CGPoint(x: start.x + flight.scatter.width, y: start.y + flight.scatter.height)
            if u < 0.4 {
                let k: CGFloat = BoardEase.out(u / 0.4)
                x = BoardEase.lerp(start.x, middle.x, k)
                y = BoardEase.lerp(start.y, middle.y, k)
            } else {
                let k: CGFloat = BoardEase.into((u - 0.4) / 0.6)
                x = BoardEase.lerp(middle.x, end.x, k)
                y = BoardEase.lerp(middle.y, end.y, k)
            }
            side = 24
        } else {
            let k: CGFloat = BoardEase.inOut(u)
            let arc: CGFloat = sin(u * .pi)
            x = BoardEase.lerp(start.x, end.x, k)
            y = BoardEase.lerp(start.y, end.y, k) - arc * 60
            side = 40 * BoardEase.lerp(0.9, 0.62, k) * (1 + arc * 0.5)
            turn = sin(u * 9) * 0.25
        }
        return RHIcon(flight.picture, fallback: "circle.fill")
            .frame(width: side, height: side)
            .rotationEffect(.radians(Double(turn)))
            .position(x: x, y: y)
            .opacity(raw < 0 ? 0 : 1)
    }
}
