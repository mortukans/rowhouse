import CoreImage
import SpriteKit
import UIKit

/// The tray, pieces, mailboxes, the ghost outline and the shapes that are drawn once into a texture.
extension RowhouseBoardScene {
    /// A shape drawn once into a texture, so it costs one sprite. Falls back to the shape itself.
    func flatten(_ shape: SKNode) -> SKNode {
        let frame: CGRect = shape.calculateAccumulatedFrame()
        guard let view = view, frame.width > 0, frame.height > 0, let texture = view.texture(from: shape) else { return shape }
        let sprite = SKSpriteNode(texture: texture)
        sprite.size = frame.size
        sprite.position = CGPoint(x: frame.midX, y: frame.midY)
        return sprite
    }

    /// drawTray: the dark plate and three lighter wells.
    func buildTrayPlate() {
        trayPlate?.removeFromParent()
        let group = SKNode()
        let plate = SKShapeNode(rect: trayFrame, cornerRadius: 20)
        plate.fillColor = SKColor(red: 0.118, green: 0.055, blue: 0.212, alpha: 0.62)
        plate.strokeColor = SKColor(red: 1, green: 0.91, blue: 0.8, alpha: 0.3)
        plate.lineWidth = 1.5
        group.addChild(plate)
        let slotWidth: CGFloat = slotSpan
        for k in 0..<3 {
            let well = SKShapeNode(
                rect: CGRect(x: 14 + slotWidth * CGFloat(k), y: trayFrame.minY + 6, width: slotWidth - 4, height: trayFrame.height - 12),
                cornerRadius: 15)
            well.fillColor = SKColor(red: 1, green: 0.863, blue: 0.745, alpha: 0.07)
            well.lineWidth = 0
            well.strokeColor = .clear
            group.addChild(well)
        }
        let node: SKNode = flatten(group)
        node.zPosition = -1
        trayLayer.addChild(node)
        trayPlate = node
    }

    /// Dashed gold frame around the board while the crane waits for a tap.
    func showCraneFrame() {
        craneFrame?.removeFromParent()
        craneFrame = nil
        guard isPickingForCrane, isBuilt else { return }
        let rect = CGRect(x: boardOrigin.x - 1, y: boardOrigin.y - 1, width: cell * 8 + 2, height: cell * 8 + 2)
        let path = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        let frame = SKShapeNode(path: path.copy(dashingWithPhase: 0, lengths: [9, 7]))
        frame.strokeColor = SKColor(red: 1, green: 0.886, blue: 0.478, alpha: 0.95)
        frame.lineWidth = 3
        frame.zPosition = 90
        effectLayer.addChild(frame)
        craneFrame = frame
    }

    func showMailbox(_ index: Int) {
        mailboxes[index]?.removeFromParent()
        mailboxes[index] = nil
        guard state.mail[index] > 0 else { return }
        let isFree: Bool = state.col[index] == RowhouseEngine.empty
        let node = SKNode()
        let picture = SKSpriteNode(imageNamed: isFree ? "mailbox" : "letter")
        let width: CGFloat = cell * (isFree ? 0.88 : 0.5)
        picture.size = CGSize(width: width, height: width)
        picture.position = isFree ? .zero : CGPoint(x: cell * 0.25, y: cell * 0.25)
        node.addChild(picture)
        if state.mail[index] > 1 {
            // A round badge: a white chip sprite tinted, not a shape node.
            let badge = SKSpriteNode(imageNamed: "fx_chip")
            badge.size = CGSize(width: cell * 0.34, height: cell * 0.34)
            badge.color = SKColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
            badge.colorBlendFactor = 1
            badge.position = CGPoint(x: cell * 0.36, y: cell * 0.36)
            let number = SKLabelNode(fontNamed: BoardText.fontName)
            number.text = "\(state.mail[index])"
            number.fontSize = cell * 0.27
            number.fontColor = SKColor(red: 0.64, green: 0.13, blue: 0.19, alpha: 1)
            number.verticalAlignmentMode = .center
            number.zPosition = 0.1
            badge.addChild(number)
            node.addChild(badge)
        }
        node.position = middle(index)
        node.zPosition = CGFloat(index) + 0.7
        houseLayer.addChild(node)
        mailboxes[index] = node
    }

