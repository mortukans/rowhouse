import SpriteKit
import UIKit

/// clearFx, floatText, flyIcon, party, drawBulbs and endSoon of game.js.
extension RowhouseBoardScene {
    // MARK: The string of bulbs

    /// drawBulbs: a sagging wire with 13 bulbs, and the moon at the right end. Built once per layout.
    func buildBulbs() {
        bulbLayer.removeAllChildren()
        bulbOn.removeAll()
        let count: Int = 13
        let outerLeft: CGFloat = boardOrigin.x - 8
        let outerWidth: CGFloat = cell * 8 + 16
        let x0: CGFloat = outerLeft + 8
        let x1: CGFloat = outerLeft + outerWidth - 34
        let wireY: CGFloat = bulbTop - 4
        let step: CGFloat = (x1 - x0) / CGFloat(count)
        let ink = SKColor(red: 0.227, green: 0.145, blue: 0.278, alpha: 1) // #3A2547

        let path = CGMutablePath()
        path.move(to: CGPoint(x: x0 - 6, y: wireY))
        for i in 1...count {
            let a: CGFloat = x0 + step * CGFloat(i)
            path.addQuadCurve(to: CGPoint(x: a, y: wireY), control: CGPoint(x: a - step / 2, y: wireY - 8))
        }
        let wire = SKShapeNode(path: path)
        wire.strokeColor = ink
        wire.lineWidth = 2
        wire.lineCap = .round
        let wireNode: SKNode = flatten(wire)
        wireNode.zPosition = 0
        bulbLayer.addChild(wireNode)

        for i in 0..<count {
            let a: CGFloat = x0 + step * (CGFloat(i) + 0.5)
            let off = SKSpriteNode(imageNamed: "bulb_off")
            off.size = CGSize(width: 36, height: 36) // most of the picture is glow
            off.position = CGPoint(x: a, y: wireY - 10)
            off.zPosition = 1
            bulbLayer.addChild(off)
            let on = SKSpriteNode(imageNamed: "bulb_on")
            on.size = off.size
            on.position = off.position
            on.zPosition = 2
            on.alpha = 0
            bulbLayer.addChild(on)
            bulbOn.append(on)
        }

        let moonCentre = CGPoint(x: outerLeft + outerWidth - 15, y: wireY - 7)
        let glow = SKSpriteNode(imageNamed: "fx_glow")
        glow.size = CGSize(width: 52, height: 52)
        glow.color = SKColor(red: 0.784, green: 0.824, blue: 1, alpha: 1)
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.position = moonCentre
        glow.zPosition = 3
        glow.alpha = 0
        bulbLayer.addChild(glow)
        moonGlow = glow
        let dark: SKNode = moonNode(lit: false)
        dark.position = moonCentre
        dark.zPosition = 4
        bulbLayer.addChild(dark)
        let bright: SKNode = moonNode(lit: true)
        bright.position = moonCentre
        bright.zPosition = 5
        bright.alpha = 0
        bulbLayer.addChild(bright)
        moonLit = bright
        updateBulbs(animated: false)
    }

    /// A dark disc with a crescent, drawn once into a texture.
    private func moonNode(lit: Bool) -> SKNode {
        let night = SKColor(red: 0.169, green: 0.122, blue: 0.278, alpha: 1) // #2B1F47
        let group = SKNode()
        let disc = SKShapeNode(circleOfRadius: 13)
        disc.fillColor = night
        disc.strokeColor = .clear
        disc.lineWidth = 0
        group.addChild(disc)
        let face = SKShapeNode(circleOfRadius: 8.6)
        face.fillColor = lit ? SKColor(red: 1, green: 0.949, blue: 0.722, alpha: 1) : SKColor(red: 0.725, green: 0.667, blue: 0.784, alpha: 1)
        face.strokeColor = .clear
        face.lineWidth = 0
        group.addChild(face)
        let bite = SKShapeNode(circleOfRadius: 7.4)
        bite.fillColor = night
        bite.strokeColor = .clear
        bite.lineWidth = 0
        bite.position = CGPoint(x: 4, y: 2.6)
        group.addChild(bite)
        let node: SKNode = flatten(group)
        node.position = .zero
        return node
    }

