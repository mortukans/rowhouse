import SpriteKit
import SwiftUI

/// A picture that leaves the board for its counter: cat, lantern, letter, snow or coin.
struct BoardFlight: Identifiable, Equatable {
    let id: Int
    let picture: String
    /// Start point in the SpriteView's own coordinates (top left).
    let from: CGPoint
    /// Goal key ("cat", "lantern", "mail", "snow") or "mayor".
    let target: String
    let start: Date
    let duration: Double
    let isCoin: Bool
    /// Coins first jump to a random spot near the start.
    let scatter: CGSize
}

/// The big sign over the board: Street Party (red) or Night falls (blue).
struct BoardSign: Equatable {
    let id: Int
    let title: String
    let subtitle: String
    let isParty: Bool
}

/// Loads the right board for the mode, owns the scene, and passes results on.
@MainActor
final class RowhouseBoardModel: ObservableObject {
    @Published private(set) var scene: RowhouseBoardScene?
    @Published private(set) var goals: [RowhouseGoal] = []
    @Published private(set) var score = 0
    @Published private(set) var best = 0
    @Published private(set) var isNight = false
    @Published private(set) var mood = "idle"
    @Published private(set) var sign: BoardSign?
    @Published private(set) var toast: String?
    @Published private(set) var isBunting = false
    @Published private(set) var world = 1
    @Published private(set) var boardDescription = "Board"
    @Published private(set) var title = ""
    @Published private(set) var isHard = false
    @Published private(set) var stars = 3
    @Published private(set) var starsLeft = 0
    @Published private(set) var isCraneOn = false
    @Published private(set) var flights: [BoardFlight] = []
    /// Icons still in the air, per goal: the counter only goes down when they arrive.
    @Published private(set) var inFlight: [String: Int] = [:]
    /// Goes up when an icon arrives, so the counter bumps.
    @Published private(set) var bumps: [String: Int] = [:]

