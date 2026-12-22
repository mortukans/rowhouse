import SwiftUI

/// 24_daily. A big house whose windows are the days of this month: lit = done, today framed,
/// days still to come dimmed. "Play today", or "Play it again" once today is done.
struct DailyScreen: View {
    @Binding var tab: RHTab
    /// Tabs with a small red dot, for example .daily while today is not played.
    let tabDots: Set<RHTab>
    let coins: Int
    let dayOfMonth: Int
    let daysInMonth: Int
    let doneDays: Set<Int>
    let streak: Int
    let playedToday: Bool
    /// Empty windows before day 1, Monday first (0 = the month starts on a Monday).
    let leadingBlanks: Int
    let onPlay: () -> Void
    let onCoins: () -> Void

    init(
        tab: Binding<RHTab>,
        tabDots: Set<RHTab> = [],
        coins: Int,
        dayOfMonth: Int,
        daysInMonth: Int,
        doneDays: Set<Int>,
        streak: Int,
        playedToday: Bool,
        leadingBlanks: Int = 0,
        onPlay: @escaping () -> Void,
        onCoins: @escaping () -> Void
    ) {
        self._tab = tab
        self.tabDots = tabDots
        self.coins = coins
        self.dayOfMonth = dayOfMonth
        self.daysInMonth = daysInMonth
        self.doneDays = doneDays
        self.streak = streak
        self.playedToday = playedToday
        self.leadingBlanks = max(0, min(6, leadingBlanks))
        self.onPlay = onPlay
        self.onCoins = onCoins
    }

    /// Monday-first blanks before day 1 of the month that contains `date`.
    static func mondayFirstBlanks(for date: Date, calendar: Calendar = Calendar.current) -> Int {
        let parts: DateComponents = calendar.dateComponents([.year, .month], from: date)
        guard let first: Date = calendar.date(from: parts) else { return 0 }
        let weekday: Int = calendar.component(.weekday, from: first) // 1 = Sunday
        return (weekday + 5) % 7
    }

    private var bubbleText: String {
        if playedToday {
            // daily.done + daily.streak
            if streak > 1 {
                return "Today's window is lit. \(streak) days in a row"
            }
            return "Today's window is lit"
        }
        return "One new board a day, the same for everyone. Finish it to light today's window." // daily.text
    }

    var body: some View {
        ZStack {
            MetaBackdrop(image: "bg_home_3_night", dim: 0.35)

            VStack(spacing: 0) {
                MetaHeader(title: "Daily Block", coins: coins, onCoins: onCoins) // daily.title

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 18) {
                        mayorBubble
                        DailyCalendarHouse(
                            dayOfMonth: dayOfMonth,
                            daysInMonth: daysInMonth,
                            doneDays: doneDays,
                            leadingBlanks: leadingBlanks
                        )
                        .padding(.top, 34)

                        if playedToday {
                            GlossyButton("Play it again", color: .cream, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onPlay) // daily.again
                        } else {
                            GlossyButton("Play today", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onPlay) // daily.play
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RHTabBar(selection: $tab, dots: tabDots)
        }
    }

    private var mayorBubble: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(playedToday ? "mittens_happy" : "mittens_wave")
                .resizable()
                .scaledToFit()
                .frame(width: 66, height: 72)
                .padding(.top, -14)
            Text(bubbleText)
                .font(RH.font(17, .bold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(RH.hex("#2B1F47").opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(RH.hex("#FFE8CD").opacity(0.28), lineWidth: 2)
        )
    }
}

/// The red house with a striped roof, a cream gutter, a door, and one window per day.
struct DailyCalendarHouse: View {
    let dayOfMonth: Int
    let daysInMonth: Int
    let doneDays: Set<Int>
    let leadingBlanks: Int

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                DailyRoof()
                    .frame(height: 44)
                    .padding(.horizontal, -10)
                Capsule()
                    .fill(LinearGradient(colors: [RH.hex("#FFF6E6"), RH.hex("#E0BFA6")], startPoint: .top, endPoint: .bottom))
                    .frame(height: 12)
                    .padding(.horizontal, -12)
                    .offset(y: 6)
                    .shadow(color: RH.hex("#3C1414").opacity(0.4), radius: 2, x: 0, y: 3)
            }
            .zIndex(1)

            VStack(spacing: 10) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(0..<leadingBlanks, id: \.self) { (_: Int) in
                        Color.clear.aspectRatio(1.0 / 0.98, contentMode: .fit)
                    }
                    ForEach(1...max(1, daysInMonth), id: \.self) { (day: Int) in
                        DailyWindow(
                            day: day,
                            isLit: doneDays.contains(day),
                            isToday: day == dayOfMonth,
                            isFuture: day > dayOfMonth
                        )
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 20)

                // The door
                MetaArch(topRatio: 0.5, bottomRadius: 0)
                    .fill(RH.hex("#2F6B57"))
                    .frame(width: 48, height: 34)
                    .overlay(
                        MetaArch(topRatio: 0.5, bottomRadius: 0)
                            .stroke(RH.hex("#FFF0D8"), lineWidth: 4)
                    )
            }
            .background(
                ZStack {
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 6, style: .continuous)
                        .fill(RH.hex("#6C2018"))
                        .offset(y: 5)
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 6, style: .continuous)
                        .fill(LinearGradient(colors: [RH.hex("#D9604A"), RH.hex("#B8422F")], startPoint: .top, endPoint: .bottom))
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 6, style: .continuous)
                        .stroke(RH.hex("#FFF0D8").opacity(0.9), lineWidth: 4)
                }
                .shadow(color: RH.hex("#140828").opacity(0.4), radius: 10, x: 0, y: 12)
            )
        }
        .accessibilityElement(children: .combine)
    }
}

