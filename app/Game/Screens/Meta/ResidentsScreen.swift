import SwiftUI

/// 25_residents. "4 of 12 have moved in", twelve window frames with portraits (locked ones as a dark
/// shape with a lock and "Level 32"), then the seven landmarks. Tapping a resident who moved in opens
/// ResidentCardSheet (26); tapping a locked one shows "Moves in at level N".
struct ResidentsScreen: View {
    @Binding var tab: RHTab
    /// Tabs with a small red dot, for example .daily while today is not played.
    let tabDots: Set<RHTab>
    let coins: Int
    /// Levels finished so far. A resident moves in when their level is finished.
    let levelsDone: Int
    let onCoins: () -> Void
    /// Called when a card opens, for the doorbell sound.
    let onOpenResident: (RHResident) -> Void

    @State private var openResident: RHResident? = nil
    @State private var toastText: String? = nil
    @State private var toastToken: Int = 0

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    init(
        tab: Binding<RHTab>,
        tabDots: Set<RHTab> = [],
        coins: Int,
        levelsDone: Int,
        onCoins: @escaping () -> Void,
        onOpenResident: @escaping (RHResident) -> Void = { _ in }
    ) {
        self._tab = tab
        self.tabDots = tabDots
        self.coins = coins
        self.levelsDone = levelsDone
        self.onCoins = onCoins
        self.onOpenResident = onOpenResident
    }

    private var movedIn: Int {
        return RHTown.residentsMovedIn(levelsDone: levelsDone)
    }

    var body: some View {
        ZStack {
            // Moved down so the moon of the picture is not beside "N of 12 have moved in".
            MetaBackdrop(image: "bg_home_1_night", dim: 0.45, offsetY: 60)

            VStack(spacing: 0) {
                MetaHeader(title: "Residents", coins: coins, onCoins: onCoins) // res.title

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        MetaSectionTitle(title: "\(movedIn) of \(RHTown.residents.count) have moved in") // res.sub

                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(RHTown.residents) { (resident: RHResident) in
                                ResidentTile(resident: resident, movedIn: resident.hasMovedIn(levelsDone: levelsDone)) {
                                    tapped(resident)
                                }
                            }
                        }

                        MetaSectionTitle(title: "Landmarks") // res.marks
                            .padding(.top, 10)

                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(RHTown.landmarks) { (mark: RHLandmark) in
                                LandmarkTile(landmark: mark, built: mark.isBuilt(levelsDone: levelsDone))
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                }
            }

            if let text = toastText {
                VStack {
                    Spacer()
                    MetaToast(text: text)
                        .padding(.bottom, 16)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RHTabBar(selection: $tab, dots: tabDots)
        }
        .overlay {
            if let resident = openResident {
                ResidentCardSheet(resident: resident) {
                    withAnimation(.easeOut(duration: 0.2)) {
                        openResident = nil
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private func tapped(_ resident: RHResident) {
        if resident.hasMovedIn(levelsDone: levelsDone) {
            onOpenResident(resident)
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                openResident = resident
            }
        } else {
            showToast("Moves in at level \(resident.moveInLevel)") // res.locked
        }
    }

    private func showToast(_ text: String) {
        toastToken += 1
        let token: Int = toastToken
        withAnimation(.easeOut(duration: 0.2)) {
            toastText = text
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if token == toastToken {
                withAnimation(.easeIn(duration: 0.2)) {
                    toastText = nil
                }
            }
        }
    }
}

/// The arched window with a resident in it (style.css .wn and .wn.off).
/// `spills`: the bust comes out over the bottom rim (the resident card), instead of being cut flat.
struct ResidentWindow: View {
    let portrait: String
    let movedIn: Bool
    var spills: Bool = false

    init(portrait: String, movedIn: Bool, spills: Bool = false) {
        self.portrait = portrait
        self.movedIn = movedIn
        self.spills = spills
    }

    var body: some View {
        if spills && movedIn {
            spillingWindow
        } else {
            framedWindow
        }
    }

    private var shape: MetaArch { return MetaArch(topRatio: 0.46, bottomRadius: 12) }

    private var framedWindow: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if movedIn {
                    MetaWarmGlass()
                } else {
                    MetaNightGlass()
                }
                if movedIn {
                    Image(portrait)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width * 0.92)
                        .offset(y: geo.size.height * 0.03)
                } else {
                    Image(portrait)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundColor(Color.black.opacity(0.42))
                        .frame(width: geo.size.width * 0.92)
                        .offset(y: geo.size.height * 0.03)
                    Image("lock")
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width * 0.32)
                        .padding(.bottom, geo.size.height * 0.28)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipShape(shape)
        .overlay(shape.stroke(RH.cream, lineWidth: 5))
        .overlay(shape.stroke(RH.hex("#784628").opacity(0.35), lineWidth: 1.5).padding(4))
        .aspectRatio(1.0 / 1.02, contentMode: .fit)
    }

    /// Glass and rim first, then the bust on top, masked by the same arch reaching 8% below the window.
    private var spillingWindow: some View {
        GeometryReader { geo in
            let size: CGSize = geo.size
            let extra: CGFloat = size.height * 0.08
            ZStack(alignment: .top) {
                MetaWarmGlass(endRadius: max(110, size.width * 0.85))
                    .frame(width: size.width, height: size.height)
                    .clipShape(shape)
                    .overlay(shape.stroke(RH.cream, lineWidth: 5))
                    .overlay(shape.stroke(RH.hex("#784628").opacity(0.35), lineWidth: 1.5).padding(4))
                Image(portrait)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size.width * 0.92)
                    .frame(width: size.width, height: size.height + extra, alignment: .bottom)
                    .mask {
                        MetaArch(topRatio: 0.46, bottomRadius: 0)
                            .frame(width: size.width, height: size.height + extra)
                    }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
        }
        .aspectRatio(1.0 / 1.02, contentMode: .fit)
    }
}

struct ResidentTile: View {
    let resident: RHResident
    let movedIn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                ResidentWindow(portrait: resident.portrait, movedIn: movedIn)
                Text(movedIn ? resident.name : "?")
                    .font(RH.font(movedIn && resident.name.count > 8 ? 16 : 20, .heavy))
                    .foregroundColor(RH.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !movedIn {
                    Text("Level \(resident.moveInLevel)") // home.level
                        .font(RH.font(15, .bold))
                        .foregroundColor(RH.inkSoft)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .rhCard(radius: 20)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(movedIn ? resident.name : "Moves in at level \(resident.moveInLevel)")
    }
}

struct LandmarkTile: View {
    let landmark: RHLandmark
    let built: Bool

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                if built {
                    Image(landmark.image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(landmark.image)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundColor(Color.black.opacity(0.35))
                }
            }
            .frame(height: 92)
            .frame(maxWidth: .infinity)

            Text(built ? landmark.name : "?") // marks.*
                .font(RH.font(15, .heavy))
                .foregroundColor(RH.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text("Level \(landmark.builtAtLevel)") // home.level
                .font(RH.font(13, .bold))
                .foregroundColor(RH.inkSoft)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .rhCard(radius: 20)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
private struct ResidentsPreviewHost: View {
    @State var tab: RHTab = .residents

    var body: some View {
        ResidentsScreen(tab: $tab, coins: 640, levelsDone: 23, onCoins: {})
    }
}

#Preview("Residents") {
    ResidentsPreviewHost()
}
#endif
