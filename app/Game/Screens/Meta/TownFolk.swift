import Foundation

/// One of the twelve residents. Words from strings.en.json "people", move-in levels from RowhouseRules.residents.
struct RHResident: Identifiable, Equatable {
    let id: String
    let name: String
    let line: String
    /// The resident moves in when this level is finished.
    let moveInLevel: Int

    /// Sprite in Assets.xcassets/Sprites.
    var portrait: String { return "res_" + id }

    func hasMovedIn(levelsDone: Int) -> Bool {
        return levelsDone >= moveInLevel
    }
}

/// One of the seven landmarks. Built on every 10th plot: bakery at 10, clock at 20, and so on.
struct RHLandmark: Identifiable, Equatable {
    let id: String
    let name: String
    let builtAtLevel: Int

    /// Sprite in Assets.xcassets/Sprites.
    var image: String { return "mark_" + id }

    func isBuilt(levelsDone: Int) -> Bool {
        return levelsDone >= builtAtLevel
    }
}

/// The people and places of the town, ported from the prototype (street.js PEOPLE, PEOPLE_AT, MARKS).
enum RHTown {
    /// strings.en.json "people": [name, one sentence].
    private static let peopleWords: [String: (String, String)] = [
        "rosa": ("Rosa", "Knits scarves for the lamp posts."),
        "otto": ("Otto", "Bakes at four. The whole street knows."),
        "pim": ("Pim", "Has a paper boat race every Sunday."),
        "lena": ("Lena", "Waters everyone's window boxes."),
        "post": ("Bram", "Never lost a letter. Well, one."),
        "ada": ("Ada", "Practices the trumpet, softly."),
        "nils": ("Nils", "First out when it snows."),
        "cap": ("Captain Joost", "Retired from the sea, not from stories."),
        "mina": ("Mina", "Draws a map of every cat in town."),
        "gus": ("Gus", "Grows tomatoes on the roof."),
        "iva": ("Iva", "Reads with the window open."),
        "sol": ("Sol", "Winds the clock tower by hand.")
    ]

    /// strings.en.json "marks".
    private static let markNames: [String: String] = [
        "bakery": "Otto's Bakery",
        "clock": "Clock Tower",
        "glass": "Winter Garden",
        "cinema": "The Little Lux",
        "mill": "Old Mill",
        "light": "Harbour Light",
        "hall": "Town Hall"
    ]

    static let residents: [RHResident] = RowhouseRules.residents.map { entry -> RHResident in
        let words: (String, String) = peopleWords[entry.id] ?? (entry.id.capitalized, "")
        return RHResident(id: entry.id, name: words.0, line: words.1, moveInLevel: entry.level)
    }

    static let landmarks: [RHLandmark] = RowhouseRules.landmarks.enumerated().map { pair -> RHLandmark in
        let name: String = markNames[pair.element] ?? pair.element.capitalized
        return RHLandmark(id: pair.element, name: name, builtAtLevel: (pair.offset + 1) * 10)
    }

    static func residentsMovedIn(levelsDone: Int) -> Int {
        return residents.filter { $0.hasMovedIn(levelsDone: levelsDone) }.count
    }
}

/// The six window lights of the shop. Glow colours from tokens.json colors.skinGlow, coin prices from RowhouseRules.skins.
enum RHSkin: String, CaseIterable, Identifiable {
    case candle, moon, rose, mint, aurora, glass

    var id: String { return rawValue }

    /// strings.en.json "skin".
    var title: String {
        switch self {
        case .candle: return "Candle"
        case .moon: return "Moonlight"
        case .rose: return "Rose"
        case .mint: return "Mint"
        case .aurora: return "Northern Lights"
        case .glass: return "Stained Glass"
        }
    }

    /// tokens.json colors.skinGlow.
    var glowHex: String {
        switch self {
        case .candle: return "#FFB040"
        case .moon: return "#82BEFF"
        case .rose: return "#FF78AA"
        case .mint: return "#6EEBA0"
        case .aurora: return "#96AAFF"
        case .glass: return "#FFBE78"
        }
    }

    /// Coin price. 0 = owned from the start, nil = comes with the No-Ads Pass.
    var coinPrice: Int? {
        for entry in RowhouseRules.skins where entry.id == rawValue {
            return entry.price
        }
        return nil
    }

    var isPassOnly: Bool { return coinPrice == nil }

    /// Preview tile for the shop: a lit house, one colour per skin, the pass skins use their prerendered glass tiles.
    var previewImage: String {
        switch self {
        case .candle: return "h1M1"
        case .moon: return "h4M1"
        case .rose: return "h5M1"
        case .mint: return "h3M1"
        case .aurora: return "h7M_aurora"
        case .glass: return "h2M_stained"
        }
    }
}

/// Which plan is picked on the No-Ads Pass screen.
enum RHPassPlan: String, CaseIterable {
    case yearly, monthly
}
