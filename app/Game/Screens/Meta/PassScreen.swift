import SwiftUI

/// 28_pass_year and 29_pass_month. The ✕ is visible from the first frame. The mayor under a string of
/// lamps, "No-Ads Pass", "Quiet evenings in town", four benefits, two plans, the main button, fine print
/// built from the price inputs, Restore · Terms · Privacy.
/// Trial wording ("7 days free", "Start 7 days free") appears only when trialEligible is true
/// (Store.isTrialAvailable) and trialDays is not nil; the number comes from trialDays.
/// "Save N%" comes from savePercent (nil: no badge). pricesLoaded false: the main button is off and
/// "Prices could not load. Try again later." stands in for the fine print.
/// Fits an iPhone SE (375x667) without scrolling: a compact layout is used when the regular one is too tall.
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
    /// Free-trial length from the StoreKit intro offer; nil means no trial wording at all.
    let trialDays: Int?
    /// Yearly saving against 12 monthly payments; nil means no badge.
    let savePercent: Int?
    /// False while StoreKit products are missing: no subscribing, one short line instead of the fine print.
    let pricesLoaded: Bool
    let onRetryPrices: () -> Void
    /// Pass gift and free hints as the economy pays them (R01 B-054): pass `services.config.values.economy`.
    /// The default equals today's bundled values (100 coins, 3 hints).
    let economyRules: EconomyRules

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
        onClose: @escaping () -> Void,
        trialDays: Int? = 7,
        savePercent: Int? = 58,
        pricesLoaded: Bool = true,
        onRetryPrices: @escaping () -> Void = {},
        economyRules: EconomyRules = EconomyRules()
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
        self.trialDays = trialDays
        self.savePercent = savePercent
        self.pricesLoaded = pricesLoaded
        self.onRetryPrices = onRetryPrices
        self.economyRules = economyRules
    }

    // MARK: Words (strings.en.json "pass", prices filled in from the inputs)

    private var yearlyLine: String { return "\(yearlyPrice) a year" } // pass.yearP
    private var monthlyLine: String { return "\(monthlyPrice) a month" } // pass.monthP

    /// The trial length when a trial is shown, otherwise nil.
    private var shownTrialDays: Int? {
        guard trialEligible, let days = trialDays, days > 0 else { return nil }
        return days
    }

    private func daysText(_ days: Int) -> String {
        return days == 1 ? "1 day" : "\(days) days"
    }

    private var saveBadge: String? {
        guard let percent = savePercent, percent > 0 else { return nil }
        return "Save \(percent)%" // pass.save
    }

    private var yearlySub: String {
        if let days = shownTrialDays {
            return "\(daysText(days)) free. \(yearlyPerMonth) a month over a year" // pass.yearS
        }
        return "\(yearlyPerMonth) a month over a year" // pass.yearS without the trial
    }

    private var ctaTitle: String {
        if passActive { return "Your pass is active" } // pass.active
        if plan == .yearly, let days = shownTrialDays { return "Start \(daysText(days)) free" } // pass.cta
        return "Subscribe" // pass.ctaM
    }

    private var finePrint: String {
        if !pricesLoaded {
            // Not in strings.en.json: wording given by the product owner for missing StoreKit products.
            return "Prices could not load. Check your connection."
        }
        switch plan {
        case .yearly:
            if let days = shownTrialDays {
                // pass.termsY
                return "Free for \(daysText(days)), then \(yearlyPrice) a year. Renews by itself until you cancel. Cancel any time in your App Store settings, at least a day before the trial ends to pay nothing."
            }
            // pass.termsM wording for the yearly plan without a trial
            return "\(yearlyPrice) a year. Renews by itself until you cancel. Cancel any time in your App Store settings."
        case .monthly:
            // pass.termsM
            return "\(monthlyPrice) a month. Renews by itself until you cancel. Cancel any time in your App Store settings."
        }
    }

    private var subscribeDisabled: Bool { return passActive || isBusy || !pricesLoaded }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // The balloon is part of this picture: lifted 55 pt it floats beside the mayor at lantern height,
            // no longer behind the left end of the sign (R01 B-033, as in 06_SCREENS/28_pass_year).
            MetaBackdrop(image: "bg_home_1_night", dim: 0.35, tint: RH.bg, offsetY: PlayTopGap.extra > 0 ? -82 : -55)

            // Regular layout when it fits; compact (smaller mayor scene, tighter spacing) on short
            // screens such as the iPhone SE; scrolling only as a last resort (Display Zoom etc.).
            ViewThatFits(in: .vertical) {
                content(compact: false)
                // Regular sizes with a smaller mayor scene before falling back to the compact layout.
                content(compact: false, shortScene: true)
                content(compact: true)
                ScrollView(.vertical, showsIndicators: false) {
                    content(compact: true)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            // B-017: reading texts grow with Dynamic Type up to the sheets' cap; past the regular layout it scrolls.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)

            // Drawn last: visible from the first frame, always tappable.
            // Square ✕ as in the design (28_pass_year).
            RHRoundButton(icon: "ic_close", fallback: "xmark", size: 46, square: true, action: onClose)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("close")
                .padding(.top, 4 + PlayTopGap.extra)
                .padding(.trailing, 14)
        }
    }

    private func content(compact: Bool, shortScene: Bool = false) -> some View {
        VStack(spacing: 0) {
            lanternScene(compact: compact, short: shortScene)
                .padding(.top, compact ? 2 : 8)

            MetaSign("No-Ads Pass", large: true) // pass.title
                // The mayor stands on the sign, not behind it (R01 B-033).
                .padding(.top, compact ? -4 : 0)
            Text("Quiet evenings in town") // pass.sub
                .font(RH.sheetFont(compact ? 17 : 19, .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, compact ? 4 : 6)

            Spacer(minLength: compact ? 8 : 12)

            benefits(compact: compact)

            Spacer(minLength: compact ? 18 : 18)

            HStack(alignment: .top, spacing: 12) {
                PassPlanCard(
                    title: "Yearly", // pass.year
                    price: yearlyLine,
                    detail: yearlySub,
                    badge: saveBadge,
                    selected: plan == .yearly,
                    compact: compact
                ) {
                    plan = .yearly
                }
                PassPlanCard(
                    title: "Monthly", // pass.month
                    price: monthlyLine,
                    detail: "No free trial", // pass.monthS
                    badge: nil,
                    selected: plan == .monthly,
                    compact: compact
                ) {
                    plan = .monthly
                }
            }
            // Both cards as tall as the taller one.
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: compact ? 12 : 12)

            GlossyButton(ctaTitle, color: passActive ? .cream : .primary, height: .tall, icon: nil, subtitle: nil, badge: nil) {
                onSubscribe(plan)
            }
            .disabled(subscribeDisabled)
            .opacity((isBusy || !pricesLoaded) && !passActive ? 0.7 : 1.0)

            Text(finePrint)
                .font(RH.sheetFont(compact ? 12 : 13, .semibold))
                .foregroundColor(RH.hex("#F1E6FF"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, compact ? 6 : 8)
                .padding(.horizontal, 2)

            if !pricesLoaded {
                linkButton("Try again", action: onRetryPrices)
            }

            HStack(spacing: 6) {
                linkButton("Restore", action: onRestore) // pass.restore
                linkButton("Terms", action: onTerms) // pass.terms
                linkButton("Privacy", action: onPrivacy) // pass.privacy
            }
            .padding(.top, 0)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, compact ? 4 : 8)
        // Fills the screen: the spare height goes to the spacers around the plans, down to Restore · Terms · Privacy.
        .frame(maxHeight: .infinity)
    }

    private func lanternScene(compact: Bool, short: Bool = false) -> some View {
        let sceneHeight: CGFloat = compact ? 84 : (short ? 118 : 152)
        let mayorHeight: CGFloat = compact ? 76 : (short ? 110 : 142)
        let lanternWidth: CGFloat = compact ? 22 : 30
        return ZStack(alignment: .bottom) {
            PassBulbString()
                .frame(height: compact ? 44 : 70)
                .frame(maxHeight: .infinity, alignment: .top)
            // Lanterns hang either side of the mayor, clear of the ✕ in the top corner.
            GeometryReader { geo in
                let size: CGSize = geo.size
                Image("lantern")
                    .resizable()
                    .scaledToFit()
                    .frame(width: lanternWidth)
                    .position(x: size.width * 0.12, y: size.height * 0.55)
                Image("lantern")
                    .resizable()
                    .scaledToFit()
                    .frame(width: lanternWidth)
                    .position(x: size.width * 0.88, y: size.height * 0.55)
            }
            Image("mittens_happy")
                .resizable()
                .scaledToFit()
                .frame(height: mayorHeight)
                .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 8)
        }
        .frame(height: sceneHeight)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func benefits(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            benefitRow(icon: "noads", text: "No banners and no ads between levels", compact: compact) // pass.b1
            benefitRow(icon: "bulb", text: "\(economyRules.passFreeHintsPerDay) free hints every day", compact: compact) // pass.b2
            benefitRow(icon: "coin", text: "\(economyRules.passDailyCoins) coins as a gift every day", compact: compact) // pass.b3
            benefitRow(icon: "h7M1", text: "Exclusive pass skins", compact: compact) // pass.b4
        }
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rhCard(radius: 26)
    }

    private func benefitRow(icon: String, text: String, compact: Bool) -> some View {
        HStack(alignment: .center, spacing: compact ? 10 : 12) {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: compact ? 24 : 30, height: compact ? 24 : 30)
            Text(text)
                .font(RH.sheetFont(compact ? 15 : 16, .bold))
                .foregroundColor(RH.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: compact ? 26 : 30)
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
    /// Tighter card for short screens (iPhone SE).
    var compact: Bool = false
    let action: () -> Void

    init(title: String, price: String, detail: String, badge: String?, selected: Bool, compact: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.price = price
        self.detail = detail
        self.badge = badge
        self.selected = selected
        self.compact = compact
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: compact ? 1 : 3) {
                Text(title)
                    .font(RH.sheetFont(compact ? 16 : 18, .heavy))
                    .foregroundColor(RH.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(price)
                    .font(RH.sheetFont(compact ? 19 : 21, .heavy))
                    .foregroundColor(RH.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(RH.sheetFont(compact ? 13 : 14, .bold))
                    .foregroundColor(RH.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .padding(.top, compact ? 14 : 16)
            .padding(.bottom, compact ? 8 : 12)
            .frame(maxWidth: .infinity, minHeight: compact ? 88 : 104, maxHeight: .infinity)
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
                .stroke(RH.hex("#28143C").opacity(0.75), lineWidth: 2)

                ForEach(0..<count, id: \.self) { (index: Int) in
                    let t: CGFloat = (CGFloat(index) + 0.5) / CGFloat(count)
                    // The same quadratic curve as the wire: x = width * t, y = 8 + 4 * sag * t * (1 - t).
                    let y: CGFloat = 8 + sag * 2 * (2 * t * (1 - t))
                    Circle()
                        .fill(LinearGradient(colors: [RH.hex("#FFE280"), RH.hex("#FFAA30")],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 12, height: 12)
                        .shadow(color: RH.hex("#FFAA30").opacity(0.5), radius: 8)
                        .position(x: width * t, y: y + 6)
                }
            }
        }
    }
}

#if DEBUG
private struct PassPreviewHost: View {
    @State var plan: RHPassPlan
    let trial: Bool
    var pricesLoaded: Bool = true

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
            onClose: {},
            trialDays: trial ? 7 : nil,
            savePercent: 58,
            pricesLoaded: pricesLoaded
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

#Preview("Pass, prices not loaded") {
    PassPreviewHost(plan: .yearly, trial: true, pricesLoaded: false)
}
#endif
