import SwiftUI
import UIKit

// Rowhouse UI kit: colours, type and the shared building blocks (buttons, signs, panels, sheets, pills,
// toggles, stat boxes, tab bar, stars, the mayor). Every colour comes from handoff/02_DESIGN/tokens.json.
// Look reference: handoff/03_PLAYABLE_PROTOTYPE/src/style.css.

// MARK: - Small enums

enum RHWeight { case semibold, bold, heavy }                              // Baloo 2 600 / 700 / 800
enum RHButtonColor { case primary, blue, green, red, cream, plum }       // colors.button.*
enum RHSignColor { case blue, red, green }                                // colors.sign.*

struct RHButtonPalette {
    let top: Color
    let bottom: Color
    let lip: Color
    let text: Color
}

struct RHSignPalette {
    let top: Color
    let bottom: Color
    let lip: Color
}

// MARK: - Tokens

enum RH {

    /// "#RGB", "#RRGGBB" or "#RRGGBBAA". Bad input gives a clear colour.
    static func hex(_ s: String) -> Color {
        var text: String = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") {
            text.removeFirst()
        }
        if text.count == 3 {
            text = text.map { (c: Character) -> String in "\(c)\(c)" }.joined()
        }
        if text.count == 6 {
            text += "FF"
        }
        guard text.count == 8, let value = UInt64(text, radix: 16) else {
            return Color.clear
        }
        let r: Double = Double((value >> 24) & 0xFF) / 255.0
        let g: Double = Double((value >> 16) & 0xFF) / 255.0
        let b: Double = Double((value >> 8) & 0xFF) / 255.0
        let a: Double = Double(value & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    // MARK: Type

    private static let font600: String? = FontRegistry.postScriptName(file: "baloo-2-600")
    private static let font700: String? = FontRegistry.postScriptName(file: "baloo-2-700")
    private static let font800: String? = FontRegistry.postScriptName(file: "baloo-2-800")

    /// Baloo 2 at a fixed size; falls back to the rounded system font.
    static func font(_ size: CGFloat, _ weight: RHWeight = .bold) -> Font {
        let name: String?
        let fallback: Font.Weight
        switch weight {
        case .semibold:
            name = font600
            fallback = .semibold
        case .bold:
            name = font700
            fallback = .bold
        case .heavy:
            name = font800
            fallback = .heavy
        }
        if let found = name {
            return Font.custom(found, fixedSize: size)
        }
        return Font.system(size: size, weight: fallback, design: .rounded)
    }

    /// Baloo 2 for reading text on sheets: starts at `size` and grows a little with Dynamic Type
    /// (relative to .body). Sheet caps Dynamic Type at .xxLarge so layouts stay intact.
    /// Game text (board, HUD, buttons, signs) keeps using the fixed `font(_:_:)`.
    static func sheetFont(_ size: CGFloat, _ weight: RHWeight = .bold) -> Font {
        let name: String?
        let fallback: Font.Weight
        switch weight {
        case .semibold:
            name = font600
            fallback = .semibold
        case .bold:
            name = font700
            fallback = .bold
        case .heavy:
            name = font800
            fallback = .heavy
        }
        if let found = name {
            return Font.custom(found, size: size, relativeTo: .body)
        }
        return Font.system(size: size, weight: fallback, design: .rounded)
    }

    /// PostScript name for SpriteKit labels or UIKit (nil if the font is missing).
    static func fontName(_ weight: RHWeight = .bold) -> String? {
        switch weight {
        case .semibold: return font600
        case .bold: return font700
        case .heavy: return font800
        }
    }

    // MARK: colors.*

    static let ink: Color = RH.hex("#3A2547")
    static let inkSoft: Color = RH.hex("#6F5A7B")
    static let cream: Color = RH.hex("#FFF6E6")
    static let creamDeep: Color = RH.hex("#FBE5C8")
    static let creamLip: Color = RH.hex("#C79F82")
    static let well: Color = RH.hex("#F9E3C5")
    static let veil: Color = RH.hex("#1B1034C0")
    static let bg: Color = RH.hex("#2B1F47")          // kit.background
    static let gold: Color = RH.hex("#FFB52E")        // kit.accent
    static let goldDark: Color = RH.hex("#C97708")    // kit.accentDark
    static let onGold: Color = RH.hex("#40220A")      // kit.onAccent
    static let success: Color = RH.hex("#1F7D4E")     // kit.success
    static let danger: Color = RH.hex("#C5342F")      // kit.danger
    static let bulbOn: Color = RH.hex("#FFE27A")
    static let bulbOff: Color = RH.hex("#8A7A9C")
    static let creamTop: Color = RH.hex("#FFFAF0")    // colors.button.cream.top (panel highlight)
    static let signLine: Color = RH.hex("#FFF6E6")    // colors.sign.line
    static let signText: Color = RH.hex("#FFFFFF")    // colors.sign.text
    static let tabActive: Color = RH.hex("#7F1C22")   // colors.button.red.lip (selected tab label)
    static let lineGlow: Color = RH.hex("#FFE27A")    // colors.board.lineGlow
    static let tray: Color = RH.hex("#1E0E369E")      // colors.board.tray

    private static let houseHex: [String] = ["#C8402F", "#F0A51E", "#1F9A6C", "#2F74D8", "#F0739C", "#F3E3C2", "#7B4BC4"]

    /// colors.house.1...7 (other numbers wrap around).
    static func house(_ n: Int) -> Color {
        let index: Int = ((n - 1) % 7 + 7) % 7
        return RH.hex(houseHex[index])
    }

    // MARK: scenes.*

    private static let sceneNames: [String] = ["Cobble Lane", "Canal Side", "Snow Hill", "Market Square", "Harbour Row", "Old Town Lights"]

    private static let skyDay: [[String]] = [
        ["#5B4A94", "#C06A9C", "#FF9D7A", "#FFD9A0"],
        ["#3F5AA0", "#8F7FC0", "#FF9F8D", "#FFE0A8"],
        ["#6A6FC0", "#B39AD8", "#F5B8CF", "#FFE9DC"],
        ["#7A3F8A", "#D05A80", "#FF9250", "#FFD37A"],
        ["#2F6F9C", "#6FB0B4", "#FFC58A", "#FFE9B4"],
        ["#3A2A7A", "#8A3F9A", "#E8628A", "#FFB87A"]
    ]

    private static let skyNight: [[String]] = [
        ["#0F1440", "#232A6B", "#4A3F86", "#7A5596"],
        ["#0B1A44", "#1B3570", "#3A4A90", "#6A5FA0"],
        ["#101A4C", "#27357C", "#4C569C", "#8A86BC"],
        ["#1A1040", "#3A1F66", "#6A3A80", "#A05A80"],
        ["#08203F", "#14406A", "#2F5F86", "#6A7A9A"],
        ["#0C0A34", "#24165C", "#4F2A7C", "#8A4486"]
    ]

    private static let groundHex: [[String]] = [
        ["#A87482", "#6B4A6C"],
        ["#5A86A8", "#2F4C78"],
        ["#E9EFFD", "#A9B6E6"],
        ["#C08A72", "#7C4A62"],
        ["#4A98A8", "#22557C"],
        ["#8A6A92", "#4D3A68"]
    ]

    private static func worldIndex(_ world: Int) -> Int {
        return ((world - 1) % 6 + 6) % 6
    }

    /// scenes.N.sky / scenes.N.night, top to bottom. World 1...6 (others wrap).
    static func sky(world: Int, night: Bool) -> LinearGradient {
        let index: Int = worldIndex(world)
        let stops: [String] = night ? skyNight[index] : skyDay[index]
        let colors: [Color] = stops.map { (s: String) -> Color in RH.hex(s) }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    /// scenes.N.ground, top to bottom.
    static func ground(world: Int) -> LinearGradient {
        let stops: [String] = groundHex[worldIndex(world)]
        let colors: [Color] = stops.map { (s: String) -> Color in RH.hex(s) }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    /// scenes.N.name ("Cobble Lane" ...).
    static func sceneName(world: Int) -> String {
        return sceneNames[worldIndex(world)]
    }

    // MARK: colors.button.* / colors.sign.*

    static func button(_ color: RHButtonColor) -> RHButtonPalette {
        switch color {
        case .primary:
            return RHButtonPalette(top: RH.hex("#FFD15C"), bottom: RH.hex("#FFAC1F"), lip: RH.hex("#C97708"), text: RH.hex("#40220A"))
        case .blue:
            return RHButtonPalette(top: RH.hex("#5B9BF0"), bottom: RH.hex("#2C69C9"), lip: RH.hex("#1A3F80"), text: RH.hex("#FFFFFF"))
        case .green:
            return RHButtonPalette(top: RH.hex("#4CB97F"), bottom: RH.hex("#1F7D4E"), lip: RH.hex("#13522F"), text: RH.hex("#FFFFFF"))
        case .red:
            return RHButtonPalette(top: RH.hex("#F0685A"), bottom: RH.hex("#C5342F"), lip: RH.hex("#7F1C22"), text: RH.hex("#FFFFFF"))
        case .cream:
            return RHButtonPalette(top: RH.hex("#FFFAF0"), bottom: RH.hex("#F6DFC2"), lip: RH.hex("#C79F82"), text: RH.hex("#3A2547"))
        case .plum:
            return RHButtonPalette(top: RH.hex("#6D5AA8"), bottom: RH.hex("#4A3A80"), lip: RH.hex("#2A1F50"), text: RH.hex("#FFFFFF"))
        }
    }

    /// tokens only define a blue lip; red and green signs borrow the matching button lip.
    static func sign(_ color: RHSignColor) -> RHSignPalette {
        switch color {
        case .blue:
            return RHSignPalette(top: RH.hex("#345FB4"), bottom: RH.hex("#22458F"), lip: RH.hex("#152C60"))
        case .red:
            return RHSignPalette(top: RH.hex("#D94C44"), bottom: RH.hex("#AD2A30"), lip: RH.hex("#7F1C22"))
        case .green:
            return RHSignPalette(top: RH.hex("#2D9462"), bottom: RH.hex("#1B6D45"), lip: RH.hex("#13522F"))
        }
    }

    /// Cream card fill (top to bottom).
    static var creamGradient: LinearGradient {
        return LinearGradient(colors: [RH.creamTop, RH.creamDeep], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Icon helper

/// An asset-catalog image if one with this name exists, otherwise an SF Symbol (`fallback` or the same name).
struct RHIcon: View {
    let name: String
    let fallback: String?

    init(_ name: String, fallback: String? = nil) {
        self.name = name
        self.fallback = fallback
    }

    var body: some View {
        if UIImage(named: name) != nil {
            Image(name)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: fallback ?? name)
                .resizable()
                .scaledToFit()
        }
    }
}

// MARK: - Glossy button

struct GlossyButton: View {
    enum Height { case hero /* 68 */, tall /* 56 */, short /* 44 */ }

    let title: String
    let color: RHButtonColor
    let height: GlossyButton.Height
    let icon: String?
    let trailingIcon: String?
    let subtitle: String?
    let badge: String?
    /// Lines the title may wrap to (1 = shrink to fit on one line).
    let titleLines: Int
    /// A second picture between `icon` and the title (e.g. ad + coin + "+57").
    let secondIcon: String?
    let action: () -> Void

    init(_ title: String,
         color: RHButtonColor = .primary,
         height: GlossyButton.Height = .tall,
         icon: String? = nil,
         trailingIcon: String? = nil,
         subtitle: String? = nil,
         badge: String? = nil,
         titleLines: Int = 1,
         secondIcon: String? = nil,
         action: @escaping () -> Void) {
        self.title = title
        self.color = color
        self.height = height
        self.icon = icon
        self.trailingIcon = trailingIcon
        self.subtitle = subtitle
        self.badge = badge
        self.titleLines = max(1, titleLines)
        self.secondIcon = secondIcon
        self.action = action
    }

    private var bodyHeight: CGFloat {
        switch height {
        case .hero: return 68
        case .tall: return 56
        case .short: return 44
        }
    }

    private var radius: CGFloat {
        switch height {
        case .hero: return 22
        case .tall: return 20
        case .short: return 16
        }
    }

    private var titleSize: CGFloat {
        switch height {
        case .hero: return 30
        case .tall: return 24
        case .short: return 17
        }
    }

    private var iconSize: CGFloat {
        switch height {
        case .hero: return 28
        case .tall: return 34
        case .short: return 26
        }
    }

    private var stackAlignment: HorizontalAlignment {
        return icon == nil ? HorizontalAlignment.center : HorizontalAlignment.leading
    }

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(RHGlossyStyle(palette: RH.button(color), height: bodyHeight, radius: radius))
        .overlay(alignment: .topTrailing) {
            if let text = badge {
                RHBadge(text: text)
                    .offset(x: -10, y: -9)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(subtitle.map { (s: String) -> String in "\(title), \(s)" } ?? title)
    }

    private var label: some View {
        HStack(spacing: 9) {
            if let name = icon {
                RHIcon(name)
                    .fontWeight(.heavy)
                    .frame(width: iconSize, height: iconSize)
            }
            if let second = secondIcon {
                RHIcon(second)
                    .fontWeight(.heavy)
                    .frame(width: iconSize, height: iconSize)
            }
            VStack(alignment: stackAlignment, spacing: -6) {
                Text(title)
                    .font(RH.font(titleLines > 1 ? titleSize - 2 : titleSize, .heavy))
                    .lineLimit(titleLines)
                    .multilineTextAlignment(icon == nil ? TextAlignment.center : TextAlignment.leading)
                    .lineSpacing(titleLines > 1 ? -4 : 0)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: titleLines > 1)
                if let sub = subtitle {
                    Text(sub)
                        .font(RH.font(14, .bold))
                        .opacity(0.95)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            if let trailing = trailingIcon {
                RHIcon(trailing)
                    .fontWeight(.heavy)
                    .frame(width: iconSize, height: iconSize)
            }
        }
        .lineLimit(1)
    }
}

private struct RHGlossyStyle: ButtonStyle {
    let palette: RHButtonPalette
    let height: CGFloat
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        RHGlossyBody(label: configuration.label,
                     isPressed: configuration.isPressed,
                     palette: palette,
                     height: height,
                     radius: radius)
    }
}

private struct RHGlossyBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let palette: RHButtonPalette
    let height: CGFloat
    let radius: CGFloat

    @Environment(\.isEnabled) private var isEnabled: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let lip: CGFloat = 5
        return label
            .foregroundStyle(palette.text)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                shape.fill(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                // soft gloss over the top half
                shape
                    .fill(LinearGradient(colors: [Color.white.opacity(0.25), Color.white.opacity(0)],
                                         startPoint: .top, endPoint: .center))
                    .allowsHitTesting(false)
            )
            .overlay(
                shape
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.65), Color.white.opacity(0)],
                                       startPoint: .top, endPoint: .center),
                        lineWidth: 2)
                    .allowsHitTesting(false)
            )
            .offset(y: isPressed ? lip : 0)
            .background(shape.fill(palette.lip).offset(y: lip))
            .padding(.bottom, lip)
            .compositingGroup()
            .shadow(color: RH.bg.opacity(isPressed ? 0.22 : 0.34),
                    radius: isPressed ? 3 : 9,
                    x: 0,
                    y: isPressed ? 3 : 10)
            .scaleEffect(isPressed ? 0.985 : 1)
            .saturation(isEnabled ? 1 : 0.35)
            .opacity(isEnabled ? 1 : 0.75)
            .animation(.easeOut(duration: 0.09), value: isPressed)
            .contentShape(Rectangle())
    }
}