/// The striped roof: a trapezoid of dark red bands.
struct DailyRoof: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { (index: Int) in
                Rectangle().fill(index % 2 == 0 ? RH.hex("#8A3134") : RH.hex("#7A2A2C"))
            }
        }
        .clipShape(DailyRoofShape())
    }
}

struct DailyRoofShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.09, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.09, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// One day of the month (style.css .dw, .dw.lit, .dw.now, .dw.no).
struct DailyWindow: View {
    let day: Int
    let isLit: Bool
    let isToday: Bool
    let isFuture: Bool

    var body: some View {
        let shape = MetaArch(topRatio: 0.4, bottomRadius: 5)
        ZStack {
            if isLit {
                RadialGradient(
                    gradient: Gradient(colors: [RH.hex("#FFF3B4"), RH.hex("#FFBE3C")]),
                    center: UnitPoint(x: 0.5, y: 0.65),
                    startRadius: 0,
                    endRadius: 34
                )
            } else {
                MetaNightGlass()
            }
            Text("\(day)")
                .font(RH.font(17, .heavy))
                .foregroundColor(textColor)
                .padding(.top, 3)
        }
        .clipShape(shape)
        .overlay(shape.stroke(isToday ? RH.hex("#FFE27A") : RH.hex("#FFF0D8"), lineWidth: 3))
        .background(
            shape
                .fill(isToday ? RH.hex("#22458F") : RH.hex("#C99A80"))
                .padding(isToday ? -4 : 0)
                .offset(y: isToday ? 2 : 4)
        )
        .shadow(color: isLit ? RH.hex("#FFBE50").opacity(0.6) : Color.clear, radius: isLit ? 8 : 0)
        .opacity(isFuture ? 0.6 : 1.0)
        .aspectRatio(1.0 / 0.98, contentMode: .fit)
        .accessibilityLabel("\(day)")
    }

    private var textColor: Color {
        if isToday { return isLit ? RH.hex("#6B3505") : Color.white }
        return isLit ? RH.hex("#6B3505") : RH.hex("#E6ECFF")
    }
}

#if DEBUG
private struct DailyScreenPreviewHost: View {
    @State var tab: RHTab = .daily
    let played: Bool

    var body: some View {
        var done: Set<Int> = [2, 3, 5, 6, 7, 8, 10, 12, 13, 14, 15, 17, 19, 20, 21]
        if played { done.insert(22) }
        return DailyScreen(
            tab: $tab,
            coins: 640,
            dayOfMonth: 22,
            daysInMonth: 31,
            doneDays: done,
            streak: 3,
            playedToday: played,
            leadingBlanks: 1,
            onPlay: {},
            onCoins: {}
        )
    }
}

#Preview("Daily") {
    DailyScreenPreviewHost(played: false)
}

#Preview("Daily done") {
    DailyScreenPreviewHost(played: true)
}
#endif
