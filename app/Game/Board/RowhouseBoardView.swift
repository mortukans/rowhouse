import SpriteKit
import SwiftUI

/// Goals or score, Mayor Mittens, the board, and the four helpers. This is what AppShell puts in the middle of the play screen.
/// The model below owns the scene and talks to PlaySession. The look must be brought up to the prototype (style.css, tokens.json).
struct RowhouseBoardView: View {
    @EnvironmentObject private var services: GameServices
    @EnvironmentObject private var economy: Economy
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @ObservedObject private var session: PlaySession
    @StateObject private var model: RowhouseBoardModel
    private let isPaused: Bool

    init(session: PlaySession, isPaused: Bool) {
        _session = ObservedObject(wrappedValue: session)
        _model = StateObject(wrappedValue: RowhouseBoardModel(session: session))
        self.isPaused = isPaused
    }

    var body: some View {
        VStack(spacing: 0) {
            topPanel
            if let scene = model.scene {
                SpriteView(scene: scene, isPaused: isPaused, options: [.allowsTransparency, .ignoresSiblingOrder])
                    .overlay(alignment: .top) { sign }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(model.boardDescription)
                // PORT: VoiceOver actions "Place at row, column" for each tray slot, GAME-DESIGN.md section 12.
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 9) {
                helper("undo", "undo", "Undo")
                helper("hint", "bulb", "Hint")
                helper("crane", "crane", "Crane")
                helper("van", "van", "New set")
            }
            .padding(.horizontal, 12)
            .frame(height: 56)
            .padding(.bottom, 8) // with the 6 points inside the row: at least 12 points to the banner
        }
        .background(background)
        .task { await model.load(services: services) }
        .onChange(of: session.revives) { _, _ in model.scene?.revive() }
        .onDisappear { model.saveOpenGame() }
        .onChange(of: isPaused) { _, paused in if paused { model.saveOpenGame() } }
    }