    /// (width - 24) / 3, from x = 12, as trayPos in game.js.
    var slotSpan: CGFloat { return (size.width - 24) / 3 }

    /// Cell size of a piece in the tray: at most 30 points, with air around it in the well. Never under about 26 points
    /// a cell while it still fits its well, so long pieces do not look tiny.
    func traySize(_ shape: RowhouseEngine.Shape) -> CGFloat {
        let high: CGFloat = CGFloat(shape.height)
        let wide: CGFloat = CGFloat(shape.width)
        let fitted: CGFloat = min(
            cell * BoardTokens.trayScaleMax, (trayFrame.height - 24) / high,
            (slotSpan - 14) / wide, 33) // about 32 points a cell in the mockups
        let lowest: CGFloat = min(26, (trayFrame.height - 22) / high, (slotSpan - 6) / wide)
        return max(fitted, lowest)
    }

    /// One soft plum shadow (#140828, 40% by default) for the whole piece, blurred, `drop` points under it.
    /// Drawn around the piece's own middle at `size` points a cell, as pieceNode. 25% read as no shadow at all
    /// over the dark board, so the held piece did not look lifted.
    func softShadow(_ shape: RowhouseEngine.Shape, size: CGFloat, alpha: CGFloat = 0.4, drop: CGFloat = 12) -> SKNode {
        let radius: CGFloat = 10
        let path = CGMutablePath()
        for part in shape.cells {
            let rect = CGRect(
                x: (CGFloat(part.column) - CGFloat(shape.width) / 2) * size,
                y: (CGFloat(shape.height) / 2 - CGFloat(part.row) - 1) * size,
                width: size, height: size)
            path.addRect(rect)
        }
        let fill = SKShapeNode(path: path)
        fill.fillColor = SKColor(red: 0.078, green: 0.031, blue: 0.157, alpha: alpha)
        fill.strokeColor = .clear
        fill.lineWidth = 0
        let blur = SKEffectNode()
        blur.filter = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
        blur.shouldEnableEffects = true
        blur.shouldRasterize = true
        // A clear margin, so the blur is not cut at the edges of the shape.
        let margin = SKSpriteNode(
            color: .clear,
            size: CGSize(width: CGFloat(shape.width) * size + radius * 6, height: CGFloat(shape.height) * size + radius * 6))
        blur.addChild(margin)
        blur.addChild(fill)
        blur.position = CGPoint(x: 0, y: -drop)
        blur.zPosition = -1
        return blur
    }

    func trayCentre(_ slot: Int) -> CGPoint {
        return CGPoint(x: 12 + slotSpan * (CGFloat(slot) + 0.5), y: trayFrame.maxY - (trayFrame.height - 8) / 2 - 1)
    }

