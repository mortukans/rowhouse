import XCTest

/// Compares the Swift rules with the JavaScript rules, field by field. Red here means the Swift code is wrong, never the file.
/// The test target compiles Game/Rules directly, so no `@testable import` is needed.
final class RowhouseEngineTests: XCTestCase {
    private struct Vectors: Decodable {
        struct Shape: Decodable {
            let id: Int
            let name: String
            let weight: Int
            let cells: [[Int]]
        }

        struct Numbers: Decodable {
            let seed: UInt32
            let values: [Double]
        }

        struct Start: Decodable {
            let level: Int
            let attempt: Int
            let state: RowhouseState
        }

        struct Move: Decodable {
            let op: String
            let slot: Int?
            let row: Int?
            let col: Int?
            let cell: Int?
        }

        struct Expected: Decodable {
            let state: RowhouseState
            let events: RowhouseEvents?
        }

        struct Case: Decodable {
            let name: String
            let state: RowhouseState
            let move: Move
            let expected: Expected
        }

        struct Final: Decodable {
            let over: Int
            let score: Int
            let pieces: Int
            let lines: Int
            let parties: Int
            let rng: UInt32
        }

        struct Game: Decodable {
            let level: Int
            let attempt: Int
            let moves: [String]
            let final: Final
        }

        let shapes: [Shape]
        let rng: Numbers
        let starts: [Start]
        let cases: [Case]
        let games: [Game]
    }

    private static func data(_ name: String) throws -> Data {
        return try RowhouseTestData.data(name)
    }

    private func vectors() throws -> Vectors {
        return try JSONDecoder().decode(Vectors.self, from: RowhouseEngineTests.data("test-vectors"))
    }

    private func levels() throws -> [RowhouseLevel] {
        return try LevelStore<RowhouseLevel>(data: RowhouseEngineTests.data("levels")).levels
    }

    func testShapes() throws {
        let expected = try vectors().shapes
        XCTAssertEqual(expected.count, RowhouseEngine.shapes.count)
        for (a, b) in zip(expected, RowhouseEngine.shapes) {
            XCTAssertEqual(a.id, b.id)
            XCTAssertEqual(a.name, b.name)
            XCTAssertEqual(a.weight, b.weight)
            XCTAssertEqual(a.cells, b.cells.map { [$0.row, $0.column] })
        }
    }

    func testRandomNumbers() throws {
        let expected = try vectors().rng
        var rng = expected.seed
        for value in expected.values {
            XCTAssertEqual(RowhouseEngine.random(&rng), value, accuracy: 0)
        }
    }

    func testFirstDeals() throws {
        let levels = try self.levels()
        for start in try vectors().starts {
            let state = RowhouseEngine.newGame(levels[start.level - 1], attempt: start.attempt)
            XCTAssertEqual(state, start.state, "level \(start.level), attempt \(start.attempt)")
        }
    }

    func testSingleMoves() throws {
        for test in try vectors().cases {
            var state = test.state
            var events: RowhouseEvents?
            switch test.move.op {
            case "place":
                let slot = try XCTUnwrap(test.move.slot)
                let row = try XCTUnwrap(test.move.row)
                let column = try XCTUnwrap(test.move.col)
                let result = RowhouseEngine.place(test.state, slot: slot, row: row, column: column)
                state = result.state
                events = result.events
            case "crane":
                let cell = try XCTUnwrap(test.move.cell)
                let result = RowhouseEngine.crane(test.state, cell: cell)
                state = result.state
                events = result.events
            case "van":
                let result = RowhouseEngine.van(test.state)
                state = result.state
                events = result.events
            case "revive":
                let result = RowhouseEngine.revive(test.state)
                state = result.state
                events = result.events
            default:
                XCTFail("Unknown move \(test.move.op)")
                continue
            }
            XCTAssertEqual(state, test.expected.state, test.name)
            XCTAssertEqual(events, test.expected.events, test.name)
        }
    }

    func testWholeGames() throws {
        let levels = try self.levels()
        for game in try vectors().games {
            var state = RowhouseEngine.newGame(levels[game.level - 1], attempt: game.attempt)
            for text in game.moves {
                let digits = text.compactMap { $0.wholeNumberValue }
                let result = RowhouseEngine.place(state, slot: digits[0], row: digits[1], column: digits[2])
                XCTAssertNotNil(result.events, "level \(game.level): \(text) is not legal")
                state = result.state
            }
            XCTAssertEqual(state.over, game.final.over, "level \(game.level)")
            XCTAssertEqual(state.score, game.final.score, "level \(game.level)")
            XCTAssertEqual(state.pieces, game.final.pieces, "level \(game.level)")
            XCTAssertEqual(state.lines, game.final.lines, "level \(game.level)")
            XCTAssertEqual(state.parties, game.final.parties, "level \(game.level)")
            XCTAssertEqual(state.rng, game.final.rng, "level \(game.level)")
        }
    }

    func testAllLevelsLoad() throws {
        let levels = try self.levels()
        XCTAssertEqual(levels.count, 300)
        for (index, level) in levels.enumerated() {
            XCTAssertEqual(level.id, index + 1)
            XCTAssertEqual(level.world, index / 50 + 1)
            XCTAssertFalse(level.goals.isEmpty)
            XCTAssertEqual(level.par.count, 2)
        }
    }

    func testAnUnfinishedGameSurvivesTheSaveFile() throws {
        let level = try levels()[57]
        var state = RowhouseEngine.newGame(level, attempt: 0)
        let move = try XCTUnwrap(RowhousePlanner.safePlan(state)?.first)
        state = RowhouseEngine.place(state, slot: move.slot, row: move.row, column: move.column).state
        let copy = try JSONDecoder().decode(RowhouseState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(state, copy)
    }

    /// The promise of the store page: a set can always be placed in some order.
    func testEverySetCanBePlaced() {
        for seed in UInt32(1)...12 {
            var state = RowhouseEngine.newGame(RowhouseGenerator.classic(seed: seed), attempt: 0)
            var picks = seed
            while state.over == 0 && state.pieces < 240 {
                let tray = state.tray.compactMap { $0?.s }
                if tray.count == 3 {
                    XCTAssertTrue(RowhouseEngine.canPlaceAll(RowhouseEngine.light(state), tray), "seed \(seed), set \(state.sets)")
                }
                // A careless player: any legal move.
                var moves: [(slot: Int, row: Int, column: Int)] = []
                for slot in 0..<3 {
                    for row in 0..<8 {
                        for column in 0..<8 where RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) {
                            moves.append((slot: slot, row: row, column: column))
                        }
                    }
                }
                let move = moves[RowhouseEngine.randomInt(&picks, moves.count)]
                state = RowhouseEngine.place(state, slot: move.slot, row: move.row, column: move.column).state
            }
        }
    }
}
