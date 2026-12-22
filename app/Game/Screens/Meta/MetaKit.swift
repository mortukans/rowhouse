import SwiftUI

// Small helpers shared by the Meta screens only. Everything that touches the shared kit in
// Game/UI/RHStyle.swift goes through here, so a change in that contract is a one-line fix.

/// Numbers as the design writes them: 1,800 and 4,500.
enum MetaFormat {
    static func number(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

/// A full-screen background picture, cropped to fill, with an optional dark veil on top.
struct MetaBackdrop: View {
    let image: String
    var dim: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RH.bg
                Image(image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                Color.black.opacity(dim)
            }
        }
        .ignoresSafeArea()
    }
}

/// The blue street sign used as a page title.
struct MetaSign: View {
    let text: String
    var large: Bool = false

    init(_ text: String, large: Bool = false) {
        self.text = text
        self.large = large
    }

    var body: some View {
        StreetSign(text, color: .blue, size: large ? 30 : 26)
    }
}

/// Page top: title sign on the left, coin pill on the right (ui.js ptop).
struct MetaHeader: View {
    let title: String
    let coins: Int
    let onCoins: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            MetaSign(title)
            Spacer(minLength: 8)
            Pill(icon: "coin", text: MetaFormat.number(coins), onPlus: onCoins)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }
}

/// A window with a round top: wide radius above, small radius below.
struct MetaArch: Shape {
    var topRatio: CGFloat = 0.42
    var bottomRadius: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let top: CGFloat = min(rect.width, rect.height) * topRatio
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: top,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: top,
            style: .continuous
        )
        return shape.path(in: rect)
    }
}

/// Dark night glass with one pale diagonal stripe (style.css .dw and .wn.off).
struct MetaNightGlass: View {
    var body: some View {
        LinearGradient(
            gradient: Gradient(stops: [
                Gradient.Stop(color: RH.hex("#25346C"), location: 0.0),
                Gradient.Stop(color: RH.hex("#1B2757"), location: 0.45),
                Gradient.Stop(color: RH.hex("#4B68B0"), location: 0.46),
                Gradient.Stop(color: RH.hex("#4B68B0"), location: 0.55),
                Gradient.Stop(color: RH.hex("#22316A"), location: 0.56),
                Gradient.Stop(color: RH.hex("#22316A"), location: 1.0)
            ]),
            startPoint: UnitPoint(x: 0.1, y: 0.0),
            endPoint: UnitPoint(x: 0.9, y: 1.0)
        )
    }
}

/// Warm lit glass (style.css .wn and .dw.lit).
struct MetaWarmGlass: View {
    var body: some View {
        RadialGradient(
            gradient: Gradient(colors: [RH.hex("#FFF0A8"), RH.hex("#FFB93A"), RH.hex("#F59A1E")]),
            center: UnitPoint(x: 0.5, y: 0.7),
            startRadius: 0,
            endRadius: 110
        )
    }
}

/// A short message that floats above the tab bar for two seconds.
struct MetaToast: View {
    let text: String

    var body: some View {
        Text(text)
            .font(RH.font(16, .bold))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                Capsule().fill(RH.hex("#2B1F47").opacity(0.92))
            )
            .overlay(
                Capsule().stroke(Color.white.opacity(0.25), lineWidth: 2)
            )
            .padding(.horizontal, 24)
    }
}

/// Section heading on a page, with an optional small line under it (ui.js .h2).
struct MetaSectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(RH.font(24, .heavy))
                .foregroundColor(.white)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(RH.font(16, .semibold))
                    .foregroundColor(RH.hex("#F1E6FF"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .shadow(color: Color.black.opacity(0.35), radius: 3, x: 0, y: 2)
    }
}
