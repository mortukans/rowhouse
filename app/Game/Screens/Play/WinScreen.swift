import SwiftUI

/// What the win screen can announce besides the house itself.
enum WinUnlock: Equatable {
    /// A resident moves in. `portrait` is a Sprites name such as "res_rosa".
    case resident(name: String, portrait: String?)
    /// A landmark is built, e.g. "Otto's Bakery".
    case landmark(name: String)
}

/// 22_win. Full screen over the night street: sign, stars pop in one by one,
/// the new house builds itself floor by floor, then the result card.
struct WinScreen: View {
    private let houseNumber: Int
    private let streetName: String
    private let world: Int
    private let stars: Int
    private let houseTiles: [String]
    private let housesPlaced: Int
    private let coins: Int
    private let isHard: Bool
    private let unlock: WinUnlock?
    private let streetStars: [Int: Int]
    private let skin: String
    private let canDouble: Bool
    private let onDouble: () -> Void
    private let onNext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownStars: Int = 0
    @State private var builtFloors: Int = 0
    @State private var shownCoins: Int = 0
    @State private var cardShown: Bool = false

    /// - Parameters:
    ///   - houseNumber: the level number; the house joins the street under this number.
    ///   - streetName: world name, e.g. "Cobble Lane".
    ///   - world: 1...6, picks the night background "bg_home_<world>_night".
    ///   - stars: 0...3 earned.
    ///   - houseTiles: tile image names bottom to top, e.g. ["h3B1", "h3M1", "h3M1", "h3T1"].
    ///   - housesPlaced: pieces placed this level.
    ///   - coins: coins earned (pass the doubled value after the ad; the number updates).
    ///   - isHard: hard street (every 10th level) shows "Hard street done" on a red sign.
    ///   - streetStars: stars of the neighbouring plots (missing ones show 3).
    ///   - skin: the window light of the street (RHSkin raw value).
    ///   - canDouble: show "Double coins" (coins > 0, not yet doubled, rewarded ad ready).
    init(
        houseNumber: Int,
        streetName: String,
        world: Int,
        stars: Int,
        houseTiles: [String],
        housesPlaced: Int,
        coins: Int,
        isHard: Bool = false,
        unlock: WinUnlock? = nil,
        streetStars: [Int: Int] = [:],
        skin: String = "candle",
        canDouble: Bool,
        onDouble: @escaping () -> Void,
        onNext: @escaping () -> Void
    ) {
        self.houseNumber = houseNumber
        self.streetName = streetName
        self.world = min(max(world, 1), 6)
        self.stars = min(max(stars, 0), 3)
        self.houseTiles = houseTiles
        self.housesPlaced = housesPlaced
        self.coins = coins
        self.isHard = isHard
        self.unlock = unlock
        self.streetStars = streetStars
        self.skin = skin
        self.canDouble = canDouble
        self.onDouble = onDouble
        self.onNext = onNext
    }

    var body: some View {
        ZStack {
            backdrop
            foreground
        }
        .task { await runIntro() }
        .onChange(of: coins) { _, newValue in
            if reduceMotion {
                shownCoins = newValue
            } else {
                withAnimation(.easeOut(duration: 0.3)) {
                    shownCoins = newValue
                }
            }
        }
    }

    // MARK: Layers

    /// The night sky of the world; the street itself is drawn in the foreground, standing on the card.
    private var backdrop: some View {
        GeometryReader { geometry in
            let size: CGSize = geometry.size
            Image("bg_home_\(world)_night")
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
        }
        .ignoresSafeArea()
    }

    private var foreground: some View {
        VStack(spacing: 0) {
            // win.title / win.titleHard
            StreetSign(isHard ? "Hard street done" : "Moved in", color: isHard ? .red : .green, size: 40)
                .playPopIn(delay: 0.0)
                .padding(.top, 8)

            starsRow
                .padding(.top, 44)
                .zIndex(2)

            street
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: 120)
                .overlay(alignment: .bottomTrailing) {
                    // Mayor Mittens stands on the pavement at the right, watching the new house.
                    MayorView(.happy, size: 92)
                        .offset(x: 10, y: -12)
                        .playPopIn(delay: 0.9)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .zIndex(1)

            resultCard
                .padding(.horizontal, 14)
                .padding(.bottom, 10 + PlayTopGap.extra)
                .offset(y: cardShown ? 0 : 60)
                .opacity(cardShown ? 1 : 0)
                // R02 N-R02-2: while the house builds the card is invisible. Its buttons are not there for
                // VoiceOver or UI tests either, so a "Next" can only be found (and tapped) once it shows.
                .allowsHitTesting(cardShown)
                .accessibilityHidden(!cardShown)
                .zIndex(3)
        }
    }

