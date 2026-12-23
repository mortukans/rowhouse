import SwiftUI

// VoiceOver and larger text for the play screen (01-DEVELOPER-AGENT.md section 6, GAME-DESIGN.md section 12).
// Streets are numbered 1 to 8 from the top, positions 1 to 8 from the left. A place names the top left of the piece.

/// One VoiceOver custom action: put the piece of a tray slot at a street and position.
struct BoardPlace: Identifiable, Equatable {
    let slot: Int
    let row: Int
    let column: Int
    let name: String

    var id: String { return "\(slot)-\(row)-\(column)" }
}

/// One VoiceOver custom action while the crane is out (R01 B-051): lift the patch around a house.
struct BoardCraneSpot: Identifiable, Equatable {
    /// Cell 0...63, the cell the touch path would pass to useCrane(at:).
    let index: Int
    /// Houses the crane would take away there.
    let count: Int
    let name: String

    var id: Int { return index }
}

/// Everything VoiceOver reads on the board. Rebuilt after every move.
struct BoardAccessInfo: Equatable {
    /// "Board, 40 of 64 places free".
    var summary = "Board"
    /// "Street 1: empty. Street 2: 6 of 8 full, free at 3 and 4. ..."
    var streets = ""
    /// Label per tray slot, "" when the slot is empty.
    var slots: [String] = ["", "", ""]
    /// The planner's moves for this tray, best first (at most three).
    var best: [BoardPlace] = []
    /// Every legal place per slot, the planner's place first.
    var places: [[BoardPlace]] = [[], [], []]
}

/// The words VoiceOver says. American English, as strings.en.json.
enum BoardAccessText {
    /// GAME-DESIGN.md section 2.
    static func colourName(_ colour: Int) -> String {
        switch colour {
        case 1: return "Brick red"
        case 2: return "Mustard"
        case 3: return "Bottle green"
        case 4: return "Blue"
        case 5: return "Pink"
        case 6: return "Timber"
        case 7: return "Violet"
        case 8: return "Lamp post"
        default: return "House"
        }
    }

    /// "Brick red house" or "Lamp post".
    static func pieceName(_ piece: RowhousePiece) -> String {
        if piece.c == RowhouseEngine.lamp { return "Lamp post" }
        return "\(colourName(piece.c)) house"
    }

    /// "Brick red house, 4 blocks, 2 storeys high, 3 wide, with a lantern, fits in 14 places".
    static func slot(_ piece: RowhousePiece, fits: Int) -> String {
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        var parts: [String] = [pieceName(piece)]
        parts.append(shape.count == 1 ? "1 block" : "\(shape.count) blocks")
        parts.append(shape.height == 1 ? "1 storey high" : "\(shape.height) storeys high")
        parts.append("\(shape.width) wide")
        if piece.it >= 0 { parts.append("with a lantern") }
        switch fits {
        case 0: parts.append("fits nowhere")
        case 1: parts.append("fits in 1 place")
        default: parts.append("fits in \(fits) places")
        }
        return parts.joined(separator: ", ")
    }

    static func summary(_ state: RowhouseState) -> String {
        var free = 0
        for value in state.col where value == RowhouseEngine.empty { free += 1 }
        return "Board, \(free) of 64 places free"
    }

    /// "Street 7: 6 of 8 full, free at 3 and 4".
    static func streets(_ state: RowhouseState) -> String {
        var lines: [String] = []
        for row in 0..<8 {
            var free: [Int] = []
            for column in 0..<8 where state.col[row * 8 + column] == RowhouseEngine.empty {
                free.append(column + 1)
            }
            if free.isEmpty {
                lines.append("Street \(row + 1): full")
            } else if free.count == 8 {
                lines.append("Street \(row + 1): empty")
            } else {
                lines.append("Street \(row + 1): \(8 - free.count) of 8 full, free at \(list(free))")
            }
        }
        return lines.joined(separator: ". ")
    }

    /// "3", "3 and 4", "1, 2 and 6".
    static func list(_ numbers: [Int]) -> String {
        let words: [String] = numbers.map { (n: Int) -> String in String(n) }
        guard let last = words.last else { return "" }
        if words.count == 1 { return last }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }

    static func placeName(_ piece: RowhousePiece, row: Int, column: Int) -> String {
        return "Place \(pieceName(piece)) at street \(row + 1), position \(column + 1)"
    }

    /// After a move: "Street 7 lit, 80 points", or "Placed, 4 points".
    static func moved(_ events: RowhouseEvents) -> String {
        var lit: [String] = events.rows.map { (row: Int) -> String in "Street \(row + 1) lit" }
        lit += events.cols.map { (column: Int) -> String in "Column \(column + 1) lit" }
        if !events.parties.isEmpty { lit.append("Street Party") }
        let points: String = events.gained == 1 ? "1 point" : "\(events.gained) points"
        if lit.isEmpty { return "Placed, \(points)" }
        return (lit + [points]).joined(separator: ", ")
    }