    private let session: PlaySession
    private weak var services: GameServices?
    private var day = 0
    private var par: [Int] = []
    private var nextFlight = 0
    private var nextSign = 0
    private var moodTask: Task<Void, Never>?
    private var signTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var buntingTask: Task<Void, Never>?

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
        par = level.par
        isHard = level.tag == "hard" || level.tag == "landmark"
        switch session.mode {
        case .journey: title = "Level \(session.level)"            // home.level
        case .daily: title = "Daily Block"                          // home.daily
        case .endless: title = "Classic"                            // home.classic
        }
        best = services?.save.data.bestScores[session.mode.rawValue] ?? 0
        scene.onSound = { [weak self] name in self?.services?.audio.play(SoundName(name)) }
        scene.onHaptic = { [weak self] kind in self?.vibrate(kind) }
        scene.onState = { [weak self] state in self?.read(state) }
        scene.onMove = { [weak self] events in self?.moved(events) }
        scene.onMessage = { [weak self] kind, number in self?.say(kind, number) }
        scene.onEnd = { [weak self] state in self?.ended(state, level: level) }
        scene.onFly = { [weak self] picture, goal, point in self?.fly(picture, goal: goal, from: point) }
        scene.onCraneUsed = { [weak self] in self?.craneUsed() }
        self.scene = scene
        read(state)
    }

    private func read(_ state: RowhouseState) {
        goals = state.goals
        score = state.score
        isNight = state.night != 0
        isCraneOn = scene?.isPickingForCrane ?? false
        let isTight = state.tight != 0 || RowhouseEngine.fill(of: state) > 0.7
        if mood != "happy" { mood = isTight ? "worried" : "idle" }
        let free = state.col.filter { $0 == RowhouseEngine.empty }.count
        boardDescription = "Board, \(free) of 64 places free"
        // ui.js hudUpdate: three stars under par[0] houses, two under par[1]; the number is houses left for this star.
        if par.count >= 2 {
            let placed = state.pieces
            let now = placed < par[0] ? 3 : (placed < par[1] ? 2 : 1)
            stars = now
            starsLeft = now == 3 ? par[0] - placed : (now == 2 ? par[1] - placed : 0)
        } else {
            stars = 3
            starsLeft = 0
        }
    }

    /// Houses still to go for a goal, counting icons that have not arrived yet.
    func left(_ goal: RowhouseGoal) -> Int {
        let waiting = inFlight[goal.t] ?? 0
        return min(goal.need, max(0, goal.need - goal.got) + waiting)
    }

    static func goalKey(_ goal: RowhouseGoal) -> String {
        return goal.t == "colour" ? "colour\(goal.k)" : goal.t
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
            mood = "worried"
            session.reportFail(score: state.score)
        }
        // Coins for the Daily Block (dailyCoins) and for Classic (classicCoins) belong in AppShell.finishWin and finishFail.
    }

    // MARK: Helpers

    func toggleCrane() {
        guard let scene = scene else { return }
        scene.isPickingForCrane.toggle()
        isCraneOn = scene.isPickingForCrane
        if isCraneOn { showToast("Tap a house. The crane lifts away the 3 by 3 patch around it.") } // boost.craneOn
    }

    var onCraneSpent: (() -> Void)?

    private func craneUsed() {
        isCraneOn = false
        onCraneSpent?()
    }

    // MARK: Flights

    private func fly(_ picture: String, goal: String, from point: CGPoint) {
        let isCoin = goal == "coins"
        let hasGoal = goals.contains { $0.t == goal }
        let target = hasGoal ? goal : "mayor"
        if hasGoal { inFlight[goal, default: 0] += 1 }
        nextFlight += 1
        let duration = isCoin ? 0.7 : BoardTokens.fly
        let flight = BoardFlight(
            id: nextFlight, picture: picture, from: point, target: target, start: Date(), duration: duration,
            isCoin: isCoin, scatter: CGSize(width: Double.random(in: -75...75), height: Double.random(in: -45...45)))
        flights.append(flight)
        let id = flight.id
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self = self else { return }
            self.flights.removeAll { $0.id == id }
            if hasGoal {
                self.inFlight[goal] = max(0, (self.inFlight[goal] ?? 1) - 1)
            }
            self.bumps[target, default: 0] += 1
            if isCoin { self.services?.audio.play(SoundName("coin")) }
        }
    }

    // MARK: Signs and toasts

    /// strings.en.json "play".
    private func say(_ kind: String, _ number: Int) {
        switch kind {
        case "party":
            showSign("Street Party", "One color, five times the points", isParty: true)
            buntingTask?.cancel()
            isBunting = true
            buntingTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                if Task.isCancelled { return }
                self?.isBunting = false
            }
        case "night":
            showSign("Night falls", "Double points this round", isParty: false)
            vibrate(.swell)
        case "nightSoon": showToast("Night falls next round")
        case "morning": showToast("A new day in town")
        default: return
        }
    }

    private func showSign(_ title: String, _ subtitle: String, isParty: Bool) {
        nextSign += 1
        sign = BoardSign(id: nextSign, title: title, subtitle: subtitle, isParty: isParty)
        signTask?.cancel()
        signTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            if Task.isCancelled { return }
            self?.sign = nil
        }
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if Task.isCancelled { return }
            self?.toast = nil
        }
    }

    // MARK: Haptics (GAME-DESIGN.md section 10)

    private func vibrate(_ kind: RowhouseHaptic) {
        guard let haptics = services?.haptics else { return }
        switch kind {
        case .tick: haptics.tick()
        case .light: haptics.tap()
        case .soft: haptics.tick()
        case .medium: haptics.thump()
        case .double:
            haptics.tap()
            pattern([0.06], strength: 0)
        case .party:
            haptics.boom(strength: 0.5)
            pattern([0.04, 0.04, 0.04, 0.06], strength: 0.5)
        case .swell:
            haptics.boom(strength: 0.3)
            pattern([0.15, 0.15], strength: 0.6)
        }
    }

    /// More beats after the first. Strength 0 means a light tap.
    private func pattern(_ gaps: [Double], strength: CGFloat) {
        Task { [weak self] in
            var level = strength
            for gap in gaps {
                try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000))
                guard let haptics = self?.services?.haptics else { return }
                if strength <= 0 {
                    haptics.tap()
                } else {
                    level = min(1, level + 0.12)
                    haptics.boom(strength: level)
                }
            }
        }
    }

    func goalImage(_ goal: RowhouseGoal) -> String {
        switch goal.t {
        case "cat": return "cat_ginger"
        case "lantern": return "lantern"
        case "mail": return "letter"
        case "colour": return "h\(goal.k)S0"
        case "snow": return "snow_cell"
        case "party": return "ic_party"
        default: return "ic_line"
        }
    }
}