/// Small tag at a button corner ("Popular", "-50%").
struct RHBadge: View {
    let text: String

    var body: some View {
        let p = RH.sign(.red)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Text(text)
            .font(RH.font(13, .heavy))
            .foregroundStyle(RH.signText)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.top, 4)
            .padding(.bottom, 3)
            .background(shape.fill(LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(RH.cream, lineWidth: 1.5))
            .shadow(color: RH.bg.opacity(0.35), radius: 2, x: 0, y: 2)
    }
}

// MARK: - Round icon button (close, pause, gear)

struct RHRoundButton: View {
    let icon: String
    let fallback: String?
    let size: CGFloat
    let square: Bool
    let action: () -> Void

    init(icon: String, fallback: String? = nil, size: CGFloat = 46, square: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.fallback = fallback
        self.size = max(44, size)
        self.square = square
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            RHIcon(icon, fallback: fallback)
                .fontWeight(.heavy)
                .foregroundStyle(RH.button(.plum).bottom)
                .frame(width: size * 0.46, height: size * 0.46)
        }
        .buttonStyle(RHRoundStyle(diameter: size, square: square))
    }
}

struct RHCloseButton: View {
    let action: () -> Void

    var body: some View {
        RHRoundButton(icon: "ic_close", fallback: "xmark", size: 46, action: action)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("close")
    }
}

