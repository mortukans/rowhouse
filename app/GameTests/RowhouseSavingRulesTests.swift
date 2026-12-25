import XCTest

/// GameMode raw values (PlaySession.swift is app code, not in this target).
private let journey: String = "journey"
private let daily: String = "daily"
private let endless: String = "endless"

/// R02 (FIXES.md step 6): the new saving rules, as far as this target reaches them.
///
/// - B-002 / B-010: a lost board ("No room left") is saved until the player gives it up, and comes back with its
///   one revive offer after a kill. RowhouseBoardModel.ended writes `RowhouseProgress.openGames[mode]` with
///   `over == 1, revived == 0`; RowhouseBoardModel.savedState() lets such a board back in; finishFail drops it and
///   books the Classic run.
/// - B-001: a win is booked at once. RowhousePlayScreen.finishWin calls the Economy and `save.flush()` before any
///   animation or ad.
///
/// What is real here: RowhouseProgress (its Codable open games), SaveStore (debounced write, flush, reading the file
/// back as a new launch does), Economy (booking) and the engine (real lost and won boards, the real revive).
/// What is NOT here: RowhouseBoardModel and RowhousePlayScreen need SpriteKit/SwiftUI and the app, so their steps are
/// replayed in the same order with the same calls. `restorable` is the real rule (RowhouseProgress). Timing (reportsEndAtOnce, pause during
/// the win animation, a kill 0.5 s after the drop) can only be checked on a device (RETEST.md).
@MainActor
final class RowhouseSavingRulesTests: XCTestCase {
    private struct NoBoard: Error, CustomStringConvertible {
        let description: String
    }

    private struct GameVectors: Decodable {
        struct Game: Decodable {
            let level: Int
            let attempt: Int
            let moves: [String]
        }

        let games: [Game]
    }

    // MARK: Helpers

    private func makeFolder() -> URL {
        return FileManager.default.temporaryDirectory.appendingPathComponent("saving-\(UUID().uuidString)")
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

    /// RowhouseBoardModel.savedState(): the open game of this mode comes back if it is the same
    /// level and day, and it is either still running or lost without a revive yet (the offer is still due).
    private func restorable(_ progress: RowhouseProgress, mode: String, level: Int, day: Int) -> RowhouseState? {
        return progress.restorable(mode: mode, level: level, day: day)
    }

    /// Any legal move, picked by a seeded counter, until the game ends.
    private func playCarelessly(_ start: RowhouseState, picks seed: UInt32, maxPieces: Int = 2_000) -> RowhouseState {
        var state: RowhouseState = start
        var picks: UInt32 = seed
        while state.over == 0 && state.pieces < maxPieces {
            var moves: [(slot: Int, row: Int, column: Int)] = []
            for slot in 0..<3 {
                for row in 0..<8 {
                    for column in 0..<8 where RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) {
                        moves.append((slot: slot, row: row, column: column))
                    }
                }
            }
            if moves.isEmpty { break }
            let move = moves[RowhouseEngine.randomInt(&picks, moves.count)]
            state = RowhouseEngine.place(state, slot: move.slot, row: move.row, column: move.column).state
        }
        return state
    }

    /// A Classic board at "No room left": over 1, no revive yet.
    private func lostClassic() throws -> (seed: UInt32, state: RowhouseState) {
        for seed in UInt32(1)...30 {
            let start: RowhouseState = RowhouseEngine.newGame(RowhouseGenerator.classic(seed: seed), attempt: 0)
            let end: RowhouseState = playCarelessly(start, picks: seed)
            if end.over == 1 && end.revived == 0 && end.pieces > 0 { return (seed, end) }
        }
        throw NoBoard(description: "no lost Classic board in 30 seeds")
    }

    /// A street level at "No room left".
    private func lostStreet() throws -> (level: Int, state: RowhouseState) {
        let all: [RowhouseLevel] = try levels()
        for number in [60, 140, 240, 300] {
            for attempt in 0..<20 {
                let start: RowhouseState = RowhouseEngine.newGame(all[number - 1], attempt: attempt)
                let end: RowhouseState = playCarelessly(start, picks: UInt32(number * 100 + attempt + 1))
                if end.over == 1 && end.revived == 0 && end.pieces > 0 { return (number, end) }
            }
        }
        throw NoBoard(description: "no lost street board found")
    }

