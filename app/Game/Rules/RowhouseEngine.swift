import Foundation

/// The rules of Rowhouse. A line by line port of `proto/src/engine.js`: pure functions, no clock, no system random numbers.
/// A state goes in, a new state comes out. Cell index i = row * 8 + column, row 0 is the top.
/// If this file and engine.js ever disagree, engine.js is right. Tests/test-vectors.json decides.
enum RowhouseEngine {
    static let side = 8
    static let cells = 64

    /// Values of `col`: 0 empty, 1 to 7 house colour, 8 lamp post, 9 park tree (never clears).
    static let empty = 0
    static let lamp = 8
    static let park = 9

    /// Bits of `link`: this storey is joined to the storey above or below.
    static let up = 1
    static let down = 2

    /// Values of `item`.
    static let cat = 1
    static let lantern = 2

    // MARK: Shapes

    struct Cell: Equatable {
        let row: Int
        let column: Int
    }

    struct Shape: Equatable {
        let id: Int
        let name: String
        let weight: Int
        let cells: [Cell]
        /// One byte per row, bit 0 is the left column.
        let masks: [Int]
        let width: Int
        let height: Int
        var count: Int { return cells.count }
    }

    /// The order matters: the dealer picks by index.
    private static let raw: [(String, Int, String)] = [
        ("1", 6, "X"),
        ("2h", 7, "XX"), ("2v", 7, "X/X"),
        ("3h", 8, "XXX"), ("3v", 8, "X/X/X"),
        ("4h", 7, "XXXX"), ("4v", 7, "X/X/X/X"),
        ("5h", 4, "XXXXX"), ("5v", 4, "X/X/X/X/X"),
        ("sq2", 9, "XX/XX"), ("sq3", 5, "XXX/XXX/XXX"), ("b23", 6, "XXX/XXX"), ("b32", 6, "XX/XX/XX"),
        ("c1", 4, "XX/X."), ("c2", 4, "XX/.X"), ("c3", 4, "X./XX"), ("c4", 4, ".X/XX"),
        ("l1", 3, "X./X./XX"), ("l2", 3, ".X/.X/XX"), ("l3", 3, "XX/X./X."), ("l4", 3, "XX/.X/.X"),
        ("l5", 3, "X../XXX"), ("l6", 3, "..X/XXX"), ("l7", 3, "XXX/X.."), ("l8", 3, "XXX/..X"),
        ("t1", 3, "XXX/.X."), ("t2", 3, ".X./XXX"), ("t3", 3, "X./XX/X."), ("t4", 3, ".X/XX/.X"),
        ("z1", 2, "XX./.XX"), ("z2", 2, ".XX/XX."), ("z3", 2, "X./XX/.X"), ("z4", 2, ".X/XX/X."),
        ("L1", 2, "X../X../XXX"), ("L2", 2, "..X/..X/XXX"), ("L3", 2, "XXX/X../X.."), ("L4", 2, "XXX/..X/..X")
    ]

    static let shapes: [Shape] = raw.enumerated().map { id, entry in
        let rows = entry.2.split(separator: "/").map { Array($0) }
        var cells: [Cell] = []
        var masks: [Int] = []
        for (row, letters) in rows.enumerated() {
            var mask = 0
            for (column, letter) in letters.enumerated() where letter == "X" {
                cells.append(Cell(row: row, column: column))
                mask |= 1 << column
            }
            masks.append(mask)
        }
        return Shape(
            id: id, name: entry.0, weight: entry.1, cells: cells, masks: masks,
            width: rows[0].count, height: rows.count
        )
    }

    /// Shape ids used when the dealer is being kind. Repeats are on purpose: they are weights.
    static let easy = [0, 0, 1, 1, 2, 2, 3, 4, 13, 14, 15, 16, 9]
    private static let all = shapes.map { $0.id }

    // MARK: Random numbers (mulberry32)

    static func random(_ rng: inout UInt32) -> Double {
        rng = rng &+ 0x6D2B_79F5
        let start: UInt32 = rng
        var t: UInt32 = (start ^ (start >> 15)) &* (start | 1)
        let mixed: UInt32 = (t ^ (t >> 7)) &* (t | 61)
        t = t ^ (t &+ mixed)
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }

