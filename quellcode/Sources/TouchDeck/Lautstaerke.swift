import SwiftUI
import TouchDeckKit

/// Aufgeklappter Lautstärkeregler für Mac und Spotify.
struct LautstaerkeAnzeige: View {
    @Environment(\.u) private var u
    var farbe: Color
    var name: String
    var wert: Double

    var body: some View {
        VStack(spacing: 1.4 * u) {
            Text(name).schrift(u, 2.6, .heavy)
            GeometryReader { g in
                let knopf = 9 * u, strecke = g.size.height - knopf
                ZStack(alignment: .top) {
                    Vertieft(radius: 1, farbe: .black).frame(width: 5 * u)
                    Capsule().fill(farbe).frame(width: 3 * u, height: strecke * wert + knopf / 2)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    Faderkappe(farbe: farbe).opacity(0.75)
                        .frame(width: 12 * u, height: knopf)
                        .offset(y: strecke * (1 - wert))
                }
                .frame(maxWidth: .infinity)
            }
            Text("\(Int((wert * 100).rounded())) %").schrift(u, 5, .heavy)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .padding(2 * u)
        .frame(width: 26 * u)
        .background(Erhaben(radius: 2.4, farbe: Color(hex: 0x232733), hoehe: 2))
        .padding(.vertical, 3 * u)
        .allowsHitTesting(false)
    }
}
