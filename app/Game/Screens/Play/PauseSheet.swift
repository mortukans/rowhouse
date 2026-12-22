import SwiftUI

/// 19_pause. Sound, music and vibration toggles, Resume, Start again, Back to street.
/// No ad when leaving it (SCREENS.md).
struct PauseSheet: View {
    @Binding private var sound: Bool
    @Binding private var music: Bool
    @Binding private var vibration: Bool
    private let onResume: () -> Void
    private let onRestart: () -> Void
    private let onHome: () -> Void

    init(
        sound: Binding<Bool>,
        music: Binding<Bool>,
        vibration: Binding<Bool>,
        onResume: @escaping () -> Void,
        onRestart: @escaping () -> Void,
        onHome: @escaping () -> Void
    ) {
        _sound = sound
        _music = music
        _vibration = vibration
        self.onResume = onResume
        self.onRestart = onRestart
        self.onHome = onHome
    }

    var body: some View {
        // pause.title
        Sheet(title: "Paused", signColor: .blue, onClose: onResume) {
            VStack(spacing: 0) {
                // pause.sound
                RHToggle("Sound", isOn: $sound)
                    .padding(.vertical, 10)
                RHDivider()
                // pause.music
                RHToggle("Music", isOn: $music)
                    .padding(.vertical, 10)
                RHDivider()
                // pause.haptics
                RHToggle("Vibration", isOn: $vibration)
                    .padding(.vertical, 10)

                // pause.resume
                GlossyButton("Resume", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onResume)
                    .padding(.top, 20)

                HStack(spacing: 12) {
                    // pause.restart
                    GlossyButton("Start again", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onRestart)
                    // pause.home
                    GlossyButton("Back to street", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onHome)
                }
                .padding(.top, 12)
            }
        }
    }
}

#if DEBUG
#Preview("19 Pause") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        PauseSheet(
            sound: .constant(true),
            music: .constant(true),
            vibration: .constant(false),
            onResume: {},
            onRestart: {},
            onHome: {}
        )
    }
}
#endif
