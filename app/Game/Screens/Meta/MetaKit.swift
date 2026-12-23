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

/// A full-screen background picture, cropped to fill, with an optional tinted veil on top.
/// The picture sits in an overlay of a plain colour, so its fill size can never change layout.
struct MetaBackdrop: View {
    let image: String
    var dim: Double = 0
    /// Colour of the dim veil.
    var tint: Color = .black
    /// Moves the picture up (negative) or down (positive) inside the crop.
    var offsetY: CGFloat = 0

    var body: some View {
        RH.bg
            .overlay {
                Image(image)
                    .resizable()
                    .scaledToFill()
                    .offset(y: offsetY)
            }
            .overlay {
                tint.opacity(dim)
            }
            .clipped()
            .accessibilityHidden(true)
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
        StreetSign(text, color: .blue, size: large ? 30 : 23)
    }
}

/// Page top: title sign on the left, coin pill on the right (ui.js ptop), on a dark fade so busy
/// backdrop art does not show behind the title. `bunting: true` hangs a flag garland under it.
struct MetaHeader: View {
    let title: String
    let coins: Int
    let onCoins: () -> Void
    var bunting: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                MetaSign(title)
                Spacer(minLength: 8)
                Pill(icon: "coin", text: MetaFormat.number(coins), onPlus: onCoins)
                    .accessibilityIdentifier("coins")
            }
            .padding(.horizontal, 14)
            .padding(.top, 0)
            if bunting {
                // Hangs right under the sign, as in the design (no gap above the page).
                MetaBunting()
                    .padding(.top, -6)
            }
        }
        .padding(.bottom, 8)
        .background(
            LinearGradient(
                gradient: Gradient(stops: [
                    Gradient.Stop(color: RH.bg.opacity(0.96), location: 0.0),
                    Gradient.Stop(color: RH.bg.opacity(0.96), location: 0.6),
                    Gradient.Stop(color: RH.bg.opacity(0.0), location: 1.0)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }
}

/// A flag garland in two sags across the width (as BoardBunting, smaller flags).
struct MetaBunting: View {
    private static let colours: [Color] = ["#E2443F", "#FFC23E", "#3FB6A8", "#FFF0D8", "#5A8DF0"].map { (hex: String) -> Color in RH.hex(hex) }

    var body: some View {
        Canvas { context, size in
            let flagWidth: CGFloat = 12
            let flagHeight: CGFloat = 13
            let step: CGFloat = 16
            let sag: CGFloat = 7
            let top: CGFloat = 2
            let half: CGFloat = size.width / 2
            guard half > 0 else { return }
            var string = Path()
            string.move(to: CGPoint(x: 0, y: top))
            string.addQuadCurve(to: CGPoint(x: half, y: top), control: CGPoint(x: half / 2, y: top + sag * 2))
            string.addQuadCurve(to: CGPoint(x: size.width, y: top), control: CGPoint(x: half + half / 2, y: top + sag * 2))
            context.stroke(string, with: .color(RH.cream.opacity(0.85)), lineWidth: 1.5)
            let count: Int = Int((size.width - flagWidth) / step) + 1
            if count <= 0 { return }
            for i in 0..<count {
                let x: CGFloat = 4 + CGFloat(i) * step
                let mid: CGFloat = x + flagWidth / 2
                let local: CGFloat = mid < half ? mid : mid - half
                let t: CGFloat = min(max(local / half, 0), 1)
                let y: CGFloat = top + 4 * sag * t * (1 - t) // follows the string
                var triangle = Path()
                triangle.move(to: CGPoint(x: x, y: y))
                triangle.addLine(to: CGPoint(x: x + flagWidth, y: y))
                triangle.addLine(to: CGPoint(x: mid, y: y + flagHeight))
                triangle.closeSubpath()
                context.fill(triangle, with: .color(MetaBunting.colours[i % MetaBunting.colours.count]))
            }
        }
        .frame(height: 24)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
            startPoint: UnitPoint(x: 0.33, y: 0.0),
            endPoint: UnitPoint(x: 0.67, y: 1.0)
        )
    }
}

/// Warm lit glass (style.css .wn and .dw.lit).
struct MetaWarmGlass: View {
    /// Radius of the glow; larger windows pass more so their rims stay amber, not burnt orange.
    var endRadius: CGFloat = 110

    var body: some View {
        RadialGradient(
            gradient: Gradient(colors: [RH.hex("#FFF0A8"), RH.hex("#FFB93A"), RH.hex("#F59A1E")]),
            center: UnitPoint(x: 0.5, y: 0.7),
            startRadius: 0,
            endRadius: endRadius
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
        .shadow(color: RH.hex("#140828").opacity(0.4), radius: 3, x: 0, y: 2)
    }
}