    /// RowhouseBoardModel.ended for a loss: the board is kept under its mode (session.level is 0 in Classic).
    private func keepLostBoard(_ save: SaveStore, mode: String, level: Int, day: Int, seed: UInt32, state: RowhouseState) {
        var copy: RowhouseProgress = progress(save)
        copy.openGames[mode] = RowhouseProgress.OpenGame(mode: mode, level: level, day: day, seed: seed, state: state)
        save.setValue(copy, key: RowhouseProgress.key)
    }

    /// The board after "Make room" goes on (or is won by the lifted patch); the offer was used.
    private func assertReviveWorks(_ board: RowhouseState, file: StaticString = #filePath, line: UInt = #line) {
        let revived: RowhouseState = RowhouseEngine.revive(board).state
        XCTAssertEqual(revived.revived, 1, file: file, line: line)
        XCTAssertNotEqual(revived.over, 1, "the board must go on after Make room", file: file, line: line)
        if revived.over == 0 {
            let canMove: Bool = (0..<3).contains { slot in
                (0..<64).contains { RowhouseEngine.canPlace(revived, slot: slot, row: $0 / 8, column: $0 % 8) }
            }
            XCTAssertTrue(canMove, "after Make room at least one piece fits", file: file, line: line)
        }
    }

    // MARK: B-002 Classic

    /// Lose, the app is killed at "No room left" (after the ~2 s lights-out, so after the 0.5 s save write),
    /// start again: the same board and the same offer; nothing is booked yet.
    func testLostClassicBoardComesBackWithItsOfferAfterAKill() async throws {
        let folder: URL = makeFolder()
        let lost = try lostClassic()
        XCTAssertEqual(lost.state.over, 1)
        XCTAssertEqual(lost.state.revived, 0)

        let first = SaveStore(folder: folder)
        keepLostBoard(first, mode: endless, level: 0, day: 0, seed: lost.seed, state: lost.state)
        // No flush on purpose: ended() leaves the write to SaveStore's 0.5 s timer. The offer comes ~2 s later.
        try await Task.sleep(nanoseconds: 900_000_000)

        let relaunched = SaveStore(folder: folder)
        let board: RowhouseState = try XCTUnwrap(
            restorable(progress(relaunched), mode: endless, level: 0, day: 0), "the lost Classic board must come back")
        XCTAssertEqual(board, lost.state, "same board, same tray, same score")
        XCTAssertEqual(progress(relaunched).openGames[endless]?.seed, lost.seed)
        // The offer: once per game, and this board was not revived yet.
        XCTAssertEqual(board.over, 1)
        XCTAssertEqual(board.revived, 0)
        assertReviveWorks(board)
        // Nothing was booked while the offer is open.
        XCTAssertEqual(relaunched.data.endlessRunsFinished, 0)
        XCTAssertNil(relaunched.data.bestScores[endless])
    }

    /// "End game" on the restored offer (RowhousePlayScreen.finishFail): best score, run count and coins once,
    /// the board is dropped, so a second launch cannot book it again.
    func testEndingTheRestoredClassicGameBooksItOnce() throws {
        let folder: URL = makeFolder()
        let lost = try lostClassic()
        let first = SaveStore(folder: folder)
        keepLostBoard(first, mode: endless, level: 0, day: 0, seed: lost.seed, state: lost.state)
        XCTAssertTrue(first.flush())

        let second = SaveStore(folder: folder)
        let economy: Economy = makeEconomy(second)
        let coinsBefore: Int = economy.coins
        let board: RowhouseState = try XCTUnwrap(restorable(progress(second), mode: endless, level: 0, day: 0))
        // finishFail, same order: give the board up, book the run, pay, write.
        var given: RowhouseProgress = progress(second)
        given.clearOpenGame(mode: endless)
        second.setValue(given, key: RowhouseProgress.key)
        let isBest: Bool = economy.recordEndlessRun(mode: endless, score: board.score)
        let coins: Int = RowhouseRules.classicCoins(score: board.score)
        economy.addCoins(coins, source: "classic")
        XCTAssertTrue(second.flush())
        XCTAssertEqual(isBest, board.score > 0)

        let third = SaveStore(folder: folder)
        XCTAssertEqual(third.data.endlessRunsFinished, 1)
        if board.score > 0 {
            XCTAssertEqual(third.data.bestScores[endless], board.score)
        }
        XCTAssertEqual(third.data.coins, coinsBefore + coins)
        XCTAssertNil(progress(third).openGames[endless], "a given-up board never comes back")
        XCTAssertNil(restorable(progress(third), mode: endless, level: 0, day: 0))
    }

