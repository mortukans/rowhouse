import Foundation

/// Boards made on the phone: the Daily Block and Classic. A line by line port of `proto/src/gen.js`.
/// The order of the random calls is part of the result. Do not tidy it up. Tests/daily-vectors.json checks it.
enum RowhouseGenerator {
    /// Same order as in gen.js. The generator picks by index.
    static let kinds = [
        "skyline", "valley", "hill", "corners", "diamond", "frame",
        "streets", "avenues", "blocks", "steps", "scatter", "crossing"
    ]

    private static let trees: [[Int]] = [
        [], [27, 36], [28, 35], [27, 28], [35, 36], [18, 21, 42, 45], [0, 7, 56, 63], [27, 28, 35, 36],
        [9, 14, 49, 54], [19, 20, 43, 44], [3, 4, 59, 60], [24, 31, 32, 39], [26, 29, 34, 37], [10, 13, 50, 53]
    ]

    struct Options {
        var mode = "street"
        var seed: UInt32 = 1
        var hard = 0
        var density = 0.0
        var pal: [Int] = []
        var trees = 0
        var cats = 0
        var lanterns = 0
        var snow = 0
        /// Number of mailboxes and letters for each.
        var mail: (count: Int, letters: Int)?
        var goals: [RowhouseGoal] = []
        var boost = 0
        var meter = 0
    }

    private static func shuffled(_ rng: inout UInt32, _ list: [Int]) -> [Int] {
        var result = list
        var k = result.count - 1
        while k > 0 {
            result.swapAt(k, RowhouseEngine.randomInt(&rng, k + 1))
            k -= 1
        }
        return result
    }

    private static func edge(_ x: Int) -> Int { return min(x, 7 - x) }

    // MARK: Masks: how a street looks before the first move

    private static func mask(_ kind: String, _ rng: inout UInt32, _ d: Double) -> [Bool] {
        var m = [Bool](repeating: false, count: 64)
        func column(_ c: Int, height: Int) {
            for r in 0..<max(0, min(7, height)) { m[(7 - r) * 8 + c] = true }
        }
        switch kind {
        case "skyline":
            var heights: [Int] = []
            for _ in 0..<4 {
                heights.append(max(1, RowhouseEngine.jsRound(d * 8 + RowhouseEngine.random(&rng) * 3.4 - 1.7)))
            }
            for c in 0..<8 { column(c, height: heights[c < 4 ? c : 7 - c]) }
        case "valley":
            let k = d * 9
            for c in 0..<8 {
                let slope = 1.25 - Double(edge(c)) * 0.38
                column(c, height: RowhouseEngine.jsRound(k * slope + RowhouseEngine.random(&rng) * 0.9))
            }
        case "hill":
            let k = d * 9
            for c in 0..<8 { column(c, height: RowhouseEngine.jsRound(k * (0.35 + Double(edge(c)) * 0.42))) }
        case "corners":
            let k = 1.5 + d * 5
            for r in 0..<8 {
                for c in 0..<8 where Double(edge(c) + edge(r)) < k - 0.5 && !(edge(c) == 3 || edge(r) == 3) {
                    m[r * 8 + c] = true
                }
            }
        case "diamond":
            let k = 1 + d * 5.5
            for r in 0..<8 {
                for c in 0..<8 where abs(Double(c) - 3.5) + abs(Double(r) - 3.5) <= k { m[r * 8 + c] = true }
            }
        case "frame":
            let k = d > 0.4 ? 2 : 1
            let gap = RowhouseEngine.randomInt(&rng, 3)
            for r in 0..<8 {
                for c in 0..<8 {
                    let x = edge(c)
                    let y = edge(r)
                    if min(x, y) == k - 1 && x != gap + 1 && y != 2 {
                        m[r * 8 + c] = true
                    } else if k == 2 && min(x, y) == 0 && (x + y) % 3 == 0 {
                        m[r * 8 + c] = true
                    }
                }
            }
        case "streets", "avenues":
            let rows = shuffled(&rng, [0, 1, 2, 3, 4, 5, 6, 7]).prefix(max(2, RowhouseEngine.jsRound(d * 11)))
            for r in rows {
                let gap = RowhouseEngine.randomInt(&rng, 4)
                let width = 1 + RowhouseEngine.randomInt(&rng, 2)
                for c in 0..<8 where !(edge(c) >= gap && edge(c) < gap + width) { m[r * 8 + c] = true }
            }
            if kind == "avenues" {
                var turned = [Bool](repeating: false, count: 64)
                for i in 0..<64 { turned[(i & 7) * 8 + (i >> 3)] = m[i] }
                m = turned
            }
        case "blocks":
            for y in 0..<4 {
                for x in 0..<2 {
                    let roll = RowhouseEngine.random(&rng)
                    if roll >= d * 1.25 { continue }
                    for a in 0..<2 {
                        for b in 0..<2 {
                            m[(y * 2 + a) * 8 + x * 2 + b] = true
                            m[(y * 2 + a) * 8 + 7 - x * 2 - b] = true
                        }
                    }
                }
            }
        case "steps":
            let k = RowhouseEngine.jsRound(d * 12)
            let isFlipped = RowhouseEngine.randomInt(&rng, 2) != 0
            for r in 0..<8 {
                for c in 0..<8 {
                    let x = isFlipped ? 7 - c : c
                    if x + (7 - r) < k && x < 7 && r > 0 { m[r * 8 + c] = true }
                }
            }
        case "scatter":
            for r in 0..<8 {
                for c in 0..<4 {
                    let roll = RowhouseEngine.random(&rng)
                    if roll >= d { continue }
                    m[r * 8 + c] = true
                    m[r * 8 + 7 - c] = true
                }
            }
        default: // crossing
            let w = d > 0.45 ? 1 : 0
            for r in 0..<8 {
                for c in 0..<8 where (edge(c) >= 3 - w) != (edge(r) >= 3 - w) {
                    m[r * 8 + c] = edge(c) != 0 && edge(r) != 0
                }
            }
        }
        return m
    }

