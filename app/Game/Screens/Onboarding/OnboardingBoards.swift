import Foundation

/// The three practice boards of the onboarding. A straight port of `UI.tutLevel(n)` in proto/src/ui.js:
/// same houses, same colours, same single piece in the middle tray slot, same target (`lv.at`).
/// Each board has exactly one winning drop, so the lesson cannot be missed and cannot be lost.
enum OnboardingBoards {
    static let stepCount = 3

    /// Top left cell of the winning drop (`lv.at` in ui.js).
    struct Target: Equatable {
        let row: Int
        let column: Int
    }

    static func target(step: Int) -> Target {
        switch step {
        case 1: return Target(row: 6, column: 3)
        case 2: return Target(row: 6, column: 4)
        default: return Target(row: 7, column: 3)
        }
    }

    /// Step 1: sq2 in purple. Step 2: 2v in blue. Step 3: 3h in blue (the one-colour street).
    static func piece(step: Int) -> RowhousePiece {
        switch step {
        case 1: return RowhousePiece(s: 9, c: 7, it: -1)
        case 2: return RowhousePiece(s: 2, c: 4, it: -1)
        default: return RowhousePiece(s: 3, c: 4, it: -1)
        }
    }

    static func level(step n: Int) -> RowhouseLevel {
        var level = RowhouseLevel()
        level.id = 0
        level.world = n
        level.mode = "tut"
        level.seed = UInt32(n)
        level.hard = 0
        level.pal = [1, 2, 4]
        level.goals = [RowhouseGoal(t: n == 3 ? "party" : "line", k: 0, need: n == 2 ? 2 : 1, got: 0)]

        if n == 1 {
            // [column, height, colour] standing on the bottom row. Gap: columns 3 and 4.
            let towers: [[Int]] = [[0, 2, 1], [1, 1, 2], [2, 3, 5], [5, 2, 3], [6, 3, 6], [7, 1, 4]]
            for tower in towers { put(&level, 7, tower[0], tower[1], tower[2]) }
        } else if n == 2 {
            // Bottom row misses column 4; column 4 misses rows 6 and 7. One 2v lights both.
            let towers: [[Int]] = [[0, 1, 4], [1, 2, 6], [2, 1, 1], [3, 1, 3], [5, 1, 2], [6, 2, 5], [7, 1, 7]]
            for tower in towers { put(&level, 7, tower[0], tower[1], tower[2]) }
            put(&level, 5, 4, 3, 2)
            put(&level, 2, 4, 3, 1)
        } else {
            // A blue street with a three-house gap in columns 3 to 5.
            let columns: [Int] = [0, 1, 2, 5, 6, 7]
            for (i, column) in columns.enumerated() { put(&level, 7, column, 1 + (i * 2) % 3, 4) }
            for row in 4...7 {
                level.col[row * 8 + 5] = 0
                level.link[row * 8 + 5] = 0
            }
        }
        level.tray = [piece(step: n)]
        return level
    }

    /// The start state: one piece, in the middle slot, as `lv.tray = [null, piece, null]`.
    static func state(step n: Int) -> RowhouseState {
        var state: RowhouseState = RowhouseEngine.newGame(level(step: n), attempt: 0)
        state.tray = [nil, piece(step: n), nil]
        return state
    }

    static func scene(step n: Int) -> RowhouseBoardScene {
        return RowhouseBoardScene(level: level(step: n), state: state(step: n))
    }

    /// `put_` in ui.js: a tower of `height` storeys whose ground floor is at `row`, joined storey to storey.
    private static func put(_ level: inout RowhouseLevel, _ row: Int, _ column: Int, _ height: Int, _ colour: Int) {
        for i in 0..<height {
            let index: Int = (row - i) * 8 + column
            level.col[index] = colour
            level.link[index] = (i < height - 1 ? RowhouseEngine.up : 0) | (i > 0 ? RowhouseEngine.down : 0)
        }
    }
}