    // MARK: B-010 street level and Daily

    /// Leave at the offer of a street level (saveForBackground flushes), come back: the board and its one
    /// "Make room" are there, the open games of the other modes are untouched, another level does not take it.
    func testLostStreetBoardKeepsItsOfferAndLeavesOtherModesAlone() throws {
        let folder: URL = makeFolder()
        let lost = try lostStreet()
        let all: [RowhouseLevel] = try levels()
        let first = SaveStore(folder: folder)
        // A Daily left in the middle earlier.
        var running: RowhouseState = RowhouseEngine.newGame(all[9], attempt: 0)
        let move = try XCTUnwrap(RowhousePlanner.safePlan(running)?.first)
        running = RowhouseEngine.place(running, slot: move.slot, row: move.row, column: move.column).state
        var withDaily: RowhouseProgress = progress(first)
        withDaily.openGames[daily] = RowhouseProgress.OpenGame(mode: daily, level: 0, day: 900, seed: 7, state: running)
        first.setValue(withDaily, key: RowhouseProgress.key)
        keepLostBoard(first, mode: journey, level: lost.level, day: 0, seed: 0, state: lost.state)
        XCTAssertTrue(first.flush())

        let second = SaveStore(folder: folder)
        let saved: RowhouseProgress = progress(second)
        let board: RowhouseState = try XCTUnwrap(restorable(saved, mode: journey, level: lost.level, day: 0))
        XCTAssertEqual(board, lost.state)
        XCTAssertNil(restorable(saved, mode: journey, level: lost.level + 1, day: 0), "only its own level")
        XCTAssertEqual(saved.openGames[daily]?.state, running, "the Daily left earlier is still there")
        assertReviveWorks(board)
    }

    /// After the revive was used and the board is lost again there is no second offer: the board does not come back.
    func testARevivedAndLostAgainBoardDoesNotComeBack() throws {
        let lost = try lostStreet()
        var again: RowhouseState = lost.state
        again.revived = 1
        var saved = RowhouseProgress()
        saved.openGames[journey] = RowhouseProgress.OpenGame(mode: journey, level: lost.level, day: 0, seed: 0, state: again)
        XCTAssertNil(restorable(saved, mode: journey, level: lost.level, day: 0))
        // A won board is never restored either.
        var won: RowhouseState = lost.state
        won.over = 2
        saved.openGames[journey]?.state = won
        XCTAssertNil(restorable(saved, mode: journey, level: lost.level, day: 0))
    }

    /// Classic books its score only after the lights-out. Lost for good after a revive, killed in that moment: the board
    /// comes back (without a second offer, the session knows about the revive) so the run is still booked.
    func testARevivedClassicLostAgainComesBackToBeBooked() throws {
        let lost = try lostClassic()
        var again: RowhouseState = lost.state
        again.revived = 1
        XCTAssertTrue(RowhouseProgress.keepsLostBoard(mode: endless, revived: 1))
        XCTAssertFalse(RowhouseProgress.keepsLostBoard(mode: journey, revived: 1))
        let folder: URL = makeFolder()
        let first = SaveStore(folder: folder)
        keepLostBoard(first, mode: endless, level: 0, day: 0, seed: lost.seed, state: again)
        XCTAssertTrue(first.flush())
        XCTAssertEqual(restorable(progress(SaveStore(folder: folder)), mode: endless, level: 0, day: 0), again)
    }

    /// A lost Daily comes back on its own day only; the next day has a new board (B-063 keeps that rule).
    func testLostDailyBoardComesBackOnItsDayOnly() throws {
        let folder: URL = makeFolder()
        let lost = try lostStreet()
        let today: Int = 1_234
        let first = SaveStore(folder: folder)
        keepLostBoard(first, mode: daily, level: 0, day: today, seed: 0, state: lost.state)
        XCTAssertTrue(first.flush())

        let saved: RowhouseProgress = progress(SaveStore(folder: folder))
        XCTAssertEqual(restorable(saved, mode: daily, level: 0, day: today), lost.state)
        XCTAssertNil(restorable(saved, mode: daily, level: 0, day: today + 1))
    }