    static func randomInt(_ rng: inout UInt32, _ count: Int) -> Int {
        return Int(random(&rng) * Double(count))
    }

    /// JavaScript's Math.round: halves go up, also below zero.
    static func jsRound(_ value: Double) -> Int {
        return Int((value + 0.5).rounded(.down))
    }

    // MARK: Light board: 8 row bytes each. Used for every search.

    struct LightBoard: Equatable {
        var occupied: [Int]
        var park: [Int]
        var snow: [Int]
    }

    struct Lines: Equatable {
        var rows: [Int]
        var columns: [Int]
        var count: Int { return rows.count + columns.count }
    }

    static func light(_ state: RowhouseState) -> LightBoard {
        var board = LightBoard(
            occupied: [Int](repeating: 0, count: side),
            park: [Int](repeating: 0, count: side),
            snow: [Int](repeating: 0, count: side)
        )
        for i in 0..<cells {
            let row = i >> 3
            let bit = 1 << (i & 7)
            if state.col[i] != empty { board.occupied[row] |= bit }
            if state.col[i] == park { board.park[row] |= bit }
            if state.snow[i] != 0 { board.snow[row] |= bit }
        }
        return board
    }

    static func fits(_ occupied: [Int], _ shape: Shape, _ row: Int, _ column: Int) -> Bool {
        if row < 0 || column < 0 || row + shape.height > side || column + shape.width > side { return false }
        for k in 0..<shape.height where occupied[row + k] & (shape.masks[k] << column) != 0 {
            return false
        }
        return true
    }

    /// A line of nothing but park trees can never be full.
    static func fullLines(_ occupied: [Int], _ park: [Int]) -> Lines {
        var lines = Lines(rows: [], columns: [])
        var filled = 255
        var trees = 255
        for row in 0..<side {
            filled &= occupied[row]
            trees &= park[row]
            if occupied[row] == 255 && park[row] != 255 { lines.rows.append(row) }
        }
        for column in 0..<side where (filled >> column) & 1 == 1 && (trees >> column) & 1 == 0 {
            lines.columns.append(column)
        }
        return lines
    }

    static func dropLight(_ board: LightBoard, _ shape: Shape, _ row: Int, _ column: Int) -> (board: LightBoard, lines: Lines) {
        var next = board
        for k in 0..<shape.height {
            next.occupied[row + k] |= shape.masks[k] << column
        }
        let lines = fullLines(next.occupied, board.park)
        if lines.count > 0 {
            var columnMask = 0
            for column in lines.columns { columnMask |= 1 << column }
            for k in 0..<side {
                let hit = lines.rows.contains(k) ? 255 : columnMask
                let keep = (board.park[k] | board.snow[k]) & hit
                next.occupied[k] = (next.occupied[k] & ~hit) | keep
                next.snow[k] = board.snow[k] & ~hit
            }
        }
        return (next, lines)
    }

    static func anyFit(_ occupied: [Int], _ shape: Shape) -> Bool {
        for row in 0...(side - shape.height) {
            for column in 0...(side - shape.width) where fits(occupied, shape, row, column) {
                return true
            }
        }
        return false
    }

    static func countFits(_ occupied: [Int], _ shape: Shape) -> Int {
        var count = 0
        for row in 0...(side - shape.height) {
            for column in 0...(side - shape.width) where fits(occupied, shape, row, column) {
                count += 1
            }
        }
        return count
    }

    /// THE fairness test: is there an order and a place for every piece?
    static func canPlaceAll(_ board: LightBoard, _ ids: [Int]) -> Bool {
        if ids.isEmpty { return true }
        for a in ids.indices {
            // The same shape twice: one order is enough.
            if let first = ids.firstIndex(of: ids[a]), first < a { continue }
            let shape = shapes[ids[a]]
            var rest = ids
            rest.remove(at: a)
            for row in 0...(side - shape.height) {
                for column in 0...(side - shape.width) where fits(board.occupied, shape, row, column) {
                    if rest.isEmpty || canPlaceAll(dropLight(board, shape, row, column).board, rest) { return true }
                }
            }
        }
        return false
    }

