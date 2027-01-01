import SwiftUI

/// Drehknopf: senkrecht ziehen oder Mausrad, Doppeltipp auf die Mitte, wenn es eine gibt.
public struct Drehregler: View {
    @Environment(\.u) private var u
    public var titel: String
    public var text: String
    /// 0…1; `nil`: nicht verstellbar.
    public var anteil: Double?
    public var farbe: Color
    /// Bogen von der Mitte aus (Pan).
    public var mitte = false
    /// Durchmesser in u.
    public var groesse: CGFloat = 7
    /// Ohne Beschriftung darunter, der Anfangsbuchstabe steht im Knopf.
    public var kurz = false
    public var setzen: (Double) -> Void
    public init(titel: String, text: String, anteil: Double?, farbe: Color, mitte: Bool = false, groesse: CGFloat = 7,
                kurz: Bool = false, setzen: @escaping (Double) -> Void) {
        (self.titel, self.text, self.anteil, self.farbe) = (titel, text, anteil, farbe)
        (self.mitte, self.groesse, self.kurz, self.setzen) = (mitte, groesse, kurz, setzen)
    }

    @State private var zug: (anteil: Double, y: CGFloat)?

    public var body: some View {
        let a = zug?.anteil ?? anteil
        VStack(spacing: 0.2 * u) {
            ZStack {
                // Knopfkörper
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0x6A7184), Color(hex: 0x262A35)], center: .init(x: 0.35, y: 0.3),
                                         startRadius: 0, endRadius: groesse * u * 0.6))
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .black.opacity(0.7)],
                                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.7), radius: 0.5 * u, y: 0.5 * u)
                    .padding(0.8 * u)
                if kurz { Text(String(titel.prefix(1))).schrift(u, 1.2, .bold).foregroundStyle(.white.opacity(0.6)).offset(y: u) }
                bogen(0, 1).stroke(.white.opacity(0.16), style: StrokeStyle(lineWidth: 0.7 * u, lineCap: .round))
                if let a {
                    bogen(mitte ? min(a, 0.5) : 0, mitte ? max(a, 0.5) : a)
                        .stroke(farbe, style: StrokeStyle(lineWidth: 0.7 * u, lineCap: .round))
                    Capsule().fill(.white).frame(width: 0.6 * u, height: groesse / 5 * u)
                        .offset(y: -groesse * 0.22 * u)
                        .rotationEffect(.degrees(-135 + 270 * a))
                }
            }
            .frame(width: groesse * u, height: groesse * u)
            Text(text).schrift(u, 1.8, .bold).lineLimit(1).minimumScaleFactor(0.6)
            if !kurz { Text(titel).schrift(u, 1.3).foregroundStyle(Theme.gedimmt) }
        }
        .frame(maxWidth: .infinity)
        .opacity(anteil == nil ? 0.4 : 1)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2).onChanged { d in
            guard let anteil else { return }
            let alt = zug ?? (anteil, d.startLocation.y)
            let neu = min(max(alt.anteil + Double((alt.y - d.location.y) / (30 * u)), 0), 1)
            zug = (neu, d.location.y)
            setzen(neu)
        }.onEnded { _ in zug = nil })
        .simultaneousGesture(TapGesture(count: 2).onEnded { if mitte && anteil != nil { setzen(0.5) } })
        .background(Mausrad { d in if let anteil { setzen(min(max(anteil + d, 0), 1)) } })
    }

    private func bogen(_ von: Double, _ bis: Double) -> some Shape {
        Circle().trim(from: 0.75 * von, to: 0.75 * bis).rotation(.degrees(135))
    }
}
