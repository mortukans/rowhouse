import SwiftUI

/// 28_pass_year and 29_pass_month. The ✕ is visible from the first frame. The mayor under a string of
/// lamps, "No-Ads Pass", "Quiet evenings in town", four benefits, two plans, the main button, fine print
/// built from the price inputs, Restore · Terms · Privacy.
/// "7 days free" appears only when trialEligible is true (Store.isTrialAvailable).
struct PassScreen: View {
    /// Product.displayPrice of the yearly plan, for example "€19.99".
    let yearlyPrice: String
    /// Product.displayPrice of the monthly plan, for example "€3.99".
    let monthlyPrice: String
    /// The yearly price divided by 12, formatted by the caller, for example "€1.67".
    let yearlyPerMonth: String
    let trialEligible: Bool
    @Binding var plan: RHPassPlan
    let passActive: Bool
    let isBusy: Bool
    let onSubscribe: (RHPassPlan) -> Void
    let onRestore: () -> Void
    let onTerms: () -> Void
    let onPrivacy: () -> Void
    let onClose: () -> Void

    init(
        yearlyPrice: String,
        monthlyPrice: String,
        yearlyPerMonth: String,
        trialEligible: Bool,
        plan: Binding<RHPassPlan>,
        passActive: Bool = false,
        isBusy: Bool = false,
        onSubscribe: @escaping (RHPassPlan) -> Void,
        onRestore: @escaping () -> Void,
        onTerms: @escaping () -> Void,
        onPrivacy: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.yearlyPrice = yearlyPrice
        self.monthlyPrice = monthlyPrice
        self.yearlyPerMonth = yearlyPerMonth
        self.trialEligible = trialEligible
        self._plan = plan
        self.passActive = passActive
        self.isBusy = isBusy
        self.onSubscribe = onSubscribe
        self.onRestore = onRestore
        self.onTerms = onTerms
        self.onPrivacy = onPrivacy
        self.onClose = onClose
    }

    // MARK: Words (strings.en.json "pass", prices filled in from the inputs)

    private var yearlyLine: String { return "\(yearlyPrice) a year" } // pass.yearP
    private var monthlyLine: String { return "\(monthlyPrice) a month" } // pass.monthP

    private var yearlySub: String {
        if trialEligible {
            return "7 days free. \(yearlyPerMonth) a month over a year" // pass.yearS
        }
        return "\(yearlyPerMonth) a month over a year" // pass.yearS without the trial
    }

    private var ctaTitle: String {
        if passActive { return "Your pass is active" } // pass.active
        if plan == .yearly && trialEligible { return "Start 7 days free" } // pass.cta
        return "Subscribe" // pass.ctaM
    }

    private var finePrint: String {
        switch plan {
        case .yearly:
            if trialEligible {
                // pass.termsY
                return "Free for 7 days, then \(yearlyPrice) a year. Renews by itself until you cancel. Cancel any time in your App Store settings, at least a day before the trial ends to pay nothing."
            }
            // pass.termsM wording for the yearly plan without a trial
            return "\(yearlyPrice) a year. Renews by itself until you cancel. Cancel any time in your App Store settings."
        case .monthly:
            // pass.termsM
            return "\(monthlyPrice) a month. Renews by itself until you cancel. Cancel any time in your App Store settings."
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            MetaBackdrop(image: "bg_home_5_night", dim: 0.45)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    lanternScene
                        .padding(.top, 8)

                    MetaSign("No-Ads Pass", large: true) // pass.title
                        .padding(.top, -14)
                    Text("Quiet evenings in town") // pass.sub
                        .font(RH.font(19, .bold))
                        .foregroundColor(.white)
                        .padding(.top, 10)

                    benefits
                        .padding(.top, 14)

                    HStack(alignment: .top, spacing: 12) {
                        PassPlanCard(
                            title: "Yearly", // pass.year
                            price: yearlyLine,
                            detail: yearlySub,
                            badge: "Save 58%", // pass.save
                            selected: plan == .yearly
                        ) {
                            plan = .yearly
                        }
                        PassPlanCard(
                            title: "Monthly", // pass.month
                            price: monthlyLine,
                            detail: "No free trial", // pass.monthS
                            badge: nil,
                            selected: plan == .monthly
                        ) {
                            plan = .monthly
                        }
                    }
                    .padding(.top, 24)

                    GlossyButton(ctaTitle, color: passActive ? .cream : .primary, height: .tall, icon: nil, subtitle: nil, badge: nil) {
                        onSubscribe(plan)
                    }
                    .disabled(passActive || isBusy)
                    .opacity(isBusy ? 0.7 : 1.0)
                    .padding(.top, 18)

                    Text(finePrint)
                        .font(RH.font(13, .semibold))
                        .foregroundColor(RH.hex("#F1E6FF"))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                        .padding(.horizontal, 2)

                    HStack(spacing: 6) {
                        linkButton("Restore", action: onRestore) // pass.restore
                        linkButton("Terms", action: onTerms) // pass.terms
                        linkButton("Privacy", action: onPrivacy) // pass.privacy
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)

            // Drawn last and outside the scroll view: visible from the first frame, always tappable.
            RHCloseButton(action: onClose)
                .padding(.top, 8)
                .padding(.trailing, 14)
        }
    }