    /// The meter as bulbs: one bulb per 1/13 of the evening. The moon lights up when night is near or here.
    func updateBulbs(animated: Bool) {
        let on: CGFloat = CGFloat(state.night != 0 ? 100 : state.meter) / 100 * CGFloat(bulbOn.count)
        for (i, bulb) in bulbOn.enumerated() {
            let light: CGFloat = min(1, max(0, on - CGFloat(i)))
            if animated {
                bulb.run(.fadeAlpha(to: light, duration: 0.33), withKey: "light")
            } else {
                bulb.alpha = light
            }
        }
        let isNear: Bool = state.night != 0 || state.pending != 0
        let target: CGFloat = isNear ? 1 : 0
        for node in [moonLit, moonGlow as SKNode?] {
            guard let node = node else { continue }
            if animated {
                node.run(.fadeAlpha(to: target, duration: 0.5), withKey: "light")
            } else {
                node.alpha = target
            }
        }
    }

    // MARK: Clear

    /// Beam, then every house grows to 120%, hops and goes out, 30 ms later per cell away from the drop,
    /// with six sparks in its colour. Cats, lanterns, letters and snow fly to their counters.
    func clear(_ events: RowhouseEvents, piece: RowhousePiece, from origin: (row: Int, column: Int), before: RowhouseState) {
        let isParty: Bool = !events.parties.isEmpty
        let calm: Bool = isCalm
        let lines: [Int] = events.rows + events.cols.map { (c: Int) -> Int in c + 8 }
        for line in lines { beam(line, calm: calm) }

        let s: CGFloat = cell
        for index in events.cleared {
            guard let node = houses[index] else { continue }
            houses[index] = nil
            let distance: Int = max(abs((index >> 3) - origin.row), abs((index & 7) - origin.column))
            let wait: TimeInterval = Double(distance) * BoardTokens.clearPerCell + (isParty ? 0.26 : 0.06)
            let total: TimeInterval = wait + BoardTokens.clearCell
            node.removeAllActions()
            node.alpha = 1
            node.zPosition = 64 + CGFloat(index)
            node.setLight(1, night: false, duration: 0.05)
            let base: CGPoint = ground(index)
            let column: CGFloat = CGFloat(index & 7)
            let life = SKAction.customAction(withDuration: total) { (house: SKNode, elapsed: CGFloat) in
                let time: TimeInterval = TimeInterval(elapsed)
                var scale: CGFloat = 1
                var hop: CGFloat = 0
                if time < wait {
                    // In a Street Party the whole line dances while it waits.
                    if isParty && !calm { hop = abs(sin(elapsed / 0.085 + column * 0.7)) * s * 0.16 }
                } else {
                    let tt: CGFloat = BoardEase.clamp01(CGFloat((time - wait) / BoardTokens.clearCell))
                    scale = tt < 0.35 ? 1 + tt / 0.35 * 0.2 : 1.2 * (1 - BoardEase.into((tt - 0.35) / 0.65))
                    hop = sin(min(1, tt * 1.4) * .pi) * s * 0.22
                }
                house.setScale(max(0.001, scale))
                // Grow around a point 40% up the house, as the prototype does.
                house.position = CGPoint(x: base.x, y: base.y + hop + s * 0.4 * (1 - scale))
            }
            node.run(.sequence([life, .removeFromParent()]))
            let colour: SKColor = HouseColour.spark(before.col[index])
            let spot: CGPoint = middle(index)
            run(.wait(forDuration: wait + 0.12)) { [weak self] in
                self?.particles.burst(at: spot, colour: colour, count: 6)
            }
        }

        let ice = SKColor(red: 0.902, green: 0.953, blue: 1, alpha: 1) // #E6F3FF
        for index in events.melted {
            houses[index]?.melt()
            let spot = CGPoint(x: middle(index).x, y: middle(index).y + cell * 0.1)
            run(.wait(forDuration: 0.12)) { [weak self] in
                self?.particles.burst(at: spot, colour: ice, count: 9, speed: 100)
            }
            fly("snow_cell", goal: "snow", from: index, after: 0.12)
        }
        let cats: [String] = ["cat_ginger", "cat_black", "cat_white"]
        for (n, item) in events.items.enumerated() {
            let picture: String = item.t == "cat" ? cats[item.i % 3] : "lantern"
            let delay: TimeInterval = 0.14 + Double(n) * 0.08
            fly(picture, goal: item.t, from: item.i, after: delay)
            if item.t == "cat" && n < 2 {
                run(.wait(forDuration: delay)) { [weak self] in self?.onSound?("cat_meow") }
            }
        }
        for (n, index) in events.mail.enumerated() {
            fly("letter", goal: "mail", from: index, after: 0.12 + Double(n) * 0.07)
        }
        if !events.mail.isEmpty {
            run(.wait(forDuration: 0.12)) { [weak self] in self?.onSound?("doorbell") }
        }

        relinkHouses()
        updateWindows(animated: true)
        onSound?("line_clear")
        onHaptic?(.double)
        showScore(events, origin: origin, isParty: isParty)
        if isParty { party(events) }
        shake(lines.count > 1 ? 5 : 2.5)
    }