private struct RHRoundStyle: ButtonStyle {
    let diameter: CGFloat
    let square: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed: Bool = configuration.isPressed
        // Square: 46 wide x 44 body + 4 lip (48 tall), corner 16. Circle: a rounded rect with half-side corners.
        let width: CGFloat = diameter
        let height: CGFloat = square ? max(44, diameter - 2) : diameter
        let corner: CGFloat = square ? 16 : diameter / 2
        let cornerStyle: RoundedCornerStyle = square ? RoundedCornerStyle.continuous : RoundedCornerStyle.circular
        let shape = RoundedRectangle(cornerRadius: corner, style: cornerStyle)
        return configuration.label
            .frame(width: width, height: height)
            .background(shape.fill(RH.creamGradient))
            .overlay(
                shape
                    .strokeBorder(LinearGradient(colors: [Color.white, Color.white.opacity(0)],
                                                 startPoint: .top, endPoint: .center),
                                  lineWidth: 2)
                    .allowsHitTesting(false)
            )
            .offset(y: pressed ? 3 : 0)
            .background(shape.fill(RH.creamLip).offset(y: 4))
            .compositingGroup()
            .shadow(color: RH.bg.opacity(0.3), radius: 6, x: 0, y: 6)
            .animation(.easeOut(duration: 0.09), value: pressed)
            .contentShape(shape)
    }
}

