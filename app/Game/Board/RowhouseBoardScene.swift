import SpriteKit
import UIKit

/// The board, the string of bulbs, the tray, and everything that moves on them. The rules live in RowhouseEngine;
/// this class only shows what the engine returns. Numbers come from GAME-DESIGN.md sections 6 and 9, tokens.json and game.js.
/// Effects (clears, words, bulbs, party, end) are in RowhouseBoardScene+Effects.swift.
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
    /// party, night, nightSoon, morning.
    var onMessage: ((String, Int) -> Void)?
    /// A cat, lantern, letter, snow or coin leaves the board: picture, goal ("cat", "lantern", "mail", "snow", "coins"),
    /// start point in the SKView's own coordinates (UIKit, top left). The SwiftUI layer flies it to its counter.
    var onFly: ((String, String, CGPoint) -> Void)?
    /// Told to the outside after the crane has worked, so the counter can go down.
    var onCraneUsed: (() -> Void)?
    /// Houses the last crane took away, read by onCraneUsed for the VoiceOver "Lifted N houses".
    private(set) var lastCraneLift = 0
    /// After every layout: the three tray slots in the SKView's own coordinates (top left), for VoiceOver.
    var onLayout: (([CGRect]) -> Void)?
    /// After every layout: the board with its stone frame (8 points around the cells) in the SKView's own coordinates (top left).
    var onBoardFrame: ((CGRect) -> Void)?
    /// True while the held piece would fill a line where it is now; false again when it no longer would or is let go.
    var onLinePreview: ((Bool) -> Void)?

    private(set) var state: RowhouseState
    private(set) var previous: RowhouseState?
    let level: RowhouseLevel
    /// Window light: candle, moon, rose, mint, aurora or glass.
    var skin = "candle"
    /// Settings: "Lift houses high above my finger". Off: 26 points instead of 58.
    var liftsHigh = true
    /// While true the next tap on a house is the crane.
    var isPickingForCrane = false {
        didSet { showCraneFrame() }
    }

    // MARK: Layout (read by the effects extension)

    var cell: CGFloat = 45
    /// Bottom left corner of the 8 x 8 field.
    var boardOrigin = CGPoint.zero
    var trayFrame = CGRect.zero
    /// Top edge of the string of bulbs.
    var bulbTop: CGFloat = 0

    let boardLayer = SKNode()
    let bulbLayer = SKNode()
    let houseLayer = SKNode()
    let trayLayer = SKNode()
    let effectLayer = SKNode()
    let dragLayer = SKNode()
    let particles = BoardParticles()
    private let boardPicture = SKSpriteNode(imageNamed: "board_base")
    var trayPlate: SKNode?
    var craneFrame: SKShapeNode?

    var houses: [HouseNode?] = [HouseNode?](repeating: nil, count: 64)
    var mailboxes: [Int: SKNode] = [:]
    private var ghost: SKNode?
    private var lineGlow: SKNode?
    /// Last value sent through onLinePreview.
    private var isLinePreviewShown = false
    var isBuilt = false
    var bulbOn: [SKSpriteNode] = []
    var moonLit: SKNode?
    var moonGlow: SKSpriteNode?

    // What the tray shows now, so it is rebuilt only when it changes (performance rule 4). Kept by showTray.
    var trayShown: [RowhousePiece?] = [nil, nil, nil]
    var trayFits: [Bool] = [true, true, true]
    var trayNight = false
    var trayCell: CGFloat = 0

    var isCalm: Bool { return UIAccessibility.isReduceMotionEnabled }

    private struct ActiveDrag {
        let slot: Int
        let piece: RowhousePiece
        let shape: RowhouseEngine.Shape
        let node: SKNode
        let touch: UITouch
        let start: CGPoint
        /// UITouch.timestamp, the same clock as ProcessInfo.systemUptime.
        let startedAt: TimeInterval
        /// Tray size divided by 1.03 board size: where the grow starts.
        let startScale: CGFloat
        /// Seconds since pick up, for the 170 ms grow.
        var age: TimeInterval = 0
        /// True once the finger has moved 6 points or rested 180 ms. A short tap never places a piece.
        var isDragging = false
        /// True once the finger has travelled half a cell. Before that the piece never snaps, so press, hold
        /// and release in the tray places nothing (R03-10-018).
        var hasTravelled = false
        var target: CGPoint
        var place: (row: Int, column: Int)?
        var lineCount = 0
    }

    private var drag: ActiveDrag?
    /// A hint is being worked out.
    var isHintRunning = false
    /// The tray slot whose piece is in the player's hand, if any.
    var draggedSlot: Int? { return drag?.slot }
    private var lastTime: TimeInterval = 0
    /// Goes up on undo, so icons whose flight was scheduled before it are not sent to the counters.
    var flyEra = 0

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

    /// Set by RowhouseSceneView. The pause starts only after the board is on screen: a board that is
    /// paused before its first frames would stay empty (plain gray).
    /// Set by the play screen's model. The practice boards of the onboarding keep the old way (after the animation).
    var reportsEndAtOnce = false
    var wantsPause = false {
        didSet { applyPause() }
    }
    private(set) var drawnFrames = 0
    /// Called once, when the board is really on screen.
    var onFirstDraw: (() -> Void)?

    private func applyPause() {
        // R01 B-041: a card or a pause puts the held piece back, so nothing lands behind it.
        if wantsPause { cancelDrag() }
        let pause = wantsPause && drawnFrames >= 3
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-preview") { NSLog("[DIAG] scene applyPause wants=%@ drawn=%d pause=%@", String(wantsPause), drawnFrames, String(pause)) }
        #endif
        if isPaused != pause { isPaused = pause }
    }

    override func didFinishUpdate() {
        super.didFinishUpdate()
        if drawnFrames < 3 {
            drawnFrames += 1
            if drawnFrames == 3 {
                onFirstDraw?()
                onFirstDraw = nil
            }
        }
        if wantsPause { applyPause() }
    }

    override func didMove(to view: SKView) {
        // A second finger is ignored.
        view.isMultipleTouchEnabled = false
        #if DEBUG
        // R01 review tooling (ReviewTools.swift): the newest board on screen, for -autoplay and -perflog.
        ReviewRobot.noteBoard(self)
        #endif
        guard !isBuilt else { return }
        isBuilt = true
        // ignoresSiblingOrder is on: layers 1000 apart, houses inside by index (lower streets in front).
        for (index, layer) in [boardLayer, bulbLayer, houseLayer, trayLayer, effectLayer, dragLayer].enumerated() {
            layer.zPosition = CGFloat(index * 1000)
            addChild(layer)
        }
        particles.node.zPosition = 500
        effectLayer.addChild(particles.node)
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

    /// layout() in game.js: bulbs 24, board 8 cells + 16, 4 gap, tray 84 to 128. The cell is the largest that fits both ways.
    /// Spare height goes above the bulbs, between board and tray, and under the tray, as in the prototype.
    private func layout() {
        let scale: CGFloat = view?.contentScaleFactor ?? 3
        // R01 B-013: 92 for the tray and 8 of air under it, so a 4 high piece and the helper badges have room.
        let fixed: CGFloat = 24 + 16 + 4 + 92 + 8
        let fromWidth: CGFloat = (size.width - 30) / 8
        let fromHeight: CGFloat = (size.height - fixed) / 8
        cell = max(24, floor(min(fromWidth, fromHeight) * scale) / scale)
        let side: CGFloat = cell * 8
        let spare: CGFloat = max(0, size.height - fixed - side)
        let trayHeight: CGFloat = 92 + min(36, spare * 0.6)
        let rest: CGFloat = max(0, spare - (trayHeight - 92))
        bulbTop = size.height - rest * 0.45
        boardOrigin = CGPoint(x: floor((size.width - side) / 2), y: bulbTop - 24 - 8 - side)
        let trayTop: CGFloat = boardOrigin.y - 8 - 4 - rest * 0.3
        trayFrame = CGRect(x: 8, y: trayTop - trayHeight, width: size.width - 16, height: trayHeight)
        // board_base.png: 8 cells + 8 points of stone on every side + 14 points of shadow around it, drawn for a 51 point cell.
        let picture: CGFloat = 51 * 8 + 16 + 28
        let ratio: CGFloat = (side + 16) / (51 * 8 + 16)
        boardPicture.size = CGSize(width: picture * ratio, height: (picture + 10) * ratio)
        boardPicture.position = CGPoint(x: boardOrigin.x + side / 2, y: boardOrigin.y + side / 2 - 5 * ratio)
        buildTrayPlate()
        buildBulbs()
        showCraneFrame()
        var slots: [CGRect] = []
        for slot in 0..<3 {
            slots.append(CGRect(
                x: 12 + slotSpan * CGFloat(slot), y: size.height - trayFrame.maxY,
                width: slotSpan, height: trayFrame.height))
        }
        onLayout?(slots)
        onBoardFrame?(CGRect(
            x: boardOrigin.x - 8, y: size.height - (boardOrigin.y + side + 8),
            width: side + 16, height: side + 16))
    }

    /// Tells the outside when a line preview starts or ends.
    func reportLinePreview(_ isOn: Bool) {
        guard isOn != isLinePreviewShown else { return }
        isLinePreviewShown = isOn
        onLinePreview?(isOn)
    }

    // MARK: Points and cells

    /// Middle of the bottom edge of a cell. Houses stand on it, so squash works from the ground up.
    func ground(_ index: Int) -> CGPoint {
        return CGPoint(
            x: boardOrigin.x + (CGFloat(index & 7) + 0.5) * cell,
            y: boardOrigin.y + CGFloat(7 - (index >> 3)) * cell
        )
    }

    func middle(_ index: Int) -> CGPoint {
        let point: CGPoint = ground(index)
        return CGPoint(x: point.x, y: point.y + cell / 2)
    }

    private func cellIndex(at point: CGPoint) -> Int? {
        let column = Int(floor((point.x - boardOrigin.x) / cell))
        let row = 7 - Int(floor((point.y - boardOrigin.y) / cell))
        guard (0..<8).contains(column), (0..<8).contains(row) else { return nil }
        return row * 8 + column
    }

    /// Centre of a piece whose top left cell is at row, column.
    func pieceCentre(_ shape: RowhouseEngine.Shape, row: Int, column: Int) -> CGPoint {
        return CGPoint(
            x: boardOrigin.x + (CGFloat(column) + CGFloat(shape.width) / 2) * cell,
            y: boardOrigin.y + (8 - CGFloat(row) - CGFloat(shape.height) / 2) * cell
        )
    }

    // MARK: Showing a state

    /// Puts the whole state on the screen at once. Used at the start, after undo, crane, new set and revive.
    func rebuild(animated: Bool) {
        cancelDrag()
        houseLayer.removeAllChildren()
        ghost = nil
        lineGlow = nil
        reportLinePreview(false)
        mailboxes.removeAll()
        houses = [HouseNode?](repeating: nil, count: 64)
        let calm: Bool = isCalm
        for index in 0..<64 {
            showMailbox(index)
            guard state.col[index] != RowhouseEngine.empty else { continue }
            let node: HouseNode = addHouse(index, from: state)
            if animated && !calm {
                // Board builds column by column, bottom up: 300 ms, 28 ms per column.
                node.setScale(0.001)
                let order: Double = Double(index & 7) * 0.028 + Double(7 - (index >> 3)) * 0.026
                node.run(.sequence([.wait(forDuration: 0.06 + order), .boardBackScale(from: 0.001, to: 1, duration: 0.3)]))
            }
        }
        updateBulbs(animated: false)
        showTray(animated: animated, force: true)
        updateWindows(animated: false)
        onState?(state)
    }

    @discardableResult
    func addHouse(_ index: Int, from source: RowhouseState) -> HouseNode {
        houses[index]?.removeFromParent()
        let node = HouseNode(
            colour: source.col[index], link: source.link[index], index: index, size: cell, skin: skin,
            isSnowy: source.snow[index] != 0, item: source.item[index]
        )
        node.position = ground(index)
        node.zPosition = CGFloat(index)
        houseLayer.addChild(node)
        houses[index] = node
        return node
    }

    /// By day a window is lit when its fixed number is below meter x 0.85, so the town brightens as the player does well.
    func updateWindows(animated: Bool) {
        let share: Double = Double(state.night != 0 ? 100 : state.meter) / 100 * 0.85
        for index in 0..<64 {
            guard let node = houses[index] else { continue }
            let isLit: Bool = state.night != 0 || WindowNumber.value(index * 7 + 3) < share
            node.setLight(isLit ? 1 : 0, night: state.night != 0, duration: animated ? 0.33 : 0)
        }
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drag == nil, state.over == 0, let touch = touches.first else { return }
        let point: CGPoint = touch.location(in: self)
        clearHint()
        if isPickingForCrane {
            isPickingForCrane = false
            if let index = cellIndex(at: point), state.col[index] != RowhouseEngine.empty, state.col[index] != RowhouseEngine.park {
                useCrane(at: index)
            } else {
                onState?(state) // the crane is put away; the helper bar follows
            }
            return
        }
        // Anywhere in a third of the tray, a little above and below it too.
        guard point.y >= trayFrame.minY - 6, point.y <= trayFrame.maxY + 10 else { return }
        let slot: Int = min(2, max(0, Int(floor((point.x - 12) / slotSpan))))
        guard let piece = state.tray[slot], let holder = trayLayer.childNode(withName: "slot\(slot)") else { return }
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        let big: CGFloat = cell * BoardTokens.dragScale
        let node: SKNode = pieceNode(piece, size: big, light: state.night != 0 ? 1 : 0)
        let startScale: CGFloat = traySize(shape) / big
        node.position = holder.position
        node.setScale(startScale)
        // One soft plum shadow under the whole piece, 10 points down.
        node.addChild(softShadow(shape, size: big))
        dragLayer.addChild(node)
        holder.isHidden = true
        drag = ActiveDrag(
            slot: slot, piece: piece, shape: shape, node: node, touch: touch,
            start: point, startedAt: touch.timestamp, startScale: startScale, target: node.position, place: nil)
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
            let point: CGPoint = active.touch.location(in: self)
            let hasMoved: Bool = hypot(point.x - active.start.x, point.y - active.start.y) > 24
            cancelDrag()
            if hasMoved {
                onSound?("no_fit")
                onHaptic?(.soft)
            } else {
                wiggle(active.slot)
            }
        }
    }

    /// A phone call or a system gesture: the piece goes back to the tray.
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelDrag()
    }

    /// aimDrag in game.js. The piece moves 1.14 times the finger's way and floats 58 points above it,
    /// so every corner is in reach and in sight. Ghost: the nearest legal place within 1.05 cells.
    private func aim(at point: CGPoint) {
        guard var active = drag else { return }
        let lift: CGFloat = liftsHigh ? BoardTokens.lift : BoardTokens.lowLift
        let height: CGFloat = CGFloat(active.shape.height) * cell
        let width: CGFloat = CGFloat(active.shape.width) * cell
        let x: CGFloat = active.start.x + (point.x - active.start.x) * BoardTokens.gain
        // The finger may leave the view (top bar, helper bar): the piece stays inside it.
        let finger: CGPoint = CGPoint(x: point.x, y: min(size.height, max(0, point.y)))
        let y: CGFloat = active.start.y + (finger.y - active.start.y) * BoardTokens.gain
        let shown: CGFloat = height * BoardTokens.dragScale
        let lowest: CGFloat = shown / 2
        let highest: CGFloat = max(lowest, size.height - shown / 2)
        active.target = CGPoint(
            x: min(size.width + cell * 0.4 - width / 2, max(width / 2 - cell * 0.4, x)),
            y: min(highest, max(lowest, y + lift + height / 2))
        )

        let travel: CGFloat = hypot(point.x - active.start.x, point.y - active.start.y)
        if travel >= 6 || ProcessInfo.processInfo.systemUptime - active.startedAt > 0.18 {
            active.isDragging = true
        }
        if travel >= cell * 0.5 {
            active.hasTravelled = true
        }

        // Row and column of the top left corner, with fractions. canPlace runs for at most four cells.
        let column: CGFloat = (active.target.x - width / 2 - boardOrigin.x) / cell
        let row: CGFloat = (boardOrigin.y + cell * 8 - active.target.y - height / 2) / cell
        var best: (row: Int, column: Int)?
        var distance: CGFloat = BoardTokens.magnet
        if active.isDragging && active.hasTravelled {
            let firstRow = Int(floor(row))
            let firstColumn = Int(floor(column))
            for r in firstRow...(firstRow + 1) {
                for c in firstColumn...(firstColumn + 1) {
                    let q: CGFloat = hypot(CGFloat(r) - row, CGFloat(c) - column)
                    if q < distance && RowhouseEngine.canPlace(state, slot: active.slot, row: r, column: c) {
                        distance = q
                        best = (row: r, column: c)
                    }
                }
            }
        }
        let hasChanged: Bool = best?.row != active.place?.row || best?.column != active.place?.column
        active.place = best
        drag = active
        if hasChanged { showGhost() }
    }

    /// The ghost: real tiles at 35%, one white outline around the whole piece. If the drop would fill a line,
    /// every window of that line lights up now and a gold frame appears.
    private func showGhost() {
        ghost?.removeFromParent()
        lineGlow?.removeFromParent()
        ghost = nil
        lineGlow = nil
        // Whatever path this takes, the outside hears whether a line would light up now.
        defer { reportLinePreview((drag?.place != nil) && (drag?.lineCount ?? 0) > 0) }
        updateWindows(animated: true)
        guard var active = drag else { return }
        guard let place = active.place else {
            if active.lineCount > 0 { setPieceLight(active.node, state.night != 0 ? 1 : 0) }
            active.lineCount = 0
            drag = active
            return
        }
        let lines: RowhouseEngine.Lines = RowhouseEngine.preview(state, slot: active.slot, row: place.row, column: place.column)
        let isClear: Bool = lines.count > 0
        if isClear != (active.lineCount > 0) {
            setPieceLight(active.node, isClear || state.night != 0 ? 1 : 0)
        }
        active.lineCount = lines.count
        drag = active

        let holder = SKNode()
        holder.position = pieceCentre(active.shape, row: place.row, column: place.column)
        holder.zPosition = 70
        let tiles: SKNode = pieceNode(active.piece, size: cell, light: isClear || state.night != 0 ? 1 : 0)
        tiles.alpha = 0.35
        holder.addChild(tiles)
        let outline = SKShapeNode(path: outlinePath(active.shape))
        outline.strokeColor = SKColor(white: 1, alpha: 0.92)
        outline.lineWidth = 2.2
        outline.lineCap = .round
        outline.zPosition = 1
        holder.addChild(outline)
        houseLayer.addChild(holder)
        ghost = holder

        guard isClear else {
            onHaptic?(.tick)
            return
        }
        onHaptic?(.light)
        let glow = SKNode()
        glow.zPosition = 69
        for line in lines.rows + lines.columns.map({ (c: Int) -> Int in c + 8 }) {
            let frame = SKShapeNode(rect: lineFrame(line).insetBy(dx: 1, dy: 1), cornerRadius: 8)
            frame.strokeColor = SKColor(red: 1, green: 0.886, blue: 0.478, alpha: 1)
            frame.fillColor = SKColor(red: 1, green: 0.824, blue: 0.431, alpha: 0.14)
            frame.lineWidth = 3
            glow.addChild(frame)
            for index in RowhouseEngine.lineCells(line) {
                houses[index]?.setLight(1, night: state.night != 0, duration: 0.12)
            }
        }
        if !isCalm {
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.5, duration: 0.35), .fadeAlpha(to: 1, duration: 0.35)])))
        }
        houseLayer.addChild(glow)
        lineGlow = glow
    }

    #if DEBUG
    /// -preview -screen drag only (PreviewRouter): a piece held over the board, a little above and right of its ghost,
    /// with the ghost and the line glow of showGhost(). No touch and no drag state: the next real touch clears it.
    func previewLift(slot askedSlot: Int, row askedRow: Int, column askedColumn: Int) {
        // The picture (13_drag_preview) wants the held piece over a lit street with room around it:
        // among the places that light a line, the one whose lifted piece covers the fewest houses wins.
        let picked: (slot: Int, row: Int, column: Int) = previewPlace(
            fallback: (slot: askedSlot, row: askedRow, column: askedColumn))
        let slot: Int = picked.slot
        let row: Int = picked.row
        let column: Int = picked.column
        guard isBuilt, drag == nil, state.tray.indices.contains(slot), let piece = state.tray[slot],
              RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) else { return }
        ghost?.removeFromParent()
        lineGlow?.removeFromParent()
        dragLayer.childNode(withName: "previewLift")?.removeFromParent()
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        let lines: RowhouseEngine.Lines = RowhouseEngine.preview(state, slot: slot, row: row, column: column)
        let isClear: Bool = lines.count > 0
        let light: CGFloat = isClear || state.night != 0 ? 1 : 0
        let centre: CGPoint = pieceCentre(shape, row: row, column: column)

        let holder = SKNode()
        holder.position = centre
        holder.zPosition = 70
        let tiles: SKNode = pieceNode(piece, size: cell, light: light)
        tiles.alpha = 0.35
        holder.addChild(tiles)
        let outline = SKShapeNode(path: outlinePath(shape))
        outline.strokeColor = SKColor(white: 1, alpha: 0.92)
        outline.lineWidth = 2.2
        outline.lineCap = .round
        outline.zPosition = 1
        holder.addChild(outline)
        houseLayer.addChild(holder)
        ghost = holder

        if isClear {
            let glow = SKNode()
            glow.zPosition = 69
            for line in lines.rows + lines.columns.map({ (c: Int) -> Int in c + 8 }) {
                let frame = SKShapeNode(rect: lineFrame(line).insetBy(dx: 1, dy: 1), cornerRadius: 8)
                frame.strokeColor = SKColor(red: 1, green: 0.886, blue: 0.478, alpha: 1)
                frame.fillColor = SKColor(red: 1, green: 0.824, blue: 0.431, alpha: 0.14)
                frame.lineWidth = 3
                glow.addChild(frame)
                for index in RowhouseEngine.lineCells(line) {
                    houses[index]?.setLight(1, night: state.night != 0, duration: 0)
                }
            }
            houseLayer.addChild(glow)
            lineGlow = glow
        }

        let big: CGFloat = cell * BoardTokens.dragScale
        let node: SKNode = pieceNode(piece, size: big, light: light)
        node.name = "previewLift"
        // Held a little less than half a cell above its ghost, so it reads as in the hand (not placed),
        // with a darker plum shadow that falls onto the ghost.
        let lift: CGFloat = (cell * 0.42).rounded()
        node.addChild(softShadow(shape, size: big, alpha: 0.5, drop: lift * 0.7 + 6))
        node.position = CGPoint(x: centre.x, y: centre.y + lift)
        node.zRotation = 0
        dragLayer.addChild(node)
        reportLinePreview(isClear)
        trayLayer.childNode(withName: "slot\(slot)")?.isHidden = true
    }

    /// -preview only: the place for previewLift. Lines lit count most (a row a little more than a column),
    /// then the fewest houses under the lifted piece (its cells one row up). Without any line: the fallback.
    private func previewPlace(fallback: (slot: Int, row: Int, column: Int)) -> (slot: Int, row: Int, column: Int) {
        var best: (slot: Int, row: Int, column: Int)?
        var bestScore: Int = Int.min
        for slot in state.tray.indices {
            guard let piece = state.tray[slot] else { continue }
            let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
            for row in 0..<8 {
                for column in 0..<8 where RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) {
                    let lines: RowhouseEngine.Lines = RowhouseEngine.preview(state, slot: slot, row: row, column: column)
                    guard lines.count > 0 else { continue }
                    var covered: Int = 0
                    for part in shape.cells {
                        let r: Int = row + part.row - 1
                        let c: Int = column + part.column
                        guard (0..<8).contains(r), (0..<8).contains(c) else { continue }
                        if state.col[r * 8 + c] != RowhouseEngine.empty { covered += 1 }
                    }
                    let score: Int = lines.count * 100 + lines.rows.count * 10 - covered * 8 + (row > 0 ? 2 : 0)
                    if score > bestScore {
                        bestScore = score
                        best = (slot: slot, row: row, column: column)
                    }
                }
            }
        }
        return best ?? fallback
    }
    #endif

    /// The piece flies back to its place in the tray in 240 ms, with a little overshoot.
    func cancelDrag() {
        guard let active = drag else { return }
        drag = nil
        showGhost()
        let node: SKNode = active.node
        node.removeAllActions()
        let from: CGPoint = node.position
        let fromScale: CGFloat = node.xScale
        let fromAngle: CGFloat = node.zRotation
        let to: CGPoint = trayCentre(active.slot)
        let back = SKAction.boardTween(BoardTokens.back, ease: BoardEase.back) { (moving: SKNode, k: CGFloat) in
            moving.position = CGPoint(x: BoardEase.lerp(from.x, to.x, k), y: BoardEase.lerp(from.y, to.y, k))
            moving.setScale(max(0.01, BoardEase.lerp(fromScale, active.startScale, k)))
            moving.zRotation = BoardEase.lerp(fromAngle, 0, k)
        }
        let slot: Int = active.slot
        node.run(.sequence([back, .run { [weak self] in
            // The same slot may already be in the hand again: then it stays hidden.
            guard let self = self, self.draggedSlot != slot else { return }
            self.trayLayer.childNode(withName: "slot\(slot)")?.isHidden = false
        }, .removeFromParent()]))
    }

    /// wiggle() in game.js: a short tap shakes the piece in the tray, 260 ms.
    private func wiggle(_ slot: Int) {
        guard !isCalm else { return }
        run(.wait(forDuration: BoardTokens.back)) { [weak self] in
            guard let self = self, let holder = self.trayLayer.childNode(withName: "slot\(slot)") else { return }
            let base: CGPoint = self.trayCentre(slot)
            let shake = SKAction.customAction(withDuration: 0.26) { (node: SKNode, elapsed: CGFloat) in
                let u: CGFloat = BoardEase.clamp01(elapsed / 0.26)
                node.position = CGPoint(x: base.x + sin(u * 18) * (1 - u) * 4, y: base.y)
            }
            holder.run(.sequence([shake, .move(to: base, duration: 0)]))
        }
    }

    /// Follow with 55% of the gap per frame at 60 fps, corrected by the real frame time (120 Hz too),
    /// and grow in 170 ms with a small overshoot. The piece stays upright (no lean), straight above its ghost.
    override func update(_ currentTime: TimeInterval) {
        let step: TimeInterval = lastTime == 0 ? 1.0 / 60 : min(0.05, max(0, currentTime - lastTime))
        lastTime = currentTime
        particles.update(CGFloat(step), floor: 0)
        if let waiting = drag, !waiting.isDragging { aim(at: waiting.touch.location(in: self)) }
        guard var active = drag else { return }
        active.age += step
        drag?.age = active.age
        let node: SKNode = active.node
        let grow: CGFloat = BoardEase.clamp01(CGFloat(active.age / BoardTokens.pickUp))
        node.setScale(max(0.01, BoardEase.lerp(active.startScale, 1, BoardEase.back(grow))))
        let part: CGFloat = 1 - pow(1 - BoardTokens.follow, CGFloat(step * 60))
        let dx: CGFloat = active.target.x - node.position.x
        node.position = CGPoint(
            x: node.position.x + dx * part,
            y: node.position.y + (active.target.y - node.position.y) * part)
        if node.zRotation != 0 { node.zRotation = 0 }
    }

    // MARK: One move

    private func drop(_ active: ActiveDrag, row: Int, column: Int) {
        let didLand: Bool = land(
            slot: active.slot, piece: active.piece, shape: active.shape, node: active.node, row: row, column: column)
        if !didLand {
            drag = active
            cancelDrag()
        }
    }

    /// VoiceOver: "Place at street N, position M". The piece flies from its tray slot as if it had been dragged there.
    @discardableResult
    func placeFromTray(slot: Int, row: Int, column: Int) -> Bool {
        guard isBuilt, drag == nil, state.over == 0, !isPickingForCrane, state.tray.indices.contains(slot),
              let piece = state.tray[slot],
              RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) else { return false }
        clearHint()
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        let big: CGFloat = cell * BoardTokens.dragScale
        let node: SKNode = pieceNode(piece, size: big, light: state.night != 0 ? 1 : 0)
        node.position = trayCentre(slot)
        node.setScale(max(0.01, traySize(shape) / big))
        dragLayer.addChild(node)
        let holder: SKNode? = trayLayer.childNode(withName: "slot\(slot)")
        holder?.isHidden = true
        onSound?("pick_up")
        let didLand: Bool = land(slot: slot, piece: piece, shape: shape, node: node, row: row, column: column)
        if !didLand {
            node.removeFromParent()
            holder?.isHidden = false
        }
        return didLand
    }

    /// Ask the engine first, then animate. Returns false, and changes nothing, when the engine says no.
    private func land(slot: Int, piece: RowhousePiece, shape: RowhouseEngine.Shape, node: SKNode, row: Int, column: Int) -> Bool {
        let old: RowhouseState = state
        let result = RowhouseEngine.place(old, slot: slot, row: row, column: column)
        guard let events = result.events else { return false }
        ghost?.removeFromParent()
        lineGlow?.removeFromParent()
        ghost = nil
        lineGlow = nil
        reportLinePreview(false)
        previous = old
        state = result.state

        // The board as it looked between landing and clearing: old houses plus the new piece.
        var landed: RowhouseState = old
        for (q, index) in events.placed.enumerated() {
            landed.col[index] = piece.c
            landed.link[index] = piece.c < RowhouseEngine.lamp
                ? RowhouseEngine.pieceLink(shape, shape.cells[q]) : 0
            landed.item[index] = q == piece.it ? RowhouseEngine.lantern : 0
        }

        // 90 ms flight to the board, ease out.
        node.removeAllActions()
        let from: CGPoint = node.position
        let fromScale: CGFloat = node.xScale
        let fromAngle: CGFloat = node.zRotation
        let to: CGPoint = pieceCentre(shape, row: row, column: column)
        let endScale: CGFloat = 1 / BoardTokens.dragScale
        let fly = SKAction.boardTween(BoardTokens.drop, ease: BoardEase.out) { (moving: SKNode, k: CGFloat) in
            moving.position = CGPoint(x: BoardEase.lerp(from.x, to.x, k), y: BoardEase.lerp(from.y, to.y, k))
            moving.setScale(BoardEase.lerp(fromScale, endScale, k))
            moving.zRotation = BoardEase.lerp(fromAngle, 0, k)
        }
        node.run(.sequence([fly, .removeFromParent()]))

        // Landing: squash from the ground line and dust at the feet of the lowest cells.
        let cleared = Set<Int>(events.cleared)
        for index in events.placed {
            let house: HouseNode = addHouse(index, from: landed)
            if cleared.contains(index) { continue }
            house.alpha = 0
            house.run(.sequence([.wait(forDuration: BoardTokens.drop), .fadeIn(withDuration: 0.01), .boardSquash()]))
            let isLowest: Bool = (index >> 3) == 7 || state.col[index + 8] == RowhouseEngine.empty
            if isLowest {
                let foot: CGPoint = ground(index)
                run(.wait(forDuration: BoardTokens.drop)) { [weak self] in
                    self?.particles.dust(at: foot, width: self?.cell ?? 40)
                }
            }
        }
        onSound?("place")
        onHaptic?(.medium)

        if events.rows.isEmpty && events.cols.isEmpty {
            relinkHouses()
            updateWindows(animated: true)
            let top = CGPoint(x: to.x, y: to.y + CGFloat(shape.height) * cell / 2)
            floatWords(["+\(events.gained)"], at: top, small: true)
        } else {
            clear(events, piece: piece, from: (row: row, column: column), before: landed)
        }
        for index in Set(events.placed + events.mail) { showMailbox(index) }
        updateBulbs(animated: true)
        showTray(animated: events.dealt != 0)
        if events.nightStart != 0 { message("night", 0, after: events.cleared.isEmpty ? 0.25 : 0.7, sound: "night_falls") }
        if events.nightEnd != 0 { message("morning", 0, after: 0.4) }
        if state.pending != 0 && old.pending == 0 && events.nightStart == 0 { message("nightSoon", 0, after: 0.65) }
        onState?(state)
        onMove?(events)
        finishIfOver(after: events.cleared.isEmpty ? 0.52 : 0.95)
        return true
    }

    /// After a clear a cut house gets a new roof or a new door. The engine has already decided which.
    func relinkHouses() {
        for index in 0..<64 {
            houses[index]?.setLink(state.link[index])
        }
    }

    // MARK: Helpers. Each returns false when it did nothing, so the counter only goes down when it worked.

    @discardableResult
    func undo() -> Bool {
        guard let old = previous, state.over == 0 else { return false }
        cancelDrag()
        flyEra += 1
        previous = nil
        state = old
        rebuild(animated: false)
        return true
    }

    @discardableResult
    func newSet() -> Bool {
        guard state.over == 0 else { return false }
        cancelDrag()
        clearHint()
        previous = nil
        state = RowhouseEngine.van(state).state
        showTray(animated: true)
        onSound?("unlock")
        onState?(state)
        finishIfOver(after: 0.4)
        return true
    }

    /// VoiceOver crane (R01 B-051): the same checks and the same useCrane(at:) as a tap on a house.
    /// Returns false, and changes nothing, when the crane is not out or the cell holds no house.
    @discardableResult
    func craneFromAccess(at index: Int) -> Bool {
        guard isBuilt, drag == nil, state.over == 0, isPickingForCrane,
              index >= 0, index < state.col.count,
              state.col[index] != RowhouseEngine.empty, state.col[index] != RowhouseEngine.park else { return false }
        clearHint()
        isPickingForCrane = false
        useCrane(at: index)
        return true
    }

    private func useCrane(at index: Int) {
        cancelDrag()
        previous = nil
        let result = RowhouseEngine.crane(state, cell: index)
        lastCraneLift = result.events.cleared.count
        liftAway(result.events.cleared)
        state = result.state
        for item in result.events.items {
            let picture: String = item.t == "cat" ? "cat_ginger" : "lantern"
            fly(picture, goal: item.t, from: item.i, after: 0)
        }
        onSound?("unlock")
        onCraneUsed?()
        onState?(state)
        shake(3)
        finishIfOver(after: 0.5)
    }

    func revive() {
        cancelDrag()
        previous = nil
        let result = RowhouseEngine.revive(state)
        let gone: [Int] = result.events.cleared
        for index in 0..<64 where !gone.contains(index) { houses[index]?.goLight() }
        liftAway(gone)
        state = result.state
        onSound?("unlock")
        showTray(animated: true)
        relinkHouses()
        onState?(state)
        finishIfOver(after: 0.5)
    }
}