    private var background: some View {
        ZStack {
            Image("bg_play_\(model.world)_day").resizable().scaledToFill()
            Image("bg_play_\(model.world)_night").resizable().scaledToFill()
                .opacity(model.isNight ? 1 : 0)
                .animation(.easeInOut(duration: 1.1), value: model.isNight)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var topPanel: some View {
        HStack(spacing: 8) {
            HStack(spacing: 12) {
                if session.mode == .endless {
                    Text("\(model.score)").font(theme.font(.display, size: 35)).monospacedDigit()
                } else {
                    ForEach(Array(model.goals.enumerated()), id: \.offset) { _, goal in
                        goalView(goal)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .foregroundStyle(theme.color(.text))
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(theme.color(.card)))
            Image("mittens_\(model.mood)").resizable().scaledToFit().frame(width: 64, height: 66).accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
    }

    private func goalView(_ goal: RowhouseGoal) -> some View {
        let left = max(0, goal.need - goal.got)
        return HStack(spacing: 5) {
            Image(model.goalImage(goal)).resizable().scaledToFit().frame(width: 36, height: 36)
            if left > 0 {
                Text("\(left)").font(theme.font(.display, size: 23)).monospacedDigit()
            } else {
                Image("ic_done").resizable().scaledToFit().frame(width: 24, height: 24)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(goal.t), \(left) to go")
    }

    @ViewBuilder
    private var sign: some View {
        if let text = model.sign {
            Text(text)
                .font(theme.font(.display, size: 30))
                .foregroundStyle(.white)
                .padding(.horizontal, 30).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.color(path: "colors.sign.redTop") ?? theme.color(.danger)))
                .padding(.top, 100)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }

    // MARK: Helpers

    private func count(_ id: String) -> Int {
        return economy.count(of: id) + (id == "hint" ? economy.freeHintsLeft(isPass: store.isPass) : 0)
    }

    private func helper(_ id: String, _ image: String, _ name: String) -> some View {
        let number = count(id)
        return Button {
            use(id)
        } label: {
            Image(image).resizable().scaledToFit().frame(height: 42)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.color(.card)))
                .overlay(alignment: .topTrailing) {
                    Text(number > 0 ? "\(number)" : "+").font(theme.font(.display, size: 14)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 1)
                        .background(Capsule().fill(number > 0 ? (theme.color(path: "colors.sign.blueTop") ?? .blue) : theme.color(.success)))
                        .offset(x: 4, y: -7)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(number)")
    }

    private func use(_ id: String) {
        guard let scene = model.scene, scene.state.over == 0 else { return }
        // The second tap of a double tap on Next must not spend a helper.
        guard Date().timeIntervalSince(session.startedAt) > 0.3 else { return }
        guard count(id) > 0 else {
            // PORT: the helper sheet (watch an ad for 1, or coins), see boost() in ui.js.
            // Ad: `await services.watchRewarded(id == "hint" ? .hint : .booster)`, then economy.addBooster(id).
            // Coins: `if economy.spendCoins(RowhouseRules.prices[id] ?? 0, item: id) { economy.addBooster(id) }`.
            return
        }
        let level = session.level
        switch id {
        case "undo":
            if scene.undo() { economy.useBooster("undo", level: level) }
        case "hint":
            scene.showHint()
            _ = economy.useHint(level: level, isPass: store.isPass)
        case "crane":
            scene.onCraneUsed = { [weak economy] in _ = economy?.useBooster("crane", level: level) }
            scene.isPickingForCrane.toggle()
        default:
            if scene.newSet() { economy.useBooster("van", level: level) }
        }
    }
}

/// Loads the right board for the mode, owns the scene, and passes results on.
@MainActor
final class RowhouseBoardModel: ObservableObject {
    @Published private(set) var scene: RowhouseBoardScene?
    @Published private(set) var goals: [RowhouseGoal] = []
    @Published private(set) var score = 0
    @Published private(set) var isNight = false
    @Published private(set) var mood = "idle"
    @Published private(set) var sign: String?
    @Published private(set) var world = 1
    @Published private(set) var boardDescription = "Board"

    private let session: PlaySession
    private weak var services: GameServices?
    private var day = 0
    private var moodTask: Task<Void, Never>?
    private var signTask: Task<Void, Never>?

    init(session: PlaySession) {
        self.session = session
    }

    private var progress: RowhouseProgress {
        get { services?.save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress() }
        set { services?.save.setValue(newValue, key: RowhouseProgress.key) }
    }

    func load(services: GameServices) async {
        guard scene == nil else { return }
        self.services = services
        giveStartHelpers()
        day = session.mode == .daily ? RowhouseGenerator.dayNumber(for: session.startedAt) : 0

        let level: RowhouseLevel
        switch session.mode {
        case .journey:
            guard let found = try? LevelStore<RowhouseLevel>().level(number: session.level) else { return }
            level = found
        case .daily:
            // Plays whole games to be sure the board can be finished, so it must not run on the main thread.
            let day = self.day
            level = await Task.detached(priority: .userInitiated) { RowhousePlanner.fairDaily(day: day) }.value
        case .endless:
            var classic = RowhouseGenerator.classic(seed: session.seed)
            classic.world = services.save.data.endlessRunsFinished % 6 + 1
            level = classic
        }
        let attempt = session.mode == .journey ? (progress.attempts[session.level] ?? 0) : 0
        show(level, state: savedState() ?? RowhouseEngine.newGame(level, attempt: attempt))
    }

    private func giveStartHelpers() {
        guard !progress.gotStartHelpers else { return }
        for (name, count) in RowhouseRules.startHelpers { services?.economy.addBooster(name, count: count) }
        progress.gotStartHelpers = true
    }

    /// The game left in the middle, if it is the one being opened now.
    private func savedState() -> RowhouseState? {
        guard let open = progress.openGame, open.mode == session.mode.rawValue, open.level == session.level,
              open.day == day, open.state.over == 0, open.state.pieces > 0 else { return nil }
        return open.state
    }

    func saveOpenGame() {
        guard let state = scene?.state else { return }
        progress.openGame = state.over == 0 && state.pieces > 0
            ? RowhouseProgress.OpenGame(
                mode: session.mode.rawValue, level: session.level, day: day, seed: session.seed, state: state)
            : nil
    }

    private func show(_ level: RowhouseLevel, state: RowhouseState) {
        let scene = RowhouseBoardScene(level: level, state: state)
        scene.liftsHigh = progress.liftsHigh
        let skin = services?.save.data.selectedSkin ?? ""
        scene.skin = skin.isEmpty ? "candle" : skin
        world = level.world
        scene.onSound = { [weak self] name in self?.services?.audio.play(SoundName(name)) }
        scene.onHaptic = { [weak self] kind in self?.vibrate(kind) }
        scene.onState = { [weak self] state in self?.read(state) }
        scene.onMove = { [weak self] events in self?.moved(events) }
        scene.onMessage = { [weak self] kind, number in self?.say(kind, number) }
        scene.onEnd = { [weak self] state in self?.ended(state, level: level) }
        self.scene = scene
        read(state)
    }

    private func read(_ state: RowhouseState) {
        goals = state.goals
        score = state.score
        isNight = state.night != 0
        let isTight = state.tight != 0 || RowhouseEngine.fill(of: state) > 0.7
        if mood != "happy" { mood = isTight ? "worried" : "idle" }
        let free = state.col.filter { $0 == RowhouseEngine.empty }.count
        boardDescription = "Board, \(free) of 64 places free"
    }

    private func moved(_ events: RowhouseEvents) {
        session.reportMove()
        guard !events.cleared.isEmpty || !events.melted.isEmpty else { return }
        if !events.parties.isEmpty {
            services?.economy.addCoins(RowhouseRules.coinsPerParty * events.parties.count, source: "street_party")
            var copy = progress
            copy.parties += events.parties.count
            progress = copy
        }
        mood = "happy"
        moodTask?.cancel()
        moodTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            guard !Task.isCancelled, let self = self, let state = self.scene?.state else { return }
            self.mood = "idle"
            self.read(state)
        }
    }

    private func ended(_ state: RowhouseState, level: RowhouseLevel) {
        var copy = progress
        copy.openGame = nil
        if session.mode == .journey {
            copy.attempts[session.level] = state.over == 2 ? 0 : (copy.attempts[session.level] ?? 0) + 1
        }
        progress = copy
        if state.over == 2 {
            session.reportWin(stars: RowhouseEngine.stars(level, state), score: state.score)
        } else {
            session.reportFail(score: state.score)
        }
        // PORT: coins for the Daily Block (dailyCoins) and for Classic (classicCoins) belong in AppShell.finishWin and finishFail.
    }

    /// PORT: use strings.en.json and the painted sign, bunting and plate of the prototype.
    private func say(_ kind: String, _ number: Int) {
        switch kind {
        case "party": sign = "Street Party"
        case "night": sign = "Night falls"
        case "nightSoon": sign = "Night falls next round"
        case "morning": sign = "A new day in town"
        case "combo": sign = "Combo x\(number)"
        default: return
        }
        signTask?.cancel()
        signTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: kind == "combo" ? 1_100_000_000 : 2_000_000_000)
            if Task.isCancelled { return }
            self?.sign = nil
        }
    }

    private func vibrate(_ kind: RowhouseHaptic) {
        guard let haptics = services?.haptics else { return }
        switch kind {
        case .tick: haptics.tick()
        case .light: haptics.tap()
        case .soft: haptics.tick()
        case .medium: haptics.thump()
        case .double: haptics.boom(strength: 0.8)
        }
    }

    func goalImage(_ goal: RowhouseGoal) -> String {
        switch goal.t {
        case "cat": return "cat_ginger"
        case "lantern": return "lantern"
        case "mail": return "letter"
        case "colour": return "h\(goal.k)S0"
        case "snow": return "ic_snow"
        case "party": return "ic_party"
        default: return "ic_line"
        }
    }
}
