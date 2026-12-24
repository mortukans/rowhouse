import XCTest

/// GameMode raw values (PlaySession.swift is app code, not in this target).
private let r03Journey: String = "journey"
private let r03Endless: String = "endless"

/// R03: the R01 points that were patched but could not be checked on video, as far as this target reaches them.
///
/// Real here: the engine (stars, van, crane, newGame), RowhouseProgress, SaveStore, Economy and AdPacer.
/// NOT here: RowhouseBoardModel, RowhouseBoardScene, RowhousePlayScreen and RowhouseShell need SpriteKit/SwiftUI and the
/// app. Where a rule lives there, its few lines are COPIED below (marked COPY, with the place they come from);
/// if that code changes, change the copy too.
@MainActor
final class RowhouseR03RulesTests: XCTestCase {
    private struct NoBoard: Error, CustomStringConvertible {
        let description: String
    }

    // MARK: Helpers

    private func makeFolder() -> URL {
        return FileManager.default.temporaryDirectory.appendingPathComponent("r03-\(UUID().uuidString)")
    }

    private func makeEconomy(_ save: SaveStore) -> Economy {
        return Economy(save: save, config: RemoteConfig(hostedURL: nil), analytics: ConsoleAnalytics())
    }

    private func levels() throws -> [RowhouseLevel] {
        return try LevelStore<RowhouseLevel>(data: RowhouseTestData.data("levels")).levels
    }

    private func progress(_ save: SaveStore) -> RowhouseProgress {
        return save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
    }

    /// COPY of the guard in RowhouseBoardModel.savedState().
    private func restorable(_ progress: RowhouseProgress, mode: String, level: Int, day: Int) -> RowhouseState? {
        guard let open = progress.openGames[mode], open.level == level, open.day == day,
              open.state.over == 0 || (open.state.over == 1 && open.state.revived == 0) else { return nil }
        return open.state
    }

    /// COPY of the condition in RowhouseBoardModel.saveOpenGame(): a running board is kept once a piece is down or
    /// a helper made it different from the board as dealt (R01 B-043).
    private func keepsOpenGame(_ state: RowhouseState, dealt: RowhouseState?) -> Bool {
        return state.over == 0 && (state.pieces > 0 || (dealt != nil && state != dealt))
    }

    /// COPY of the HUD star meter in RowhouseBoardModel.read(_:) (R01 B-022).
    private func hudStars(placed: Int, par: [Int]) -> Int {
        guard par.count >= 2 else { return 3 }
        return placed <= par[0] ? 3 : (placed <= par[1] ? 2 : 1)
    }

    /// COPY of the gate in RowhousePlayScreen.finishFail(): is the interstitial pacer asked at all (R01 B-011)?
    private func asksPacerAtFail(revives: Int, isClassic: Bool) -> Bool {
        return revives == 0 || isClassic
    }

    // MARK: B-022 stars on the exact par drop

    /// The HUD and the win screen (RowhouseEngine.stars via session.reportWin) give the same stars for every drop
    /// count, in particular exactly on par[0] (3 stars) and exactly on par[1] (2 stars).
    func testHUDStarsMatchTheWinScreenOnEveryDropCount() throws {
        let all: [RowhouseLevel] = try levels()
        var checked: Int = 0
        for level in all where level.par.count == 2 {
            var state: RowhouseState = RowhouseEngine.newGame(level, attempt: 0)
            state.over = 2
            for placed in 0...(level.par[1] + 2) {
                state.pieces = placed
                XCTAssertEqual(hudStars(placed: placed, par: level.par), RowhouseEngine.stars(level, state),
                               "level \(level.id), \(placed) houses")
            }
            state.pieces = level.par[0]
            XCTAssertEqual(RowhouseEngine.stars(level, state), 3, "level \(level.id): exactly par[0] is 3 stars")
            XCTAssertEqual(hudStars(placed: level.par[0], par: level.par), 3)
            if level.par[1] > level.par[0] {
                state.pieces = level.par[1]
                XCTAssertEqual(RowhouseEngine.stars(level, state), 2, "level \(level.id): exactly par[1] is 2 stars")
                XCTAssertEqual(hudStars(placed: level.par[1], par: level.par), 2)
            }
            checked += 1
        }
        XCTAssertGreaterThan(checked, 0, "no level with two par values")
    }

    // MARK: B-042 Undo takes back Street Party coins