private struct RHPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

// MARK: - Street sign

struct StreetSign: View {
    let text: String
    let color: RHSignColor
    let size: CGFloat
    let rivets: Bool

    init(_ text: String, color: RHSignColor = .blue, size: CGFloat = 20, rivets: Bool = true) {
        self.text = text
        self.color = color
        self.size = max(13, size)
        self.rivets = rivets
    }

    var body: some View {
        if rivets {
            rivetedSign
        } else {
            tagSign
        }
    }

    /// Small tag: no rivets, tight padding, cream outline, short lip.
    private var tagSign: some View {
        let p: RHSignPalette = RH.sign(color)
        let k: CGFloat = size / 23
        let radius: CGFloat = max(7, 10 * k)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return Text(text)
            .font(RH.font(size, .heavy))
            .foregroundStyle(RH.signText)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 10)
            .padding(.vertical, 1)
            .background(shape.fill(LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom)))
            .overlay(
                shape
                    .strokeBorder(RH.signLine, lineWidth: 2)
                    .allowsHitTesting(false)
            )
            .background(shape.fill(p.lip).offset(y: 3))
            .compositingGroup()
            .shadow(color: RH.bg.opacity(0.3), radius: 3, x: 0, y: 3)
            .accessibilityAddTraits(.isHeader)
    }

    private var rivetedSign: some View {
        let p: RHSignPalette = RH.sign(color)
        let k: CGFloat = size / 23
        let radius: CGFloat = max(8, 13 * k)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dot: CGFloat = max(4, 5 * k)
        let padH: CGFloat = 26 * k
        let padTop: CGFloat = 7 * k
        let padBottom: CGFloat = 5 * k
        let rimInset: CGFloat = 3.5 * k
        let rimWidth: CGFloat = 2 * k
        let dotPad: CGFloat = 11 * k - dot / 2
        let lipY: CGFloat = 4 * k
        let shadowR: CGFloat = 7 * k
        let shadowY: CGFloat = 8 * k
        let body: LinearGradient = LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom)
        // dark rim, then the cream enamel line
        let rim = shape
            .inset(by: rimInset)
            .stroke(RH.signLine, lineWidth: rimWidth)
            .allowsHitTesting(false)
        let rivets = HStack(spacing: 0) {
            Circle().fill(RH.creamDeep).frame(width: dot, height: dot)
            Spacer(minLength: 0)
            Circle().fill(RH.creamDeep).frame(width: dot, height: dot)
        }
        .shadow(color: RH.bg.opacity(0.45), radius: 0.5, x: 0, y: 1)
        .padding(.horizontal, dotPad)
        .allowsHitTesting(false)
        let label = Text(text)
            .font(RH.font(size, .heavy))
            .foregroundStyle(RH.signText)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, padH)
            .padding(.top, padTop)
            .padding(.bottom, padBottom)
        return label
            .background(shape.fill(body))
            .overlay(rim)
            .overlay(rivets)
            .background(shape.fill(p.lip).offset(y: lipY))
            .compositingGroup()
            .shadow(color: RH.bg.opacity(0.35), radius: shadowR, x: 0, y: shadowY)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Cream card

