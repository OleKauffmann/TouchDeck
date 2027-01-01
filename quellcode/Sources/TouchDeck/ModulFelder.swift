import SwiftUI

/// Die Einstellungen eines Moduls: Inhalt, Verhalten, Aussehen. Leere Bereiche fehlen.
struct ModulFelder: View {
    @Environment(Verbindungen.self) private var verbindungen
    @Environment(Tastatur.self) private var tastatur
    @Environment(ConfigStore.self) private var store
    @Environment(LayoutEditor.self) private var editor
    @Binding var kachel: Kachel
    /// Größe des Bausteins in Rasterfeldern.
    var maasse: (w: Int, h: Int)

    var body: some View {
        felder
        antippen
    }

    /// Für Kacheln, die sonst nichts mit dem Antippen anfangen.
    @ViewBuilder private var antippen: some View {
        if let standard = Oeffnen.standard(kachel) ?? kachel.oeffnet {
            Section("Beim Antippen") {
                LabeledContent("Öffnet") {
                    Text(Oeffnen.ziel(kachel).map(Oeffnen.name) ?? "nichts").lineLimit(1)
                }
                Button("Andere App oder Datei …") { Dialog.nachher { zielWaehlen() } }
                Uebernahmefeld(titel: "Webadresse", hinweis: "https://…", wert: kachel.oeffnet?.contains("://") == true ? kachel.oeffnet ?? "" : "") { text in
                    let t = text.trimmingCharacters(in: .whitespaces)
                    if !t.isEmpty { kachel.oeffnet = t.contains("://") ? t : "https://" + t }
                }
                if kachel.oeffnet != "" { Button("Nichts öffnen") { kachel.oeffnet = "" } }
                if kachel.oeffnet != nil { Button("Wieder Standard (\(Oeffnen.name(standard)))") { kachel.oeffnet = nil } }
            }
        }
    }

    private func zielWaehlen() {
        let wahl = NSOpenPanel()
        wahl.directoryURL = URL(fileURLWithPath: "/Applications")
        wahl.canChooseDirectories = true
        Dialog.vorn(wahl)
        if wahl.runModal() == .OK, let url = wahl.url { kachel.oeffnet = url.path }
    }

    @ViewBuilder private var felder: some View {
        switch kachel.typ {
        case .akku:
            Section("Aussehen") { titel }
        case .tasten:
            tastenfeld
        case .einzeltaste:
            Section("Taste") {
                LabeledContent("Belegung", value: kachel.taste.map { $0.titel ?? Tastenart($0.art)?.name ?? "belegt" } ?? "noch leer")
                Button("Taste belegen und einstellen …") {
                    if let id = editor.gewaehlt { editor.auswaehlen(id, platz: tastatur.einzelPlatz(id)) }
                }
            }
        default:
            if let p = Plugins.fuer(kachel.typ) {
                p.kachelEinstellungen(kachel.typ.rawValue, $kachel.daten)
                let art = Verzeichnis.kachel(kachel.typ)
                let mitTitel = art?.extras["ohneTitel"] == nil
                if mitTitel || art?.farbe != nil {
                    Section("Aussehen") {
                        if mitTitel { titel }
                        if let farbe = art?.farbe { Farbwahl(farbe: $kachel.farbe, ohne: farbe) }
                    }
                }
            }
        }
    }

    private func text(_ pfad: WritableKeyPath<Kachel, String?> & Sendable) -> Binding<String> {
        Binding { kachel[keyPath: pfad] ?? "" } set: { kachel[keyPath: pfad] = $0.isEmpty ? nil : $0 }
    }

    private func warnung(_ hinweis: String) -> some View {
        Section("Warnung") {
            let tage = Binding { kachel.warnTage ?? KachelDaten.warnTageVorgabe } set: { kachel.warnTage = $0 }
            Stepper(tage.wrappedValue == 0 ? "Nicht blinken" : "Rot blinken nach \(tage.wrappedValue) Tagen",
                    value: tage, in: 0...90)
            Text(hinweis).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func schalter(_ wert: String) -> Binding<Bool> {
        Binding { kachel.darstellung == wert } set: { kachel.darstellung = $0 ? wert : nil }
    }

    private var titel: some View {
        TextField("Titel", text: text(\.titel), prompt: Text(Verzeichnis.kachel(kachel.typ)?.titelHinweis ?? "ohne"))
    }

    @ViewBuilder private var tastenfeld: some View {
        let spalten = Binding { kachel.tastenSpalten ?? 5 } set: { kachel.tastenSpalten = $0 }
        let zeilen = Binding { kachel.tastenZeilen ?? 5 } set: { kachel.tastenZeilen = $0 }
        let ab = Binding { (kachel.tastenAb ?? 0) + 1 } set: { kachel.tastenAb = $0 - 1 }
        Section("Inhalt") {
            Stepper("Beginnt bei Tastenzeile \(ab.wrappedValue)", value: ab, in: 1...20)
            Text("Die Belegung bleibt je Platz erhalten; ein kleineres Feld blendet nur aus.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section("Aussehen") {
            Stepper("Spalten: \(spalten.wrappedValue)", value: spalten, in: 1...10)
            Stepper("Zeilen: \(zeilen.wrappedValue)", value: zeilen, in: 1...10)
            // Kantenlänge auf dem 10″-Display: ein Rasterfeld ist etwa 6,4 × 4,6 mm groß.
            let kante = min(Double(maasse.w) * 0.64 / Double(spalten.wrappedValue), Double(maasse.h) * 0.46 / Double(zeilen.wrappedValue))
            if kante < 1.5 {
                Text("Auf dem 10″-Display wären die Tasten nur etwa \(kante.formatted(.number.precision(.fractionLength(1)))) cm groß.")
                    .foregroundStyle(.orange)
            }
        }
    }
}
