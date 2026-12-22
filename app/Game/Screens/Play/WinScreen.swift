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

    /// Night street with the new house standing on the pavement line.
    private var backdrop: some View {
        GeometryReader { geometry in
            let size: CGSize = geometry.size
            // The pavement edge in bg_home_*_night sits at ~56% of the picture height.
            let streetY: CGFloat = size.height * 0.56
            let tile: CGFloat = tileSize(available: max(streetY - 250, 120))
            let houseHeight: CGFloat = tile * CGFloat(max(houseTiles.count, 1))

            ZStack(alignment: .topLeading) {
                Image("bg_home_\(world)_night")
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()

                Image("fx_glow")
                    .resizable()
                    .scaledToFit()
                    .frame(width: tile * 3.2, height: tile * 3.2)
                    .opacity(builtFloors > 0 ? 0.85 : 0.0)
                    .position(x: size.width / 2, y: streetY - houseHeight / 2)

                house(tile: tile)
                    .frame(width: tile, height: houseHeight, alignment: .bottom)
                    .position(x: size.width / 2, y: streetY - houseHeight / 2)

                MayorView(.happy, size: 92)
                    .position(x: size.width - 58, y: streetY - 40)
                    .playPopIn(delay: 0.9)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
    }

    private var foreground: some View {
        VStack(spacing: 0) {
            // win.title / win.titleHard
            StreetSign(isHard ? "Hard street done" : "Moved in", color: isHard ? .red : .green, size: 40)
                .playPopIn(delay: 0.0)
                .padding(.top, 24)

            starsRow
                .padding(.top, 18)

            Spacer(minLength: 12)

            resultCard
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .offset(y: cardShown ? 0 : 60)
                .opacity(cardShown ? 1 : 0)
        }
    }

    private var starsRow: some View {
        HStack(alignment: .center, spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                let won: Bool = index < shownStars
                Image(won ? "star_won" : "star_empty")
                    .resizable()
                    .scaledToFit()
                    .frame(width: index == 1 ? 92 : 72, height: index == 1 ? 92 : 72)
                    .scaleEffect(won ? 1.0 : 0.82)
                    .offset(y: index == 1 ? -14 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(stars) of 3"))
    }

    /// Floors from the top down in the stack; only the built ones are shown,
    /// so the house grows up from the pavement.
    private func house(tile: CGFloat) -> some View {
        let count: Int = houseTiles.count
        return VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { row in
                // row 0 is the top floor.
                let floorIndex: Int = count - 1 - row
                if floorIndex < builtFloors {
                    Image(houseTiles[floorIndex])
                        .resizable()
                        .interpolation(.high)
                        .frame(width: tile, height: tile)
                        .transition(
                            .asymmetric(
                                insertion: .offset(x: 0, y: -tile * 0.9).combined(with: .opacity),
                                removal: .opacity
                            )
                        )
                }
            }
        }
        .accessibilityHidden(true)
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
                    GlossyButton("Double coins", color: .cream, height: .tall, icon: "ic_ad", subtitle: nil, badge: nil, action: onDouble)
                        .accessibilityLabel(Text("Double coins, watch an ad"))
                }
                // win.next
                GlossyButton("Next", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onNext)
            }
        }
        .padding(18)
        .rhCard(radius: 30)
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
                        .font(RH.font(17, .bold))
                        .foregroundStyle(RH.ink)
                    // win.residentSub
                    Text("See who lives here in Residents")
                        .font(RH.font(14, .semibold))
                        .foregroundStyle(RH.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
        case .landmark(let name):
            // win.landmark
            Text("New landmark: \(name)")
                .font(RH.font(17, .bold))
                .foregroundStyle(RH.inkSoft)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Motion

    private func tileSize(available: CGFloat) -> CGFloat {
        let count: CGFloat = CGFloat(max(houseTiles.count, 1))
        return min(96, available / count)
    }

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
