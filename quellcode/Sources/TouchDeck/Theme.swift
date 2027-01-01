import SwiftUI

enum Theme {
    static let text = Color(hex: 0xDFF6FF)
    static let gedimmt = Color(hex: 0x9FB6D8)
    static let einheit = Color(hex: 0x8AA4C8)
    static let ueberschrift = Color(hex: 0x6FDCFF)
    static let cyan = Color(hex: 0x35F2FF)
    static let blau = Color(hex: 0x35C8FF)
    static let violett = Color(hex: 0x8F9BFF)
    static let pink = Color(hex: 0xFF5FD2)
    static let orange = Color(hex: 0xFFB340)
    static let gold = Color(hex: 0xFFC14D)
    static let claude = Color(hex: 0xE07A52)
    static let temperatur = Color(hex: 0xFF8A4D)
    static let gruen = Color(hex: 0x3DDC84)
    /// Gate: nicht grün, das sind schon die Pegel.
    static let gate = violett
    static let rot = Color(hex: 0xFF5470)
    static let hintergrund = Color(hex: 0x03040C)

    static func farbe(_ name: String?) -> Color {
        switch name {
        case "violett": violett
        case "pink": pink
        case "orange": orange
        case "gruen": gruen
        case "rot": rot
        case "blau": blau
        case "gold": gold
        default: cyan
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

extension EnvironmentValues {
    /// 1 % der Fensterhöhe. Alle Maße sind Vielfache davon.
    @Entry var u: CGFloat = 7.2
    @Entry var fluggrenzen = Fluggrenzen()
    @Entry var wettertage = 7
    @Entry var drohnenwetter = true
    @Entry var moduleAus: Set<Modul> = []
}

extension View {
    func schrift(_ u: CGFloat, _ groesse: CGFloat, _ gewicht: Font.Weight = .regular) -> some View {
        font(.system(size: groesse * u, weight: gewicht))
    }
}

/// Glaskachel mit Leuchtrand.
struct Glas<Inhalt: View>: View {
    @Environment(\.u) private var u
    var waagerecht: CGFloat = 1.8
    var senkrecht: CGFloat = 1.4
    var ausrichtung: Alignment = .topLeading
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        inhalt
            .padding(.horizontal, waagerecht * u)
            .padding(.vertical, senkrecht * u)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: ausrichtung)
            .background(Erhaben(radius: 2.6, farbe: Color(hex: 0x18213A)))
    }
}

struct Ueberschrift: View {
    @Environment(\.u) private var u
    var text: String
    var body: some View {
        Text(text.uppercased())
            .schrift(u, 1.6)
            .kerning(0.45 * u)
            .foregroundStyle(Theme.ueberschrift)
            .lineLimit(1)
    }
}

/// Leuchtring mit Inhalt in der Mitte.
struct Ring<Mitte: View>: View {
    @Environment(\.u) private var u
    var anteil: Double
    var farbe: Color
    var durchmesser: CGFloat
    @ViewBuilder var mitte: Mitte

    var body: some View {
        let breite = durchmesser * u * 0.09
        ZStack {
            Circle().stroke(.white.opacity(0.08), lineWidth: breite)
            Circle().trim(from: 0, to: min(max(anteil, 0), 1))
                .stroke(farbe, style: StrokeStyle(lineWidth: breite, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: farbe.opacity(0.8), radius: 0.5 * u)
            mitte
        }
        .padding(breite / 2)
        .frame(width: durchmesser * u, height: durchmesser * u)
    }
}
