#if DEBUG
import SwiftUI

/// CI screenshots: `-preview -screen <name>` (and -level N, -moves N, -seed N, -coins N, -stars N) opens one picture
/// of handoff/06_SCREENS in a real state, like `__game.goto(...)` in the prototype (SCREENS.md "Open any screen").
/// Boards are real: the planner plays the first move of its plan N times (play_n in main.js) and the result is stored
/// as the open game, so the board view restores it the normal way.
/// Debug builds only, and only with -preview (GameServices .preview: mock ads, a throw-away save). Without -screen,
/// or on a normal launch, nothing here runs. The launch lines are in Scripts/screens.txt.
@MainActor
enum PreviewRouter {
    enum Start {
        case splash
        case onboarding(Int)
        case tabs(RHTab)
        case play(PlaySession)
    }

    /// A sheet the shell lays over the tabs.
    enum Sheet {
        case levelCard(LevelCardModel)
        case gift(Int)
        case resident(RHResident)
        case ad(rewarded: Bool)
    }

    /// What the play screen opens once the board has built.
    enum PlayExtra {
        case pause
        case helper(String)
        case twist(String)
        case revive(score: Int, goals: [RowhouseGoal])
        case lost(goals: [RowhouseGoal])
        case win(stars: Int, coins: Int, houses: Int)
        case classicOver(score: Int, best: Int, lines: Int, parties: Int, houses: Int, coins: Int)
    }

    /// What the board itself shows once it is on screen.
    enum BoardExtra {
        case party
        case night
        case lift(slot: Int, row: Int, column: Int)
    }

    struct Launch {
        var start: Start
        var showsSettings = false
        var pass: RHPassPlan?
        var sheet: Sheet?
        var playExtra: PlayExtra?
    }

    /// nil unless the app was started with -preview -screen <name>.
    private(set) static var launch: Launch?
    private static var isPrepared = false

    /// The splash stays on screen instead of moving on.
    static var holdsSplash: Bool {
        if case .some(.splash) = launch?.start { return true }
        return false
    }

    static var onboardingStep: Int {
        if case .some(.onboarding(let step)) = launch?.start { return step }
        return 1
    }

    /// The extra for this play screen, only for the session the launch made (not after Next or Try again).
    static func playExtra(for session: PlaySession) -> PlayExtra? {
        guard let launch = launch, case .play(let first) = launch.start, first === session else { return nil }
        return launch.playExtra
    }

    /// Call once, right after GameServices is made and before the first screen. Seeds the throw-away save.
    static func prepare(services: GameServices) {
        guard !isPrepared else { return }
        isPrepared = true
        guard let args = Args(ProcessInfo.processInfo.arguments) else { return }
        launch = makeLaunch(args, services: services)
        print("[PREVIEW] screen \(args.screen): \(launch == nil ? "unknown name" : "ready")")
    }

    // MARK: Arguments

    private struct Args {
        let screen: String
        let level: Int?
        let moves: Int?
        let seed: Int?
        let coins: Int?
        let stars: Int?

        init?(_ list: [String]) {
            guard list.contains("-preview"), let name = Args.text("-screen", list) else { return nil }
            screen = name.lowercased()
            level = Args.number("-level", list)
            moves = Args.number("-moves", list)
            seed = Args.number("-seed", list)
            coins = Args.number("-coins", list)
            stars = Args.number("-stars", list)
        }

        static func text(_ key: String, _ list: [String]) -> String? {
            guard let index = list.firstIndex(of: key), index + 1 < list.count else { return nil }
            return list[index + 1]
        }

        static func number(_ key: String, _ list: [String]) -> Int? {
            guard let value = text(key, list) else { return nil }
            return Int(value)
        }
    }

    // MARK: Screens

