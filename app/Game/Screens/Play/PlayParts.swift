import SwiftUI

// Small pieces shared by the play sheets (pause, revive, lost, win, classic over, twist, helper).
// Everything here is plain: values in, closures out. Texts come from strings.en.json.

/// Springy pop-in for a picture or a sign inside a sheet. With Reduce Motion it is simply there.
struct PlayPopIn: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown: Bool = false

    func body(content: Content) -> some View {
        let visible: Bool = isShown || reduceMotion
        return content
            .scaleEffect(visible ? 1.0 : 0.6)
            .opacity(visible ? 1.0 : 0.0)
            .onAppear {
                if reduceMotion {
                    isShown = true
                    return
                }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.58).delay(delay)) {
                    isShown = true
                }
            }
    }
}

extension View {
    /// Springy appear. Respects Reduce Motion.
    func playPopIn(delay: Double = 0) -> some View {
        return modifier(PlayPopIn(delay: delay))
    }
}

/// The one quiet line shown instead of a rewarded button when no video is loaded.
struct PlayNoVideoLine: View {
    var body: some View {
        // Wording given by the product owner for "no ad loaded" (strings.en.json "toast.noVideo").
        Text(RHText.string("toast.noVideo"))
            .font(RH.sheetFont(16, .semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(RH.inkSoft)
            .frame(maxWidth: .infinity, minHeight: 56)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// One goal still needed: picture + count, as in the HUD.
struct PlayGoalChip: View {
    let icon: String
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: 40, height: 40)
            Text("\(count)")
                .font(RH.font(28, .heavy))
                .foregroundStyle(RH.ink)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(count)"))
    }
}

/// Lead sentence under a picture in a sheet.
struct PlayLead: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(RH.sheetFont(18, .semibold))
            .foregroundStyle(RH.ink)
            .multilineTextAlignment(.center)
            .lineSpacing(0)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

enum PlayNumber {
    /// 14248 -> "14,248" (English grouping, as in the design).
    static func grouped(_ value: Int) -> String {
        let formatter: NumberFormatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        let text: String? = formatter.string(from: NSNumber(value: value))
        return text ?? String(value)
    }
}