    /// The beam of light along a line, 560 ms, sine. Reduce Motion: a 200 ms glow.
    private func beam(_ line: Int, calm: Bool) {
        let frame: CGRect = lineFrame(line)
        let isRow: Bool = line < 8
        let sprite = SKSpriteNode(imageNamed: isRow ? "beam_h" : "beam_v")
        sprite.blendMode = .add
        sprite.position = CGPoint(x: frame.midX, y: frame.midY)
        sprite.zPosition = 10
        sprite.alpha = 0
        effectLayer.addChild(sprite)
        let long: CGFloat = cell * 8 + 32
        let s: CGFloat = cell
        let duration: TimeInterval = calm ? BoardTokens.calmBeam : BoardTokens.beam
        let total: CGFloat = CGFloat(duration)
        let shine = SKAction.customAction(withDuration: duration) { (node: SKNode, elapsed: CGFloat) in
            guard let beam = node as? SKSpriteNode else { return }
            let a: CGFloat = sin(BoardEase.clamp01(elapsed / total) * .pi)
            let thickness: CGFloat = calm ? s : s * (0.3 + a)
            beam.alpha = a * (calm ? 0.6 : 0.85)
            beam.size = isRow ? CGSize(width: long, height: thickness) : CGSize(width: thickness, height: long)
        }
        sprite.run(.sequence([shine, .removeFromParent()]))
    }

    // MARK: Points and words

