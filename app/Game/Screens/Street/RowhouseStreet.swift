import Foundation

/// One plot of the home street, worked out from its level number alone (port of `houseOf` in street.js).
struct StreetHouse: Equatable {
    /// Tile family 1...7: images h<colour>B/M/T. Never the same as the plot to the left.
    var colour: Int
    /// 2...4 storeys.
    var storeys: Int
    /// Landmark id (sprite mark_<id>) on every 10th plot, else nil.
    var landmark: String?
    /// How many residents had moved in before this plot.
    var residents: Int
}

/// Pure functions behind the home street. No state, no UI.
enum RowhouseStreet {
    static let plotCount = 300
    static let plotIDs: [Int] = Array(1...300)
    static let levelsPerWorld = 50

    // world.1 ... world.6
    static let worldNames: [String] = ["Cobble Lane", "Canal Side", "Snow Hill", "Market Square", "Harbour Row", "Old Town Lights"]

    // MARK: - Port of street.js / core.js

    /// core.js `hash(n)`: Math.imul mixing on 32 bits, result in 0..<1.
    static func hash(_ n: Int) -> Double {
        var x: UInt32 = UInt32(truncatingIfNeeded: n)
        x = (x ^ (x >> 15)) &* 0x2c1b_3c6d
        x = (x ^ (x >> 12)) &* 0x297a_2d39
        x = x ^ (x >> 15)
        return Double(x) / 4_294_967_296.0
    }

    /// street.js `houseOf(id)`.
    static func houseOf(_ id: Int) -> StreetHouse {
        var colour: Int = 1 + Int(floor(hash(id * 31 + 7) * 7))
        let previous: Int = 1 + Int(floor(hash((id - 1) * 31 + 7) * 7))
        if colour == previous { colour = colour % 7 + 1 }
        let storeys: Int = 2 + Int(floor(hash(id * 17 + 3) * 3))
        var landmark: String? = nil
        let marks: [String] = RowhouseRules.landmarks
        if id >= 10 && id % 10 == 0 && !marks.isEmpty {
            landmark = marks[(id / 10 - 1) % marks.count]
        }
        var residents: Int = 0
        for entry in RowhouseRules.residents where entry.level < id { residents += 1 }
        return StreetHouse(colour: colour, storeys: storeys, landmark: landmark, residents: residents)
    }

    /// drawHouse: storey k of a built house has its windows lit unless this hash says otherwise.
    static func isLit(plot id: Int, storey k: Int) -> Bool {
        return hash(id * 13 + k * 5) < 0.82
    }

    /// B for the ground storey, T for the roof, M in between.
    static func storeyKind(_ k: Int, of storeys: Int) -> String {
        if k == 0 { return "B" }
        if k == storeys - 1 { return "T" }
        return "M"
    }

    /// Tile image for one storey. Lit windows follow the chosen window light where art exists
    /// (Northern Lights and Stained Glass have their own tiles; the other lights only change the glow).
    static func tileName(colour: Int, kind: String, lit: Bool, skin: String) -> String {
        if lit && (skin == "aurora" || skin == "glass") {
            return "h\(colour)\(kind)_\(skin)"
        }
        return "h\(colour)\(kind)\(lit ? 1 : 0)"
    }

    /// game.js GLOW: colour of the glow around lit windows, as RGB 0...255.
    static func glowRGB(skin: String) -> (r: Double, g: Double, b: Double) {
        switch skin {
        case "moon": return (130, 190, 255)
        case "rose": return (255, 120, 170)
        case "mint": return (110, 235, 160)
        case "aurora": return (150, 170, 255)
        case "glass": return (255, 190, 120)
        default: return (255, 118, 22)
        }
    }

    /// A resident leans out of the first-floor window of some built houses.
    static func residentInWindow(plot id: Int, house: StreetHouse) -> String? {
        guard id % 5 == 2, house.residents > 0, house.storeys > 2, house.landmark == nil else { return nil }
        let people: [String] = RowhouseRules.residents.map { $0.id }
        let index: Int = (id * 7 + id / 5) % house.residents
        guard index >= 0, index < people.count else { return nil }
        return "res_" + people[index]
    }

    /// A cat sits on some low roofs.
    static func catOnRoof(plot id: Int, house: StreetHouse) -> String? {
        guard id % 7 == 3, house.storeys < 4, house.landmark == nil else { return nil }
        let cats: [String] = ["cat_ginger", "cat_black", "cat_white"]
        return cats[id % 3]
    }

    /// Lamp posts every 4th plot, kept away from the building site and the mayor.
    static func hasLamp(plot id: Int, house: StreetHouse, current: Int) -> Bool {
        return id % 4 == 0 && house.landmark == nil && id != current && id != current + 1
    }

    /// A dark post marks where one street ends and the next begins.
    static func startsNewStreet(plot id: Int) -> Bool {
        return id > 1 && (id - 1) % levelsPerWorld == 0
    }

    // MARK: - Layout and words

    /// street.js `streetSize` on the home screen: tile = clamp(H / 15, 54, 66).
    static func tileSize(screenHeight: Double) -> Double {
        return (min(66, max(54, screenHeight / 15))).rounded()
    }

    /// street.js `plotW`: landmark plots are 2.3 tiles wide.
    static func plotWidth(_ id: Int, tile: Double) -> Double {
        return id % 10 == 0 ? tile * 2.3 : tile
    }

    /// 1...6 for a plot or level number.
    static func world(of id: Int) -> Int {
        let w: Int = (max(1, id) - 1) / levelsPerWorld + 1
        return min(6, max(1, w))
    }

    static func worldName(_ world: Int) -> String {
        let i: Int = min(worldNames.count - 1, max(0, world - 1))
        return worldNames[i]
    }

    /// Houses built on the given street, 0...50 (ui.js `streetName`).
    static func built(world: Int, currentLevel: Int) -> Int {
        return min(levelsPerWorld, max(0, currentLevel - 1 - (world - 1) * levelsPerWorld))
    }

    /// 12430 -> "12,430" whatever the phone's region (the English strings use commas).
    static func grouped(_ n: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// ui.js `goalIcon`: the picture for a goal. `overlay` sits on top (snow on a house).
    static func goalIcon(_ goal: RowhouseGoal) -> (base: String, overlay: String?) {
        switch goal.t {
        case "cat": return ("cat_ginger", nil)
        case "lantern": return ("lantern", nil)
        case "mail": return ("letter", nil)
        case "colour":
            let k: Int = (goal.k >= 1 && goal.k <= 7) ? goal.k : 1
            return ("h\(k)S0", nil)
        case "snow": return ("h1S0", "snow_cell")
        case "party": return ("ic_party", nil)
        default: return ("ic_line", nil)
        }
    }

    /// goal.* labels, for VoiceOver.
    static func goalLabel(_ goal: RowhouseGoal) -> String {
        switch goal.t {
        case "cat": return "Bring the cats home"       // goal.cat
        case "lantern": return "Light the lanterns"     // goal.lantern
        case "colour": return "Light these houses"      // goal.colour
        case "mail": return "Deliver the letters"       // goal.mail
        case "snow": return "Melt the snow"             // goal.snow
        case "party": return "Throw Street Parties"     // goal.party
        default: return "Fill rows or columns"          // goal.line
        }
    }
}
