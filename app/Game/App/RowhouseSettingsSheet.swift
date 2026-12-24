import SwiftUI

/// What the shell shows for 30_settings. The looks are SettingsSheet's (Game/Screens/Meta); the differences:
/// - no Language row while the game is English only;
/// - "Help and contact", "Privacy" and "Terms" are left out when their action is nil (nothing set in Config.plist),
///   so there is never a dead button.
struct RowhouseSettingsSheet: View {
    @Binding var sound: Bool
    @Binding var music: Bool
    @Binding var vibration: Bool
    @Binding var liftHigh: Bool
    @Binding var reminder: Bool
    /// The marketing version, "1.0" gives "Version 1.0".
    let version: String
    let onHowToPlay: () -> Void
    let onHelp: (() -> Void)?
    let onPrivacy: (() -> Void)?
    /// Opens Google's consent form again. nil hides "Ad choices" (ConsentManager.needsPrivacyRow is false).
    let onAdChoices: (() -> Void)?
    let onTerms: (() -> Void)?
    let onRestore: () -> Void
    let onClose: () -> Void

    init(
        sound: Binding<Bool>,
        music: Binding<Bool>,
        vibration: Binding<Bool>,
        liftHigh: Binding<Bool>,
        reminder: Binding<Bool>,
        version: String,
        onHowToPlay: @escaping () -> Void,
        onHelp: (() -> Void)?,
        onPrivacy: (() -> Void)?,
        onAdChoices: (() -> Void)?,
        onTerms: (() -> Void)?,
        onRestore: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self._sound = sound
        self._music = music
        self._vibration = vibration
        self._liftHigh = liftHigh
        self._reminder = reminder
        self.version = version
        self.onHowToPlay = onHowToPlay
        self.onHelp = onHelp
        self.onPrivacy = onPrivacy
        self.onAdChoices = onAdChoices
        self.onTerms = onTerms
        self.onRestore = onRestore
        self.onClose = onClose
    }

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    /// Phones without a notch (375 x 667). The panel is centred, so every point taken off the card lifts its
    /// bottom edge by half a point: shorter rows and grid gaps keep it clear of the tab icons (R02 N-R02-1).
    private var isSmallPhone: Bool { PlayTopGap.extra > 0 }

    var body: some View {
        Sheet(title: RHText.string("set.title"), signColor: .blue, onClose: onClose) {
            VStack(spacing: 0) {
                settingRow { RHToggle(RHText.string("set.sound"), isOn: $sound) }
                RHDivider()
                settingRow { RHToggle(RHText.string("set.music"), isOn: $music) }
                RHDivider()
                settingRow { RHToggle(RHText.string("set.haptics"), isOn: $vibration) }
                RHDivider()
                settingRow { RHToggle(RHText.string("set.lift"), isOn: $liftHigh) }
                RHDivider()
                settingRow { RHToggle(RHText.string("set.reminder"), isOn: $reminder) } // R01 B-057
                RHDivider()

                LazyVGrid(columns: columns, spacing: isSmallPhone ? 8 : 12) {
                    button(RHText.string("set.how"), action: onHowToPlay)
                    if let onHelp = onHelp {
                        button(RHText.string("set.help"), action: onHelp)
                    }
                    if let onPrivacy = onPrivacy {
                        button(RHText.string("set.privacy"), action: onPrivacy)
                    }
                    if let onAdChoices = onAdChoices {
                        button(RHText.string("set.adchoice"), action: onAdChoices)
                    }
                    if let onTerms = onTerms {
                        button(RHText.string("set.terms"), action: onTerms)
                    }
                    if !restoreIsAlone {
                        button(RHText.string("pass.restore"), action: onRestore) // half width: the short word
                    }
                }
                .padding(.top, PlayTopGap.extra > 0 ? 10 : 18)

                if restoreIsAlone {
                    // An odd count would leave Restore half-width on its own row: full width, full words (R01 B-049).
                    button(RHText.string("set.restore"), action: onRestore)
                        .padding(.top, PlayTopGap.extra > 0 ? 8 : 12)
                }

                // Phones without a notch (375 x 667): the card ends above the tab bar's icons (R02 N-R02-1).
                Text(RHText.string("set.version", ["n": version]))
                    .font(RH.font(14, .semibold))
                    .foregroundColor(RH.inkSoft)
                    .padding(.top, PlayTopGap.extra > 0 ? 6 : 16)
            }
        }
    }

    /// How to play, the optional links and Restore: with an odd count Restore goes full width under the grid.
    private var restoreIsAlone: Bool {
        var count: Int = 2
        if onHelp != nil { count += 1 }
        if onPrivacy != nil { count += 1 }
        if onAdChoices != nil { count += 1 }
        if onTerms != nil { count += 1 }
        return count % 2 == 1
    }

    private func button(_ title: String, action: @escaping () -> Void) -> GlossyButton {
        return GlossyButton(title, color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: action)
    }

    private func settingRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(minHeight: isSmallPhone ? 41 : 50)
    }
}