    // MARK: Board

    static func makeBoard(_ o: Options) -> RowhouseLevel {
        var rng: UInt32 = o.seed ^ 0x51ED27
        let kind = kinds[RowhouseEngine.randomInt(&rng, kinds.count)]
        var m = o.density > 0 ? mask(kind, &rng, o.density) : [Bool](repeating: false, count: 64)
        var col = [Int](repeating: 0, count: 64)
        var link = [Int](repeating: 0, count: 64)
        for i in trees[o.trees] {
            m[i] = false
            col[i] = RowhouseEngine.park
        }

        // At least one gap in every line.
        for line in 0..<16 {
            var full: [Int] = []
            var open = 0
            for i in RowhouseEngine.lineCells(line) where col[i] != RowhouseEngine.park {
                if m[i] { full.append(i) } else { open += 1 }
            }
            if !full.isEmpty && open < 1 { m[full[RowhouseEngine.randomInt(&rng, full.count)]] = false }
        }

        // Vertical runs become houses of 1 to 4 storeys, neighbours in different colours.
        for c in 0..<8 {
            var r = 7
            while r >= 0 {
                let i = r * 8 + c
                if !m[i] {
                    r -= 1
                    continue
                }
                var run = 0
                while r - run >= 0 && m[i - run * 8] { run += 1 }
                var height = min(run, 1 + RowhouseEngine.randomInt(&rng, 4))
                if run - height == 1 && height < 4 { height = run }
                var taken: Set<Int> = []
                if c > 0 {
                    for k in 0..<height { taken.insert(col[i - k * 8 - 1]) }
                }
                if r < 7 { taken.insert(col[i + 8]) }
                var free = o.pal.filter { !taken.contains($0) }
                if free.isEmpty { free = o.pal }
                let colour: Int
                if o.boost != 0 && free.contains(o.boost) && RowhouseEngine.random(&rng) < 0.35 {
                    colour = o.boost
                } else {
                    colour = free[RowhouseEngine.randomInt(&rng, free.count)]
                }
                for k in 0..<height {
                    col[i - k * 8] = colour
                    link[i - k * 8] = (k < height - 1 ? RowhouseEngine.up : 0) | (k > 0 ? RowhouseEngine.down : 0)
                }
                r -= height
            }
        }

        var level = RowhouseLevel()
        var houses: [Int] = []
        var roofs: [Int] = []
        var ground: [Int] = []
        for i in 0..<64 {
            if col[i] != 0 && col[i] != RowhouseEngine.park {
                houses.append(i)
                if link[i] & RowhouseEngine.up == 0 { roofs.append(i) }
            }
            if col[i] != RowhouseEngine.park { ground.append(i) }
        }
        // Roofs first: cats like it up there.
        let firstSpots = shuffled(&rng, roofs)
        let otherSpots = shuffled(&rng, houses.filter { !roofs.contains($0) })
        var spots = firstSpots + otherSpots
        for i in spots.prefix(o.cats) { level.item[i] = RowhouseEngine.cat }
        spots = Array(spots.dropFirst(o.cats))
        for i in spots.prefix(o.lanterns) { level.item[i] = RowhouseEngine.lantern }
        spots = Array(spots.dropFirst(o.lanterns))
        for i in spots.prefix(o.snow) { level.snow[i] = 1 }
        if let mail = o.mail {
            for i in shuffled(&rng, ground).prefix(mail.count) { level.mail[i] = mail.letters }
        }

        let found = [
            "cat": level.item.filter { $0 == RowhouseEngine.cat }.count,
            "snow": level.snow.filter { $0 != 0 }.count,
            "mail": level.mail.reduce(0, +)
        ]
        level.goals = o.goals.map { goal in
            var copy = goal
            copy.need = found[goal.t] ?? goal.need
            return copy
        }.filter { $0.need > 0 }
        level.mode = o.mode
        level.seed = o.seed
        level.hard = o.hard
        level.pal = o.pal
        level.boost = o.boost
        level.meter = o.meter
        level.col = col
        level.link = link
        return level
    }