    static func clearsNow(_ board: LightBoard, _ shape: Shape) -> Bool {
        for row in 0...(side - shape.height) {
            for column in 0...(side - shape.width) where fits(board.occupied, shape, row, column) {
                if dropLight(board, shape, row, column).lines.count > 0 { return true }
            }
        }
        return false
    }

    // MARK: The fair dealer

    /// Share of the cells without trees that hold a house or a lamp.
    static func fill(of state: RowhouseState) -> Double {
        var filled = 0
        var trees = 0
        for value in state.col {
            if value == park { trees += 1 } else if value != empty { filled += 1 }
        }
        return Double(filled) / Double(cells - trees)
    }

    private static func clamp(_ x: Double, _ low: Double, _ high: Double) -> Double {
        return x < low ? low : (x > high ? high : x)
    }

    private static func pickWeighted(_ rng: inout UInt32, _ ids: [Int], _ weight: (Int) -> Double) -> Int {
        var total = 0.0
        for id in ids { total += weight(id) }
        var x = random(&rng) * total
        for id in ids {
            x -= weight(id)
            if x < 0 { return id }
        }
        return ids[ids.count - 1]
    }

    /// Changes `state` in place: a new tray, and night begins or ends.
    static func deal(_ state: inout RowhouseState) {
        let board = light(state)
        let full = fill(of: state)
        let hard = Double(state.mode == "classic" ? min(60, state.sets) : state.cfg.hard) / 100
        if state.pending != 0 {
            state.night = 1
            state.pending = 0
        } else if state.night != 0 {
            state.night = 0
            state.meter = 0
        }
        if (full > 0.68 || state.tight != 0) && hard < 0.7 { state.mercy = 2 }
        let isKind = state.mercy > 0
        let isNight = state.night != 0
        let slots = isNight ? 2 : 3
        let clearChance = isKind ? 1.0 : clamp(0.25 + clamp((full - 0.25) / 0.45, 0, 1) * 0.6 - hard * 0.55, 0, 0.9)
        let cap = (full < 0.3 ? 17 : (full < 0.55 ? 14 : 11)) + jsRound(hard * 5)
        let weight: (Int) -> Double = { id in
            let shape = shapes[id]
            let factor: Double = shape.count >= 5 ? 0.55 + hard * 1.5 : (shape.count <= 2 ? 1.25 - hard * 0.95 : 1)
            return Double(shape.weight) * factor
        }

        let wantsClear = random(&state.rng) < clearChance
        let clearers = wantsClear ? all.filter { clearsNow(board, shapes[$0]) } : []
        var ids: [Int] = []
        var attempt = 0
        while attempt < 24 && ids.isEmpty {
            var set: [Int] = []
            if !clearers.isEmpty { set.append(pickWeighted(&state.rng, clearers, weight)) }
            while set.count < slots {
                let id = isKind && attempt % 2 == 0
                    ? easy[randomInt(&state.rng, easy.count)]
                    : pickWeighted(&state.rng, all, weight)
                if !set.contains(id) || shapes[id].count < 3 { set.append(id) }
            }
            let size = set.reduce(0) { $0 + shapes[$1].count }
            if size <= cap && canPlaceAll(board, isNight ? set + [0] : set) { ids = set }
            attempt += 1
        }
        attempt = 0
        while attempt < 24 && ids.isEmpty {
            var set: [Int] = []
            while set.count < slots { set.append(easy[randomInt(&state.rng, easy.count)]) }
            if canPlaceAll(board, isNight ? set + [0] : set) { ids = set }
            attempt += 1
        }
        if ids.isEmpty { ids = [Int](repeating: 0, count: slots) }

        var k = ids.count - 1
        while k > 0 {
            ids.swapAt(k, randomInt(&state.rng, k + 1))
            k -= 1
        }

        // Colours: no repeats inside a tray, except when the dealer helps a one-colour street along.
        let palette = state.cfg.pal
        var bag = palette
        let help = bestColourLine(state)
        var tray: [RowhousePiece?] = []
        var lanternsLeft = goalLeft(state, "lantern") - countLanterns(state)
        for id in ids {
            var colour: Int
            if help != 0 && random(&state.rng) < 0.35 {
                colour = help
            } else {
                if bag.isEmpty { bag = palette }
                colour = bag.remove(at: randomInt(&state.rng, bag.count))
                if state.cfg.boost != 0 && random(&state.rng) < 0.3 { colour = state.cfg.boost }
            }
            var lanternCell = -1
            if lanternsLeft > 0 && random(&state.rng) < 0.55 {
                lanternCell = randomInt(&state.rng, shapes[id].count)
                lanternsLeft -= 1
            }
            tray.append(RowhousePiece(s: id, c: colour, it: lanternCell))
        }
        if isNight {
            tray.insert(RowhousePiece(s: 0, c: lamp, it: -1), at: randomInt(&state.rng, 3))
        }
        state.tray = tray
        state.sets += 1
        state.tight = 0
        if state.mercy > 0 { state.mercy -= 1 }
    }