    /// RowhouseBoardModel.moved pays coinsPerParty per party and counts it; Undo (RowhouseBoardView.use "undo" ->
    /// RowhouseBoardModel.undoParties) spends the same coins and lowers the count. Party, Undo, party again: paid once.
    func testUndoTakesBackStreetPartyCoins() throws {
        let save = SaveStore(folder: makeFolder())
        let economy: Economy = makeEconomy(save)
        let before: Int = economy.coins
        let parties: Int = 2

        // moved(): the party move.
        economy.addCoins(RowhouseRules.coinsPerParty * parties, source: "street_party")
        var copy: RowhouseProgress = progress(save)
        copy.parties += parties
        save.setValue(copy, key: RowhouseProgress.key)
        XCTAssertEqual(economy.coins, before + RowhouseRules.coinsPerParty * parties)

        // undoParties(): same order, same calls.
        XCTAssertEqual(economy.takeBackCoins(RowhouseRules.coinsPerParty * parties, item: "undo_party"), RowhouseRules.coinsPerParty * parties)
        var undone: RowhouseProgress = progress(save)
        undone.parties = max(0, undone.parties - parties)
        save.setValue(undone, key: RowhouseProgress.key)
        XCTAssertEqual(economy.coins, before, "Undo gives the party coins back")
        XCTAssertEqual(progress(save).parties, 0)

        // The same party again: counted once.
        economy.addCoins(RowhouseRules.coinsPerParty * parties, source: "street_party")
        XCTAssertEqual(economy.coins, before + RowhouseRules.coinsPerParty * parties)
    }

    /// B-042 gap: the party coins were partly spent before Undo. Undo takes back what is left, down to zero.
    func testUndoTakesBackWhatIsLeftWhenPartyCoinsWereSpent() throws {
        let save = SaveStore(folder: makeFolder())
        let economy: Economy = makeEconomy(save)
        _ = economy.spendCoins(economy.coins, item: "empty_wallet")
        XCTAssertEqual(economy.coins, 0)
        let party: Int = RowhouseRules.coinsPerParty
        economy.addCoins(party, source: "street_party")
        XCTAssertTrue(economy.spendCoins(party - 1, item: "helper"))
        XCTAssertEqual(economy.takeBackCoins(party, item: "undo_party"), 1)
        XCTAssertEqual(economy.coins, 0, "never below zero")
        XCTAssertEqual(economy.takeBackCoins(party, item: "undo_party"), 0)
    }

    // MARK: B-043 helper before the first drop survives a resume

    /// New set before the first drop: the board differs from the one dealt (pieces is still 0), so it is kept,
    /// and after a relaunch the same tray comes back. An untouched board is not kept.
    func testNewSetBeforeTheFirstDropIsKeptThroughARelaunch() throws {
        let all: [RowhouseLevel] = try levels()
        let number: Int = 10
        let level: RowhouseLevel = all[number - 1]
        let dealt: RowhouseState = RowhouseEngine.newGame(level, attempt: 0)
        XCTAssertEqual(dealt, RowhouseEngine.newGame(level, attempt: 0), "the same attempt deals the same board")
        XCTAssertFalse(keepsOpenGame(dealt, dealt: dealt), "an untouched board leaves no open game")

        let afterVan: RowhouseState = RowhouseEngine.van(dealt).state
        XCTAssertEqual(afterVan.pieces, 0)
        XCTAssertEqual(afterVan.over, 0)
        XCTAssertNotEqual(afterVan, dealt, "New set deals again (the random number moves on)")
        XCTAssertTrue(keepsOpenGame(afterVan, dealt: dealt), "a New set before the first drop must be kept")

        let folder: URL = makeFolder()
        let first = SaveStore(folder: folder)
        var copy: RowhouseProgress = progress(first)
        copy.openGames[r03Journey] = RowhouseProgress.OpenGame(mode: r03Journey, level: number, day: 0, seed: 0, state: afterVan)
        first.setValue(copy, key: RowhouseProgress.key)
        XCTAssertTrue(first.flush())

        let relaunched = SaveStore(folder: folder)
        let back: RowhouseState = try XCTUnwrap(restorable(progress(relaunched), mode: r03Journey, level: number, day: 0))
        XCTAssertEqual(back, afterVan)
        XCTAssertEqual(back.tray, afterVan.tray, "same pieces after coming back")
    }

    /// Crane before the first drop: the lifted houses stay lifted (the board is kept).
    func testCraneBeforeTheFirstDropIsKept() throws {
        let all: [RowhouseLevel] = try levels()
        for level in all {
            let dealt: RowhouseState = RowhouseEngine.newGame(level, attempt: 0)
            guard let cell = (0..<64).first(where: {
                dealt.col[$0] != RowhouseEngine.empty && dealt.col[$0] != RowhouseEngine.park
            }) else { continue }
            let lifted: RowhouseState = RowhouseEngine.crane(dealt, cell: cell).state
            guard lifted.over == 0 else { continue }
            XCTAssertEqual(lifted.pieces, 0)
            XCTAssertEqual(lifted.col[cell], RowhouseEngine.empty, "the crane lifted the house")
            XCTAssertTrue(keepsOpenGame(lifted, dealt: dealt), "level \(level.id): a crane before the first drop must be kept")
            return
        }
        throw NoBoard(description: "no level starts with a house the crane can lift")
    }

