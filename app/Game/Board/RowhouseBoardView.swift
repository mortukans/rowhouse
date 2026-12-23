import Combine
import SpriteKit
import SwiftUI
import UIKit

/// Goals or score, Mayor Mittens, the board, and the four helpers. This is what AppShell puts in the middle of the play screen.
/// Layout from the top (SCREENS.md "Layout of the play screen"): 70 top bar (66 + 4 for the tags on the card), bulbs 24 + board + tray (the scene),
/// helpers 44, then 12 free. The pause button (left 56 points of the top bar) and the 50 point banner belong to the shell.
struct RowhouseBoardView: View {
    @EnvironmentObject private var services: GameServices
    @EnvironmentObject private var economy: Economy
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Set by the shell: closes the play screen ("Back to street"). Used when the level cannot be loaded.
    @Environment(\.rowhouseLeaveBoard) private var leaveBoard
    @ObservedObject private var session: PlaySession
    @StateObject private var model: RowhouseBoardModel
    private let isPaused: Bool

    @State private var spriteFrame: CGRect = .zero
    @State private var targets: [String: CGRect] = [:]
    /// Height of the whole board view, to give the helper bar more room above the banner on tall phones.
    @State private var viewHeight: CGFloat = 0

    init(session: PlaySession, isPaused: Bool) {
        _session = ObservedObject(wrappedValue: session)
        _model = StateObject(wrappedValue: RowhouseBoardModel(session: session))
        self.isPaused = isPaused
    }