    private static func makeLaunch(_ a: Args, services: GameServices) -> Launch? {
        let coins: Int = a.coins ?? 640
        switch a.screen {
        case "splash":
            return Launch(start: .splash)
        case "onboarding1", "onboarding2", "onboarding3":
            let step: Int = Int(a.screen.dropFirst("onboarding".count)) ?? 1
            return Launch(start: .onboarding(step))
        case "street":
            seed(services, levelsDone: (a.level ?? 24) - 1, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.street))
        case "levelcard":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.street), sheet: .levelCard(levelCard(a.level ?? 24, services: services)))
        case "daily":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.daily))
        case "residents", "residentcard":
            seed(services, levelsDone: (a.level ?? 24) - 1, coins: coins, stars: a.stars)
            guard a.screen == "residentcard", let first = RHTown.residents.first else {
                return Launch(start: .tabs(.residents))
            }
            let resident: RHResident = RHTown.residents.count > 1 ? RHTown.residents[1] : first
            return Launch(start: .tabs(.residents), sheet: .resident(resident))
        case "shop":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.shop))
        case "pass", "passyear", "passmonth":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.street), pass: a.screen == "passmonth" ? .monthly : .yearly)
        case "settings":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.street), showsSettings: true)
        case "gift":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.street), sheet: .gift(50))
        case "adplaceholder", "ad":
            seed(services, levelsDone: 23, coins: coins, stars: a.stars)
            return Launch(start: .tabs(.street), sheet: .ad(rewarded: true))
        case "play":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 8)
            return Launch(start: .play(game.session))
        case "drag":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 6)
            if let state = game.state, let lift = bestLift(state) { hookBoard(lift) }
            return Launch(start: .play(game.session))
        case "party":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 5)
            hookBoard(.party)
            return Launch(start: .play(game.session))
        case "night":
            let game = classic(services, a, moves: a.moves ?? 24, isNight: true)
            hookBoard(.night)
            return Launch(start: .play(game.session))
        case "classic":
            // 21 moves: a fresh deal, so the hand shows all three pieces as in 16_classic.
            let game = classic(services, a, moves: a.moves ?? 21)
            return Launch(start: .play(game.session))
        case "twist":
            let number: Int = a.level ?? 101
            let key: String = RowhouseLevelBook.level(number)?.twist ?? "snow"
            let game = journey(services, a, level: number, moves: a.moves ?? 0, seenTwist: key)
            return Launch(start: .play(game.session), playExtra: .twist(key))
        case "helper":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 3, crane: 2)
            return Launch(start: .play(game.session), playExtra: .helper("crane"))
        case "pause":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 4)
            return Launch(start: .play(game.session), playExtra: .pause)
        case "revive":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 6)
            let state: RowhouseState? = game.state
            return Launch(start: .play(game.session),
                          playExtra: .revive(score: state?.score ?? 0, goals: state?.goals ?? []))
        case "lost":
            let game = journey(services, a, level: a.level ?? 23, moves: a.moves ?? 6)
            return Launch(start: .play(game.session), playExtra: .lost(goals: game.state?.goals ?? []))
        case "win":
            let number: Int = a.level ?? 24
            let stars: Int = min(3, max(1, a.stars ?? 3))
            // The coins of a first win: counted on the save before this level's stars are in it.
            seed(services, levelsDone: number - 1, coins: a.coins ?? 640, stars: nil)
            let earned: Int = services.economy.coinsForWin(level: number, stars: stars)
            let game = journey(services, a, level: number, moves: 0, finished: true, winStars: stars)
            let houses: Int = RowhouseLevelBook.level(number)?.par.first ?? 0
            return Launch(start: .play(game.session), playExtra: .win(stars: stars, coins: earned, houses: houses))
        case "classicover", "over":
            let game = classic(services, a, moves: a.moves ?? 40, best: 0)
            let state: RowhouseState = game.state
            let extra = PlayExtra.classicOver(
                score: state.score, best: state.score, lines: state.lines, parties: state.parties,
                houses: state.pieces, coins: RowhouseRules.classicCoins(score: state.score))
            return Launch(start: .play(game.session), playExtra: extra)
        default:
            return nil
        }
    }

    private static func levelCard(_ number: Int, services: GameServices) -> LevelCardModel {
        let stars: Int = services.save.data.stars[number] ?? 0
        if let level = RowhouseLevelBook.level(number) {
            return LevelCardModel(level: level, stars: stars, currentLevel: 24)
        }
        return LevelCardModel(level: number, stars: stars, goals: [], isHard: number % 10 == 0, isReplay: number < 24)
    }

    // MARK: Boards

    /// A street level after `moves` planner moves, stored as the open game.
    private static func journey(
        _ services: GameServices, _ a: Args, level: Int, moves: Int,
        crane: Int = 2, seenTwist: String? = nil, finished: Bool = false, winStars: Int = 3
    ) -> (session: PlaySession, state: RowhouseState?) {
        let number: Int = min(RowhouseStreet.plotCount, max(1, level))
        seed(services, levelsDone: finished ? number : max(23, number - 1), coins: a.coins ?? 640, stars: nil, crane: crane)
        if finished {
            services.save.update { $0.stars[number] = winStars }
        }
        if let key = seenTwist {
            var progress: RowhouseProgress = currentProgress(services)
            if !progress.seenTwists.contains(key) { progress.seenTwists.append(key) }
            services.save.setValue(progress, key: RowhouseProgress.key)
        }
        let session = PlaySession(mode: .journey, level: number, seed: UInt32(clamping: number))
        guard let found = RowhouseLevelBook.level(number) else { return (session, nil) }
        let state: RowhouseState = played(found, moves: moves)
        keep(state, session: session, services: services)
        return (session, state)
    }

    /// A Classic game (seed 77 unless -seed) after `moves` planner moves, stored as the open game.
    private static func classic(
        _ services: GameServices, _ a: Args, moves: Int, isNight: Bool = false, best: Int = 18_420
    ) -> (session: PlaySession, state: RowhouseState) {
        seed(services, levelsDone: 23, coins: a.coins ?? 640, stars: nil, best: best)
        let number: UInt32 = UInt32(clamping: a.seed ?? 77)
        let session = PlaySession(mode: .endless, level: 0, seed: number)
        var state: RowhouseState = played(RowhouseGenerator.classic(seed: number), moves: moves)
        if isNight {
            // As goto('night') in main.js: night is switched on over the played board.
            state.night = 1
        }
        keep(state, session: session, services: services)
        return (session, state)
    }

    /// play_n in main.js: the first move of the planner's plan, `moves` times. Stops before a move that ends the game.
    private static func played(_ level: RowhouseLevel, moves: Int) -> RowhouseState {
        var state: RowhouseState = RowhouseEngine.newGame(level, attempt: 0)
        var left: Int = moves
        while left > 0 && state.over == 0 {
            guard let plan = RowhousePlanner.safePlan(state), let move = plan.first else { break }
            let result = RowhouseEngine.place(state, slot: move.slot, row: move.row, column: move.column)
            guard result.events != nil, result.state.over == 0 else { break }
            state = result.state
            left -= 1
        }
        return state
    }

    private static func keep(_ state: RowhouseState, session: PlaySession, services: GameServices) {
        guard state.pieces > 0, state.over == 0 else { return }
        var progress: RowhouseProgress = currentProgress(services)
        let mode: String = session.mode.rawValue
        progress.openGames[mode] = RowhouseProgress.OpenGame(
            mode: mode, level: session.level, day: 0, seed: session.seed, state: state)
        services.save.setValue(progress, key: RowhouseProgress.key)
    }

    /// The place that lights the most lines; without one, the planner's next move.
    private static func bestLift(_ state: RowhouseState) -> BoardExtra? {
        var best: (slot: Int, row: Int, column: Int, lines: Int)?
        for slot in state.tray.indices where state.tray[slot] != nil {
            for row in 0..<8 {
                for column in 0..<8 where RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) {
                    let lines: Int = RowhouseEngine.preview(state, slot: slot, row: row, column: column).count
                    if lines > (best?.lines ?? -1) {
                        best = (slot: slot, row: row, column: column, lines: lines)
                    }
                }
            }
        }
        if let found = best, found.lines > 0 {
            return .lift(slot: found.slot, row: found.row, column: found.column)
        }
        if let move = RowhousePlanner.safePlan(state)?.first {
            return .lift(slot: move.slot, row: move.row, column: move.column)
        }
        guard let found = best else { return nil }
        return .lift(slot: found.slot, row: found.row, column: found.column)
    }

    /// The first board that comes on screen gets the extra, once its build animation has played.
    private static func hookBoard(_ extra: BoardExtra) {
        RowhouseBoardModel.previewDidShow = { (model: RowhouseBoardModel) in
            RowhouseBoardModel.previewDidShow = nil
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                switch extra {
                case .party:
                    model.previewHoldSign(isParty: true)
                case .night:
                    model.previewHoldSign(isParty: false)
                case .lift(let slot, let row, let column):
                    model.scene?.previewLift(slot: slot, row: row, column: column)
                }
            }
        }
    }

    // MARK: Save

    private static func currentProgress(_ services: GameServices) -> RowhouseProgress {
        return services.save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
    }

    /// Stars of the first plots as in the pictures (StreetScreen's preview host): plot 21 has one star.
    private static let pictureStars: [Int: Int] = [
        1: 3, 2: 3, 3: 2, 4: 3, 5: 1, 6: 3, 7: 2, 8: 3, 9: 3, 10: 3, 11: 2, 12: 3, 13: 3, 14: 1,
        15: 3, 16: 2, 17: 3, 18: 3, 19: 2, 20: 3, 21: 1, 22: 2, 23: 3
    ]

    /// Days back from today with a finished Daily Block, as in 24_daily (day 22 with 2, 3, 5...21 done):
    /// the last three days in a row, so the streak is 3.
    private static let pictureDailyDaysBack: [Int] = [1, 2, 3, 5, 7, 8, 9, 10, 12, 14, 15, 16, 17, 19, 20]

    /// The save of the pictures: `levelsDone` finished (stars as in the pictures), coins, a 3-day Daily streak, helpers.
    private static func seed(
        _ services: GameServices, levelsDone: Int, coins: Int, stars: Int?, best: Int = 12_430, crane: Int = 2
    ) {
        let done: Int = max(0, min(RowhouseStreet.plotCount, levelsDone))
        let calendar: Calendar = DayClock.calendar
        let now = Date()
        var keys: [String] = []
        for back in pictureDailyDaysBack {
            if let day = calendar.date(byAdding: .day, value: -back, to: now) {
                keys.append(DayClock.key(for: day))
            }
        }
        var allStars: [Int: Int] = [:]
        if done > 0 {
            for number in 1...done {
                allStars[number] = stars.map { min(3, max(1, $0)) } ?? (pictureStars[number] ?? (number % 7 == 0 ? 2 : 3))
            }
        }
        services.save.update { data in
            data.coins = coins
            data.highestLevelFinished = done
            data.stars = allStars
            data.bestScores[GameMode.endless.rawValue] = best
            data.dailyDoneKeys = keys
            data.dailyStreak = 3
            data.ownedSkins = ["candle", "moon"]
            data.selectedSkin = "candle"
            data.boosters = ["undo": 3, "hint": 2, "crane": crane, "van": 2]
            data.tutorialDone = true
        }
        var progress: RowhouseProgress = currentProgress(services)
        progress.onboardingDone = true
        progress.gotStartHelpers = true
        services.save.setValue(progress, key: RowhouseProgress.key)
    }
}

/// The sheet of a preview picture over the tabs (level card, daily gift, resident card, ad placeholder).
struct PreviewSheetLayer: View {
    let sheet: PreviewRouter.Sheet
    /// "Play" / "Play again" on the level card: the shell starts that level.
    var onPlayLevel: (Int) -> Void = { _ in }
    /// Any other way the sheet is closed.
    var onDone: () -> Void = {}
    @State private var isShown = true {
        didSet { if !isShown { onDone() } }
    }

    var body: some View {
        if isShown {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch sheet {
        case .levelCard(let model):
            LevelCardSheet(model: model, onPlay: { onPlayLevel(model.level) }, onClose: { isShown = false })
        case .gift(let amount):
            DailyGiftSheet(amount: amount, onWatchAd: {}, onTake: { isShown = false }, onClose: { isShown = false })
        case .resident(let resident):
            ResidentCardSheet(resident: resident) { isShown = false }
        case .ad(let rewarded):
            AdPlaceholderView(isRewarded: rewarded, onClose: { isShown = false })
        }
    }
}
#endif
