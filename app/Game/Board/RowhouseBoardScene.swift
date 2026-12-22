import SpriteKit
import UIKit

/// The board, the string of bulbs, the tray, and everything that moves on them. The rules live in RowhouseEngine;
/// this class only shows what the engine returns. Numbers come from GAME-DESIGN.md sections 6 and 9 and from game.js.
/// Spots marked PORT: are left for the developer, with the name of the function to copy.
///
/// Order of every move: ask the engine first, then animate. The next piece can be picked up while the last one still flies.
final class RowhouseBoardScene: SKScene {
    // MARK: What the outside world needs

    var onSound: ((String) -> Void)?
    var onState: ((RowhouseState) -> Void)?
    var onMove: ((RowhouseEvents) -> Void)?
    /// Won or lost, sent after the last animation.
    var onEnd: ((RowhouseState) -> Void)?
    var onHaptic: ((RowhouseHaptic) -> Void)?
    /// party, night, nightSoon, morning, combo, words.
    var onMessage: ((String, Int) -> Void)?

    private(set) var state: RowhouseState
    private(set) var previous: RowhouseState?
    let level: RowhouseLevel
    /// Window light: candle, moon, rose, mint, aurora or glass.
    var skin = "candle"
    var liftsHigh = true
    /// While true the next tap on a house is the crane.
    var isPickingForCrane = false

    // MARK: Layout

    private var cell: CGFloat = 45
    private var boardOrigin = CGPoint.zero // bottom left corner of the 8 x 8 field
    private var trayFrame = CGRect.zero

    private let boardLayer = SKNode()
    private let houseLayer = SKNode()
    private let effectLayer = SKNode()
    private let trayLayer = SKNode()
    private let dragLayer = SKNode()
    private let bulbLayer = SKNode()
    private let boardPicture = SKSpriteNode(imageNamed: "board_base")

    private var houses: [HouseNode?] = [HouseNode?](repeating: nil, count: 64)
    private var mailboxes: [Int: SKNode] = [:]
    private var ghost: SKNode?
    private var lineGlow: SKNode?
    private var isBuilt = false

    private enum Drag {
        static let lift: CGFloat = 58
        static let lowLift: CGFloat = 26
        static let gain: CGFloat = 1.14
        static let magnet: CGFloat = 1.05
        static let follow: CGFloat = 0.55
    }

    private struct ActiveDrag {
        let slot: Int
        let piece: RowhousePiece
        let shape: RowhouseEngine.Shape
        let node: SKNode
        let touch: UITouch
        let start: CGPoint
        /// UITouch.timestamp, the same clock as ProcessInfo.systemUptime.
        let startedAt: TimeInterval
        /// True once the finger has moved 6 points or rested 180 ms. A short tap never places a piece.
        var isDragging = false
        var target: CGPoint
        var place: (row: Int, column: Int)?
    }

    private var drag: ActiveDrag?
    private var lastTime: TimeInterval = 0

    init(level: RowhouseLevel, state: RowhouseState) {
        self.level = level
        self.state = state
        super.init(size: CGSize(width: 390, height: 600))
        scaleMode = .resizeFill
        backgroundColor = .clear
        isUserInteractionEnabled = true
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("Not used from a file")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = false
        guard !isBuilt else { return }
        isBuilt = true
        for (index, layer) in [boardLayer, bulbLayer, houseLayer, trayLayer, effectLayer, dragLayer].enumerated() {
            layer.zPosition = CGFloat(index * 100)
            addChild(layer)
        }
        boardLayer.addChild(boardPicture)
        layout()
        rebuild(animated: true)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard isBuilt else { return }
        cancelDrag()
        layout()
        rebuild(animated: false)
    }