    /// "+points" in gold, then a word (Lovely, Double, Whole block clear...), or the combo on a red plate.
    private func showScore(_ events: RowhouseEvents, origin: (row: Int, column: Int), isParty: Bool) {
        let middleX: CGFloat = boardOrigin.x + 4 * cell
        let row: Int = events.rows.first ?? origin.row
        var y: CGFloat = boardOrigin.y + (8 - CGFloat(row) - 0.5) * cell
        y = min(boardOrigin.y + cell * 8 - 70, max(boardOrigin.y + 50, y))
        let gold = SKColor(red: 1, green: 0.886, blue: 0.478, alpha: 1) // #FFE27A
        floatText("+\(BoardWords.number(events.gained))", at: CGPoint(x: middleX, y: y - 24), size: 30, colour: gold, big: true)
        guard !isParty else { return }
        let count: Int = events.rows.count + events.cols.count
        var word: String?
        if events.sweep != 0 {
            word = BoardWords.sweep
        } else if count > 1 {
            word = BoardWords.multi(count)
        } else if events.combo <= 1 {
            word = BoardWords.nice(state.lines)
        }
        if let word = word {
            floatText(word, at: CGPoint(x: middleX, y: y + 14), size: 26, colour: .white, big: true)
        }
        if events.combo > 1 {
            let size: CGFloat = 24 + CGFloat(min(events.combo, 6)) * 2.4
            floatText(BoardWords.combo(events.combo), at: CGPoint(x: middleX, y: y + (word == nil ? 18 : 48)),
                      size: size, colour: SKColor(red: 1, green: 0.96, blue: 0.9, alpha: 1), big: true, plate: true)
            message("combo", events.combo, after: 0.2, sound: "combo\(min(5, events.combo - 1))")
            run(.wait(forDuration: 0.2)) { [weak self] in self?.onHaptic?(.medium) }
        }
    }