    /// Colour of the longest line that so far holds one single colour (3 houses or more), else 0.
    static func bestColourLine(_ state: RowhouseState) -> Int {
        var best = 2
        var colour = 0
        for line in 0..<16 {
            var found = 0
            var count = 0
            var isSame = true
            for i in lineCells(line) {
                let value = state.col[i]
                if value == empty || value == park || value == lamp { continue }
                if found == 0 { found = value }
                if value != found {
                    isSame = false
                    break
                }
                count += 1
            }
            if isSame && count > best {
                best = count
                colour = found
            }
        }
        return colour
    }

    /// Lines 0 to 7 are rows from the top, 8 to 15 are columns from the left.
    static func lineCells(_ line: Int) -> [Int] {
        return (0..<side).map { line < 8 ? line * 8 + $0 : $0 * 8 + line - 8 }
    }

    private static func countLanterns(_ state: RowhouseState) -> Int {
        let onBoard = state.item.filter { $0 == lantern }.count
        let inTray = state.tray.filter { ($0?.it ?? -1) >= 0 }.count
        return onBoard + inTray
    }

    private static func goalLeft(_ state: RowhouseState, _ type: String) -> Int {
        return state.goals.reduce(0) { $1.t == type ? $0 + max(0, $1.need - $1.got) : $0 }
    }

    // MARK: Start

    /// Attempt 0 is the deal the stored solution was made for. Attempt n is a new deal on the same board.
    static func newGame(_ level: RowhouseLevel, attempt: Int) -> RowhouseState {
        var state = RowhouseState(
            mode: level.mode,
            col: level.col, link: level.link, snow: level.snow, item: level.item, mail: level.mail,
            tray: [nil, nil, nil],
            score: 0, combo: 0, idle: 0, meter: level.meter, night: 0, pending: 0,
            rng: level.seed &+ UInt32(truncatingIfNeeded: attempt) &* 7919,
            pieces: 0, sets: 0, mercy: 0, tight: 0, lines: 0, parties: 0, revived: 0, over: 0,
            goals: level.goals.map { RowhouseGoal(t: $0.t, k: $0.k, need: $0.need, got: 0) },
            cfg: RowhouseState.Config(hard: level.hard, pal: level.pal, boost: level.boost)
        )
        if let tray = level.tray {
            state.tray = tray.map { Optional($0) }
            state.sets = 1
        } else {
            deal(&state)
        }
        return state
    }

    // MARK: Moves

    static func canPlace(_ state: RowhouseState, slot: Int, row: Int, column: Int) -> Bool {
        guard state.over == 0, state.tray.indices.contains(slot), let piece = state.tray[slot] else { return false }
        return fits(light(state).occupied, shapes[piece.s], row, column)
    }

    /// The lines that would light up. Call only for a legal place.
    static func preview(_ state: RowhouseState, slot: Int, row: Int, column: Int) -> Lines {
        guard let piece = state.tray[slot] else { return Lines(rows: [], columns: []) }
        return dropLight(light(state), shapes[piece.s], row, column).lines
    }

    /// A storey whose neighbour has gone becomes a roof, a ground floor or a cottage.
    static func relink(_ state: inout RowhouseState) {
        for i in 0..<cells {
            let value = state.col[i]
            if value == empty || value >= lamp {
                state.link[i] = 0
                continue
            }
            if state.link[i] & up != 0 && !(i >= 8 && state.col[i - 8] == value) { state.link[i] &= ~up }
            if state.link[i] & down != 0 && !(i < 56 && state.col[i + 8] == value) { state.link[i] &= ~down }
        }
    }