    /// Bulbs 24, board 8 cells + 16, gap, tray 84 to 128 points. The cell is the largest that fits both ways.
    private func layout() {
        let scale = view?.contentScaleFactor ?? 3
        let fromWidth = (size.width - 30) / 8
        let fromHeight = (size.height - 24 - 16 - 8 - 84) / 8
        cell = max(24, floor(min(fromWidth, fromHeight) * scale) / scale)
        let side = cell * 8
        let spare = max(0, size.height - 24 - side - 16 - 8 - 84)
        let trayHeight = 84 + min(44, spare * 0.6)
        boardOrigin = CGPoint(x: (size.width - side) / 2, y: size.height - 24 - 8 - side)
        trayFrame = CGRect(x: 8, y: boardOrigin.y - 16 - trayHeight, width: size.width - 16, height: trayHeight)
        // board_base.png: 8 cells + 8 points of stone on every side + 14 points of shadow around it, drawn for a 51 point cell.
        let picture = (51 * 8 + 16 + 28) as CGFloat
        let ratio = (side + 16) / (51 * 8 + 16)
        boardPicture.size = CGSize(width: picture * ratio, height: (picture + 10) * ratio)
        boardPicture.position = CGPoint(x: size.width / 2, y: boardOrigin.y + side / 2 - 5 * ratio)
    }

    // MARK: Points and cells

    /// Middle of the bottom edge of a cell. Houses stand on it, so squash works from the ground up.
    private func ground(_ index: Int) -> CGPoint {
        return CGPoint(
            x: boardOrigin.x + (CGFloat(index & 7) + 0.5) * cell,
            y: boardOrigin.y + CGFloat(7 - (index >> 3)) * cell
        )
    }

    private func middle(_ index: Int) -> CGPoint {
        let point = ground(index)
        return CGPoint(x: point.x, y: point.y + cell / 2)
    }

    private func cellIndex(at point: CGPoint) -> Int? {
        let column = Int(floor((point.x - boardOrigin.x) / cell))
        let row = 7 - Int(floor((point.y - boardOrigin.y) / cell))
        guard (0..<8).contains(column), (0..<8).contains(row) else { return nil }
        return row * 8 + column
    }

    // MARK: Showing a state

    /// Puts the whole state on the screen at once. Used at the start, after undo, crane, new set and revive.
    private func rebuild(animated: Bool) {
        houseLayer.removeAllChildren()
        mailboxes.removeAll()
        houses = [HouseNode?](repeating: nil, count: 64)
        for index in 0..<64 {
            showMailbox(index)
            guard state.col[index] != RowhouseEngine.empty else { continue }
            let node = addHouse(index, from: state)
            if animated {
                node.setScale(0.01)
                let order = Double(index & 7) * 0.028 + Double(7 - (index >> 3)) * 0.026
                node.run(.sequence([.wait(forDuration: 0.06 + order), .bouncyScale(to: 1, duration: 0.3)]))
            }
        }
        showBulbs()
        showTray(animated: animated)
        updateWindows(animated: false)
        onState?(state)
    }

    @discardableResult
    private func addHouse(_ index: Int, from source: RowhouseState) -> HouseNode {
        houses[index]?.removeFromParent()
        let node = HouseNode(
            colour: source.col[index], link: source.link[index], index: index, size: cell, skin: skin,
            isSnowy: source.snow[index] != 0, item: source.item[index]
        )
        node.position = ground(index)
        node.zPosition = CGFloat(index) / 64
        houseLayer.addChild(node)
        houses[index] = node
        return node
    }

    private func showMailbox(_ index: Int) {
        mailboxes[index]?.removeFromParent()
        mailboxes[index] = nil
        guard state.mail[index] > 0 else { return }
        let isFree = state.col[index] == RowhouseEngine.empty
        let node = SKNode()
        let picture = SKSpriteNode(imageNamed: isFree ? "mailbox" : "letter")
        let width = cell * (isFree ? 0.88 : 0.5)
        picture.size = CGSize(width: width, height: width)
        picture.position = isFree ? .zero : CGPoint(x: cell * 0.25, y: cell * 0.25)
        node.addChild(picture)
        if state.mail[index] > 1 {
            let badge = SKShapeNode(circleOfRadius: cell * 0.17)
            badge.fillColor = SKColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
            badge.lineWidth = 0
            badge.position = CGPoint(x: cell * 0.36, y: cell * 0.36)
            let number = SKLabelNode(fontNamed: BoardFont.heavy)
            number.text = "\(state.mail[index])"
            number.fontSize = cell * 0.27
            number.fontColor = SKColor(red: 0.64, green: 0.13, blue: 0.19, alpha: 1)
            number.verticalAlignmentMode = .center
            badge.addChild(number)
            node.addChild(badge)
        }
        node.position = middle(index)
        node.zPosition = 2
        houseLayer.addChild(node)
        mailboxes[index] = node
    }

