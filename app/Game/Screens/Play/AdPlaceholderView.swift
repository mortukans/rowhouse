import SwiftUI

/// 32_ad_placeholder. Grey full-screen stand-in where a full-screen ad would play.
/// Only for DEBUG builds / the -preview launch flag; the real ad comes from AdMob.
/// The type itself compiles in every configuration so call sites can gate it with `#if DEBUG`
/// or a runtime flag without breaking a release build.
struct AdPlaceholderView: View {
    private let isRewarded: Bool
    private let onClose: () -> Void

    init(isRewarded: Bool, onClose: @escaping () -> Void) {
        self.isRewarded = isRewarded
        self.onClose = onClose
    }

    // Placeholder greys from the design (not brand tokens on purpose).
    private let paper: Color = Color(red: 0.875, green: 0.847, blue: 0.890)
    private let dark: Color = Color(red: 0.239, green: 0.208, blue: 0.275)
    private let mid: Color = Color(red: 0.36, green: 0.33, blue: 0.40)

    var body: some View {
        ZStack {
            paper.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    // ad.tag
                    Text("Advert")
                        .font(RH.font(14, .bold))
                        .foregroundStyle(dark)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(mid, lineWidth: 1)
                        )
                    Spacer()
                    Button(action: onClose) {
                        HStack(spacing: 8) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .heavy))
                            // ad.close
                            Text("Close ad")
                                .font(RH.font(17, .heavy))
                        }
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 46)
                        .background(Capsule().fill(dark))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()

                VStack(spacing: 10) {
                    // ad.text
                    Text("Ad plays here")
                        .font(RH.font(26, .heavy))
                        .foregroundStyle(dark)
                    // ad.sub
                    Text("Placeholder in this prototype")
                        .font(RH.font(15, .semibold))
                        .foregroundStyle(mid)
                    if isRewarded {
                        // ad.reward
                        Text("Reward after the ad")
                            .font(RH.font(15, .heavy))
                            .foregroundStyle(RH.success)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(height: 332)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(mid.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                )
                .padding(.horizontal, 43)

                Spacer()
                Spacer()
            }
        }
    }
}

#if DEBUG
#Preview("32 Ad placeholder") {
    AdPlaceholderView(isRewarded: true, onClose: {})
}
#endif
