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