    private var starsRow: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                let won: Bool = index < shownStars
                let side: CGFloat = index == 1 ? 110 : 86
                Image(won ? "star_won" : "star_empty")
                    .resizable()
                    .scaledToFit()
                    .frame(width: side, height: side)
                    .scaleEffect(won ? 1.0 : 0.82)
                    .offset(y: index == 1 ? -16 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(stars) of 3"))
    }

    // MARK: Street

    /// The plots around the new house, as on the home street: two built neighbours on the left, the new house
    /// in the middle (it builds up floor by floor), the next building site with its crane on the right.
    /// The pavement sits just above the result card.
    private var street: some View {
        GeometryReader { geometry in
            let size: CGSize = geometry.size
            // Leave room under the pavement line for the plot plaques and their stars.
            let ground: CGFloat = max(0, size.height - 50)
            let tile: CGFloat = streetTile(width: size.width, ground: ground)
            let up: CGFloat = StreetPlotView.above(tile: tile)
            let plots: [WinPlot] = plotLayout(width: size.width, tile: tile)
            let mid: Int = streetCentre

            ZStack(alignment: .topLeading) {
                WinPavement()
                    .frame(width: size.width, height: 34)
                    .offset(y: ground - 2)

                Image("fx_glow")
                    .resizable()
                    .scaledToFit()
                    .frame(width: tile * 3.2, height: tile * 3.2)
                    .opacity(builtFloors > 0 ? 0.75 : 0.0)
                    .position(x: size.width / 2, y: ground - tile * 1.6)

                ForEach(plots) { plot in
                    plotView(plot.id, tile: tile)
                        .mask(alignment: .bottom) {
                            Rectangle()
                                .frame(height: plot.id == mid ? revealHeight(tile: tile) : up + StreetPlotView.below)
                        }
                        .offset(x: plot.x, y: ground - up)
                        .zIndex(plot.id == mid + 1 ? 1 : 0)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The plot of the new house (the level number, kept on the street).
    private var streetCentre: Int {
        return min(RowhouseStreet.plotCount, max(1, houseNumber))
    }

    @ViewBuilder
    private func plotView(_ id: Int, tile: CGFloat) -> some View {
        let mid: Int = streetCentre
        let plotStars: Int = id == mid ? stars : (streetStars[id] ?? 3)
        if id > mid + 1 {
            // Further down the street: an unbuilt silhouette (and no second Mittens).
            StreetPlotView(id: id, tile: tile, currentLevel: mid, stars: 0, skin: skin)
        } else {
            // Built up to the new house, the crane on the next plot.
            StreetPlotView(id: id, tile: tile, currentLevel: mid + 1, stars: plotStars, skin: skin)
        }
    }

    /// Plot ids and their left edges, the new house centred on the screen.
    private func plotLayout(width: CGFloat, tile: CGFloat) -> [WinPlot] {
        let mid: Int = streetCentre
        let midWidth: CGFloat = plotWidth(mid, tile: tile)
        var result: [WinPlot] = []
        let midX: CGFloat = (width - midWidth) / 2
        result.append(WinPlot(id: mid, x: midX))
        var left: CGFloat = midX
        var id: Int = mid - 1
        while id >= 1 && left > 0 {
            left -= plotWidth(id, tile: tile)
            result.append(WinPlot(id: id, x: left))
            id -= 1
        }
        var right: CGFloat = midX + midWidth
        id = mid + 1
        while id <= RowhouseStreet.plotCount && right < width {
            result.append(WinPlot(id: id, x: right))
            right += plotWidth(id, tile: tile)
            id += 1
        }
        return result
    }

    private func plotWidth(_ id: Int, tile: CGFloat) -> CGFloat {
        return CGFloat(RowhouseStreet.plotWidth(id, tile: Double(tile)))
    }

    /// As large as the design (about 4.5 plots across) while the tallest house still clears the stars.
    private func streetTile(width: CGFloat, ground: CGFloat) -> CGFloat {
        let mid: Int = streetCentre
        var tallest: CGFloat = 2
        for id in (mid - 2)...(mid + 1) where id >= 1 && id <= RowhouseStreet.plotCount {
            let house: StreetHouse = RowhouseStreet.houseOf(id)
            let floors: CGFloat = house.landmark != nil ? 3.7 : CGFloat(house.storeys) + 0.4
            tallest = max(tallest, floors)
        }
        let byHeight: CGFloat = (ground + 50) / tallest
        return max(48, min(86, width / 4.6, byHeight))
    }

    /// How much of the new house's plot shows, from the bottom: the pavement, then floor by floor.
    private func revealHeight(tile: CGFloat) -> CGFloat {
        let full: CGFloat = StreetPlotView.above(tile: tile) + StreetPlotView.below
        let steps: Int = houseTiles.count
        if steps == 0 || builtFloors >= steps { return full }
        let house: StreetHouse = RowhouseStreet.houseOf(streetCentre)
        let height: CGFloat = house.landmark != nil ? tile * 3.7 : tile * (CGFloat(house.storeys) + 0.5)
        return StreetPlotView.below + height * CGFloat(builtFloors) / CGFloat(steps)
    }

    private var resultCard: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                // win.house
                Text("House \(houseNumber) joins \(streetName)")
                    .font(RH.font(22, .heavy))
                    .foregroundStyle(RH.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
                    .lineLimit(2)
                if let unlock = unlock {
                    unlockLine(unlock)
                }
            }

            HStack(spacing: 12) {
                // win.pieces
                StatBox("Houses placed", value: "\(housesPlaced)", icon: nil)
                // win.coins
                StatBox("Coins", value: "\(shownCoins)", icon: "coin")
            }

            HStack(spacing: 12) {
                if canDouble {
                    // win.double: the button says what you get before the tap.
                    GlossyButton("Double coins", color: .cream, height: .tall, icon: "ic_ad", subtitle: nil, badge: nil, titleLines: 2, action: onDouble)
                        .accessibilityLabel(Text("Double coins, watch an ad"))
                }
                // win.next
                GlossyButton("Next", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onNext)
            }
        }
        .padding(18)
        .rhCard(radius: 30)
        // B-017: the small texts grow with Dynamic Type, capped like the sheets so the card keeps its shape.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder
    private func unlockLine(_ unlock: WinUnlock) -> some View {
        switch unlock {
        case .resident(let name, let portrait):
            HStack(spacing: 8) {
                if let portrait = portrait {
                    Image(portrait)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 40, height: 40)
                }
                VStack(alignment: .leading, spacing: 0) {
                    // win.resident
                    Text("\(name) moved in")
                        .font(RH.sheetFont(17, .bold))
                        .foregroundStyle(RH.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    // win.residentSub
                    Text("See who lives here in Residents")
                        .font(RH.sheetFont(14, .semibold))
                        .foregroundStyle(RH.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        case .landmark(let name):
            // win.landmark
            Text("New landmark: \(name)")
                .font(RH.sheetFont(17, .bold))
                .foregroundStyle(RH.inkSoft)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Motion

    private func runIntro() async {
        if reduceMotion {
            shownStars = stars
            builtFloors = houseTiles.count
            shownCoins = coins
            cardShown = true
            return
        }

        // Floors first, one every quarter second, with a springy drop.
        for floor in 0..<houseTiles.count {
            try? await Task.sleep(nanoseconds: floor == 0 ? 250_000_000 : 230_000_000)
            if Task.isCancelled { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.62)) {
                builtFloors = floor + 1
            }
        }

        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            cardShown = true
        }

        // Then the stars, one by one (prototype: 300 ms apart).
        for index in 0..<stars {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) {
                shownStars = index + 1
            }
        }

        // Coins count up.
        let target: Int = coins
        if target <= 0 {
            shownCoins = target
            return
        }
        let steps: Int = min(target, 20)
        for step in 1...steps {
            try? await Task.sleep(nanoseconds: 35_000_000)
            if Task.isCancelled { return }
            shownCoins = target * step / steps
        }
        shownCoins = coins
    }
}

/// One plot of the win street and its left edge.
private struct WinPlot: Identifiable {
    let id: Int
    let x: CGFloat
}

/// The pavement strip under the plots (as StreetScreen's, which is private there).
private struct WinPavement: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(streetRGB(25, 12, 50, 0.35)).frame(height: 7).offset(y: 3)
            Rectangle()
                .fill(LinearGradient(colors: [streetRGB(243, 220, 200), streetRGB(196, 154, 156)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 27)
            Rectangle().fill(Color.white.opacity(0.55)).frame(height: 1.5)
            Rectangle().fill(streetRGB(110, 60, 90, 0.28)).frame(height: 1.2).offset(y: 13)
            Rectangle().fill(streetRGB(123, 90, 120)).frame(height: 7).offset(y: 27)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

#if DEBUG
#Preview("22 Win") {
    WinScreen(
        houseNumber: 24,
        streetName: "Cobble Lane",
        world: 1,
        stars: 3,
        houseTiles: ["h3B1", "h3M1", "h3M1", "h3T1"],
        housesPlaced: 19,
        coins: 35,
        canDouble: true,
        onDouble: {},
        onNext: {}
    )
}

#Preview("22 Win, hard + resident") {
    WinScreen(
        houseNumber: 30,
        streetName: "Cobble Lane",
        world: 1,
        stars: 2,
        houseTiles: ["h5B1", "h5M1", "h5T1"],
        housesPlaced: 24,
        coins: 30,
        isHard: true,
        unlock: .resident(name: "Rosa", portrait: "res_rosa"),
        canDouble: false,
        onDouble: {},
        onNext: {}
    )
}
#endif
