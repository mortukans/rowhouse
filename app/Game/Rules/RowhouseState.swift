import Foundation

/// One piece in the tray. Short names on purpose: they are the keys in levels.json, test-vectors.json and the saved game.
struct RowhousePiece: Codable, Equatable {
    /// Index into RowhouseEngine.shapes.
    var s: Int
    /// 1 to 7 house colour, 8 lamp post.
    var c: Int
    /// Which cell of the shape carries a lantern, or -1.
    var it: Int
}

struct RowhouseGoal: Codable, Equatable {
    /// line, cat, lantern, colour, mail, snow or party.
    var t: String
    /// The house colour for a colour goal, else 0.
    var k: Int
    var need: Int
    var got: Int
}

/// A whole game. Codable, so leaving in the middle is: encode this, decode it later.
struct RowhouseState: Codable, Equatable {
    struct Config: Codable, Equatable {
        var hard: Int
        var pal: [Int]
        var boost: Int
    }

    /// street, daily, classic or tut.
    var mode: String
    var col: [Int]
    var link: [Int]
    var snow: [Int]
    var item: [Int]
    var mail: [Int]
    var tray: [RowhousePiece?]
    var score: Int
    var combo: Int
    /// Drops since the last cleared line.
    var idle: Int
    /// Evening meter, 0 to 100.
    var meter: Int
    var night: Int
    /// 1 when the meter is full and night comes with the next set.
    var pending: Int
    var rng: UInt32
    var pieces: Int
    var sets: Int
    var mercy: Int
    var tight: Int
    var lines: Int
    var parties: Int
    var revived: Int
    /// 0 running, 1 lost, 2 won.
    var over: Int
    var goals: [RowhouseGoal]
    var cfg: Config
}

/// What happened in one move. The scene turns this into animation and sound.
struct RowhouseEvents: Codable, Equatable {
    struct Item: Codable, Equatable {
        var i: Int
        var t: String
    }

    struct Party: Codable, Equatable {
        var line: Int
        var colour: Int
    }

    var placed: [Int] = []
    var rows: [Int] = []
    var cols: [Int] = []
    var cleared: [Int] = []
    var melted: [Int] = []
    var mail: [Int] = []
    var items: [Item] = []
    var parties: [Party] = []
    var gained = 0
    var combo = 0
    var mult = 0
    var nightStart = 0
    var nightEnd = 0
    var dealt = 0
    var sweep = 0
    /// The 4 x 4 patch of a revive.
    var cells: [Int] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case placed, rows, cols, cleared, melted, mail, items, parties
        case gained, combo, mult, nightStart, nightEnd, dealt, sweep, cells
    }

    /// Helpers write fewer keys than moves do, so every key may be missing.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        placed = try box.decodeIfPresent([Int].self, forKey: .placed) ?? []
        rows = try box.decodeIfPresent([Int].self, forKey: .rows) ?? []
        cols = try box.decodeIfPresent([Int].self, forKey: .cols) ?? []
        cleared = try box.decodeIfPresent([Int].self, forKey: .cleared) ?? []
        melted = try box.decodeIfPresent([Int].self, forKey: .melted) ?? []
        mail = try box.decodeIfPresent([Int].self, forKey: .mail) ?? []
        items = try box.decodeIfPresent([Item].self, forKey: .items) ?? []
        parties = try box.decodeIfPresent([Party].self, forKey: .parties) ?? []
        gained = try box.decodeIfPresent(Int.self, forKey: .gained) ?? 0
        combo = try box.decodeIfPresent(Int.self, forKey: .combo) ?? 0
        mult = try box.decodeIfPresent(Int.self, forKey: .mult) ?? 0
        nightStart = try box.decodeIfPresent(Int.self, forKey: .nightStart) ?? 0
        nightEnd = try box.decodeIfPresent(Int.self, forKey: .nightEnd) ?? 0
        dealt = try box.decodeIfPresent(Int.self, forKey: .dealt) ?? 0
        sweep = try box.decodeIfPresent(Int.self, forKey: .sweep) ?? 0
        cells = try box.decodeIfPresent([Int].self, forKey: .cells) ?? []
    }
}