    // MARK: Daily Block and Classic

    /// `day` = whole local days since 1 January 2026. Monday is gentle, Sunday is hard.
    /// Players must get `RowhousePlanner.fairDaily(day:)`, which skips the rare board nobody can finish.
    static func daily(day: Int, salt: Int = 0) -> RowhouseLevel {
        var rng: UInt32 = UInt32(truncatingIfNeeded: day) &* 2_654_435_761 &+ UInt32(truncatingIfNeeded: salt * 977)
        let weekday = (day + 3) % 7
        let pal = Array(shuffled(&rng, [1, 2, 3, 4, 5, 6, 7]).prefix(5))
        let t = Double(weekday) / 6
        var o = Options()
        o.mode = "daily"
        o.seed = rng ^ 0xDA11
        o.hard = RowhouseEngine.jsRound(5 + t * 40)
        o.density = 0.25 + t * 0.2
        o.pal = pal
        o.trees = RowhouseEngine.random(&rng) < 0.35 ? 1 + RowhouseEngine.randomInt(&rng, 13) : 0
        let n = 5 + weekday
        let themeCount = weekday < 2 ? 1 : (weekday < 6 ? 2 : 3)
        for theme in shuffled(&rng, [0, 1, 2, 3, 4]).prefix(themeCount) {
            switch theme {
            case 0:
                o.cats = n
                o.goals.append(RowhouseGoal(t: "cat", k: 0, need: 0, got: 0))
            case 1:
                o.goals.append(RowhouseGoal(t: "lantern", k: 0, need: 6 + weekday * 2, got: 0))
            case 2:
                o.boost = pal[0]
                o.goals.append(RowhouseGoal(t: "colour", k: pal[0], need: 14 + weekday * 3, got: 0))
            case 3:
                o.mail = (count: 3 + (weekday >> 1), letters: 2)
                o.goals.append(RowhouseGoal(t: "mail", k: 0, need: 0, got: 0))
            default:
                o.snow = n + 1
                o.goals.append(RowhouseGoal(t: "snow", k: 0, need: 0, got: 0))
            }
        }
        var level = makeBoard(o)
        level.day = day
        level.world = day % 6 + 1
        level.par = [18 + weekday * 4, 30 + weekday * 5]
        return level
    }

    static func classic(seed: UInt32) -> RowhouseLevel {
        var rng = seed
        var level = RowhouseLevel()
        level.mode = "classic"
        level.seed = seed
        level.pal = Array(shuffled(&rng, [1, 2, 3, 4, 5, 6, 7]).prefix(5))
        return level
    }

    /// Whole days since 1 January 2026 in the player's own time zone, the same as dayNo() in core.js.
    static func dayNumber(for date: Date, calendar: Calendar = .current) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? utc.timeZone
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        let parts = local.dateComponents([.year, .month, .day], from: date)
        guard let today = utc.date(from: parts),
              let start = utc.date(from: DateComponents(year: 2026, month: 1, day: 1)) else { return 0 }
        return Int((today.timeIntervalSince(start) / 86_400).rounded(.down))
    }
}