    private static func addGoal(_ state: inout RowhouseState, _ type: String, colour: Int = 0) {
        for g in state.goals.indices where state.goals[g].t == type && (type != "colour" || state.goals[g].k == colour) {
            state.goals[g].got = min(state.goals[g].need, state.goals[g].got + 1)
        }
    }

    static func goalsDone(_ state: RowhouseState) -> Bool {
        return !state.goals.isEmpty && state.goals.allSatisfy { $0.got >= $0.need }
    }

    /// One house leaves the board and pays its goals.
    private static func takeCell(_ state: inout RowhouseState, _ i: Int, _ events: inout RowhouseEvents) {
        let colour = state.col[i]
        if colour >= 1 && colour <= 7 { addGoal(&state, "colour", colour: colour) }
        if state.item[i] == cat {
            addGoal(&state, "cat")
            events.items.append(RowhouseEvents.Item(i: i, t: "cat"))
        }
        if state.item[i] == lantern {
            addGoal(&state, "lantern")
            events.items.append(RowhouseEvents.Item(i: i, t: "lantern"))
        }
        state.col[i] = empty
        state.link[i] = 0
        state.item[i] = 0
        events.cleared.append(i)
    }

    private static func checkEnd(_ state: inout RowhouseState) {
        if goalsDone(state) {
            state.over = 2
            return
        }
        let occupied = light(state).occupied
        let left = state.tray.compactMap { $0 }
        let places = left.reduce(0) { $0 + countFits(occupied, shapes[$1.s]) }
        if !left.isEmpty && places == 0 {
            state.over = 1
        } else if !left.isEmpty && places <= 3 {
            state.tight = 1
        }
    }

    /// Returns nil for the events when the move is not legal; the state is then unchanged.
    static func place(_ old: RowhouseState, slot: Int, row: Int, column: Int) -> (state: RowhouseState, events: RowhouseEvents?) {
        guard canPlace(old, slot: slot, row: row, column: column), let piece = old.tray[slot] else { return (old, nil) }
        var state = old
        let shape = shapes[piece.s]
        var events = RowhouseEvents()
        events.gained = shape.count
        events.mult = 1

        for (q, cell) in shape.cells.enumerated() {
            let i = (row + cell.row) * 8 + column + cell.column
            state.col[i] = piece.c
            events.placed.append(i)
            state.item[i] = q == piece.it ? lantern : 0
            state.link[i] = piece.c < lamp ? pieceLink(shape, cell) : 0
        }
        state.tray[slot] = nil
        state.pieces += 1
        state.idle += 1

        let board = light(state)
        let lines = fullLines(board.occupied, board.park)
        if lines.count > 0 {
            state.combo = state.idle <= 3 ? state.combo + 1 : 1
            state.idle = 0
            state.lines += lines.count
            events.rows = lines.rows
            events.cols = lines.columns
            var isHit = [Bool](repeating: false, count: cells)
            var order: [Int] = []
            for line in lines.rows + lines.columns.map({ $0 + 8 }) {
                var colour = 0
                var isSame = true
                for i in lineCells(line) {
                    let value = state.col[i]
                    if value == park { continue }
                    if !isHit[i] {
                        isHit[i] = true
                        order.append(i)
                    }
                    if value == lamp { continue }
                    if colour == 0 { colour = value } else if colour != value { isSame = false }
                }
                if isSame && colour != 0 { events.parties.append(RowhouseEvents.Party(line: line, colour: colour)) }
                addGoal(&state, "line")
            }
            for i in order {
                if state.mail[i] != 0 {
                    state.mail[i] -= 1
                    addGoal(&state, "mail")
                    events.mail.append(i)
                }
                if state.snow[i] != 0 {
                    state.snow[i] = 0
                    addGoal(&state, "snow")
                    events.melted.append(i)
                } else {
                    takeCell(&state, i, &events)
                }
            }
            for _ in events.parties {
                state.parties += 1
                addGoal(&state, "party")
            }
            events.combo = state.combo
            events.mult = min(state.combo, 10) * (events.parties.isEmpty ? 1 : 5) * (state.night != 0 ? 2 : 1)
            events.gained += 10 * order.count * events.mult
            if state.col.allSatisfy({ $0 == empty || $0 == park }) {
                events.sweep = 1
                events.gained += 300
            }
            if state.night == 0 && state.pending == 0 {
                state.meter = min(100, state.meter + 12 * lines.count + 2 * min(state.combo, 6))
                if state.meter >= 100 { state.pending = 1 }
            }
        } else if state.idle >= 3 {
            state.combo = 0
        }
        state.score += events.gained
        relink(&state)
        if goalsDone(state) {
            state.over = 2
            return (state, events)
        }
        if state.tray.allSatisfy({ $0 == nil }) {
            let wasNight = state.night != 0
            deal(&state)
            events.dealt = 1
            events.nightStart = !wasNight && state.night != 0 ? 1 : 0
            events.nightEnd = wasNight && state.night == 0 ? 1 : 0
        }
        checkEnd(&state)
        return (state, events)
    }