    /// By day a window is lit when its fixed number is below meter x 0.85, so the town brightens as the player does well.
    private func updateWindows(animated: Bool) {
        let share = Double(state.night != 0 ? 100 : state.meter) / 100 * 0.85
        for index in 0..<64 {
            guard let node = houses[index] else { continue }
            let isLit = state.night != 0 || WindowNumber.value(index * 7 + 3) < share
            node.setLight(isLit ? 1 : 0, night: state.night != 0, duration: animated ? 0.33 : 0)
        }
    }

    /// 13 bulbs for the evening meter. PORT: the wire, the glow and the moon at the end, see drawBulbs in game.js.
    private func showBulbs() {
        bulbLayer.removeAllChildren()
        let count = 13
        let on = Double(state.night != 0 ? 100 : state.meter) / 100 * Double(count)
        let left = boardOrigin.x
        let width = cell * 8 - 26
        for i in 0..<count {
            let bulb = SKSpriteNode(imageNamed: Double(i) + 0.5 < on ? "bulb_on" : "bulb_off")
            bulb.size = CGSize(width: 36, height: 36) // most of the picture is glow
            bulb.position = CGPoint(
                x: left + width * (CGFloat(i) + 0.5) / CGFloat(count),
                y: boardOrigin.y + cell * 8 + 8 + 12
            )
            bulbLayer.addChild(bulb)
        }
    }

    // MARK: Tray

    private func traySize(_ shape: RowhouseEngine.Shape) -> CGFloat {
        let slotWidth = trayFrame.width / 3
        return min(cell * 0.72, (trayFrame.height - 14) / CGFloat(shape.height), (slotWidth - 14) / CGFloat(shape.width), 34)
    }

    private func trayCentre(_ slot: Int) -> CGPoint {
        return CGPoint(x: trayFrame.minX + trayFrame.width / 3 * (CGFloat(slot) + 0.5), y: trayFrame.midY)
    }

    private func showTray(animated: Bool) {
        trayLayer.removeAllChildren()
        let plate = SKShapeNode(rect: trayFrame, cornerRadius: 20)
        plate.fillColor = SKColor(red: 0.12, green: 0.05, blue: 0.21, alpha: 0.62)
        plate.strokeColor = SKColor(red: 1, green: 0.91, blue: 0.8, alpha: 0.3)
        plate.lineWidth = 1.5
        plate.zPosition = -1
        trayLayer.addChild(plate)
        let occupied = RowhouseEngine.light(state).occupied
        for slot in 0..<3 {
            guard let piece = state.tray[slot] else { continue }
            let shape = RowhouseEngine.shapes[piece.s]
            let node = pieceNode(piece, size: traySize(shape), light: state.night != 0 ? 1 : 0)
            node.name = "slot\(slot)"
            node.position = trayCentre(slot)
            node.alpha = RowhouseEngine.anyFit(occupied, shape) ? 1 : 0.34
            trayLayer.addChild(node)
            if animated {
                node.setScale(0.01)
                node.run(.sequence([.wait(forDuration: 0.07 * Double(slot)), .bouncyScale(to: 1, duration: 0.32)]))
            }
        }
    }

