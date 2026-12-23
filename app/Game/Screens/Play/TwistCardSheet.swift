import SwiftUI

/// 17_twist_card. "Something new": a picture, one sentence, Got it.
/// Shown at levels 2, 6, 16, 31, 51, 101, 151, 201.
struct TwistCardSheet: View {
    private let picture: String
    private let overlayPicture: String?
    private let text: String
    private let onGotIt: () -> Void

    /// Generic form: any picture (asset name) and sentence.
    /// `overlayPicture` is drawn on top of `picture` at the same size (snow on a house).
    init(picture: String, overlayPicture: String? = nil, text: String, onGotIt: @escaping () -> Void) {
        self.picture = picture
        self.overlayPicture = overlayPicture
        self.text = text
        self.onGotIt = onGotIt
    }

    /// Convenience: twist key from the level ("cat", "lantern", "colour", "mail", "tree",
    /// "snow", "party", "night"). `colour` is the house color 1...7 for the "colour" twist.
    /// Returns nil for an unknown key (or "line", which has no card).
    init?(twist: String, colour: Int = 1, onGotIt: @escaping () -> Void) {
        let c: Int = min(max(colour, 1), 7)
        let pic: String
        var over: String? = nil
        let sentence: String
        switch twist {
        case "cat":
            pic = "cat_ginger"
            sentence = "Cats are sitting on the roofs. Fill their row or column to bring them home." // twist.cat
        case "lantern":
            pic = "lantern"
            sentence = "Some houses carry a lantern. Clear those houses to light it." // twist.lantern
        case "colour":
            pic = "h\(c)S1"
            sentence = "Clear houses of this color. You will be dealt more of them." // twist.colour
        case "mail":
            pic = "mailbox"
            sentence = "Each time a row or column over a mailbox lights up, a letter is delivered." // twist.mail
        case "tree":
            pic = "tree_cell"
            sentence = "Park trees stay where they are. Fill the rest of the row and it still counts." // twist.tree
        case "snow":
            pic = "h1S0"
            over = "snow_cell"
            sentence = "Snowy houses need two goes. The first melts the snow, the second clears the house." // twist.snow
        case "party":
            pic = "ic_party"
            sentence = "Fill a row or column with one color to throw a Street Party." // twist.party
        case "night":
            pic = "lamp_cell"
            sentence = "The evening starts early here. Clear a line and night falls next round." // twist.night
        default:
            return nil
        }
        self.init(picture: pic, overlayPicture: over, text: sentence, onGotIt: onGotIt)
    }

    var body: some View {
        // twist.title
        Sheet(title: "Something new", signColor: .green, onClose: nil) {
            VStack(spacing: 0) {
                ZStack {
                    // Soft plum floor shadow under the picture.
                    Ellipse()
                        .fill(Color(red: 0.42, green: 0.25, blue: 0.48).opacity(0.22))
                        .frame(width: 92, height: 16)
                        .blur(radius: 3)
                        .offset(y: 50)
                    Image(picture)
                        .resizable()
                        .scaledToFit()
                    if let overlayPicture = overlayPicture {
                        Image(overlayPicture)
                            .resizable()
                            .scaledToFit()
                    }
                }
                .frame(width: 112, height: 112)
                .playPopIn(delay: 0.1)
                .accessibilityHidden(true)
                .padding(.top, 4)

                PlayLead(text)
                    .padding(.top, 12)

                // twist.ok
                GlossyButton("Got it", color: .green, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onGotIt)
                    .padding(.top, 20)
            }
        }
    }
}

#if DEBUG
#Preview("17 Twist card, snow") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        TwistCardSheet(twist: "snow", onGotIt: {})
    }
}

#Preview("17 Twist card, cat") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        TwistCardSheet(picture: "cat_ginger", text: "Cats are sitting on the roofs. Fill their row or column to bring them home.", onGotIt: {})
    }
}
#endif