    var body: some View {
        VStack(spacing: 0) {
            BoardTopBar(model: model, isClassic: session.mode == .endless, onTarget: setTarget)
                .padding(.top, PlayTopGap.extra)
                .frame(height: 70 + PlayTopGap.extra)
                // Mittens may reach a little below the bar: drawn over the board, never cut by it.
                .zIndex(1)
            board
            BoardHelperBar(
                undo: count("undo"), hint: count("hint"), crane: count("crane"), van: count("van"),
                isCraneOn: model.isCraneOn, refresh: model.helperTick, action: use)
                .padding(.horizontal, 12)
                .frame(height: 44)
                // The banner sits right under this view: 20 points to it where there is room, never under 12.
                .padding(.bottom, viewHeight >= 640 ? 20 : 12)
        }
        .onGeometryChange(for: CGFloat.self) { (proxy: GeometryProxy) -> CGFloat in
            proxy.size.height
        } action: { (height: CGFloat) in
            viewHeight = height
        }
        .coordinateSpace(.named(BoardSpace.name))
        .overlay(alignment: .top) { skyConfetti }
        .overlay { BoardFlightLayer(model: model, spriteOrigin: spriteFrame.origin, targets: targets) }
        .background(background)
        .task { await model.load(services: services) }
        .onChange(of: session.revives) { _, count in model.sessionRevived(count) }
        .onAppear { model.attachBridge() }
        .onDisappear {
            model.saveOpenGame()
            model.detachBridge()
        }
        .onChange(of: isPaused) { _, paused in if paused { model.saveOpenGame() } }
        // Kill safety (M4): the open game is on disk before iOS may end the app.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            model.saveOpenGame()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            model.saveForBackground()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
            model.voiceOverChanged()
        }
    }

    private func setTarget(_ key: String, _ rect: CGRect) {
        targets[key] = rect
    }

    @ViewBuilder
    private var board: some View {
        if let scene = model.scene {
            RowhouseSceneView(scene: scene, isPaused: isPaused)
                .onGeometryChange(for: CGRect.self) { (proxy: GeometryProxy) -> CGRect in
                    proxy.frame(in: .named(BoardSpace.name))
                } action: { (rect: CGRect) in
                    spriteFrame = rect
                }
                .overlay(alignment: .topLeading) { bunting }
                .overlay(alignment: .top) { toast }
                .overlay(alignment: .topLeading) { signOnBoard }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.boardDescription)
                .accessibilityValue(model.access.streets)
                .accessibilityHint(model.craneSpots.isEmpty ? "" : "Crane ready. Swipe up or down to choose a patch to lift")
                .accessibilityActions {
                    if model.craneSpots.isEmpty {
                        // The planner's best three first; every place is on the tray slots below.
                        ForEach(model.access.best) { (place: BoardPlace) in
                            Button(place.name) { model.place(place) }
                        }
                    } else {
                        // R01 B-051: while the crane is out, the patches with the most houses first (at most 12).
                        ForEach(model.craneSpots) { (spot: BoardCraneSpot) in
                            Button(spot.name) { model.lift(spot) }
                        }
                    }
                }
                .overlay { BoardAccessTray(model: model) }
        } else if model.loadFailed {
            loadError
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The level file could not be read. Never a spinner that turns forever.
    private var loadError: some View {
        VStack(spacing: 16) {
            Text("This street could not be opened.")
                .font(RH.font(21 * BoardType.scale(typeSize), .heavy))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
            if let leave = leaveBoard {
                GlossyButton("Back to street", color: .cream, height: .short, action: leave)
                    .frame(maxWidth: 260)
            } else {
                Text("Use the pause button to go back to the street.")
                    .font(RH.font(16 * BoardType.scale(typeSize), .bold))
                    .foregroundStyle(RH.cream)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var background: some View {
        ZStack {
            Image("bg_play_\(model.world)_day").resizable().scaledToFill()
            Image("bg_play_\(model.world)_night").resizable().scaledToFill()
                .opacity(model.isNight ? 1 : 0)
                .animation(.timingCurve(0.65, 0, 0.35, 1, duration: 1.1), value: model.isNight) // easeInOutCubic
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Street Party confetti from the top of the screen down to the string of bulbs (14_street_party.png).
    private var skyConfetti: some View {
        // Top bar (70) plus the scene down to its bulbs, which sit 32 points above the board frame.
        let band: CGFloat = 70 + max(60, model.boardFrame.minY + 10)
        return BoardSkyConfetti(isShown: model.isBunting, reduceMotion: reduceMotion)
            .frame(height: band)
            .frame(maxWidth: .infinity)
            .ignoresSafeArea(edges: .top)
    }

    /// The flags hang along the board's top frame, under the string of bulbs.
    @ViewBuilder
    private var bunting: some View {
        let frame: CGRect = model.boardFrame
        if frame.width > 0 {
            BoardBunting(isShown: model.isBunting, reduceMotion: reduceMotion)
                .frame(width: max(0, frame.width - 8))
                .offset(x: frame.minX + 4, y: frame.minY - 3)
        }
    }

    /// The event sign, centred on the board itself (not on board and tray).
    @ViewBuilder
    private var signOnBoard: some View {
        let frame: CGRect = model.boardFrame
        if frame.width > 0 {
            sign
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
        } else {
            sign
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Street Party (red) or Night falls (blue): overshoot in, fade out, 2.1 s.
    @ViewBuilder
    private var sign: some View {
        ZStack {
            if let shown = model.sign {
                VStack(spacing: 6) {
                    StreetSign(shown.title, color: shown.isParty ? .red : .blue, size: 38)
                    BoardOutlinedText(text: shown.subtitle, size: 21 * BoardType.scale(typeSize))
                }
                .padding(.horizontal, 20)
                .id(shown.id)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.55), value: model.sign)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var toast: some View {
        ZStack {
            if let text = model.toast {
                Text(text)
                    .font(RH.font(16 * BoardType.scale(typeSize), .bold))
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(Capsule().fill(RH.bg.opacity(0.88)))
                    .overlay(Capsule().strokeBorder(RH.creamDeep.opacity(0.35), lineWidth: 2))
                    .padding(.horizontal, 24)
                    .transition(.opacity)
            }
        }
        .padding(.top, 40)
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .allowsHitTesting(false)
    }

    // MARK: Helpers

    private func count(_ id: String) -> Int {
        return economy.count(of: id) + (id == "hint" ? economy.freeHintsLeft(isPass: store.isPass) : 0)
    }

    private func use(_ id: String) {
        guard let scene = model.scene, scene.state.over == 0 else { return }
        // The second tap of a double tap on Next must not spend a helper.
        guard Date().timeIntervalSince(session.startedAt) > 0.3 else { return }
        services.audio.play(SoundName("button"))
        services.haptics.tick()
        guard count(id) > 0 else {
            // M4: the play screen shows the helper sheet (an ad for 1, or coins) and calls back through
            // RowhousePlayBridge.granted, which bumps model.helperTick so the counts redraw.
            if model.isCraneOn { model.toggleCrane() }
            RowhousePlayBridge.helperEmpty(id)
            return
        }
        let level = session.level
        switch id {
        case "undo":
            if scene.undo() {
                model.clearFlights()
                model.undoParties()
                economy.useBooster("undo", level: level)
            } else {
                model.showToast(RHText.string("boost.nothing"))
            }
        case "hint":
            // One hint at a time: a double tap must not pay twice (R01 B-007).
            guard !scene.hasHint else { return }
            // Charged only once a hint is really on the board.
            let economy: Economy = self.economy
            let store: Store = self.store
            let model: RowhouseBoardModel = self.model
            scene.showHint { (isShown: Bool) in
                if isShown {
                    _ = economy.useHint(level: level, isPass: store.isPass)
                } else {
                    model.showToast(RHText.string("toast.noHint"))
                }
            }
        case "crane":
            model.onCraneSpent = { [weak economy] in _ = economy?.useBooster("crane", level: level) }
            model.toggleCrane()
        default:
            if scene.newSet() { economy.useBooster("van", level: level) }
        }
    }
}

/// White words with one crisp dark outline: eight hard copies around the text, no blur.
struct BoardOutlinedText: View {
    let text: String
    let size: CGFloat

    private static let around: [CGSize] = [
        CGSize(width: -1.5, height: -1.5), CGSize(width: 0, height: -1.5), CGSize(width: 1.5, height: -1.5),
        CGSize(width: -1.5, height: 0), CGSize(width: 1.5, height: 0),
        CGSize(width: -1.5, height: 1.5), CGSize(width: 0, height: 1.5), CGSize(width: 1.5, height: 1.5)
    ]

    var body: some View {
        ZStack {
            ForEach(0..<BoardOutlinedText.around.count, id: \.self) { (i: Int) in
                words
                    .foregroundStyle(RH.bg)
                    .offset(BoardOutlinedText.around[i])
                    .accessibilityHidden(true)
            }
            words
                .foregroundStyle(Color.white)
        }
    }

    private var words: some View {
        Text(text)
            .font(RH.font(size, .heavy))
            .multilineTextAlignment(.center)
    }
}

enum BoardSpace {
    static let name = "rowhouse.play"
}

private struct RowhouseLeaveBoardKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// The shell sets this on the play screen, e.g. `.environment(\.rowhouseLeaveBoard, { goHome() })`.
    var rowhouseLeaveBoard: (() -> Void)? {
        get { return self[RowhouseLeaveBoardKey.self] }
        set { self[RowhouseLeaveBoardKey.self] = newValue }
    }
}
