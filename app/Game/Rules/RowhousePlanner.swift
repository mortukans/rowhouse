import Foundation

/// Finds good moves for the whole tray. Used by the Hint helper and to check the Daily Block. A port of `planner` in `proto/src/solver.js`.
/// A plan takes a few milliseconds. `fairDaily` plays whole games: call it from a background task and keep the result for the day.
enum RowhousePlanner {
    struct Move: Codable, Equatable {
        var slot: Int
        var row: Int
        var column: Int
    }

    private typealias Engine = RowhouseEngine

    private struct Wishes {
        var cell = [Double](repeating: 0, count: 64)
        var line = 0.0
        var colour = 0
        var wantsParty = false
    }

    private struct Node {
        var board: RowhouseEngine.LightBoard
        var moves: [Move]
        var value: Double
        var left: [Int]
        var total = 0.0
    }

    private struct Key: Hashable {
        let occupied: [Int]
        let left: [Int]
    }

    /// How healthy a board is: few edges, room for big pieces.
    static func shapeScore(_ board: RowhouseEngine.LightBoard) -> Double {
        let o = board.occupied
        var score = 0.0
        var filled = 0
        for r in 0..<8 {
            let x = o[r]
            let above = r > 0 ? o[r - 1] : 255
            let below = r < 7 ? o[r + 1] : 255
            filled += x.nonzeroBitCount
            score -= Double(((x ^ ((x << 1) | 1)) & 255).nonzeroBitCount)
            score -= Double(((x ^ above) & 255).nonzeroBitCount)
            let sides = ((x << 1) | 1) & ((x >> 1) | 128)
            let holes = ~x & 255 & above & below & sides
            score -= Double(holes.nonzeroBitCount * 4)
        }
        score -= Double(filled) * 0.55
        if !Engine.anyFit(o, Engine.shapes[10]) { score -= 14 }
        if !Engine.anyFit(o, Engine.shapes[7]) { score -= 7 }
        if !Engine.anyFit(o, Engine.shapes[8]) { score -= 7 }
        if !Engine.anyFit(o, Engine.shapes[9]) { score -= 20 }
        return score
    }

    private static func wishes(_ state: RowhouseState) -> Wishes {
        var open: [String: RowhouseGoal] = [:]
        for goal in state.goals where goal.got < goal.need { open[goal.t] = goal }
        var result = Wishes()
        result.line = open["line"] != nil ? 7 : 0
        result.wantsParty = open["party"] != nil
        result.colour = open["colour"]?.k ?? 0
        for i in 0..<64 {
            if open["cat"] != nil && state.item[i] == Engine.cat { result.cell[i] += 9 }
            if open["lantern"] != nil && state.item[i] == Engine.lantern { result.cell[i] += 7 }
            if open["mail"] != nil && state.mail[i] != 0 { result.cell[i] += 7 }
            if open["snow"] != nil && state.snow[i] != 0 { result.cell[i] += 6 }
            if result.colour != 0 && state.col[i] == result.colour { result.cell[i] += 2.2 }
        }
        return result
    }

    private static func gain(
        _ wish: Wishes, _ shape: RowhouseEngine.Shape, _ row: Int, _ column: Int,
        _ lines: RowhouseEngine.Lines, _ piece: RowhousePiece, _ colours: [Int]
    ) -> Double {
        if lines.count == 0 {
            guard wish.wantsParty && piece.c < 8 else { return 0 }
            // Likes the same colour side by side in a row.
            var hope = 0.0
            for cell in shape.cells {
                for q in 0..<8 {
                    let other = colours[(row + cell.row) * 8 + q]
                    if other != 0 && other < 8 { hope += other == piece.c ? 0.5 : -0.35 }
                }
            }
            return hope
        }
        var value = Double(lines.count) * (6 + wish.line)
        var seen = [Bool](repeating: false, count: 64)
        for line in lines.rows + lines.columns.map({ $0 + 8 }) {
            for i in Engine.lineCells(line) where !seen[i] {
                seen[i] = true
                value += wish.cell[i]
            }
        }
        if wish.colour != 0 && piece.c == wish.colour { value += 2 }
        return value
    }

    static func plan(_ state: RowhouseState, width: Int) -> [Move]? {
        let wish = wishes(state)
        let slots = [0, 1, 2].filter { $0 < state.tray.count && state.tray[$0] != nil }
        var beam = [Node(board: Engine.light(state), moves: [], value: 0, left: slots)]
        var best: Node?
        for depth in slots.indices {
            var next: [Node] = []
            for node in beam {
                for (q, slot) in node.left.enumerated() {
                    guard let piece = state.tray[slot] else { continue }
                    let isRepeat = node.left[..<q].contains { state.tray[$0]?.s == piece.s && state.tray[$0]?.c == piece.c }
                    if isRepeat { continue }
                    let shape = Engine.shapes[piece.s]
                    for row in 0...(8 - shape.height) {
                        for column in 0...(8 - shape.width) where Engine.fits(node.board.occupied, shape, row, column) {
                            let drop = Engine.dropLight(node.board, shape, row, column)
                            let factor = 1 - 0.02 * Double(depth)
                            let value = node.value + gain(wish, shape, row, column, drop.lines, piece, state.col) * factor
                            next.append(Node(
                                board: drop.board,
                                moves: node.moves + [Move(slot: slot, row: row, column: column)],
                                value: value,
                                left: node.left.filter { $0 != slot },
                                total: value + shapeScore(drop.board)
                            ))
                        }
                    }
                }
            }
            if next.isEmpty { break }
            // JavaScript's sort keeps equal items in order. Swift does not promise that, so the index decides.
            let order = next.indices.sorted { a, b in
                next[a].total != next[b].total ? next[a].total > next[b].total : a < b
            }
            var seen: Set<Key> = []
            beam = []
            for index in order {
                if beam.count >= width { break }
                let node = next[index]
                if seen.insert(Key(occupied: node.board.occupied, left: node.left)).inserted { beam.append(node) }
            }
            best = beam.first
        }
        return best?.moves
    }

    /// Widens the search until the whole tray is placed. A dealt set can always be placed.
    static func safePlan(_ state: RowhouseState) -> [Move]? {
        let need = state.tray.filter { $0 != nil }.count
        var width = 14
        var plan: [Move]?
        while width <= 4000 {
            plan = self.plan(state, width: width)
            if let plan = plan, plan.count == need { return plan }
            width *= 6
        }
        return plan
    }

    static func canFinish(_ level: RowhouseLevel, attempt: Int = 0, maxPieces: Int = 200) -> Bool {
        var state = Engine.newGame(level, attempt: attempt)
        var count = 0
        while state.over == 0 && count < maxPieces {
            guard let moves = safePlan(state), !moves.isEmpty else { break }
            for move in moves where state.over == 0 {
                let result = Engine.place(state, slot: move.slot, row: move.row, column: move.column)
                guard result.events != nil else { return false }
                state = result.state
                count += 1
            }
        }
        return state.over == 2
    }

    static func fairDaily(day: Int) -> RowhouseLevel {
        for salt in 0..<8 {
            let level = RowhouseGenerator.daily(day: day, salt: salt)
            if canFinish(level) { return level }
        }
        return RowhouseGenerator.daily(day: day)
    }
}
