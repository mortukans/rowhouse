import SpriteKit
import UIKit

/// One storey: dark, lit and night picture on top of each other, the coloured glass of a window light, plus snow, cat or lantern.
/// The node stands on its bottom edge, so scaling it squashes the house against the ground.
final class HouseNode: SKNode {
    let colour: Int
    private let index: Int
    private let size: CGFloat
    private let skin: String
    private var link: Int
    private let dark = SKSpriteNode()
    private let lit = SKSpriteNode()
    private let night = SKSpriteNode()
    private let glass = SKSpriteNode()
    private let shade = SKSpriteNode(color: SKColor(red: 0.09, green: 0.05, blue: 0.19, alpha: 1), size: .zero)
    private var snow: SKSpriteNode?

    init(colour: Int, link: Int, index: Int, size: CGFloat, skin: String, isSnowy: Bool, item: Int) {
        self.colour = colour
        self.link = link
        self.index = index
        self.size = size
        self.skin = skin
        super.init()
        for (order, part) in [dark, lit, night, glass].enumerated() {
            part.anchorPoint = CGPoint(x: 0.5, y: 0)
            part.zPosition = CGFloat(order) * 0.1
            addChild(part)
        }
        lit.alpha = 0
        night.alpha = 0
        glass.alpha = 0
        showPictures()
        if isSnowy {
            let cover = overlay("snow_cell", width: size)
            cover.zPosition = 0.4
            snow = cover
        }
        if item == RowhouseEngine.cat {
            let cat = overlay(["cat_ginger", "cat_black", "cat_white"][index % 3], width: size * 0.84)
            cat.zPosition = 0.5
            cat.run(.repeatForever(.sequence([
                .wait(forDuration: 3 + Double(index % 7) * 0.6, withRange: 2),
                .moveBy(x: 0, y: size * 0.06, duration: 0.12), .moveBy(x: 0, y: -size * 0.06, duration: 0.14)
            ])))
        } else if item == RowhouseEngine.lantern {
            overlay("lantern", width: size * 0.72).zPosition = 0.5
        }
        shade.size = CGSize(width: size, height: size)
        shade.anchorPoint = CGPoint(x: 0.5, y: 0)
        shade.alpha = 0
        shade.zPosition = 0.6
        addChild(shade)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("Not used from a file")
    }

    @discardableResult
    private func overlay(_ name: String, width: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(imageNamed: name)
        node.size = CGSize(width: width, height: width)
        node.position = CGPoint(x: 0, y: size * 0.5)
        addChild(node)
        return node
    }

    /// S cottage, B ground floor, T top floor, M middle floor.
    private static func variant(_ link: Int) -> String {
        switch link {
        case RowhouseEngine.up: return "B"
        case RowhouseEngine.down: return "T"
        case RowhouseEngine.up | RowhouseEngine.down: return "M"
        default: return "S"
        }
    }

    private func showPictures() {
        let square = CGSize(width: size, height: size)
        if colour == RowhouseEngine.lamp || colour == RowhouseEngine.park {
            let name = colour == RowhouseEngine.lamp ? "lamp_cell" : (index % 3 == 1 ? "fountain_cell" : "tree_cell")
            dark.texture = SKTexture(imageNamed: name)
        } else {
            let base = "h\(colour)\(HouseNode.variant(link))"
            dark.texture = SKTexture(imageNamed: "\(base)0")
            lit.texture = SKTexture(imageNamed: "\(base)1")
            night.texture = SKTexture(imageNamed: "\(base)n")
            showGlass(base)
        }
        [dark, lit, night, glass].forEach { $0.size = square }
    }

    /// Only the panes, on a transparent picture. Moonlight, Rose and Mint tint a white one, the two pass lights have their own.
    private func showGlass(_ base: String) {
        switch skin {
        case "aurora": glass.texture = SKTexture(imageNamed: "\(base)_aurora")
        case "glass": glass.texture = SKTexture(imageNamed: "\(base)_stained")
        default:
            guard let tint = HouseColour.windowLight[skin] else {
                glass.texture = nil
                glass.isHidden = true
                return
            }
            glass.texture = SKTexture(imageNamed: "\(base)_glass")
            glass.color = tint
            glass.colorBlendFactor = 1
        }
    }

    func setLink(_ new: Int) {
        guard new != link, colour < RowhouseEngine.lamp else { return }
        link = new
        showPictures()
    }

    func setLight(_ light: CGFloat, night isNight: Bool, duration: TimeInterval) {
        guard colour < RowhouseEngine.lamp else { return }
        let nightAlpha: CGFloat = isNight ? light : 0
        guard duration > 0 else {
            lit.alpha = light
            night.alpha = nightAlpha
            glass.alpha = light
            return
        }
        lit.run(.fadeAlpha(to: light, duration: duration), withKey: "light")
        night.run(.fadeAlpha(to: nightAlpha, duration: duration), withKey: "light")
        glass.run(.fadeAlpha(to: light, duration: duration), withKey: "light")
    }

    func melt() {
        snow?.run(.sequence([.group([.fadeOut(withDuration: 0.3), .scale(to: 1.15, duration: 0.3)]), .removeFromParent()]))
        snow = nil
    }

    func goDark() { shade.run(.fadeAlpha(to: 0.62, duration: 0.2)) }
    func goLight() { shade.run(.fadeAlpha(to: 0, duration: 0.2)) }
}

/// The fixed number of each window, the same as hash() in core.js, so both versions light the same windows.
enum WindowNumber {
    static func value(_ seed: Int) -> Double {
        var n = UInt32(truncatingIfNeeded: seed)
        n = (n ^ (n >> 15)) &* 0x2c1b_3c6d
        n = (n ^ (n >> 12)) &* 0x297a_2d39
        return Double(n ^ (n >> 15)) / 4_294_967_296.0
    }
}

enum HouseColour {
    /// tokens.json, colors.spark
    static func spark(_ colour: Int) -> SKColor {
        let list: [UInt32] = [0xFFFFFF, 0xE8604A, 0xFFC23E, 0x3FC08C, 0x5A9DF2, 0xFF9DBB, 0xF3E3C2, 0x9D72E0, 0xFFE27A]
        return color(list.indices.contains(colour) ? list[colour] : 0xFFFFFF)
    }

    /// tokens.json, colors.confetti
    static let confetti: [SKColor] = ([0xE2443F, 0xFFC23E, 0x3FB6A8, 0xFFF0D8, 0x5A8DF0, 0xFF9DBB] as [UInt32]).map { HouseColour.color($0) }

    /// The three window lights that are one colour. Candle is the lit picture itself.
    static let windowLight: [String: SKColor] = [
        "moon": HouseColour.color(0xB0D6FF), "rose": HouseColour.color(0xFFA8C4), "mint": HouseColour.color(0x9CECB6)
    ]

    private static func color(_ hex: UInt32) -> SKColor {
        return SKColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}

enum BoardFont {
    /// Baloo 2 ExtraBold. FontRegistry knows the real name of the file; this falls back to the system font.
    static let heavy = FontRegistry.postScriptName(file: "baloo-2-800") ?? UIFont.systemFont(ofSize: 12, weight: .heavy).fontName
}
