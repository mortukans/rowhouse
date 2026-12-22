import Foundation

/// A board before the first move. Three sources: levels.json (Decodable below), the Daily Block and Classic (RowhouseGenerator).
struct RowhouseLevel: Equatable {
    var id = 0
    /// 1 to 6: Cobble Lane, Canal Side, Snow Hill, Market Square, Harbour Row, Old Town Lights.
    var world = 1
    /// normal, new, hard or landmark.
    var tag = "normal"
    /// Key of the "Something new" card, if this level shows one.
    var twist: String?
    var mode = "street"
    var seed: UInt32 = 1
    var hard = 0
    var pal: [Int] = []
    var boost = 0
    var meter = 0
    var goals: [RowhouseGoal] = []
    var col = [Int](repeating: 0, count: 64)
    var link = [Int](repeating: 0, count: 64)
    var snow = [Int](repeating: 0, count: 64)
    var item = [Int](repeating: 0, count: 64)
    var mail = [Int](repeating: 0, count: 64)
    /// Levels 1 to 3 begin with a fixed tray.
    var tray: [RowhousePiece]?
    /// Houses placed for three stars and for two stars.
    var par: [Int] = []
    var day = 0

    init() {}
}

/// Reads the compact form of levels.json. See 04_LEVELS/schema.md.
extension RowhouseLevel: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, world, tag, twist, seed, hard, pal, boost, meter, goals, col, link, snow, cat, lantern, mail, tray, par
    }

    /// ["cat", 6] or ["colour", 14, 3]
    private struct CompactGoal: Decodable {
        let goal: RowhouseGoal

        init(from decoder: Decoder) throws {
            var list = try decoder.unkeyedContainer()
            let type = try list.decode(String.self)
            let need = try list.decode(Int.self)
            var colour = 0
            if !list.isAtEnd { colour = try list.decode(Int.self) }
            goal = RowhouseGoal(t: type, k: colour, need: need, got: 0)
        }
    }

    init(from decoder: Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(Int.self, forKey: .id)
        world = try box.decode(Int.self, forKey: .world)
        tag = try box.decode(String.self, forKey: .tag)
        twist = try box.decodeIfPresent(String.self, forKey: .twist)
        seed = try box.decode(UInt32.self, forKey: .seed)
        hard = try box.decode(Int.self, forKey: .hard)
        pal = try box.decode(String.self, forKey: .pal).compactMap { $0.wholeNumberValue }
        boost = try box.decodeIfPresent(Int.self, forKey: .boost) ?? 0
        meter = try box.decodeIfPresent(Int.self, forKey: .meter) ?? 0
        goals = try box.decode([CompactGoal].self, forKey: .goals).map { $0.goal }
        par = try box.decode([Int].self, forKey: .par)

        col = try box.decode(String.self, forKey: .col).map { letter in
            letter == "." ? RowhouseEngine.empty : (letter == "#" ? RowhouseEngine.park : letter.wholeNumberValue ?? 0)
        }
        link = try box.decode(String.self, forKey: .link).map { $0.wholeNumberValue ?? 0 }
        guard col.count == 64, link.count == 64 else {
            throw DecodingError.dataCorruptedError(forKey: .col, in: box, debugDescription: "Level \(id): board is not 64 cells")
        }
        for i in try box.decodeIfPresent([Int].self, forKey: .snow) ?? [] { snow[i] = 1 }
        for i in try box.decodeIfPresent([Int].self, forKey: .cat) ?? [] { item[i] = RowhouseEngine.cat }
        for i in try box.decodeIfPresent([Int].self, forKey: .lantern) ?? [] { item[i] = RowhouseEngine.lantern }
        for pair in try box.decodeIfPresent([[Int]].self, forKey: .mail) ?? [] where pair.count == 2 { mail[pair[0]] = pair[1] }
        if let list = try box.decodeIfPresent([[Int]].self, forKey: .tray) {
            tray = list.map { RowhousePiece(s: $0[0], c: $0[1], it: $0.count > 2 ? $0[2] : -1) }
        }
    }
}