    /// A piece drawn around its own middle.
    private func pieceNode(_ piece: RowhousePiece, size: CGFloat, light: CGFloat) -> SKNode {
        let shape = RowhouseEngine.shapes[piece.s]
        let node = SKNode()
        for (q, part) in shape.cells.enumerated() {
            let house = HouseNode(
                colour: piece.c, link: piece.c < RowhouseEngine.lamp ? RowhouseEngine.pieceLink(shape, part) : 0,
                index: q, size: size, skin: skin, isSnowy: false, item: q == piece.it ? RowhouseEngine.lantern : 0
            )
            house.setLight(light, night: state.night != 0, duration: 0)
            house.position = CGPoint(
                x: (CGFloat(part.column) + 0.5 - CGFloat(shape.width) / 2) * size,
                y: (CGFloat(shape.height) / 2 - CGFloat(part.row) - 1) * size
            )
            node.addChild(house)
        }
        return node
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drag == nil, state.over == 0, let touch = touches.first else { return }
        let point = touch.location(in: self)
        clearHint()
        if isPickingForCrane {
            isPickingForCrane = false
            if let index = cellIndex(at: point), ![RowhouseEngine.empty, RowhouseEngine.park].contains(state.col[index]) {
                useCrane(at: index)
            }
            return
        }
        guard trayFrame.insetBy(dx: 0, dy: -10).contains(point) else { return }
        let slot = min(2, max(0, Int((point.x - trayFrame.minX) / (trayFrame.width / 3))))
        guard let piece = state.tray[slot] else { return }
        let shape = RowhouseEngine.shapes[piece.s]
        let node = pieceNode(piece, size: cell * 1.03, light: state.night != 0 ? 1 : 0)
        node.position = trayCentre(slot)
        node.setScale(traySize(shape) / (cell * 1.03))
        node.run(.bouncyScale(to: 1, duration: 0.17))
        dragLayer.addChild(node)
        trayLayer.childNode(withName: "slot\(slot)")?.isHidden = true
        drag = ActiveDrag(
            slot: slot, piece: piece, shape: shape, node: node, touch: touch,
            start: point, startedAt: touch.timestamp, target: point, place: nil)
        aim(at: point)
        onSound?("pick_up")
        onHaptic?(.light)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let active = drag, touches.contains(active.touch) else { return }
        aim(at: active.touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let active = drag, touches.contains(active.touch) else { return }
        if let place = active.place {
            drag = nil
            drop(active, row: place.row, column: place.column)
        } else {
            let point = active.touch.location(in: self)
            let hasMoved = hypot(point.x - active.start.x, point.y - active.start.y) > 24
            cancelDrag()
            if hasMoved {
                onSound?("no_fit")
                onHaptic?(.soft)
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelDrag()
    }

    /// The piece moves 1.14 times the finger's way and floats 58 points above it, so every corner is in reach and in sight.
    private func aim(at point: CGPoint) {
        guard var active = drag else { return }
        let lift = liftsHigh ? Drag.lift : Drag.lowLift
        let height = CGFloat(active.shape.height) * cell
        let width = CGFloat(active.shape.width) * cell
        let x = active.start.x + (point.x - active.start.x) * Drag.gain
        let y = active.start.y + (point.y - active.start.y) * Drag.gain
        active.target = CGPoint(
            x: min(size.width + cell * 0.4 - width / 2, max(width / 2 - cell * 0.4, x)),
            y: y + lift + height / 2
        )

        if hypot(point.x - active.start.x, point.y - active.start.y) >= 6
            || ProcessInfo.processInfo.systemUptime - active.startedAt > 0.18 {
            active.isDragging = true
        }

        // The nearest legal place within 1.05 cells. Row and column of the top left corner, with fractions.
        let column = (active.target.x - width / 2 - boardOrigin.x) / cell
        let row = (boardOrigin.y + cell * 8 - active.target.y - height / 2) / cell
        var best: (row: Int, column: Int)?
        var distance = Drag.magnet
        for r in Int(floor(row))...(Int(floor(row)) + 1) {
            for c in Int(floor(column))...(Int(floor(column)) + 1) {
                let q = hypot(CGFloat(r) - row, CGFloat(c) - column)
                if active.isDragging && q < distance && RowhouseEngine.canPlace(state, slot: active.slot, row: r, column: c) {
                    distance = q
                    best = (row: r, column: c)
                }
            }
        }
        let hasChanged = best?.row != active.place?.row || best?.column != active.place?.column
        active.place = best
        drag = active
        if hasChanged { showGhost() }
    }

    private func showGhost() {
        ghost?.removeFromParent()
        lineGlow?.removeFromParent()
        ghost = nil
        lineGlow = nil
        updateWindows(animated: true)
        guard let active = drag, let place = active.place else { return }
        let lines = RowhouseEngine.preview(state, slot: active.slot, row: place.row, column: place.column)
        let isClear = lines.count > 0
        let node = pieceNode(active.piece, size: cell, light: isClear || state.night != 0 ? 1 : 0)
        node.alpha = 0.62
        node.position = CGPoint(
            x: boardOrigin.x + (CGFloat(place.column) + CGFloat(active.shape.width) / 2) * cell,
            y: boardOrigin.y + (8 - CGFloat(place.row) - CGFloat(active.shape.height) / 2) * cell
        )
        node.zPosition = 10
        // PORT: the white outline around the whole piece, see "gh" in drawPlay.
        houseLayer.addChild(node)
        ghost = node

        guard isClear else {
            onHaptic?(.tick)
            return
        }
        onHaptic?(.light)
        let glow = SKNode()
        glow.zPosition = 9
        for line in lines.rows + lines.columns.map({ $0 + 8 }) {
            let frame = SKShapeNode(rect: lineFrame(line).insetBy(dx: 1, dy: 1), cornerRadius: 8)
            frame.strokeColor = SKColor(red: 1, green: 0.89, blue: 0.48, alpha: 1)
            frame.fillColor = SKColor(red: 1, green: 0.82, blue: 0.43, alpha: 0.14)
            frame.lineWidth = 3
            glow.addChild(frame)
            for index in RowhouseEngine.lineCells(line) {
                houses[index]?.setLight(1, night: state.night != 0, duration: 0.12)
            }
        }
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.55, duration: 0.35), .fadeAlpha(to: 1, duration: 0.35)])))
        houseLayer.addChild(glow)
        lineGlow = glow
    }

    private func lineFrame(_ line: Int) -> CGRect {
        if line < 8 {
            return CGRect(x: boardOrigin.x, y: boardOrigin.y + CGFloat(7 - line) * cell, width: cell * 8, height: cell)
        }
        return CGRect(x: boardOrigin.x + CGFloat(line - 8) * cell, y: boardOrigin.y, width: cell, height: cell * 8)
    }

    private func cancelDrag() {
        guard let active = drag else { return }
        drag = nil
        showGhost()
        let back = SKAction.group([
            .move(to: trayCentre(active.slot), duration: 0.24),
            .scale(to: traySize(active.shape) / (cell * 1.03), duration: 0.24)
        ])
        back.timingMode = .easeOut
        active.node.run(.sequence([back, .run { [weak self] in
            self?.trayLayer.childNode(withName: "slot\(active.slot)")?.isHidden = false
        }, .removeFromParent()]))
    }

    /// Follow with 55% per frame at 60 fps, corrected by the real frame time, and lean a little into the movement.
    override func update(_ currentTime: TimeInterval) {
        let step = lastTime == 0 ? 1.0 / 60 : min(0.05, currentTime - lastTime)
        lastTime = currentTime
        if let waiting = drag, !waiting.isDragging { aim(at: waiting.touch.location(in: self)) }
        guard let active = drag else { return }
        let part = 1 - pow(1 - Drag.follow, CGFloat(step * 60))
        let node = active.node
        let dx = active.target.x - node.position.x
        node.position.x += dx * part
        node.position.y += (active.target.y - node.position.y) * part
        let tilt = UIAccessibility.isReduceMotionEnabled ? 0 : max(-0.07, min(0.07, -dx * 0.0022))
        node.zRotation += (tilt - node.zRotation) * 0.2
    }

    // MARK: One move

    private func drop(_ active: ActiveDrag, row: Int, column: Int) {
        let old = state
        let result = RowhouseEngine.place(old, slot: active.slot, row: row, column: column)
        guard let events = result.events else {
            drag = active
            cancelDrag()
            return
        }
        ghost?.removeFromParent()
        lineGlow?.removeFromParent()
        ghost = nil
        lineGlow = nil
        previous = old
        state = result.state

        // The board as it looked between landing and clearing: old houses plus the new piece.
        var landed = old
        for (q, index) in events.placed.enumerated() {
            landed.col[index] = active.piece.c
            landed.link[index] = active.piece.c < RowhouseEngine.lamp
                ? RowhouseEngine.pieceLink(active.shape, active.shape.cells[q]) : 0
            landed.item[index] = q == active.piece.it ? RowhouseEngine.lantern : 0
        }

        active.node.removeAllActions()
        let target = CGPoint(
            x: boardOrigin.x + (CGFloat(column) + CGFloat(active.shape.width) / 2) * cell,
            y: boardOrigin.y + (8 - CGFloat(row) - CGFloat(active.shape.height) / 2) * cell
        )
        let fly = SKAction.group([
            .move(to: target, duration: 0.09), .scale(to: 1 / 1.03, duration: 0.09), .rotate(toAngle: 0, duration: 0.09)
        ])
        fly.timingMode = .easeOut
        active.node.run(.sequence([fly, .removeFromParent()]))

        for index in events.placed {
            let node = addHouse(index, from: landed)
            node.alpha = 0
            node.run(.sequence([.wait(forDuration: 0.09), .fadeIn(withDuration: 0.01), .squash()]))
        }
        onSound?("place")
        onHaptic?(.medium)

        if events.rows.isEmpty && events.cols.isEmpty {
            relinkHouses()
            updateWindows(animated: true)
        } else {
            clear(events, from: (row: row, column: column), before: landed)
        }
        for index in Set(events.placed + events.mail) { showMailbox(index) }
        showBulbs()
        showTray(animated: events.dealt != 0)
        if events.nightStart != 0 { message("night", 0, after: events.cleared.isEmpty ? 0.25 : 0.7, sound: "night_falls") }
        if events.nightEnd != 0 { message("morning", 0, after: 0.4) }
        if state.pending != 0 && old.pending == 0 && events.nightStart == 0 { message("nightSoon", 0, after: 0.65) }
        onState?(state)
        onMove?(events)
        finishIfOver(after: events.cleared.isEmpty ? 0.52 : 0.95)
    }

    /// Beam, then every house grows, hops and goes out, 30 ms later per cell away from the drop.
    private func clear(_ events: RowhouseEvents, from origin: (row: Int, column: Int), before: RowhouseState) {
        let isParty = !events.parties.isEmpty
        for line in events.rows + events.cols.map({ $0 + 8 }) {
            let frame = lineFrame(line)
            let beam = SKSpriteNode(imageNamed: line < 8 ? "beam_h" : "beam_v")
            beam.blendMode = .add
            beam.position = CGPoint(x: frame.midX, y: frame.midY)
            beam.size = CGSize(width: line < 8 ? cell * 8 + 32 : cell * 1.3, height: line < 8 ? cell * 1.3 : cell * 8 + 32)
            beam.alpha = 0
            effectLayer.addChild(beam)
            let rise = SKAction.fadeAlpha(to: 0.85, duration: 0.28)
            rise.timingMode = .easeOut
            beam.run(.sequence([rise, .fadeOut(withDuration: 0.28), .removeFromParent()]))
        }
        for index in events.cleared {
            let distance = max(abs((index >> 3) - origin.row), abs((index & 7) - origin.column))
            let wait = Double(distance) * 0.03 + (isParty ? 0.26 : 0.06) + 0.09
            guard let node = houses[index] else { continue }
            houses[index] = nil
            node.zPosition = 20
            node.setLight(1, night: false, duration: 0.05)
            let grow = SKAction.group([.scale(to: 1.2, duration: 0.1), .moveBy(x: 0, y: cell * 0.22, duration: 0.1)])
            grow.timingMode = .easeOut
            let vanish = SKAction.group([.scale(to: 0.01, duration: 0.2), .moveBy(x: 0, y: -cell * 0.1, duration: 0.2)])
            vanish.timingMode = .easeIn
            let colour = before.col[index]
            node.run(.sequence([
                .wait(forDuration: wait), grow,
                .run { [weak self] in self?.sparks(at: index, colour: colour) },
                vanish, .removeFromParent()
            ]))
        }
        for index in events.melted {
            houses[index]?.melt()
            sparks(at: index, colour: 6)
        }
        for (n, item) in events.items.enumerated() where item.t == "cat" && n < 2 {
            run(.sequence([.wait(forDuration: 0.14 + Double(n) * 0.08), .run { [weak self] in self?.onSound?("cat_meow") }]))
        }
        // PORT: cats, lanterns and letters fly on an arc to their goal counter in 620 ms (flyIcon), points and words (floatText).
        relinkHouses()
        updateWindows(animated: true)
        onSound?("line_clear")
        onHaptic?(.double)
        if !events.mail.isEmpty { onSound?("doorbell") }
        if events.combo > 1 { message("combo", events.combo, after: 0.2, sound: "combo\(min(5, events.combo - 1))") }
        if isParty {
            message("party", events.parties.count, after: 0.2, sound: "street_party")
            confetti()
        }
        shake(events.rows.count + events.cols.count > 1 ? 5 : 2.5)
    }

    /// After a clear a cut house gets a new roof or a new door. The engine has already decided which.
    private func relinkHouses() {
        for index in 0..<64 {
            houses[index]?.setLink(state.link[index])
        }
    }

    private func finishIfOver(after delay: TimeInterval) {
        guard state.over != 0 else { return }
        if state.over == 2 {
            run(.sequence([.wait(forDuration: delay), .run { [weak self] in
                guard let self = self else { return }
                self.onEnd?(self.state)
            }]))
            return
        }
        // Lost: the windows go dark from the top street down, then the revive offer.
        for index in 0..<64 {
            let wait = delay + Double(index >> 3) * 0.07 + Double(index & 7) * 0.012
            houses[index]?.run(.sequence([.wait(forDuration: wait), .run { [weak self] in self?.houses[index]?.goDark() }]))
        }
        run(.sequence([
            .wait(forDuration: delay), .run { [weak self] in self?.onSound?("fail") },
            .wait(forDuration: 1), .run { [weak self] in
                guard let self = self else { return }
                self.onEnd?(self.state)
            }
        ]))
    }

    // MARK: Helpers. Each returns false when it did nothing, so the counter only goes down when it worked.

    @discardableResult
    func undo() -> Bool {
        guard let old = previous, state.over == 0 else { return false }
        previous = nil
        state = old
        rebuild(animated: false)
        return true
    }

    @discardableResult
    func newSet() -> Bool {
        guard state.over == 0 else { return false }
        previous = nil
        state = RowhouseEngine.van(state).state
        showTray(animated: true)
        onSound?("unlock")
        onState?(state)
        finishIfOver(after: 0.4)
        return true
    }

    /// Told to the outside after the crane has worked, so the counter can go down.
    var onCraneUsed: (() -> Void)?

    private func useCrane(at index: Int) {
        previous = nil
        let result = RowhouseEngine.crane(state, cell: index)
        liftAway(result.events.cleared)
        state = result.state
        onSound?("unlock")
        onCraneUsed?()
        onState?(state)
        finishIfOver(after: 0.5)
    }

    func revive() {
        previous = nil
        let result = RowhouseEngine.revive(state)
        let gone = result.events.cleared
        for index in 0..<64 where !gone.contains(index) { houses[index]?.goLight() }
        liftAway(gone)
        state = result.state
        onSound?("unlock")
        showTray(animated: true)
        relinkHouses()
        onState?(state)
        finishIfOver(after: 0.5)
    }

    private func liftAway(_ indices: [Int]) {
        for index in indices {
            guard let node = houses[index] else { continue }
            houses[index] = nil
            node.zPosition = 20
            let up = SKAction.group([.moveBy(x: 0, y: 260, duration: 0.52), .fadeOut(withDuration: 0.52)])
            up.timingMode = .easeIn
            node.run(.sequence([.wait(forDuration: Double(index & 7) * 0.03), up, .removeFromParent()]))
        }
        run(.sequence([.wait(forDuration: 0.05), .run { [weak self] in
            self?.relinkHouses()
            for index in 0..<64 { self?.showMailbox(index) }
            self?.showTray(animated: false)
        }]))
    }

    /// Plans on a background thread, then shows the first move until the next touch.
    func showHint() {
        let current = state
        Task { @MainActor [weak self] in
            let plan = await Task.detached(priority: .userInitiated) { RowhousePlanner.safePlan(current) }.value
            guard let self = self, self.state == current, let move = plan?.first, let piece = current.tray[move.slot] else { return }
            self.clearHint()
            let shape = RowhouseEngine.shapes[piece.s]
            let node = self.pieceNode(piece, size: self.cell, light: 0)
            node.name = "hint"
            node.alpha = 0.68
            node.zPosition = 10
            node.position = CGPoint(
                x: self.boardOrigin.x + (CGFloat(move.column) + CGFloat(shape.width) / 2) * self.cell,
                y: self.boardOrigin.y + (8 - CGFloat(move.row) - CGFloat(shape.height) / 2) * self.cell
            )
            node.run(.repeatForever(.sequence([.fadeAlpha(to: 0.82, duration: 0.6), .fadeAlpha(to: 0.54, duration: 0.6)])))
            self.houseLayer.addChild(node)
            self.onSound?("hint")
        }
    }

    private func clearHint() {
        houseLayer.childNode(withName: "hint")?.removeFromParent()
    }

    // MARK: Effects

    private func message(_ kind: String, _ number: Int, after delay: TimeInterval, sound: String? = nil) {
        run(.sequence([.wait(forDuration: delay), .run { [weak self] in
            if let sound = sound { self?.onSound?(sound) }
            self?.onMessage?(kind, number)
        }]))
    }

    /// Six sparks per house in the house colour, one in three a star. Shared textures, so this stays one draw call.
    private func sparks(at index: Int, colour: Int) {
        let start = middle(index)
        for k in 0..<6 {
            let spark = SKSpriteNode(imageNamed: k % 3 == 0 ? "fx_star" : "fx_chip")
            spark.size = CGSize(width: 9, height: 9)
            spark.color = k % 3 == 0 ? SKColor(red: 1, green: 0.94, blue: 0.69, alpha: 1) : HouseColour.spark(colour)
            spark.colorBlendFactor = 1
            spark.position = start
            effectLayer.addChild(spark)
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let speed = CGFloat.random(in: 52...156)
            let life = Double.random(in: 0.6...0.9)
            let vx = cos(angle) * speed
            let vy = sin(angle) * speed + 60
            let path = SKAction.customAction(withDuration: life) { node, time in
                node.position = CGPoint(x: start.x + vx * time, y: start.y + vy * time - 210 * time * time)
            }
            spark.run(.sequence([
                .group([path, .rotate(byAngle: CGFloat.random(in: -7...7), duration: life), .fadeOut(withDuration: life)]),
                .removeFromParent()
            ]))
        }
    }

    private func confetti() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for k in 0..<90 {
            let piece = SKSpriteNode(imageNamed: "fx_chip")
            piece.size = CGSize(width: 11, height: 7)
            piece.color = HouseColour.confetti[k % HouseColour.confetti.count]
            piece.colorBlendFactor = 1
            piece.position = CGPoint(x: CGFloat.random(in: 0...size.width), y: size.height + CGFloat.random(in: 10...160))
            effectLayer.addChild(piece)
            let life = Double.random(in: 1.7...2.4)
            let fall = SKAction.moveBy(x: CGFloat.random(in: -60...60), y: -size.height - 180, duration: life)
            fall.timingMode = .easeIn
            piece.run(.sequence([
                .group([fall, .repeat(.sequence([.scaleY(to: -1, duration: 0.2), .scaleY(to: 1, duration: 0.2)]), count: 5)]),
                .removeFromParent()
            ]))
        }
    }

    private func shake(_ strength: CGFloat) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for layer in [boardLayer, houseLayer] {
            layer.removeAction(forKey: "shake")
            layer.position = .zero
            let steps = (0..<6).map { step -> SKAction in
                let left = strength * CGFloat(6 - step) / 6
                return .move(to: CGPoint(x: CGFloat.random(in: -left...left), y: CGFloat.random(in: -left...left)), duration: 0.03)
            }
            layer.run(.sequence(steps + [.move(to: .zero, duration: 0.03)]), withKey: "shake")
        }
    }
}

enum RowhouseHaptic {
    case tick, light, soft, medium, double
}

private extension SKAction {
    /// easeOutBack: past the goal by about 8%, then back.
    static func bouncyScale(to scale: CGFloat, duration: TimeInterval) -> SKAction {
        let up = SKAction.scale(to: scale * 1.08, duration: duration * 0.62)
        up.timingMode = .easeOut
        let settle = SKAction.scale(to: scale, duration: duration * 0.38)
        settle.timingMode = .easeInEaseOut
        return .sequence([up, settle])
    }

    /// Damped sine, 16% at the start, 300 ms. The node's origin is on the ground, so the house squashes downwards.
    static func squash() -> SKAction {
        return .sequence([
            .group([.scaleX(to: 1.13, duration: 0.07), .scaleY(to: 0.87, duration: 0.07)]),
            .group([.scaleX(to: 0.95, duration: 0.09), .scaleY(to: 1.05, duration: 0.09)]),
            .group([.scaleX(to: 1, duration: 0.14), .scaleY(to: 1, duration: 0.14)])
        ])
    }
}
