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
    /// The boards the player left in the middle, one per mode, keyed by GameMode.rawValue.
    var openGames: [String: OpenGame] = [:]
    /// Daily Block games started per day (RowhouseGenerator.dayNumber). Attempt n deals new pieces on the same board.
    var dailyAttempts: [Int: Int] = [:]
    /// The three onboarding boards were played (or the player already had progress before onboarding existed).
    var onboardingDone = false

    enum CodingKeys: String, CodingKey {
        case gotStartHelpers, attempts, seenTwists, liftsHigh, parties, catsHome, openGames, dailyAttempts, onboardingDone
    }

    /// Builds before R03-10-007 kept a single open game under this key.
    enum LegacyKeys: String, CodingKey {
        case openGame
    }

    /// Old single-slot accessor, kept so older call sites compile. Reading gives any open game;
    /// setting nil drops ALL open games (use clearOpenGame(mode:) to drop one); setting a game stores it under its mode.
    var openGame: OpenGame? {
        get {
            let modes: [String] = openGames.keys.sorted()
            guard let first = modes.first else { return nil }
            return openGames[first]
        }
        set {
            if let game = newValue {
                openGames[game.mode] = game
            } else {
                openGames.removeAll()
            }
        }
    }

    /// Drops the open game of one mode (GameMode.rawValue); the other modes keep theirs.
    mutating func clearOpenGame(mode: String) {
        openGames[mode] = nil
    }

    /// A lost board is kept until its result is booked: while the one revive offer is still due, and in Classic also
    /// after a revive (its score, best score and coins are only booked after the lights-out; a kill in between lost them).
    static func keepsLostBoard(mode: String, revived: Int) -> Bool {
        return revived == 0 || mode == "endless"
    }

    /// The game left in this mode, if it is this level and day and may come back.
    func restorable(mode: String, level: Int, day: Int) -> RowhouseState? {
        guard let open = openGames[mode], open.level == level, open.day == day else { return nil }
        switch open.state.over {
        case 0: return open.state
        case 1: return RowhouseProgress.keepsLostBoard(mode: mode, revived: open.state.revived) ? open.state : nil
        default: return nil
        }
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
        let games: [String: OpenGame]? = try? values.decodeIfPresent([String: OpenGame].self, forKey: .openGames)
        openGames = games ?? [:]
        dailyAttempts = (try? values.decodeIfPresent([Int: Int].self, forKey: .dailyAttempts)) ?? [:]
        // Migrate the single open game of an older save into its mode's slot.
        if let legacy = try? decoder.container(keyedBy: LegacyKeys.self) {
            let old: OpenGame? = try? legacy.decodeIfPresent(OpenGame.self, forKey: .openGame)
            if let old = old, openGames[old.mode] == nil {
                openGames[old.mode] = old
            }
        }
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
