import SwiftUI

/// What the level card shows for one plot.
struct LevelCardModel: Equatable {
    var level: Int
    /// 0...3 stars won so far.
    var stars: Int
    var goals: [RowhouseGoal]
    /// Hard and landmark levels get the red sign.
    var isHard: Bool
    /// Already finished: the button says "Play again".
    var isReplay: Bool

    init(level: Int, stars: Int, goals: [RowhouseGoal], isHard: Bool, isReplay: Bool) {
        self.level = level
        self.stars = stars
        self.goals = goals
        self.isHard = isHard
        self.isReplay = isReplay
    }

    /// Straight from levels.json.
    init(level: RowhouseLevel, stars: Int, currentLevel: Int) {
        self.init(level: level.id,
                  stars: stars,
                  goals: level.goals,
                  isHard: level.tag == "hard" || level.tag == "landmark",
                  isReplay: level.id < currentLevel)
    }
}

/// 06_level_card: tap on a finished house or the building site.
struct LevelCardSheet: View {
    let model: LevelCardModel
    let onPlay: () -> Void
    let onClose: () -> Void

    init(model: LevelCardModel, onPlay: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.model = model
        self.onPlay = onPlay
        self.onClose = onClose
    }

    var body: some View {
        // home.level
        Sheet(title: "Level \(model.level)", signColor: model.isHard ? .red : .blue, onClose: onClose) {
            VStack(spacing: 18) {
                Stars(model.stars, of: 3, size: 84)
                    .padding(.top, 4)
                    // The stars' frame has air under the lower two: pull the goals up to them (06_level_card).
                    .padding(.bottom, -10)
                goalsBox
                // home.replay / home.play
                GlossyButton(model.isReplay ? "Play again" : "Play",
                             color: .primary,
                             height: .tall,
                             icon: nil,
                             subtitle: nil,
                             badge: nil,
                             action: onPlay)
            }
        }
    }

    private var goalsBox: some View {
        HStack(spacing: 16) {
            ForEach(Array(model.goals.enumerated()), id: \.offset) { pair in
                GoalChip(goal: pair.element)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 48)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(RH.creamDeep)
        )
    }
}

/// Goal picture and the number needed (ui.js `goalHtml`).
private struct GoalChip: View {
    let goal: RowhouseGoal

    var body: some View {
        let icon = RowhouseStreet.goalIcon(goal)
        HStack(spacing: 8) {
            ZStack {
                Image(icon.base).resizable().scaledToFit()
                if let overlay = icon.overlay {
                    Image(overlay).resizable().scaledToFit()
                }
            }
            .frame(width: 34, height: 34)
            Text("\(goal.need)")
                .font(RH.font(24, .heavy))
                .foregroundStyle(RH.ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(RowhouseStreet.goalLabel(goal)): \(goal.need)")
    }
}

#if DEBUG
#Preview("Level card, replay") {
    LevelCardSheet(model: LevelCardModel(level: 23,
                                         stars: 3,
                                         goals: [RowhouseGoal(t: "cat", k: 0, need: 6, got: 0)],
                                         isHard: false,
                                         isReplay: true),
                   onPlay: {},
                   onClose: {})
}

#Preview("Level card, hard, two goals") {
    LevelCardSheet(model: LevelCardModel(level: 30,
                                         stars: 0,
                                         goals: [RowhouseGoal(t: "line", k: 0, need: 12, got: 0),
                                                 RowhouseGoal(t: "colour", k: 3, need: 14, got: 0)],
                                         isHard: true,
                                         isReplay: false),
                   onPlay: {},
                   onClose: {})
}
#endif
