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

    var body: some View {
        Sheet(title: "Settings", signColor: .blue, onClose: onClose) { // set.title
            VStack(spacing: 0) {
                settingRow { RHToggle("Sound", isOn: $sound) } // set.sound
                RHDivider()
                settingRow { RHToggle("Music", isOn: $music) } // set.music
                RHDivider()
                settingRow { RHToggle("Vibration", isOn: $vibration) } // set.haptics
                RHDivider()
                settingRow { RHToggle("Lift houses high above my finger", isOn: $liftHigh) } // set.lift
                RHDivider()
                settingRow { RHToggle("Daily reminder", isOn: $reminder) } // R01 B-057
                RHDivider()

                LazyVGrid(columns: columns, spacing: 12) {
                    button("How to play", action: onHowToPlay) // set.how
                    if let onHelp = onHelp {
                        button("Help and contact", action: onHelp) // set.help
                    }
                    if let onPrivacy = onPrivacy {
                        button("Privacy", action: onPrivacy) // set.privacy
                    }
                    if let onAdChoices = onAdChoices {
                        button("Ad choices", action: onAdChoices) // set.adchoice
                    }
                    if let onTerms = onTerms {
                        button("Terms", action: onTerms) // set.terms
                    }
                    if !restoreIsAlone {
                        button("Restore", action: onRestore) // pass.restore (the prototype uses it here)
                    }
                }
                .padding(.top, 18)

                if restoreIsAlone {
                    // An odd count would leave Restore half-width on its own row: full width instead.
                    button("Restore", action: onRestore) // pass.restore
                        .padding(.top, 12)
                }

                Text("Version \(version)") // set.ver
                    .font(RH.font(14, .semibold))
                    .foregroundColor(RH.inkSoft)
                    .padding(.top, 16)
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
            .frame(minHeight: 50)
    }
}
