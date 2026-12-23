import SwiftUI

/// 26_resident_card. Over a dark veil: the resident's name on a blue sign, the portrait in a lit
/// window, one sentence, Close. The ✕ closes it too. Uses the shared Sheet (veil + centred panel).
struct ResidentCardSheet: View {
    let resident: RHResident
    let onClose: () -> Void

    init(resident: RHResident, onClose: @escaping () -> Void) {
        self.resident = resident
        self.onClose = onClose
    }

    var body: some View {
        Sheet(title: resident.name, signColor: .blue, onClose: onClose) {
            ResidentWindow(portrait: resident.portrait, movedIn: true, spills: true)
                .frame(width: 190)
                .padding(.top, 4)
                // Room for the bust spilling over the bottom rim.
                .padding(.bottom, 12)

            Text(resident.line) // people.<id>[1]
                .font(RH.sheetFont(19, .bold))
                .foregroundColor(RH.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)

            GlossyButton("Close", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onClose) // res.close
        }
    }
}

#if DEBUG
#Preview("Resident card") {
    ZStack {
        MetaBackdrop(image: "bg_home_1_night", dim: 0.45)
        ResidentCardSheet(resident: RHTown.residents[1], onClose: {})
    }
}
#endif