extension View {
    /// Cream card fill with the darker lip below it.
    func rhCard(radius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.background(
            ZStack {
                shape.fill(RH.creamLip).offset(y: 6)
                shape.fill(RH.creamGradient)
                shape.strokeBorder(LinearGradient(colors: [Color.white, Color.white.opacity(0.35)],
                                                  startPoint: .top, endPoint: .bottom),
                                   lineWidth: 2.5)
            }
            .compositingGroup()
            .shadow(color: RH.bg.opacity(0.42), radius: 16, x: 0, y: 14)
        )
    }
}

// MARK: - Panel

struct Panel<Content: View>: View {
    let title: String?
    let signColor: RHSignColor
    let onClose: (() -> Void)?
    let content: Content

    init(title: String? = nil,
         signColor: RHSignColor = .blue,
         onClose: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.signColor = signColor
        self.onClose = onClose
        self.content = content()
    }

    private var topRoom: CGFloat {
        if title != nil { return 28 }
        if onClose != nil { return 16 }
        return 0
    }

    /// Half the height of a size-26 sign (Baloo 2 at 1.2 line height + sign padding), so the sign's
    /// centre sits on the card's top edge.
    private static var signLift: CGFloat { 24 }

    var body: some View {
        VStack(spacing: 13) {
            content
        }
        .padding(.top, title == nil ? 22 : 36)
        .padding(.horizontal, 18)
        .padding(.bottom, PlayTopGap.extra > 0 ? 16 : 22)
        .frame(maxWidth: .infinity)
        .rhCard(radius: 22)
        .overlay(alignment: .top) {
            if let text = title {
                StreetSign(text, color: signColor, size: 26)
                    .padding(.horizontal, 52)
                    .offset(y: -Panel.signLift)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let close = onClose {
                RHCloseButton(action: close)
                    .offset(x: 6, y: -16)
            }
        }
        .padding(.top, topRoom)
    }
}

// MARK: - Sheet (veil + centred panel)

struct Sheet<Content: View>: View {
    let title: String
    let signColor: RHSignColor
    let onClose: (() -> Void)?
    let content: Content