    private var lanternScene: some View {
        ZStack(alignment: .bottom) {
            PassBulbString()
                .frame(height: 70)
                .frame(maxHeight: .infinity, alignment: .top)
            HStack(alignment: .center) {
                Image("lantern")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 26)
                    .padding(.leading, 28)
                Spacer()
                Image("lantern")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 26)
                    .padding(.trailing, 28)
            }
            .frame(maxHeight: .infinity, alignment: .center)
            Image("mittens_happy")
                .resizable()
                .scaledToFit()
                .frame(height: 150)
                .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 8)
        }
        .frame(height: 170)
        .frame(maxWidth: .infinity)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 6) {
            benefitRow(icon: "noads", text: "No banners and no ads between levels") // pass.b1
            benefitRow(icon: "bulb", text: "3 free hints every day") // pass.b2
            benefitRow(icon: "coin", text: "100 coins as a gift every day") // pass.b3
            benefitRow(icon: "h7M1", text: "Exclusive pass skins") // pass.b4
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rhCard(radius: 26)
    }

    private func benefitRow(icon: String, text: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
            Text(text)
                .font(RH.font(16, .bold))
                .foregroundColor(RH.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 34)
    }

    private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(RH.font(16, .bold))
                .underline()
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

/// A plan card: radio dot, name, price, one small line, optional red badge on top (style.css .plan).
struct PassPlanCard: View {
    let title: String
    let price: String
    let detail: String
    let badge: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(title)
                    .font(RH.font(18, .heavy))
                    .foregroundColor(RH.ink)
                Text(price)
                    .font(RH.font(21, .heavy))
                    .foregroundColor(RH.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(RH.font(14, .bold))
                    .foregroundColor(RH.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .padding(.top, 18)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, minHeight: 104)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(selected ? RH.hex("#C97708") : RH.creamLip)
                        .offset(y: 5)
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(selected ? RH.hex("#FFFAF0") : RH.cream)
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(selected ? RH.hex("#FFAC1F") : RH.hex("#E8C9A6"), lineWidth: selected ? 4 : 2)
                }
            )
            .overlay(alignment: .topTrailing) {
                ZStack {
                    Circle()
                        .strokeBorder(selected ? RH.hex("#1F7D4E") : RH.hex("#A58F9F"), lineWidth: 2.5)
                    if selected {
                        Circle()
                            .fill(RH.hex("#1F7D4E"))
                            .padding(4)
                    }
                }
                .frame(width: 22, height: 22)
                .padding(9)
            }
            .overlay(alignment: .top) {
                if let badge = badge {
                    Text(badge)
                        .font(RH.font(13, .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(RH.hex("#AD2A30")))
                        .overlay(Capsule().stroke(RH.cream, lineWidth: 2))
                        .offset(y: -12)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A sagging string of warm bulbs across the top of the pass scene.
struct PassBulbString: View {
    private let count: Int = 14

    var body: some View {
        GeometryReader { geo in
            let width: CGFloat = geo.size.width
            let sag: CGFloat = 34
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 8))
                    path.addQuadCurve(to: CGPoint(x: width, y: 8), control: CGPoint(x: width / 2, y: 8 + sag * 2))
                }
                .stroke(RH.hex("#2A1F50"), lineWidth: 2)

                ForEach(0..<count, id: \.self) { (index: Int) in
                    let t: CGFloat = (CGFloat(index) + 0.5) / CGFloat(count)
                    // The same quadratic curve as the wire: x = width * t, y = 8 + 4 * sag * t * (1 - t).
                    let y: CGFloat = 8 + sag * 2 * (2 * t * (1 - t))
                    Circle()
                        .fill(RH.bulbOn)
                        .frame(width: 10, height: 10)
                        .shadow(color: RH.bulbOn.opacity(0.9), radius: 6)
                        .position(x: width * t, y: y + 5)
                }
            }
        }
    }
}

#if DEBUG
private struct PassPreviewHost: View {
    @State var plan: RHPassPlan
    let trial: Bool

    var body: some View {
        PassScreen(
            yearlyPrice: "€19.99",
            monthlyPrice: "€3.99",
            yearlyPerMonth: "€1.67",
            trialEligible: trial,
            plan: $plan,
            onSubscribe: { _ in },
            onRestore: {},
            onTerms: {},
            onPrivacy: {},
            onClose: {}
        )
    }
}

#Preview("Pass yearly") {
    PassPreviewHost(plan: .yearly, trial: true)
}

#Preview("Pass monthly") {
    PassPreviewHost(plan: .monthly, trial: true)
}

#Preview("Pass no trial") {
    PassPreviewHost(plan: .yearly, trial: false)
}
#endif