    // MARK: B-040 hint ghost after New set

    /// RowhouseBoardScene.newSet clears the hint on the board, and a hint still being planned is dropped because its
    /// task only draws when the scene's state is still the one it planned for (showHint: `self.state == current`).
    /// That needs New set to change the state, always.
    func testNewSetAlwaysChangesTheBoardSoAPlannedHintIsDropped() throws {
        let all: [RowhouseLevel] = try levels()
        for number in [1, 4, 10, 60, 150, 300] {
            let state: RowhouseState = RowhouseEngine.newGame(all[number - 1], attempt: 0)
            let next: RowhouseState = RowhouseEngine.van(state).state
            XCTAssertNotEqual(next, state, "level \(number)")
            let again: RowhouseState = RowhouseEngine.van(next).state
            XCTAssertNotEqual(again, next, "level \(number), second New set")
        }
    }

    // MARK: B-059 Try once starts a new Classic game

    /// The board model's guard does not look at the seed, so a Classic game left open would come back in the
    /// "Try once" session (new random seed, level 0, day 0). RowhouseShell.trySkin drops it first
    /// (dropOpenGame(mode: endless)); the open games of the other modes stay.
    func testTryOnceDropsTheOpenClassicGameOnly() throws {
        let all: [RowhouseLevel] = try levels()
        let classic: RowhouseState = RowhouseEngine.newGame(RowhouseGenerator.classic(seed: 11), attempt: 0)
        let street: RowhouseState = RowhouseEngine.newGame(all[9], attempt: 0)
        var saved = RowhouseProgress()
        saved.openGames[r03Endless] = RowhouseProgress.OpenGame(mode: r03Endless, level: 0, day: 0, seed: 11, state: classic)
        saved.openGames[r03Journey] = RowhouseProgress.OpenGame(mode: r03Journey, level: 10, day: 0, seed: 0, state: street)

        // Without the drop the old game would be resumed by a session with any other seed.
        XCTAssertEqual(restorable(saved, mode: r03Endless, level: 0, day: 0), classic)

        // trySkin -> dropOpenGame(mode: endless).
        saved.clearOpenGame(mode: r03Endless)
        XCTAssertNil(restorable(saved, mode: r03Endless, level: 0, day: 0), "Try once must start an empty board")
        XCTAssertEqual(restorable(saved, mode: r03Journey, level: 10, day: 0), street, "the street game stays")
    }

    // MARK: B-011 interstitial at Classic game over after "Make room"

    /// MONETIZATION.md: after a lost game "none if the game was revived"; Classic "only when the game is over";
    /// 01-DEVELOPER-AGENT.md: skip levelEnded when a STREET level was revived. So a revived street level asks for no
    /// ad, a revived Classic run asks the pacer at game over, with the usual gaps (60 s after the revive's ad).
    func testClassicGameOverAfterMakeRoomFollowsTheUsualGaps() {
        XCTAssertTrue(asksPacerAtFail(revives: 0, isClassic: false))
        XCTAssertFalse(asksPacerAtFail(revives: 1, isClassic: false), "revived street level: no interstitial")
        XCTAssertTrue(asksPacerAtFail(revives: 1, isClassic: true), "revived Classic run: asked at game over")

        let rules = AdRules()
        let now: TimeInterval = 1_000_000
        let context = AdContext(progressLevel: 10, now: now, isPass: false, hasRemoveAds: false)

        var soon = AdHistory()
        soon.recordRewarded(at: now - 30)
        soon.recordPlay()
        XCTAssertEqual(AdPacer.interstitial(trigger: .endlessGameOver, context: context, history: soon, rules: rules),
                       .skip(.afterRewarded), "game over 30 s after the Make room ad")

        var later = AdHistory()
        later.recordRewarded(at: now - 61)
        later.recordPlay()
        XCTAssertEqual(AdPacer.interstitial(trigger: .endlessGameOver, context: context, history: later, rules: rules),
                       .show, "game over more than 60 s after the Make room ad")

        XCTAssertEqual(AdPacer.interstitial(trigger: .levelRevived, context: context, history: later, rules: rules),
                       .skip(.levelContinues), "never at the revive itself")
    }
}
