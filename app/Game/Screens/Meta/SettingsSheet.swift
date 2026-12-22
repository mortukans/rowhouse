import SwiftUI

/// 30_settings. Sound, Music, Vibration, "Lift houses high above my finger", Language, then six cream
/// buttons and "Version 1.0". Shown over the Street with the shared Sheet (veil + centred panel); the ✕ closes it.
struct SettingsSheet: View {
    @Binding var sound: Bool
    @Binding var music: Bool
    @Binding var vibration: Bool
    @Binding var liftHigh: Bool
    /// The marketing version, "1.0" gives "Version 1.0".
    let version: String
    let onLanguage: () -> Void
    let onHowToPlay: () -> Void
    let onHelp: () -> Void
    let onPrivacy: () -> Void
    /// Opens Google's consent form again.
    let onAdChoices: () -> Void
    let onTerms: () -> Void
    let onRestore: () -> Void
    let onClose: () -> Void

    init(
        sound: Binding<Bool>,
        music: Binding<Bool>,
        vibration: Binding<Bool>,
        liftHigh: Binding<Bool>,
        version: String = "1.0",
        onLanguage: @escaping () -> Void = {},
        onHowToPlay: @escaping () -> Void,
        onHelp: @escaping () -> Void,
        onPrivacy: @escaping () -> Void,
        onAdChoices: @escaping () -> Void,
        onTerms: @escaping () -> Void,
        onRestore: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self._sound = sound
        self._music = music
        self._vibration = vibration
        self._liftHigh = liftHigh
        self.version = version
        self.onLanguage = onLanguage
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
                divider
                settingRow { RHToggle("Music", isOn: $music) } // set.music
                divider
                settingRow { RHToggle("Vibration", isOn: $vibration) } // set.haptics
                divider
                settingRow { RHToggle("Lift houses high above my finger", isOn: $liftHigh) } // set.lift
                divider
                Button(action: onLanguage) {
                    HStack {
                        Text("Language") // set.language
                            .font(RH.font(18, .bold))
                            .foregroundColor(RH.ink)
                        Spacer()
                        Text("English") // set.langV
                            .font(RH.font(18, .bold))
                            .foregroundColor(RH.inkSoft)
                    }
                    .padding(.horizontal, 4)
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                divider

                LazyVGrid(columns: columns, spacing: 12) {
                    GlossyButton("How to play", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onHowToPlay) // set.how
                    GlossyButton("Help and contact", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onHelp) // set.help
                    GlossyButton("Privacy", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onPrivacy) // set.privacy
                    GlossyButton("Ad choices", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onAdChoices) // set.adchoice
                    GlossyButton("Terms", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onTerms) // set.terms
                    GlossyButton("Restore", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onRestore) // pass.restore (the prototype uses it here)
                }
                .padding(.top, 18)

                Text("Version \(version)") // set.ver
                    .font(RH.font(14, .semibold))
                    .foregroundColor(RH.inkSoft)
                    .padding(.top, 16)
            }
        }
    }

    private var divider: some View {
        RHDivider()
    }

    private func settingRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(minHeight: 50)
            .padding(.vertical, 2)
    }
}

#if DEBUG
private struct SettingsPreviewHost: View {
    @State var sound: Bool = true
    @State var music: Bool = true
    @State var vibration: Bool = true
    @State var lift: Bool = true

    var body: some View {
        ZStack {
            MetaBackdrop(image: "bg_home_1_day")
            SettingsSheet(
                sound: $sound,
                music: $music,
                vibration: $vibration,
                liftHigh: $lift,
                onHowToPlay: {},
                onHelp: {},
                onPrivacy: {},
                onAdChoices: {},
                onTerms: {},
                onRestore: {},
                onClose: {}
            )
        }
    }
}

#Preview("Settings") {
    SettingsPreviewHost()
}
#endif