    /// The lost board survives the progress coding with every field the offer and the result need.
    func testLostBoardKeepsScoreAndCountsThroughTheSaveFile() throws {
        let lost = try lostClassic()
        var saved = RowhouseProgress()
        saved.openGames[endless] = RowhouseProgress.OpenGame(mode: endless, level: 0, day: 0, seed: lost.seed, state: lost.state)
        let copy: RowhouseProgress = try JSONDecoder().decode(RowhouseProgress.self, from: JSONEncoder().encode(saved))
        let state: RowhouseState = try XCTUnwrap(copy.openGames[endless]?.state)
        XCTAssertEqual(state.over, 1)
        XCTAssertEqual(state.revived, 0)
        XCTAssertEqual(state.score, lost.state.score)
        XCTAssertEqual(state.pieces, lost.state.pieces)
        XCTAssertEqual(state.lines, lost.state.lines)
        XCTAssertEqual(state.parties, lost.state.parties)
    }

    // MARK: B-001 win

    /// finishWin books before it waits: right after recordJourneyWin + flush a new launch has the stars and coins.
    /// Without the flush the 0.5 s timer would not have written yet, which is why finishWin flushes.
    func testStreetWinIsOnDiskAtOnce() throws {
        let folder: URL = makeFolder()
        let all: [RowhouseLevel] = try levels()
        let vectors = try JSONDecoder().decode(GameVectors.self, from: RowhouseTestData.data("test-vectors"))
        let game = try XCTUnwrap(vectors.games.first { $0.level == 1 })
        let level: RowhouseLevel = all[0]
        var state: RowhouseState = RowhouseEngine.newGame(level, attempt: game.attempt)
        for text in game.moves {
            let digits: [Int] = text.compactMap { $0.wholeNumberValue }
            state = RowhouseEngine.place(state, slot: digits[0], row: digits[1], column: digits[2]).state
        }
        XCTAssertEqual(state.over, 2)
        let stars: Int = RowhouseEngine.stars(level, state)
        XCTAssertGreaterThan(stars, 0)

        let save = SaveStore(folder: folder)
        let economy: Economy = makeEconomy(save)
        XCTAssertTrue(save.flush())
        let coinsBefore: Int = economy.coins
        let earned: Int = economy.recordJourneyWin(level: 1, stars: stars)
        XCTAssertGreaterThan(earned, 0)
        XCTAssertNil(SaveStore(folder: folder).data.stars[1], "not on disk before the flush")
        XCTAssertTrue(save.flush())

        let killed = SaveStore(folder: folder)
        XCTAssertEqual(killed.data.stars[1], stars)
        XCTAssertEqual(killed.data.highestLevelFinished, 1)
        XCTAssertEqual(killed.data.coins, coinsBefore + earned)
    }

    /// A Daily won after midnight counts for the board's own day, and is on disk at once.
    func testDailyWinIsBookedForItsBoardDayAtOnce() throws {
        let folder: URL = makeFolder()
        let save = SaveStore(folder: folder)
        let economy: Economy = makeEconomy(save)
        let boardDay: Date = Date().addingTimeInterval(-86_400)
        let coinsBefore: Int = economy.coins
        XCTAssertFalse(economy.isDailyDone(now: boardDay))
        economy.recordDailyWin(now: boardDay)
        economy.addCoins(RowhouseRules.dailyCoins, source: "daily_block")
        XCTAssertTrue(save.flush())

        let killed = SaveStore(folder: folder)
        XCTAssertTrue(killed.data.dailyDoneKeys.contains(DayClock.key(for: boardDay)))
        XCTAssertEqual(killed.data.coins, coinsBefore + RowhouseRules.dailyCoins)
        XCTAssertTrue(makeEconomy(killed).isDailyDone(now: boardDay))
    }

    /// A replay of a won level never lowers its stars and pays only new stars.
    func testReplayWinKeepsTheBestStars() throws {
        let save = SaveStore(folder: makeFolder())
        let economy: Economy = makeEconomy(save)
        economy.recordJourneyWin(level: 5, stars: 3)
        let paid: Int = economy.recordJourneyWin(level: 5, stars: 1)
        XCTAssertEqual(paid, 0)
        XCTAssertEqual(save.data.stars[5], 3)
    }
}