    @State private var shown: Bool = false
    @State private var armed: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    init(title: String,
         signColor: RHSignColor = .blue,
         onClose: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.signColor = signColor
        self.onClose = onClose
        self.content = content()
    }

    var body: some View {
        ZStack {
            // Swallows every tap outside the panel (and on it, until armed).
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { }
                .ignoresSafeArea()
            RH.veil
                .opacity(shown ? 1 : 0)
                .allowsHitTesting(false)
                .ignoresSafeArea()
            // Fits: the panel as before. Taller than the screen (small phone, big text): it scrolls.
            ViewThatFits(in: .vertical) {
                panel
                    .padding(.vertical, 12)
                ScrollView(.vertical, showsIndicators: false) {
                    panel
                        .padding(.vertical, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .scaleEffect((shown || reduceMotion) ? 1 : 0.8)
            .offset(y: (shown || reduceMotion) ? 0 : 30)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(armed)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear {
            if reduceMotion {
                // Reduce Motion: a plain fade, no spring, no scale, no slide.
                withAnimation(.easeOut(duration: 0.2)) {
                    shown = true
                }
            } else {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.62)) {
                    shown = true
                }
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 280_000_000)
            armed = true
        }
    }

    private var panel: some View {
        Panel(title: title, signColor: signColor, onClose: onClose) {
            content
        }
        .frame(maxWidth: 372)
        .padding(.horizontal, 16)
    }
}

// MARK: - Pill (coins etc.)

struct Pill: View {
    let icon: String
    let text: String
    let onPlus: (() -> Void)?

    init(icon: String, text: String, onPlus: (() -> Void)? = nil) {
        self.icon = icon
        self.text = text
        self.onPlus = onPlus
    }

    var body: some View {
        if let plus = onPlus {
            Button(action: plus) {
                pillBody
            }
            .buttonStyle(RHPressStyle())
            .accessibilityLabel("\(text), add more")
        } else {
            pillBody
                .accessibilityElement(children: .combine)
        }
    }

    private var pillBody: some View {
        HStack(spacing: 6) {
            RHIcon(icon, fallback: "circle.fill")
                .foregroundStyle(RH.gold)
                .frame(width: 34, height: 34)
            Text(text)
                .font(RH.font(19, .heavy))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .monospacedDigit()
            if onPlus != nil {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(RH.button(.green).bottom)
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(Color.white)
                }
                .frame(width: 26, height: 26)
            }
        }
        .padding(.leading, 5)
        .padding(.trailing, onPlus == nil ? 16 : 9)
        .frame(height: 44)
        .background(Capsule().fill(RH.bg.opacity(0.82)))
        .overlay(Capsule().strokeBorder(RH.creamDeep.opacity(0.35), lineWidth: 2))
        .shadow(color: RH.bg.opacity(0.3), radius: 5, x: 0, y: 4)
        .contentShape(Capsule())
    }
}

// MARK: - Toggle row

struct RHToggle: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        self._isOn = isOn
    }

    var body: some View {
        Button {
            if reduceMotion {
                // Reduce Motion: the knob does not slide; the new state fades in.
                isOn.toggle()
            } else {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.62)) {
                    isOn.toggle()
                }
            }
        } label: {
            HStack(spacing: 12) {
                Text(title)
                    .font(RH.sheetFont(18, .bold))
                    .foregroundStyle(RH.ink)
                    .multilineTextAlignment(.leading)
                    .layoutPriority(1)
                Spacer(minLength: 2)
                if reduceMotion {
                    // Two still switches, cross-faded: opacity only.
                    ZStack {
                        RHSwitch(isOn: false).opacity(isOn ? 0 : 1)
                        RHSwitch(isOn: true).opacity(isOn ? 1 : 0)
                    }
                    .animation(.easeInOut(duration: 0.15), value: isOn)
                } else {
                    RHSwitch(isOn: isOn)
                }
            }
            .padding(.horizontal, 4)
            // Phones without a notch (375 x 667): 42 pt rows keep the Settings card above the tab bar
            // (R02 N-R02-1). Still a 44 pt-wide tap target with the label.
            .frame(minHeight: PlayTopGap.extra > 0 ? 42 : 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

private struct RHSwitch: View {
    let isOn: Bool

    var body: some View {
        let track: Color = isOn ? RH.button(.green).bottom : RH.bulbOff
        return ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(track.shadow(.inner(color: RH.bg.opacity(0.35), radius: 2, x: 0, y: 2)))
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 9)
            }
            Circle()
                .fill(LinearGradient(colors: [Color.white, RH.cream], startPoint: .top, endPoint: .bottom))
                .frame(width: 27, height: 27)
                .shadow(color: RH.bg.opacity(0.4), radius: 1.5, x: 0, y: 2)
                .padding(3)
        }
        .frame(width: 58, height: 33)
    }
}

