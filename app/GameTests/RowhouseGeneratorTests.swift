import XCTest

/// The Daily Block must be the same board on every phone and in the prototype.
final class RowhouseGeneratorTests: XCTestCase {
    private struct Vectors: Decodable {
        struct Board: Decodable, Equatable {
            let seed: UInt32
            let hard: Int
            let pal: [Int]
            let boost: Int
            let goals: [RowhouseGoal]
            let col: [Int]
            let link: [Int]
            let snow: [Int]
            let item: [Int]
            let mail: [Int]
            let par: [Int]
        }

        struct Daily: Decodable {
            let day: Int
            let salt: Int
            let level: Board
        }

        struct Fair: Decodable {
            let day: Int
            let seed: UInt32
        }

        struct Classic: Decodable {
            let seed: UInt32
            let pal: [Int]
            let state: RowhouseState
        }

        struct Plan: Decodable {
            let state: RowhouseState
            let moves: [RowhousePlanner.Move]
        }

        struct Day: Decodable {
            let date: String
            let day: Int
        }

        let boards: [Daily]
        let fair: [Fair]
        let classic: [Classic]
        let plans: [Plan]
        let days: [Day]
    }

    private func vectors() throws -> Vectors {
        return try JSONDecoder().decode(Vectors.self, from: RowhouseTestData.data("daily-vectors"))
    }

    func testDailyBoards() throws {
        for test in try vectors().boards {
            let level = RowhouseGenerator.daily(day: test.day, salt: test.salt)
            let board = Vectors.Board(
                seed: level.seed, hard: level.hard, pal: level.pal, boost: level.boost, goals: level.goals,
                col: level.col, link: level.link, snow: level.snow, item: level.item, mail: level.mail, par: level.par
            )
            XCTAssertEqual(board, test.level, "day \(test.day), salt \(test.salt)")
        }
    }

    func testClassicStarts() throws {
        for test in try vectors().classic {
            let level = RowhouseGenerator.classic(seed: test.seed)
            XCTAssertEqual(level.pal, test.pal)
            XCTAssertEqual(RowhouseEngine.newGame(level, attempt: 0), test.state, "seed \(test.seed)")
        }
    }

    func testPlans() throws {
        for (index, test) in try vectors().plans.enumerated() {
            XCTAssertEqual(RowhousePlanner.safePlan(test.state), test.moves, "plan \(index)")
        }
    }

    func testFairDailyPicksTheSameBoard() throws {
        for test in try vectors().fair {
            XCTAssertEqual(RowhousePlanner.fairDaily(day: test.day).seed, test.seed, "day \(test.day)")
        }
    }

    func testDayNumber() throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        for zone in ["Europe/Riga", "America/Los_Angeles", "Asia/Tokyo"] {
            let timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            formatter.timeZone = timeZone
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            for test in try vectors().days {
                for hour in ["00:05", "23:55"] {
                    let date = try XCTUnwrap(formatter.date(from: "\(test.date) \(hour)"))
                    XCTAssertEqual(RowhouseGenerator.dayNumber(for: date, calendar: calendar), test.day, "\(zone) \(test.date) \(hour)")
                }
            }
        }
    }
}
