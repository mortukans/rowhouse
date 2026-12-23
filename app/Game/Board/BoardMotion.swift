import SpriteKit
import UIKit

/// The easing curves of core.js (Ease.out, in, io, back), so the board moves like the prototype.
enum BoardEase {
    static func clamp01(_ t: CGFloat) -> CGFloat {
        return min(1, max(0, t))
    }

    /// Ease.out: cubic.
    static func out(_ t: CGFloat) -> CGFloat {
        let u: CGFloat = 1 - t
        return 1 - u * u * u
    }

    /// Ease.in: cubic.
    static func into(_ t: CGFloat) -> CGFloat {
        return t * t * t
    }

    /// Ease.io: in and out, cubic.
    static func inOut(_ t: CGFloat) -> CGFloat {
        if t < 0.5 { return 4 * t * t * t }
        let u: CGFloat = -2 * t + 2
        return 1 - u * u * u / 2
    }

    /// Ease.back with c = 1.9: past the goal, then back.
    static func back(_ t: CGFloat) -> CGFloat {
        let c: CGFloat = 1.9
        let u: CGFloat = t - 1
        return 1 + (c + 1) * u * u * u + c * u * u
    }

    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        return a + (b - a) * t
    }
}

/// tokens.json "drag" and "timing". Seconds here, milliseconds there.
enum BoardTokens {
    static let lift: CGFloat = 58          // drag.liftPt
    static let lowLift: CGFloat = 26       // drag.liftLowPt
    static let gain: CGFloat = 1.14        // drag.gain
    static let magnet: CGFloat = 1.05      // drag.magnetCells
    static let follow: CGFloat = 0.55      // drag.follow
    static let maxTilt: CGFloat = 0.07     // drag.maxTiltRad
    static let dragScale: CGFloat = 1.03   // drag.scale
    static let trayScaleMax: CGFloat = 0.72 // drag.trayScaleMax

    static let pickUp: TimeInterval = 0.17
    static let drop: TimeInterval = 0.09
    static let squash: TimeInterval = 0.3
    static let back: TimeInterval = 0.24
    static let clearPerCell: TimeInterval = 0.03
    static let clearCell: TimeInterval = 0.3
    static let beam: TimeInterval = 0.56
    static let calmBeam: TimeInterval = 0.2
    static let floatText: TimeInterval = 1.1
    static let fly: TimeInterval = 0.62
    static let deal: TimeInterval = 0.32
    static let dealStagger: TimeInterval = 0.07
    static let lightsOutRow: TimeInterval = 0.07
}

extension SKAction {
    /// Runs `step` with an eased 0...1 for `duration` seconds.
    static func boardTween(_ duration: TimeInterval, ease: @escaping (CGFloat) -> CGFloat,
                           step: @escaping (SKNode, CGFloat) -> Void) -> SKAction {
        let total: CGFloat = CGFloat(max(0.0001, duration))
        return SKAction.customAction(withDuration: duration) { (node: SKNode, elapsed: CGFloat) in
            step(node, ease(BoardEase.clamp01(elapsed / total)))
        }
    }

    /// Ease.back scale, as tw(..., Ease.back) in game.js.
    static func boardBackScale(from start: CGFloat, to end: CGFloat, duration: TimeInterval) -> SKAction {
        return boardTween(duration, ease: BoardEase.back) { (node: SKNode, k: CGFloat) in
            node.setScale(max(0.001, BoardEase.lerp(start, end, k)))
        }
    }

    /// squash() in game.js: damped sine, 16%, 300 ms. The node stands on the ground, so it squashes downwards.
    static func boardSquash() -> SKAction {
        let total: CGFloat = CGFloat(BoardTokens.squash)
        let wave = SKAction.customAction(withDuration: BoardTokens.squash) { (node: SKNode, elapsed: CGFloat) in
            let u: CGFloat = BoardEase.clamp01(elapsed / total)
            let q: CGFloat = sin(u * .pi * 2.2) * (1 - u) * 0.16
            node.xScale = 1 + q
            node.yScale = 1 - q
        }
        return SKAction.sequence([wave, SKAction.scale(to: 1, duration: 0)])
    }
}

/// Text with a dark rim, as floatText draws it.
enum BoardText {
    static var fontName: String {
        return RH.fontName(.heavy) ?? BoardFont.heavy
    }

    static func label(_ text: String, size: CGFloat, colour: UIColor, rim: Bool) -> SKLabelNode {
        let label = SKLabelNode()
        let font: UIFont = UIFont(name: BoardText.fontName, size: size) ?? UIFont.systemFont(ofSize: size, weight: .heavy)
        label.attributedText = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: colour])
        if rim {
            // R01-03: a rim drawn on the letters themselves eats their colour. A fat dark copy goes behind them.
            let ink = UIColor(red: 0.227, green: 0.122, blue: 0.290, alpha: 1) // #3A1F4A
            let back = SKLabelNode()
            back.attributedText = NSAttributedString(string: text, attributes: [
                .font: font, .foregroundColor: ink, .strokeColor: ink, .strokeWidth: NSNumber(value: -24)
            ])
            back.verticalAlignmentMode = .center
            back.horizontalAlignmentMode = .center
            back.zPosition = -0.1
            label.addChild(back)
        }
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }
}
