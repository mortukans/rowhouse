import Foundation

/// What Rowhouse saves on top of the shared SaveData. Store it with `save.setValue(progress, key: RowhouseProgress.key)`.
/// The shared save already holds coins, stars per level, helpers (hint, undo, crane, van), streak, gifts, skins and settings.
struct RowhouseProgress: Codable, Equatable {
    static let key = "rowhouse"

    var gotStartHelpers = false
    /// Games started per level since its last win. Attempt n deals new pieces on the same board.
    var attempts: [Int: Int] = [:]
    /// Keys of the "Something new" cards that were shown.
    var seenTwists: [String] = []
    var liftsHigh = true
    var parties = 0
    var catsHome = 0
    /// The board the player left in the middle.
    var openGame: OpenGame?
    /// The three onboarding boards were played (or the player already had progress before onboarding existed).
    var onboardingDone = false

    enum CodingKeys: String, CodingKey {
        case gotStartHelpers, attempts, seenTwists, liftsHigh, parties, catsHome, openGame, onboardingDone
    }

    struct OpenGame: Codable, Equatable {
        /// GameMode.rawValue: journey, daily or endless.
        var mode: String
        var level: Int
        /// RowhouseGenerator.dayNumber for a Daily Block, else 0.
        var day: Int
        var seed: UInt32
        var state: RowhouseState
    }
}

/// Every key is optional when reading, so a save written by an older build (without a newer key) still loads
/// instead of falling back to a blank RowhouseProgress. In an extension, so `RowhouseProgress()` keeps working.
extension RowhouseProgress {
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        gotStartHelpers = try values.decodeIfPresent(Bool.self, forKey: .gotStartHelpers) ?? false
        attempts = try values.decodeIfPresent([Int: Int].self, forKey: .attempts) ?? [:]
        seenTwists = try values.decodeIfPresent([String].self, forKey: .seenTwists) ?? []
        liftsHigh = try values.decodeIfPresent(Bool.self, forKey: .liftsHigh) ?? true
        parties = try values.decodeIfPresent(Int.self, forKey: .parties) ?? 0
        catsHome = try values.decodeIfPresent(Int.self, forKey: .catsHome) ?? 0
        // A broken open game must not cost the rest of the progress.
        openGame = try? values.decodeIfPresent(OpenGame.self, forKey: .openGame)
        onboardingDone = try values.decodeIfPresent(Bool.self, forKey: .onboardingDone) ?? false
    }
}

/// Numbers from GAME-DESIGN.md section 8. The ones the kit needs also live in Resources/remote_config.json.
enum RowhouseRules {
    static let startHelpers = ["undo": 3, "hint": 2, "crane": 2, "van": 2]
    static let prices = ["undo": 20, "hint": 30, "crane": 80, "van": 60]
    static let reviveCoins = 100
    static let coinsPerParty = 5
    static let dailyCoins = 60
    static let freeCoins = 30

    /// Paid when a Classic game ends.
    static func classicCoins(score: Int) -> Int {
        return min(60, max(5, RowhouseEngine.jsRound(Double(score) / 250)))
    }

    /// Coin price, 0 = owned from the start, nil = pass only.
    static let skins: [(id: String, price: Int?)] = [
        ("candle", 0), ("moon", 500), ("rose", 800), ("mint", 800), ("aurora", nil), ("glass", nil)
    ]

    /// Sprite res_<id>. The resident moves in when this level is finished.
    static let residents: [(id: String, level: Int)] = [
        ("rosa", 3), ("otto", 8), ("pim", 14), ("lena", 22), ("post", 32), ("ada", 45),
        ("nils", 60), ("cap", 80), ("mina", 105), ("gus", 140), ("iva", 190), ("sol", 240)
    ]

    /// Sprite mark_<id>. One on every 10th plot, repeating.
    static let landmarks = ["bakery", "clock", "glass", "cinema", "mill", "light", "hall"]
}
