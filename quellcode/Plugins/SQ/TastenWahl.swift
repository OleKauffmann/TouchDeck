import SwiftUI
import TouchDeckKit

/// Funktion und Kanal einer Taste.
struct SQTastenWahl: View {
    @Binding var daten: TasteDaten
    @Environment(SQ.self) private var sq

    private var taste: SQTaste { daten.sqTaste ?? SQTaste() }

    var body: some View { sqInhalt }

    private func sqFeld<W: Sendable>(_ pfad: WritableKeyPath<SQTaste, W> & Sendable) -> Binding<W> {
        Binding { taste[keyPath: pfad] } set: {
            var s = taste
            s[keyPath: pfad] = $0
            daten.sqTaste = s.passend
        }
    }

    @ViewBuilder private var sqInhalt: some View {
        let s = taste
        Picker("Funktion", selection: sqFeld(\.funktion)) {
            // Lauter/Leiser ersetzt der Regler (Pegeltaste halten); alte Tasten behalten ihre Funktion.
            ForEach(SQTaste.Funktion.allCases.filter { ![.lauter, .leiser].contains($0) || $0 == s.funktion }, id: \.self) { Text($0.name).tag($0) }
        }
        if s.funktion.hatKanal {
            KanalFelder(art: sqFeld(\.art), nummer: sqFeld(\.nummer), zweiter: sqFeld(\.zweiter),
                        aux: s.funktion == .mute || s.funktion == .waehlen ? nil : sqFeld(\.aux),
                        arten: SQArt.allCases.filter { s.funktion == .mute || $0.hatPegel },
                        gewaehlt: s.funktion == .waehlen ? nil : Binding {
                            s.gewaehlt == true
                        } set: { sqFeld(\.gewaehlt).wrappedValue = $0 ? true : nil })
        }
        switch s.funktion {
        case .lauter, .leiser:
            Picker("Schritt", selection: sqFeld(\.db)) {
                ForEach([1.0, 2, 3, 6], id: \.self) { Text("\(Int($0)) dB").tag($0) }
            }
        case .pegelSetzen:
            Picker("Zielwert", selection: sqFeld(\.db)) {
                ForEach([10.0, 5, 3, 0, -3, -5, -6, -10, -15, -20, -30, -40, -90], id: \.self) {
                    Text($0 <= -90 ? "−∞" : "\(Int($0)) dB").tag($0)
                }
            }
        case .szene:
            Picker("Szene", selection: sqFeld(\.nr)) {
                ForEach(1...300, id: \.self) { n in Text(sq.szenen[n].map { "\(n)  \($0)" } ?? "\(n)").tag(n) }
            }
        case .sends:
            Picker("Mix", selection: sqFeld(\.nr)) {
                ForEach(0...16, id: \.self) { n in
                    Text(SQAnsichtTaste(art: .mix, nummer: n).bezeichnung + (n > 0 && sq.verbunden ? "  " + sq.zielName(n) : "")).tag(n)
                }
            }
        case .softKey:
            Picker("SoftKey", selection: sqFeld(\.nr)) {
                ForEach(1...16, id: \.self) { Text("\($0)").tag($0) }
            }
        case .fx:
            Picker("FX-Gerät", selection: sqFeld(\.nr)) {
                ForEach(1...SQFX.plaetze, id: \.self) { n in Text("FX \(n)" + (sq.fxTyp(n - 1).map { "  " + SQFX.typName($0) } ?? "")).tag(n) }
            }
        case .usb:
            Picker("Befehl", selection: sqFeld(\.befehl)) {
                ForEach(SQTaste.usbBefehle.indices, id: \.self) { Text(SQTaste.usbBefehle[$0]).tag($0) }
            }
            Picker("Player", selection: sqFeld(\.multitrack)) {
                Text("Stereo").tag(false)
                Text("Multitrack").tag(true)
            }
        case .mute, .pegel, .tempo, .waehlen:
            EmptyView()
        }
    }
}

/// Antippen, Doppeltipp und Halten einer Taste.
struct SQTastenVerhalten: View {
    @Binding var daten: TasteDaten

    var body: some View {
        SQGestenWahl(tippen: feld(\.tippen), doppelt: feld(\.doppelt), halten: feld(\.halten), vorgabe: daten.sqTaste ?? SQTaste())
    }

    private func feld(_ pfad: WritableKeyPath<SQTaste, SQGeste?> & Sendable) -> Binding<SQGeste?> {
        Binding { (daten.sqTaste ?? SQTaste())[keyPath: pfad] } set: {
            var s = daten.sqTaste ?? SQTaste()
            s[keyPath: pfad] = $0
            daten.sqTaste = s.passend
        }
    }
}