/// The thin line between toggle rows.
struct RHDivider: View {
    var body: some View {
        Rectangle()
            .fill(RH.creamLip.opacity(0.25))
            .frame(height: 2)
    }
}

// MARK: - Stat box

struct StatBox: View {
    let label: String
    let value: String
    let icon: String?

    init(_ label: String, value: String, icon: String? = nil) {
        self.label = label
        self.value = value
        self.icon = icon
    }

    var body: some View {
        VStack(spacing: -2) {
            Text(label)
                .font(RH.sheetFont(17, .bold))
                .foregroundStyle(RH.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(spacing: 4) {
                if let name = icon {
                    RHIcon(name)
                        .frame(width: 28, height: 28)
                }
                Text(value)
                    .font(RH.font(32, .heavy))
                    .foregroundStyle(RH.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .fixedSize(horizontal: false, vertical: true)
                    .monospacedDigit()
            }
        }
        .padding(.top, 9)
        .padding(.bottom, 6)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(RH.well.shadow(.inner(color: RH.creamLip.opacity(0.55), radius: 3, x: 0, y: 2)))
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Tab bar

enum RHTab: String, CaseIterable {
    case street, daily, residents, shop

    var title: String {
        switch self {
        case .street: return "Street"
        case .daily: return "Daily"
        case .residents: return "Residents"
        case .shop: return "Shop"
        }
    }

    /// Sprites asset (as the prototype nav uses).
    var icon: String {
        switch self {
        case .street: return "endless"
        case .daily: return "calendar"
        case .residents: return "book"
        case .shop: return "basket"
        }
    }

    var fallbackSymbol: String {
        switch self {
        case .street: return "house.fill"
        case .daily: return "calendar"
        case .residents: return "book.fill"
        case .shop: return "basket.fill"
        }
    }
}

struct RHTabBar: View {
    @Binding var selection: RHTab
    /// Tabs that show a small red dot (e.g. today's daily not played).
    let dots: Set<RHTab>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    init(selection: Binding<RHTab>, dots: Set<RHTab> = []) {
        self._selection = selection
        self.dots = dots
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RHTab.allCases, id: \.self) { (tab: RHTab) in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 66)
        .background(barBackground)
    }

    private var barBackground: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous)
        return ZStack {
            shape.fill(RH.creamLip.opacity(0.9)).offset(y: -5)
            shape.fill(RH.creamGradient)
        }
        .compositingGroup()
        .shadow(color: RH.bg.opacity(0.28), radius: 12, x: 0, y: -8)
        .ignoresSafeArea(edges: .bottom)
    }

    private func tabButton(_ tab: RHTab) -> some View {
        let on: Bool = tab == selection
        return Button {
            if reduceMotion {
                selection = tab
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    selection = tab
                }
            }
        } label: {
            VStack(spacing: 0) {
                RHIcon(tab.icon, fallback: tab.fallbackSymbol)
                    .foregroundStyle(RH.inkSoft)
                    .frame(width: 36, height: 36)
                    .overlay(alignment: .topTrailing) {
                        if dots.contains(tab) {
                            Circle()
                                .fill(RH.danger)
                                .frame(width: 13, height: 13)
                                .overlay(Circle().strokeBorder(RH.cream, lineWidth: 2.5))
                                .offset(x: 6, y: -2)
                        }
                    }
                    .saturation(on ? 1 : 0.85)
                    .scaleEffect(on ? 1.25 : 1)
                    .offset(y: on ? -7 : 0)
                Text(tab.title)
                    .font(RH.font(13, on ? .heavy : .bold))
                    .foregroundStyle(on ? RH.tabActive : RH.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }
}

// MARK: - Stars

struct Stars: View {
    let count: Int
    let total: Int
    let size: CGFloat

    init(_ count: Int, of total: Int = 3, size: CGFloat = 44) {
        self.count = count
        self.total = max(0, total)
        self.size = size
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: -size * 0.1) {
            ForEach(0..<total, id: \.self) { (i: Int) in
                star(i)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(min(max(count, 0), total)) of \(total) stars")
    }

    private func isMiddle(_ i: Int) -> Bool {
        return total > 1 && total % 2 == 1 && i == total / 2
    }

    @ViewBuilder
    private func star(_ i: Int) -> some View {
        let big: Bool = isMiddle(i)
        let side: CGFloat = big ? size * 1.26 : size
        if i < count {
            RHIcon("star_won", fallback: "star.fill")
                .foregroundStyle(RH.gold)
                .frame(width: side, height: side)
                .padding(.bottom, big ? size * 0.1 : 0)
        } else {
            RHIcon("star_empty", fallback: "star.fill")
                .foregroundStyle(RH.bulbOff)
                .opacity(0.8)
                .frame(width: side, height: side)
                .padding(.bottom, big ? size * 0.1 : 0)
        }
    }
}

// MARK: - Mayor Mittens

struct MayorView: View {
    enum Mood { case idle, happy, worried, sleepy }

    let mood: MayorView.Mood
    let size: CGFloat

    init(_ mood: MayorView.Mood = .idle, size: CGFloat = 120) {
        self.mood = mood
        self.size = size
    }

    private var assetName: String {
        switch mood {
        case .idle: return "mittens_idle"
        case .happy: return "mittens_happy"
        case .worried: return "mittens_worried"
        case .sleepy: return UIImage(named: "mittens_asleep") != nil ? "mittens_asleep" : "mittens_worried"
        }
    }

    var body: some View {
        RHIcon(assetName, fallback: "pawprint.fill")
            .foregroundStyle(RH.button(.plum).top)
            .frame(width: size, height: size)
            .accessibilityLabel("Mayor Mittens")
    }
}

// MARK: - Preview gallery

#if DEBUG
private struct RHStyleGallery: View {
    @State private var sound: Bool = true
    @State private var music: Bool = false
    @State private var tab: RHTab = .street
    @State private var showSheet: Bool = false

    var body: some View {
        ZStack {
            RH.sky(world: 1, night: false).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    HStack {
                        Pill(icon: "coin", text: "640", onPlus: { })
                        Spacer()
                        RHRoundButton(icon: "ic_gear", fallback: "gearshape.fill") { }
                    }
                    StreetSign("Cobble Lane", size: 30)
                    HStack(spacing: 12) {
                        StreetSign("Paused", color: .blue)
                        StreetSign("No room left", color: .red)
                        StreetSign("Done", color: .green)
                    }
                    GlossyButton("Level 24", icon: "ic_play") { showSheet = true }
                    HStack(spacing: 12) {
                        GlossyButton("Classic", color: .blue, subtitle: "Best 12,430") { }
                        GlossyButton("Daily Block", color: .cream, subtitle: "3 day streak") { }
                    }
                    HStack(spacing: 12) {
                        GlossyButton("Revive", color: .green, height: .short, icon: "ic_ad") { }
                        GlossyButton("Give up", color: .red, height: .short) { }
                    }
                    GlossyButton("Year pass", color: .plum, subtitle: "Best value", badge: "Popular") { }
                    GlossyButton("Disabled", color: .primary, height: .short) { }
                        .disabled(true)
                    Panel(title: "Paused", onClose: { }) {
                        RHToggle("Sound", isOn: $sound)
                        RHDivider()
                        RHToggle("Music", isOn: $music)
                        HStack(spacing: 10) {
                            StatBox("Houses placed", value: "19")
                            StatBox("Coins", value: "35", icon: "coin")
                        }
                    }
                    Panel {
                        HStack {
                            MayorView(.idle, size: 80)
                            MayorView(.happy, size: 80)
                            MayorView(.worried, size: 80)
                            MayorView(.sleepy, size: 80)
                        }
                        Stars(2)
                        Stars(1, size: 30)
                    }
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { (n: Int) in
                            RoundedRectangle(cornerRadius: 5).fill(RH.house(n)).frame(height: 30)
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(1...6, id: \.self) { (w: Int) in
                            RoundedRectangle(cornerRadius: 5).fill(RH.sky(world: w, night: true)).frame(height: 50)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 20)
                .padding(.bottom, 120)
            }
            VStack {
                Spacer()
                RHTabBar(selection: $tab, dots: [.daily])
            }
            if showSheet {
                Sheet(title: "No room left", signColor: .red, onClose: { showSheet = false }) {
                    Text("Clear a row to make space.")
                        .font(RH.font(17, .semibold))
                        .foregroundStyle(RH.ink)
                        .multilineTextAlignment(.center)
                    GlossyButton("Try again") { showSheet = false }
                }
            }
        }
    }
}

#Preview("Rowhouse UI kit") {
    RHStyleGallery()
}
#endif
