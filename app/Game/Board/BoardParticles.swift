import SpriteKit
import UIKit

/// Sparks, dust and confetti, as parts[] in game.js. 340 sprites are made once and reused; `update` only moves them,
/// so nothing is allocated per frame. Shared textures, so the whole pool stays a few draw calls.
final class BoardParticles {
    enum Kind {
        case chip, star, puff, confetti
    }

    private struct Particle {
        var kind: Kind = .chip
        var alive: Bool = false
        var x: CGFloat = 0
        var y: CGFloat = 0
        var vx: CGFloat = 0
        var vy: CGFloat = 0
        /// Points per second squared, downwards.
        var gravity: CGFloat = 0
        var size: CGFloat = 4
        var rotation: CGFloat = 0
        var spin: CGFloat = 0
        var life: CGFloat = 0
        var maxLife: CGFloat = 1
    }

    /// SpriteKit performance rules: at most 340 alive.
    static let capacity: Int = 340

    let node = SKNode()
    private var sprites: [SKSpriteNode] = []
    private var items: [Particle] = []
    private var cursor: Int = 0
    private let chipTexture = SKTexture(imageNamed: "fx_chip")
    private let starTexture = SKTexture(imageNamed: "fx_star")
    private let puffTexture = SKTexture(imageNamed: "fx_puff")
    private let starColour = UIColor(red: 1, green: 0.941, blue: 0.69, alpha: 1)   // #FFF0B0
    private let puffColour = UIColor(red: 0.914, green: 0.851, blue: 0.933, alpha: 1) // #E9D9EE

    init() {
        items = [Particle](repeating: Particle(), count: BoardParticles.capacity)
        sprites.reserveCapacity(BoardParticles.capacity)
        for _ in 0..<BoardParticles.capacity {
            let sprite = SKSpriteNode(texture: chipTexture)
            sprite.isHidden = true
            sprite.colorBlendFactor = 1
            node.addChild(sprite)
            sprites.append(sprite)
        }
    }

    // MARK: Making them

    /// burst() in game.js: six sparks per house, one in three a star. Speed in points per second.
    func burst(at point: CGPoint, colour: UIColor, count: Int, speed: CGFloat = 130) {
        guard count > 0 else { return }
        for k in 0..<count {
            let angle: CGFloat = CGFloat.random(in: 0...(2 * .pi))
            let v: CGFloat = speed * CGFloat.random(in: 0.4...1.2)
            let isStar: Bool = k % 3 == 0
            spawn(
                kind: isStar ? .star : .chip, at: point,
                velocity: CGVector(dx: cos(angle) * v, dy: sin(angle) * v + 60), gravity: 420,
                size: CGFloat.random(in: 2.5...6.1), colour: isStar ? starColour : colour,
                life: CGFloat.random(in: 0.6...0.9), maxLife: 0.9
            )
        }
    }

    /// puff() in game.js: three small clouds of dust at the foot of a house, 420 ms.
    func dust(at foot: CGPoint, width: CGFloat) {
        for _ in 0..<3 {
            spawn(
                kind: .puff,
                at: CGPoint(x: foot.x + CGFloat.random(in: -0.5...0.5) * width, y: foot.y + 2),
                velocity: CGVector(dx: CGFloat.random(in: -30...30), dy: CGFloat.random(in: 0...26)), gravity: 0,
                size: CGFloat.random(in: 3...7), colour: puffColour, life: 0.42, maxLife: 0.42
            )
        }
    }

    /// party() in game.js: confetti from above the top edge, 2.4 s.
    func confetti(count: Int, width: CGFloat, top: CGFloat) {
        guard count > 0 else { return }
        let colours: [UIColor] = HouseColour.confetti
        for k in 0..<count {
            spawn(
                kind: .confetti,
                at: CGPoint(x: CGFloat.random(in: 0...width), y: top + 20 + CGFloat.random(in: 0...180)),
                velocity: CGVector(dx: CGFloat.random(in: -35...35), dy: -CGFloat.random(in: 120...280)), gravity: 60,
                size: CGFloat.random(in: 4...8), colour: colours[k % colours.count], life: 2.4, maxLife: 2.4
            )
        }
    }

    private func spawn(kind: Kind, at point: CGPoint, velocity: CGVector, gravity: CGFloat,
                       size: CGFloat, colour: UIColor, life: CGFloat, maxLife: CGFloat) {
        // A free slot after the cursor; when all 340 are alive the oldest one is taken.
        var slot: Int = cursor
        let count: Int = items.count
        for step in 0..<count {
            let candidate: Int = (cursor + step) % count
            if !items[candidate].alive {
                slot = candidate
                break
            }
        }
        cursor = (slot + 1) % count

        var p = Particle()
        p.kind = kind
        p.alive = true
        p.x = point.x
        p.y = point.y
        p.vx = velocity.dx
        p.vy = velocity.dy
        p.gravity = gravity
        p.size = size
        p.rotation = CGFloat.random(in: 0...6)
        p.spin = kind == .confetti ? CGFloat.random(in: -6...6) : CGFloat.random(in: -7...7)
        p.life = life
        p.maxLife = maxLife
        items[slot] = p

        let sprite: SKSpriteNode = sprites[slot]
        switch kind {
        case .chip, .confetti: sprite.texture = chipTexture
        case .star: sprite.texture = starTexture
        case .puff: sprite.texture = puffTexture
        }
        sprite.color = colour
        sprite.blendMode = kind == .star ? .add : .alpha
        if kind == .confetti {
            sprite.size = CGSize(width: size * 2, height: size * 1.2)
        } else {
            sprite.size = CGSize(width: size * 2, height: size * 2)
        }
        sprite.setScale(1)
        sprite.position = point
        sprite.zRotation = p.rotation
        sprite.alpha = 1
        sprite.isHidden = false
    }

    // MARK: Every frame

    /// Moves every living particle. No allocation here.
    func update(_ dt: CGFloat, floor: CGFloat) {
        let count: Int = items.count
        for i in 0..<count where items[i].alive {
            items[i].life -= dt
            items[i].vy -= items[i].gravity * dt
            items[i].x += items[i].vx * dt
            items[i].y += items[i].vy * dt
            items[i].rotation += items[i].spin * dt
            let sprite: SKSpriteNode = sprites[i]
            if items[i].life <= 0 || items[i].y < floor - 30 {
                items[i].alive = false
                sprite.isHidden = true
                continue
            }
            let share: CGFloat = items[i].life / items[i].maxLife
            let alpha: CGFloat = min(1, max(0, share * 1.6))
            sprite.position = CGPoint(x: items[i].x, y: items[i].y)
            switch items[i].kind {
            case .puff:
                sprite.alpha = alpha * 0.5
                sprite.setScale(1.6 - share * 0.6)
            case .confetti:
                sprite.alpha = alpha
                sprite.zRotation = items[i].rotation
                sprite.xScale = 1
                sprite.yScale = cos(items[i].rotation * 2)
            case .chip, .star:
                sprite.alpha = alpha
                sprite.zRotation = items[i].rotation
            }
        }
    }

    func removeAll() {
        for i in 0..<items.count {
            items[i].alive = false
            sprites[i].isHidden = true
        }
    }
}
