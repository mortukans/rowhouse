import SwiftUI

/// levels.json, read once and kept. Used by the level card, the twist cards and the win screen.
@MainActor
enum RowhouseLevelBook {
    private static var store: LevelStore<RowhouseLevel>?
    private static var didTry = false

    static func level(_ number: Int) -> RowhouseLevel? {
        if !didTry {
            didTry = true
            store = try? LevelStore<RowhouseLevel>()
        }
        return store?.level(number: number)
    }

    static func isHard(_ number: Int) -> Bool {
        if let found = level(number) {
            return found.tag == "hard" || found.tag == "landmark"
        }
        return number % 10 == 0
    }
}

/// "Try once": a window light lent for one Classic game. Memory only, never saved, so it also ends with a restart.
/// The board may read `current` (falls back to the saved selectedSkin when nil).
@MainActor
enum RowhouseTrySkin {
    static var current: String?
}

/// Facts about the game that just ended which PlaySession does not carry. The board may fill these before it
/// reports the end; the result screens show 0 / nothing when it does not.
@MainActor
enum RowhousePlayStats {
    static var linesLit: Int = 0
    static var housesPlaced: Int = 0
    static var goalsLeft: [RowhouseGoal] = []
    /// Of the whole game, also when it was left and opened again.
    static var parties: Int = 0

    static func reset() {
        parties = 0
        linesLit = 0
        housesPlaced = 0
        goalsLeft = []
    }
}

/// The twist levels of the design (SCREENS.md 17_twist_card).
enum RowhouseTwists {
    static let levels: [Int] = [2, 6, 16, 31, 51, 101, 151, 201]
}

/// Friendly question before iOS's own notification question (kit order: shown after a Daily Block win).
struct ReminderOfferSheet: View {
    let onYes: () -> Void
    let onNo: () -> Void

    init(onYes: @escaping () -> Void, onNo: @escaping () -> Void) {
        self.onYes = onYes
        self.onNo = onNo
    }

    var body: some View {
        Sheet(title: RHText.string("daily.title"), signColor: .green, onClose: nil) {
            VStack(spacing: 0) {
                MayorView(.happy, size: 120)
                PlayLead(RHText.string("remind.text"))
                    .padding(.top, 8)
                GlossyButton(RHText.string("remind.yes"), color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onYes)
                    .padding(.top, 20)
                GlossyButton(RHText.string("remind.no"), color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onNo)
                    .padding(.top, 12)
            }
        }
    }
}

/// A short line at the bottom of the screen for "No ad is available right now" and purchase results.
struct RowhouseToastLayer: View {
    let text: String?

    var body: some View {
        VStack {
            Spacer()
            if let text = text {
                MetaToast(text: text)
                    .padding(.bottom, 90)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: text)
    }
}
