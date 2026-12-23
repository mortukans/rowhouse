import SwiftUI

/// 21_lost. After End game (and a possible ad). The mayor asleep, Try again, Back to street.
struct LostSheet: View {
    private let onTryAgain: () -> Void
    private let onHome: () -> Void

    init(onTryAgain: @escaping () -> Void, onHome: @escaping () -> Void) {
        self.onTryAgain = onTryAgain
        self.onHome = onHome
    }

    var body: some View {
        // fail.over
        Sheet(title: "Lights out", signColor: .red, onClose: nil) {
            VStack(spacing: 0) {
                MayorView(.sleepy, size: 140)
                    .playPopIn(delay: 0.08)
                    .padding(.top, 8)

                // fail.overText
                PlayLead("The street is full.")
                    .padding(.top, 10)

                // fail.again
                GlossyButton("Try again", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onTryAgain)
                    .padding(.top, 18)
                // pause.home
                GlossyButton("Back to street", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onHome)
                    .padding(.top, 12)
            }
        }
    }
}

#if DEBUG
#Preview("21 Lost") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        LostSheet(onTryAgain: {}, onHome: {})
    }
}
#endif