    /// Which storeys of a piece belong together. Also used to draw the piece in the tray and under the finger.
    static func pieceLink(_ shape: Shape, _ cell: Cell) -> Int {
        var link = 0
        for other in shape.cells where other.column == cell.column {
            if other.row == cell.row - 1 { link |= up }
            if other.row == cell.row + 1 { link |= down }
        }
        return link
    }

    // MARK: Helpers

    private static func lift(_ state: inout RowhouseState, _ indices: [Int], _ events: inout RowhouseEvents) {
        for i in indices where state.col[i] != empty && state.col[i] != park {
            if state.snow[i] != 0 {
                state.snow[i] = 0
                addGoal(&state, "snow")
                events.melted.append(i)
            }
            takeCell(&state, i, &events)
        }
        relink(&state)
    }

    /// Lifts away the 3 x 3 patch around cell `i`.
    static func crane(_ old: RowhouseState, cell i: Int) -> (state: RowhouseState, events: RowhouseEvents) {
        var state = old
        var events = RowhouseEvents()
        var patch: [Int] = []
        for row in ((i >> 3) - 1)...((i >> 3) + 1) where row >= 0 && row < side {
            for column in ((i & 7) - 1)...((i & 7) + 1) where column >= 0 && column < side {
                patch.append(row * 8 + column)
            }
        }
        lift(&state, patch, &events)
        state.over = 0
        if goalsDone(state) { state.over = 2 } else { checkEnd(&state) }
        return (state, events)
    }

    /// Three new pieces. Night, meter and the waiting night stay as they are.
    static func van(_ old: RowhouseState) -> (state: RowhouseState, events: RowhouseEvents) {
        var state = old
        let night = state.night
        let pending = state.pending
        let meter = state.meter
        state.pending = night != 0 ? 1 : 0
        state.night = 0
        deal(&state)
        state.night = night
        state.pending = pending
        state.meter = meter
        state.over = 0
        checkEnd(&state)
        return (state, RowhouseEvents())
    }

    /// "Make room": the fullest 4 x 4 patch leaves and a kind set is dealt.
    static func revive(_ old: RowhouseState) -> (state: RowhouseState, events: RowhouseEvents) {
        var state = old
        var events = RowhouseEvents()
        var best = -1
        var corner = 0
        for row in 0...4 {
            for column in 0...4 {
                var count = 0
                for y in 0..<4 {
                    for x in 0..<4 {
                        let value = state.col[(row + y) * 8 + column + x]
                        if value != empty && value != park { count += 1 }
                    }
                }
                if count > best {
                    best = count
                    corner = row * 8 + column
                }
            }
        }
        var patch: [Int] = []
        for y in 0..<4 {
            for x in 0..<4 { patch.append(corner + y * 8 + x) }
        }
        lift(&state, patch, &events)
        state.over = 0
        state.revived += 1
        state.tight = 1
        state.combo = 0
        state.idle = 0
        events.cells = patch
        if goalsDone(state) {
            state.over = 2
            return (state, events)
        }
        return (van(state).state, events)
    }

    static func stars(_ level: RowhouseLevel, _ state: RowhouseState) -> Int {
        guard state.over == 2, level.par.count == 2 else { return 0 }
        return state.pieces <= level.par[0] ? 3 : (state.pieces <= level.par[1] ? 2 : 1)
    }
}