    /// floatText in game.js: big ones pop in with overshoot and rise 26 points, small ones rise 34; all fade after 72%.
    func floatText(_ text: String, at point: CGPoint, size: CGFloat, colour: SKColor, big: Bool, plate: Bool = false) {
        let holder = SKNode()
        let label: SKLabelNode = BoardText.label(text, size: size, colour: colour, rim: !plate)
        label.zPosition = 1
        if plate {
            let back = SKSpriteNode(imageNamed: "sign_red")
            back.centerRect = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)
            // sign_red.png has a clear margin: 12 of 194 points at each side, 43 of 65 points high are the sign.
            back.size = CGSize(width: label.frame.width + 56, height: size * 1.36 * 65 / 43)
            back.position = CGPoint(x: 0, y: -size * 0.1)
            back.zPosition = 0
            holder.addChild(back)
        }
        holder.addChild(label)
        let start = CGPoint(x: min(self.size.width - 60, max(60, point.x)), y: point.y)
        holder.position = start
        holder.zPosition = 300
        holder.zRotation = big ? 0.03 : 0
        holder.setScale(0.001)
        effectLayer.addChild(holder)
        let duration: TimeInterval = big ? BoardTokens.floatText : 0.9
        let total: CGFloat = CGFloat(duration)
        let rise: CGFloat = big ? 26 : 34
        let motion = SKAction.customAction(withDuration: duration) { (node: SKNode, elapsed: CGFloat) in
            let u: CGFloat = BoardEase.clamp01(elapsed / total)
            let scale: CGFloat = big ? (u < 0.22 ? BoardEase.back(u / 0.22) : 1) : min(1, u * 8)
            node.setScale(max(0.001, scale))
            node.alpha = u > 0.72 ? max(0, 1 - (u - 0.72) / 0.28) : 1
            node.position = CGPoint(x: start.x, y: start.y + BoardEase.out(u) * rise)
        }
        holder.run(.sequence([motion, .removeFromParent()]))
    }

    /// "+points" over a piece that filled no line: small and cream.
    func floatWords(_ words: [String], at point: CGPoint, small: Bool) {
        let cream = SKColor(red: 1, green: 0.965, blue: 0.902, alpha: 1)
        for (n, word) in words.enumerated() {
            floatText(word, at: CGPoint(x: point.x, y: point.y + CGFloat(n) * 24), size: small ? 17 : 26, colour: cream, big: !small)
        }
    }

    // MARK: Flying to the counters

    func fly(_ picture: String, goal: String, from index: Int, after delay: TimeInterval) {
        fly(picture, goal: goal, at: middle(index), after: delay)
    }

    /// The SwiftUI layer draws the flight (620 ms on an arc), because the counters live outside the scene.
    func fly(_ picture: String, goal: String, at point: CGPoint, after delay: TimeInterval) {
        let era: Int = flyEra
        run(.wait(forDuration: delay)) { [weak self] in
            guard let self = self, self.view != nil, self.flyEra == era else { return }
            self.onFly?(picture, goal, self.convertPoint(toView: point))
        }
    }

    // MARK: Street Party

    /// party() in game.js: sign and bunting (SwiftUI), 110 pieces of confetti, 5 coins per party that fly.
    private func party(_ events: RowhouseEvents) {
        let count: Int = events.parties.count
        message("party", count, after: 0.2, sound: "street_party")
        let calm: Bool = isCalm
        let from = CGPoint(x: boardOrigin.x + 4 * cell, y: boardOrigin.y + 5 * cell)
        run(.wait(forDuration: 0.2)) { [weak self] in
            guard let self = self else { return }
            self.onHaptic?(.party)
            if !calm {
                self.particles.confetti(count: 110, width: self.size.width, top: self.size.height)
            }
            for k in 0..<(5 * count) {
                self.fly("coin", goal: "coins", at: from, after: Double(k) * 0.06)
            }
        }
    }

    func shake(_ strength: CGFloat) {
        guard !isCalm else { return }
        for layer in [boardLayer, houseLayer, bulbLayer] {
            layer.removeAction(forKey: "shake")
            layer.position = .zero
            var steps: [SKAction] = []
            for step in 0..<6 {
                let left: CGFloat = strength * CGFloat(6 - step) / 6 / 2
                steps.append(.move(to: CGPoint(x: CGFloat.random(in: -left...left), y: CGFloat.random(in: -left...left)), duration: 0.03))
            }
            steps.append(.move(to: .zero, duration: 0.03))
            layer.run(.sequence(steps), withKey: "shake")
        }
    }

    // MARK: The end

    /// Won: tell the outside after the last animation. Lost: the windows go dark from the top street down,
    /// 70 ms per row, then the offer. The fail sound belongs to the play screen (sounds.json: "as the fail panel
    /// slides in"), so it is not played here too.
    func finishIfOver(after delay: TimeInterval) {
        guard state.over != 0 else { return }
        if reportsEndAtOnce {
            // R01 B-001, B-002: a scene action stands still while the board is paused, and a win could get lost in
            // it. The result is told now; the play screen waits for the animation before it shows anything.
            if state.over == 1 { darken(after: delay) }
            onEnd?(state)
            return
        }
        if state.over == 2 {
            run(.wait(forDuration: delay)) { [weak self] in
                guard let self = self else { return }
                self.onEnd?(self.state)
            }
            return
        }
        darken(after: delay)
        run(.sequence([
            .wait(forDuration: delay + 1), .run { [weak self] in
                guard let self = self else { return }
                self.onEnd?(self.state)
            }
        ]))
    }

    private func darken(after delay: TimeInterval) {
        for index in 0..<64 {
            let wait: TimeInterval = delay + Double(index >> 3) * BoardTokens.lightsOutRow + Double(index & 7) * 0.012
            run(.wait(forDuration: wait)) { [weak self] in
                // Paused half way (app left during the lights-out) and then revived: the rest must not go dark any more.
                guard let self = self, self.state.over == 1 else { return }
                self.houses[index]?.goDark()
            }
        }
    }
}

/// strings.en.json "play". The board's own words.
enum BoardWords {
    static let sweep = "Whole block clear"

    static func nice(_ lines: Int) -> String {
        let words: [String] = ["Lovely", "Lights on", "Cozy", "Well built"]
        return words[((lines % 4) + 4) % 4]
    }

    static func multi(_ count: Int) -> String {
        switch min(count, 5) {
        case 2: return "Double"
        case 3: return "Triple"
        case 4: return "Four at once"
        default: return "Whole town"
        }
    }

    static func combo(_ n: Int) -> String {
        return "Combo x\(n)"
    }

    /// 12,430
    static func number(_ value: Int) -> String {
        return PlayNumber.grouped(value)
    }
}
