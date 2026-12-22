import Combine
import SpriteKit
import SwiftUI
import UIKit

/// Goals or score, Mayor Mittens, the board, and the four helpers. This is what AppShell puts in the middle of the play screen.
/// Layout from the top (SCREENS.md "Layout of the play screen"): 66 top bar, bulbs 24 + board + tray (the scene),
/// helpers 44, then 12 free. The pause button (left 56 points of the top bar) and the 50 point banner belong to the shell.
struct RowhouseBoardView: View {
    @EnvironmentObject private var services: GameServices
    @EnvironmentObject private var economy: Economy
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var session: PlaySession
    @StateObject private var model: RowhouseBoardModel
    private let isPaused: Bool

    @State private var spriteFrame: CGRect = .zero
    @State private var targets: [String: CGRect] = [:]

    init(session: PlaySession, isPaused: Bool) {
        _session = ObservedObject(wrappedValue: session)
        _model = StateObject(wrappedValue: RowhouseBoardModel(session: session))
        self.isPaused = isPaused
    }

    var body: some View {
        VStack(spacing: 0) {
            BoardTopBar(model: model, isClassic: session.mode == .endless, onTarget: setTarget)
                .frame(height: 66)
            board
            BoardHelperBar(
                undo: count("undo"), hint: count("hint"), crane: count("crane"), van: count("van"),
                isCraneOn: model.isCraneOn, refresh: model.helperTick, action: use)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .padding(.bottom, 12) // at least 12 points to the banner
        }
        .coordinateSpace(.named(BoardSpace.name))
        .overlay { BoardFlightLayer(model: model, spriteOrigin: spriteFrame.origin, targets: targets) }
        .background(background)
        .task { await model.load(services: services) }
        .onChange(of: session.revives) { _, _ in model.scene?.revive() }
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
            SpriteView(scene: scene, isPaused: isPaused, options: [.allowsTransparency, .ignoresSiblingOrder])
                .onGeometryChange(for: CGRect.self) { (proxy: GeometryProxy) -> CGRect in
                    proxy.frame(in: .named(BoardSpace.name))
                } action: { (rect: CGRect) in
                    spriteFrame = rect
                }
                .overlay(alignment: .top) {
                    BoardBunting(isShown: model.isBunting, reduceMotion: reduceMotion)
                        .padding(.top, 6)
                }
                .overlay(alignment: .top) { toast }
                .overlay { sign }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(model.boardDescription)
                .accessibilityValue(model.access.streets)
                .accessibilityActions {
                    // The planner's best three first; every place is on the tray slots below.
                    ForEach(model.access.best) { (place: BoardPlace) in
                        Button(place.name) { model.place(place) }
                    }
                }
                .overlay { BoardAccessTray(model: model) }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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

    /// Street Party (red) or Night falls (blue): overshoot in, fade out, 2.1 s.
    @ViewBuilder
    private var sign: some View {
        ZStack {
            if let shown = model.sign {
                VStack(spacing: 6) {
                    StreetSign(shown.title, color: shown.isParty ? .red : .blue, size: 38)
                    Text(shown.subtitle)
                        .font(RH.font(21 * BoardType.scale(typeSize), .heavy))
                        .foregroundStyle(Color.white)
                        .shadow(color: RH.bg.opacity(0.9), radius: 0, x: 0, y: 2)
                        .shadow(color: RH.bg.opacity(0.6), radius: 4, x: 0, y: 0)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .id(shown.id)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .offset(y: -40)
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
                economy.useBooster("undo", level: level)
            } else {
                model.showToast("Nothing to undo yet") // boost.nothing
            }
        case "hint":
            scene.showHint()
            _ = economy.useHint(level: level, isPass: store.isPass)
        case "crane":
            model.onCraneSpent = { [weak economy] in _ = economy?.useBooster("crane", level: level) }
            model.toggleCrane()
        default:
            if scene.newSet() { economy.useBooster("van", level: level) }
        }
    }
}

enum BoardSpace {
    static let name = "rowhouse.play"
}