    /// A cell that holds a house the crane can take (not empty, not a park), as RowhouseEngine.lift.
    static func isHouse(_ state: RowhouseState, _ index: Int) -> Bool {
        guard index >= 0, index < state.col.count else { return false }
        let value: Int = state.col[index]
        return value != RowhouseEngine.empty && value != RowhouseEngine.park
    }

    /// The cells RowhouseEngine.crane takes for a tap on `index`: the 3 x 3 patch around it, cut at the board edge.
    /// A copy of the engine's loop (read only, the engine is not changed); keep the two the same.
    static func cranePatch(_ index: Int) -> [Int] {
        let side: Int = RowhouseEngine.side
        let centreRow: Int = index / side
        let centreColumn: Int = index % side
        var patch: [Int] = []
        for row in (centreRow - 1)...(centreRow + 1) where row >= 0 && row < side {
            for column in (centreColumn - 1)...(centreColumn + 1) where column >= 0 && column < side {
                patch.append(row * side + column)
            }
        }
        return patch
    }

    /// Houses the crane would lift for a tap on `index`.
    static func craneCount(_ state: RowhouseState, at index: Int) -> Int {
        var count = 0
        for cell in cranePatch(index) where isHouse(state, cell) { count += 1 }
        return count
    }

    /// "Lifted 5 houses".
    static func lifted(_ count: Int) -> String {
        return count == 1 ? "Lifted 1 house" : "Lifted \(count) houses"
    }

    /// One action per house, the patches with the most houses first (top left first on a tie), at most 12.
    /// Rows and columns 1-based.
    static func craneSpots(_ state: RowhouseState) -> [BoardCraneSpot] {
        let side: Int = RowhouseEngine.side
        var spots: [BoardCraneSpot] = []
        for index in 0..<min(state.col.count, side * side) where isHouse(state, index) {
            let row: Int = index / side + 1
            let column: Int = index % side + 1
            spots.append(BoardCraneSpot(
                index: index, count: craneCount(state, at: index),
                name: "Lift the patch at row \(row), column \(column)"))
        }
        spots.sort { (a: BoardCraneSpot, b: BoardCraneSpot) -> Bool in
            if a.count != b.count { return a.count > b.count }
            return a.index < b.index
        }
        return Array(spots.prefix(12))
    }

    /// Everything but the planner's moves, which come later from a background task.
    static func info(_ state: RowhouseState, best moves: [RowhousePlanner.Move]) -> BoardAccessInfo {
        var info = BoardAccessInfo()
        info.summary = summary(state)
        info.streets = streets(state)
        let occupied: [Int] = RowhouseEngine.light(state).occupied
        for move in moves.prefix(3) {
            guard move.slot >= 0, move.slot < state.tray.count, let piece = state.tray[move.slot] else { continue }
            info.best.append(BoardPlace(
                slot: move.slot, row: move.row, column: move.column,
                name: "Best move: " + placeName(piece, row: move.row, column: move.column)))
        }
        for slot in 0..<3 {
            guard slot < state.tray.count, let piece = state.tray[slot] else { continue }
            let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
            var all: [BoardPlace] = []
            var first: BoardPlace?
            let planned: RowhousePlanner.Move? = moves.first { (move: RowhousePlanner.Move) -> Bool in move.slot == slot }
            for row in 0...(8 - shape.height) {
                for column in 0...(8 - shape.width) where RowhouseEngine.fits(occupied, shape, row, column) {
                    let place = BoardPlace(slot: slot, row: row, column: column,
                                           name: placeName(piece, row: row, column: column))
                    if let planned = planned, planned.row == row, planned.column == column {
                        first = place
                    } else {
                        all.append(place)
                    }
                }
            }
            if let first = first { all.insert(first, at: 0) }
            info.places[slot] = all
            info.slots[slot] = self.slot(piece, fits: all.count)
        }
        return info
    }
}

/// Dynamic Type on the play screen: never smaller than the design, at most 130%.
enum BoardType {
    static func scale(_ size: DynamicTypeSize) -> CGFloat {
        if size >= .xxxLarge { return 1.3 }
        if size >= .xxLarge { return 1.2 }
        if size >= .xLarge { return 1.1 }
        return 1
    }
}

/// Three invisible VoiceOver elements over the tray slots, each with "Place at street N, position M" actions.
/// They never take a touch, so dragging is unchanged.
struct BoardAccessTray: View {
    @ObservedObject var model: RowhouseBoardModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(0..<3, id: \.self) { (slot: Int) in
                if slot < model.slotFrames.count, slot < model.access.slots.count, !model.access.slots[slot].isEmpty {
                    slotElement(slot, frame: model.slotFrames[slot])
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func slotElement(_ slot: Int, frame: CGRect) -> some View {
        let places: [BoardPlace] = slot < model.access.places.count ? model.access.places[slot] : []
        let label: String = model.access.slots[slot]
        let hint: String = places.isEmpty ? "" : "Swipe up or down to choose a place"
        return Rectangle()
            .fill(Color.white.opacity(0.001))
            .frame(width: max(1, frame.width), height: max(1, frame.height))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityActions {
                ForEach(places) { (place: BoardPlace) in
                    Button(place.name) { model.place(place) }
                }
            }
            .position(x: frame.midX, y: frame.midY)
    }
}