    /// Shows the tray. A slot is only rebuilt when its piece changed (performance rule 4): after a normal drop the
    /// other two slots stay as they are and at most get dimmer or brighter. `animated` is a new deal: all three arrive.
    /// `force` redraws everything (start, undo, new layout).
    func showTray(animated: Bool, force: Bool = false) {
        let occupied: [Int] = RowhouseEngine.light(state).occupied
        let isNight: Bool = state.night != 0
        let redrawAll: Bool = force || animated || isNight != trayNight || cell != trayCell
        trayNight = isNight
        trayCell = cell
        let calm: Bool = isCalm
        for slot in 0..<3 {
            let current: RowhousePiece? = slot < state.tray.count ? state.tray[slot] : nil
            var fits = true
            if let shown = current {
                fits = RowhouseEngine.anyFit(occupied, RowhouseEngine.shapes[shown.s])
            }
            let old: SKNode? = trayLayer.childNode(withName: "slot\(slot)")
            if !redrawAll, current != nil, let old = old, trayShown[slot] == current {
                if trayFits[slot] != fits {
                    old.childNode(withName: "piece")?.alpha = fits ? 1 : 0.34
                    trayFits[slot] = fits
                }
                continue
            }
            old?.removeFromParent()
            trayShown[slot] = current
            trayFits[slot] = fits
            guard let piece = current else { continue }
            let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
            let holder = SKNode()
            holder.name = "slot\(slot)"
            holder.position = trayCentre(slot)
            let node: SKNode = pieceNode(piece, size: traySize(shape), light: isNight ? 1 : 0)
            node.name = "piece"
            node.alpha = fits ? 1 : 0.34
            if piece.c == RowhouseEngine.lamp {
                let glow = SKSpriteNode(imageNamed: "fx_glow")
                glow.size = CGSize(width: 92, height: 92)
                glow.color = SKColor(red: 1, green: 0.78, blue: 0.35, alpha: 1)
                glow.colorBlendFactor = 1
                glow.blendMode = .add
                glow.zPosition = -0.5
                holder.addChild(glow)
            }
            holder.addChild(node)
            holder.isHidden = draggedSlot == slot
            trayLayer.addChild(holder)
            if !calm {
                // A slow bob of 1.2 points, as in drawTray.
                let bob = SKAction.moveBy(x: 0, y: 2.4, duration: 2.2)
                bob.timingMode = .easeInEaseOut
                node.position = CGPoint(x: 0, y: -1.2)
                node.run(.sequence([.wait(forDuration: Double(slot) * 0.9), .repeatForever(.sequence([bob, bob.reversed()]))]))
            }
            if animated {
                holder.setScale(0.001)
                holder.run(.sequence([
                    .wait(forDuration: BoardTokens.dealStagger * Double(slot)),
                    .boardBackScale(from: 0.001, to: 1, duration: BoardTokens.deal)
                ]))
            }
        }
    }

    /// A piece drawn around its own middle.
    func pieceNode(_ piece: RowhousePiece, size: CGFloat, light: CGFloat) -> SKNode {
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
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
            // Lower storeys in front.
            house.zPosition = CGFloat(part.row) * 0.01
            node.addChild(house)
        }
        return node
    }

    func setPieceLight(_ node: SKNode, _ light: CGFloat) {
        for child in node.children {
            if let house = child as? HouseNode {
                house.setLight(light, night: state.night != 0, duration: 0.12)
            }
        }
    }

    /// Only the outer edges of the piece, around its own middle: one path, one shape node.
    func outlinePath(_ shape: RowhouseEngine.Shape) -> CGPath {
        let path = CGMutablePath()
        var filled = Set<Int>()
        for part in shape.cells { filled.insert(part.row * 16 + part.column) }
        let s: CGFloat = cell
        for part in shape.cells {
            let left: CGFloat = (CGFloat(part.column) - CGFloat(shape.width) / 2) * s
            let top: CGFloat = (CGFloat(shape.height) / 2 - CGFloat(part.row)) * s
            let right: CGFloat = left + s
            let bottom: CGFloat = top - s
            if !filled.contains((part.row - 1) * 16 + part.column) {
                path.move(to: CGPoint(x: left + 1, y: top - 1))
                path.addLine(to: CGPoint(x: right - 1, y: top - 1))
            }
            if !filled.contains((part.row + 1) * 16 + part.column) {
                path.move(to: CGPoint(x: left + 1, y: bottom + 1))
                path.addLine(to: CGPoint(x: right - 1, y: bottom + 1))
            }
            if part.column == 0 || !filled.contains(part.row * 16 + part.column - 1) {
                path.move(to: CGPoint(x: left + 1, y: top - 1))
                path.addLine(to: CGPoint(x: left + 1, y: bottom + 1))
            }
            if !filled.contains(part.row * 16 + part.column + 1) {
                path.move(to: CGPoint(x: right - 1, y: top - 1))
                path.addLine(to: CGPoint(x: right - 1, y: bottom + 1))
            }
        }
        return path
    }

    func lineFrame(_ line: Int) -> CGRect {
        if line < 8 {
            return CGRect(x: boardOrigin.x, y: boardOrigin.y + CGFloat(7 - line) * cell, width: cell * 8, height: cell)
        }
        return CGRect(x: boardOrigin.x + CGFloat(line - 8) * cell, y: boardOrigin.y, width: cell, height: cell * 8)
    }
}
