import SpriteKit
import SwiftUI
import UIKit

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
    /// What VoiceOver reads and the places it offers. Filled only while VoiceOver runs.
    @Published private(set) var access = BoardAccessInfo()
    /// While the crane is out and VoiceOver runs: "Lift the patch at row R, column C" actions (R01 B-051).
    @Published private(set) var craneSpots: [BoardCraneSpot] = []
    /// The three tray slots in the SpriteView's own coordinates, for the VoiceOver elements.
    @Published private(set) var slotFrames: [CGRect] = []
    /// Goes up when the shell added a helper (ad or coins), so the helper bar redraws its counts.
    @Published private(set) var helperTick = 0
    /// The level could not be loaded: the view shows a message and a way back to the street.
    @Published private(set) var loadFailed = false
    /// True while the piece in the hand would light up a street where it is held (Mittens cheers).
    @Published private(set) var isLinePreview = false
    /// The board with its stone frame, in the scene view's own coordinates (top left). Zero before the first layout.
    @Published private(set) var boardFrame: CGRect = .zero

    /// The board that last took the helper bridge, so an old board leaving cannot unhook a new one.
    private static var bridgeOwner: ObjectIdentifier?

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
    private var accessTask: Task<Void, Never>?
    private var holdTask: Task<Void, Never>?
    /// The attempt this journey board was dealt with, and whether it has been counted in RowhouseProgress.attempts.
    private var attempt = 0
    private var isAttemptCounted = true
    /// load() is async (the Daily Block is planned off the main thread): a second .task must not load twice.
    private var isLoading = false
    /// session.revives already shown on the board. A restored revived game raises session.revives without a new revive.
    private var handledRevives = 0
    /// Goes up on undo, so flights started before it do not touch the counters when they land.
    private var flightEra = 0
    /// The board as it was dealt. A helper used before the first drop makes it different (R01 B-043).
    private var dealtState: RowhouseState?
    /// Street Parties of the last move, taken back by Undo (R01 B-042).
    private var lastParties = 0

    init(session: PlaySession) {
        self.session = session
    }

    private var progress: RowhouseProgress {
        get { services?.save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress() }
        set { services?.save.setValue(newValue, key: RowhouseProgress.key) }
    }

    func load(services: GameServices) async {
        guard scene == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        self.services = services
        giveStartHelpers()
        day = session.mode == .daily ? RowhouseGenerator.dayNumber(for: session.startedAt) : 0

        let level: RowhouseLevel
        switch session.mode {
        case .journey:
            guard let found = RowhouseLevelBook.level(session.level) else {
                loadFailed = true
                return
            }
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
        if let saved = savedState() {
            // Same board, same tray, same random number: its attempt was counted when it was first played.
            if saved.revived != 0 && session.revives == 0 {
                // The game was revived before it was left: the session must know, so the revive offer
                // (once per game) and the no-forced-ad rule hold after a resume. PlaySession only raises
                // revives from a failed report; both changes land in this same main-actor turn, so the
                // play screen never sees the failed report.
                session.reportFail(score: saved.score)
                session.revive()
            }
            handledRevives = session.revives
            if saved.pieces == 0 {
                // Only a helper was used so far: this attempt has not been counted yet.
                attempt = session.mode == .daily ? progress.dailyAttempts[day] ?? 0 : progress.attempts[session.level] ?? 0
                isAttemptCounted = session.mode == .endless
                // R03 B-043: the board as it was dealt, so a second leave before the first drop still keeps the
                // New set / Crane (saveOpenGame keeps a board that differs from its deal).
                dealtState = RowhouseEngine.newGame(level, attempt: attempt)
            }
            show(level, state: saved)
            if saved.over == 1 {
                // R01 B-002, B-010: left at "No room left". The same board and the same offer come back.
                Task { @MainActor [weak self] in
                    // One moment later: the play screen clears its numbers when it appears.
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard let self = self, self.session.report == nil else { return }
                    self.fillStats(saved)
                    self.session.reportFail(score: saved.score)
                }
            }
            return
        }
        // A new game uses the next attempt, so a retry (after a loss, or Start again from pause, which drops the
        // open game) deals new pieces on the same board. The attempt counts once the first piece is down.
        switch session.mode {
        case .journey: attempt = progress.attempts[session.level] ?? 0
        case .daily: attempt = progress.dailyAttempts[day] ?? 0
        case .endless: attempt = 0
        }
        isAttemptCounted = session.mode == .endless
        handledRevives = session.revives
        let fresh = RowhouseEngine.newGame(level, attempt: attempt)
        dealtState = fresh
        show(level, state: fresh)
    }

    /// At most once per session (isAttemptCounted), and never below what is already stored.
    private func countAttempt() {
        guard !isAttemptCounted else { return }
        isAttemptCounted = true
        var copy = progress
        switch session.mode {
        case .journey:
            copy.attempts[session.level] = max(copy.attempts[session.level] ?? 0, attempt + 1)
        case .daily:
            let today: Int = day
            var kept: [Int: Int] = copy.dailyAttempts.filter { $0.key >= today - 1 }
            kept[today] = max(kept[today] ?? 0, attempt + 1)
            copy.dailyAttempts = kept
        case .endless:
            return
        }
        progress = copy
    }

    /// session.revives went up: give the board its revive, unless that count was already on the board (restored game).
    func sessionRevived(_ count: Int) {
        guard count > handledRevives else { return }
        handledRevives = count
        scene?.revive()
    }

    private func giveStartHelpers() {
        guard !progress.gotStartHelpers else { return }
        for (name, count) in RowhouseRules.startHelpers {
            services?.economy.addBooster(name, count: count)
            services?.analytics.log(.custom(name: "helper_got", params: ["kind": name, "source": "start", "count": "\(count)"]))
        }
        progress.gotStartHelpers = true
    }

    /// The game left in the middle, if it is the one being opened now.
    private func savedState() -> RowhouseState? {
        guard let open = progress.openGames[session.mode.rawValue], open.level == session.level,
              open.day == day,
              open.state.over == 0 || (open.state.over == 1 && open.state.revived == 0) else { return nil }
        return open.state
    }

    /// Called when the app leaves the front, when the board pauses and when the screen closes.
    /// A game that has not started yet or is won leaves no open game. A lost game is kept by `ended` until the
    /// player gives it up (RowhousePlayScreen.finishFail).
    func saveOpenGame() {
        guard let state = scene?.state, state.over != 1 else { return }
        var copy = progress
        let mode: String = session.mode.rawValue
        if state.over == 0 && (state.pieces > 0 || (dealtState != nil && state != dealtState)) {
            copy.openGames[mode] = RowhouseProgress.OpenGame(
                mode: mode, level: session.level, day: day, seed: session.seed, state: state)
        } else if copy.openGames[mode]?.level == session.level {
            // Only this game's own entry is dropped; the open games of the other modes stay.
            copy.clearOpenGame(mode: mode)
        }
        if copy != progress { progress = copy }
    }

    /// App goes to the background: save now and write the file at once, in case iOS ends the app.
    func saveForBackground() {
        saveOpenGame()
        services?.save.flush()
    }

    private func show(_ level: RowhouseLevel, state: RowhouseState) {
        let scene = RowhouseBoardScene(level: level, state: state)
        scene.liftsHigh = progress.liftsHigh
        scene.skin = windowLight()
        scene.reportsEndAtOnce = true
        world = level.world
        par = level.par
        isHard = level.tag == "hard" || level.tag == "landmark"
        switch session.mode {
        case .journey: title = "Level \(session.level)"            // home.level
        case .daily: title = "Daily Block"                          // home.daily
        case .endless: title = "Classic"                            // home.classic
        }
        best = services?.save.data.bestScores[session.mode.rawValue] ?? 0
        scene.onSound = { [weak self] name in self?.play(name) }
        scene.onHaptic = { [weak self] kind in self?.vibrate(kind) }
        scene.onState = { [weak self] state in self?.read(state) }
        scene.onMove = { [weak self] events in self?.moved(events) }
        scene.onMessage = { [weak self] kind, number in self?.say(kind, number) }
        scene.onEnd = { [weak self] state in self?.ended(state, level: level) }
        scene.onFly = { [weak self] picture, goal, point in self?.fly(picture, goal: goal, from: point) }
        scene.onCraneUsed = { [weak self] in self?.craneUsed() }
        // Layout runs while SwiftUI presents the scene: publish a moment later, not inside that update.
        scene.onLayout = { [weak self] (frames: [CGRect]) in
            guard let model = self else { return }
            Task { @MainActor in model.slotFrames = frames }
        }
        scene.onBoardFrame = { [weak self] (frame: CGRect) in
            guard let model = self else { return }
            Task { @MainActor in
                if model.boardFrame != frame { model.boardFrame = frame }
            }
        }
        scene.onLinePreview = { [weak self] (isOn: Bool) in
            guard let model = self else { return }
            Task { @MainActor in
                if model.isLinePreview != isOn { model.isLinePreview = isOn }
            }
        }
        self.scene = scene
        read(state)
        #if DEBUG
        RowhouseBoardModel.previewDidShow?(self)
        #endif
    }

    #if DEBUG
    /// -preview -screen only (PreviewRouter): told when a board is on screen, to hold a sign or lift a piece.
    static var previewDidShow: ((RowhouseBoardModel) -> Void)?

    /// -preview only: the Street Party sign with bunting and confetti, kept up for a screenshot. Night shows
    /// the night itself, as 15_night.png: lit town, x2 and the cheering mayor, no sign over the houses.
    func previewHoldSign(isParty: Bool) {
        signTask?.cancel()
        buntingTask?.cancel()
        guard isParty else {
            sign = nil
            isBunting = false
            return
        }
        nextSign += 1
        sign = BoardSign(id: nextSign, title: "Street Party", subtitle: "One color, five times the points", isParty: true)
        isBunting = true
    }
    #endif

    /// "Try once" first (memory only, one Classic game), then the saved light. A pass light falls back to Candle
    /// when the pass has ended, as on the street.
    private func windowLight() -> String {
        if let lent = RowhouseTrySkin.current, !lent.isEmpty { return lent }
        let saved: String = services?.save.data.selectedSkin ?? ""
        guard let chosen = RHSkin(rawValue: saved) else { return RHSkin.candle.rawValue }
        if chosen.isPassOnly && !(services?.store.isPass ?? false) { return RHSkin.candle.rawValue }
        return chosen.rawValue
    }

    /// Sound and the haptic of GAME-DESIGN.md section 10 for the sounds that have no haptic of their own in the scene.
    private func play(_ name: String) {
        if name == "pick_up" { pieceLifted() }
        services?.audio.play(SoundName(name))
        switch name {
        case "doorbell": services?.haptics.tap()
        case "hint", "unlock": services?.haptics.tick()
        default: break
        }
    }

    private func read(_ state: RowhouseState) {
        goals = state.goals
        score = state.score
        isNight = state.night != 0
        isCraneOn = scene?.isPickingForCrane ?? false
        refreshCraneSpots(state)
        let isTight = state.tight != 0 || RowhouseEngine.fill(of: state) > 0.7
        if mood != "happy" { mood = isTight ? "worried" : "idle" }
        boardDescription = BoardAccessText.summary(state)
        refreshAccess(state)
        // ui.js hudUpdate: three stars under par[0] houses, two under par[1]; the number is houses left for this star.
        if par.count >= 2 {
            let placed = state.pieces
            // As RowhouseEngine.stars: exactly par still counts (R01 B-022).
            let now = placed <= par[0] ? 3 : (placed <= par[1] ? 2 : 1)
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
        countAttempt()
        lastParties = events.parties.count
        if let state = scene?.state {
            fillStats(state)
            holdCounters(state)
        }
        saveOpenGame()   // R01 B-019: a crash or a kill costs one move at most
        session.reportMove()
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: BoardAccessText.moved(events))
        }
        // R01 B-053: once per Street Party move and once per nightfall, from the engine's events of this move.
        // Onboarding practice boards use RowhouseBoardScene without this model, so they never log these.
        if !events.parties.isEmpty {
            services?.analytics.log(.custom(name: "street_party", params: [
                "mode": session.mode.rawValue, "level": String(session.level), "count": String(events.parties.count)]))
        }
        if events.nightStart != 0 {
            services?.analytics.log(.custom(name: "night", params: [
                "mode": session.mode.rawValue, "level": String(session.level)]))
        }
        guard !events.cleared.isEmpty || !events.melted.isEmpty else { return }
        if !events.parties.isEmpty {
            services?.economy.addCoins(RowhouseRules.coinsPerParty * events.parties.count, source: "street_party")
            var copy = progress
            copy.parties += events.parties.count
            progress = copy
        }
        mood = "happy"
        moodTask?.cancel()
        moodTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            guard !Task.isCancelled, let self = self, let state = self.scene?.state else { return }
            self.mood = "idle"
            self.read(state)
        }
    }

    private func ended(_ state: RowhouseState, level: RowhouseLevel) {
        countAttempt()
        fillStats(state)
        var copy = progress
        let mode: String = session.mode.rawValue
        if state.over == 1 && state.revived == 0 {
            copy.openGames[mode] = RowhouseProgress.OpenGame(
                mode: mode, level: session.level, day: day, seed: session.seed, state: state)
        } else {
            copy.clearOpenGame(mode: mode)
        }
        if session.mode == .journey && state.over == 2 {
            // A win starts the count again. A loss was already counted when the game began.
            copy.attempts[session.level] = 0
        }
        progress = copy
        // The lost board (B-002/B-010) is on disk at once, not after the 0.5 s write: a kill right after the
        // losing drop must not bring back the board from one move earlier.
        _ = services?.save.flush()
        if state.over == 2 {
            session.reportWin(stars: RowhouseEngine.stars(level, state), score: state.score)
        } else {
            mood = "worried"
            session.reportFail(score: state.score)
        }
        // Coins for the Daily Block (dailyCoins) and for Classic (classicCoins) belong in AppShell.finishWin and finishFail.
    }

    /// The facts the result screens show, filled before the end is reported (RowhousePlayStats).
    private func fillStats(_ state: RowhouseState) {
        RowhousePlayStats.linesLit = state.lines
        RowhousePlayStats.housesPlaced = state.pieces
        RowhousePlayStats.goalsLeft = state.goals
        RowhousePlayStats.parties = state.parties
    }

    /// The counters wait for the icons. Registered with the move, not when an icon takes off: that made a counter
    /// jump down, up and down again (R01 B-039).
    private func holdCounters(_ state: RowhouseState) {
        guard let old = scene?.previous else { return }
        var held: [String: Int] = [:]
        for goal in state.goals where goal.t == "cat" || goal.t == "lantern" || goal.t == "mail" || goal.t == "snow" {
            let before: Int = old.goals.first { $0.t == goal.t && $0.k == goal.k }?.got ?? goal.got
            let gained: Int = min(goal.need, goal.got) - min(goal.need, before)
            if gained > 0 { held[goal.t] = gained }
        }
        guard !held.isEmpty else { return }
        for (key, count) in held { inFlight[key, default: 0] += count }
        let era: Int = flightEra
        // Whatever happens to the icons, no counter waits longer than this.
        holdTask?.cancel()
        holdTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled, let self = self, self.flightEra == era else { return }
            self.inFlight.removeAll()
        }
    }

    /// Undo of a move with a Street Party: its coins and its count go back too.
    func undoParties() {
        guard lastParties > 0 else { return }
        let count: Int = lastParties
        lastParties = 0
        _ = services?.economy.spendCoins(RowhouseRules.coinsPerParty * count, item: "undo_party")
        var copy = progress
        copy.parties = max(0, copy.parties - count)
        progress = copy
    }

    // MARK: Helpers

    /// While this board is on screen, the shell tells it when a helper was added after the helper sheet.
    func attachBridge() {
        RowhouseBoardModel.bridgeOwner = ObjectIdentifier(self)
        RowhousePlayBridge.onHelperGranted = { [weak self] key in self?.helperGranted(key) }
    }

    func detachBridge() {
        guard RowhouseBoardModel.bridgeOwner == ObjectIdentifier(self) else { return }
        RowhouseBoardModel.bridgeOwner = nil
        RowhousePlayBridge.onHelperGranted = nil
    }

    private func helperGranted(_ key: String) {
        helperTick += 1
        services?.haptics.tick()
    }

    func toggleCrane() {
        guard let scene = scene else { return }
        scene.isPickingForCrane.toggle()
        isCraneOn = scene.isPickingForCrane
        refreshCraneSpots(scene.state)
        if isCraneOn { showToast(RHText.string("boost.craneOn")) }
    }

    var onCraneSpent: (() -> Void)?

    private func craneUsed() {
        isCraneOn = false
        craneSpots = []
        onCraneSpent?()
        if UIAccessibility.isVoiceOverRunning, let scene = scene {
            UIAccessibility.post(notification: .announcement, argument: BoardAccessText.lifted(scene.lastCraneLift))
        }
    }

    /// The crane actions exist only while the crane waits for a house and VoiceOver runs.
    private func refreshCraneSpots(_ state: RowhouseState) {
        let isPicking: Bool = scene?.isPickingForCrane ?? false
        let spots: [BoardCraneSpot] = isPicking && state.over == 0 && UIAccessibility.isVoiceOverRunning
            ? BoardAccessText.craneSpots(state) : []
        if spots != craneSpots { craneSpots = spots }
    }

    /// A VoiceOver crane action: the same useCrane(at:) path as a tap on the house.
    func lift(_ spot: BoardCraneSpot) {
        guard let scene = scene else { return }
        if !scene.craneFromAccess(at: spot.index) {
            UIAccessibility.post(notification: .announcement, argument: "No house there")
            refreshCraneSpots(scene.state)
        }
    }

    // MARK: Flights

    private func fly(_ picture: String, goal: String, from point: CGPoint) {
        let isCoin = goal == "coins"
        let hasGoal = goals.contains { $0.t == goal }
        let target = hasGoal ? goal : "mayor"
        let era: Int = flightEra
        nextFlight += 1
        let duration = isCoin ? 0.7 : BoardTokens.fly
        let flight = BoardFlight(
            id: nextFlight, picture: picture, from: point, target: target, start: Date(), duration: duration,
            isCoin: isCoin, scatter: CGSize(width: Double.random(in: -75...75), height: Double.random(in: -45...45)))
        flights.append(flight)
        let id = flight.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self = self, self.flightEra == era else { return }
            self.flights.removeAll { $0.id == id }
            if hasGoal {
                self.inFlight[goal] = max(0, (self.inFlight[goal] ?? 1) - 1)
            }
            self.bumps[target, default: 0] += 1
            if isCoin {
                self.services?.audio.play(SoundName("coin"))
                self.services?.haptics.tick()
            }
        }
    }

    /// Undo: the icons of the undone move must not land on the counters.
    func clearFlights() {
        flightEra += 1
        flights.removeAll()
        inFlight.removeAll()
    }

    // MARK: Signs and toasts

    /// strings.en.json "play".
    private func say(_ kind: String, _ number: Int) {
        switch kind {
        case "party":
            showSign("Street Party", "One color, five times the points", isParty: true)
            buntingTask?.cancel()
            isBunting = true
            buntingTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 2_400_000_000)
                if Task.isCancelled { return }
                self?.isBunting = false
            }
        case "night":
            showSign("Night falls", "Double points this round", isParty: false)
            vibrate(.swell)
        case "nightSoon": showToast(RHText.string("play.nightSoon"))
        case "morning": showToast(RHText.string("play.morning"))
        default: return
        }
    }

    private func showSign(_ title: String, _ subtitle: String, isParty: Bool) {
        nextSign += 1
        sign = BoardSign(id: nextSign, title: title, subtitle: subtitle, isParty: isParty)
        signTask?.cancel()
        signTask = Task { @MainActor [weak self] in
            // R01 B-024: play goes on under the sign, so "Night falls" leaves sooner.
            try? await Task.sleep(nanoseconds: isParty ? 2_100_000_000 : 1_300_000_000)
            if Task.isCancelled { return }
            self?.sign = nil
        }
    }

    /// R02 B-024: play goes on under the sign. A piece picked up while "Night falls" is up sends the sign away
    /// at once, so it never covers the board during a drag and drop.
    private func pieceLifted() {
        guard let shown = sign, !shown.isParty else { return }
        signTask?.cancel()
        sign = nil
    }

    func showToast(_ text: String) {
        toast = text
        UIAccessibility.post(notification: .announcement, argument: text)
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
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
        Task { @MainActor [weak self] in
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

    // MARK: VoiceOver

    /// Board and tray words now; the planner's best moves follow from a background task. Only while VoiceOver runs.
    func refreshAccess(_ state: RowhouseState) {
        accessTask?.cancel()
        guard UIAccessibility.isVoiceOverRunning else {
            if access != BoardAccessInfo() { access = BoardAccessInfo() }
            return
        }
        access = BoardAccessText.info(state, best: [])
        guard state.over == 0 else { return }
        let current: RowhouseState = state
        accessTask = Task { @MainActor [weak self] in
            let plan: [RowhousePlanner.Move]? = await Task.detached(priority: .userInitiated) {
                RowhousePlanner.plan(current, width: 14)
            }.value
            guard !Task.isCancelled, let self = self, self.scene?.state == current else { return }
            self.access = BoardAccessText.info(current, best: plan ?? [])
        }
    }

    /// VoiceOver switched on or off while playing.
    func voiceOverChanged() {
        guard let state = scene?.state else { return }
        refreshAccess(state)
        refreshCraneSpots(state)
    }

    /// A VoiceOver custom action.
    func place(_ place: BoardPlace) {
        guard let scene = scene else { return }
        if !scene.placeFromTray(slot: place.slot, row: place.row, column: place.column) {
            UIAccessibility.post(notification: .announcement, argument: "That place is not free")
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
