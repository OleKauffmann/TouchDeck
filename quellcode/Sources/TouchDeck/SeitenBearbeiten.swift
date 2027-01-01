import AppKit
import SwiftUI

extension LayoutEditor {
    var seitenzahl: Int { store.config.grundLayout.seitenzahl }
    var seite: Int { min(store.config.aktiveSeite, seitenzahl - 1) }

    func seiteLeer() { anhaengen([Seite()]) }

    func seiteKopieren() { anhaengen([store.config.grundLayout.alleSeiten[seite].kopie()]) }

    /// Das Ausgangslayout zum Mischen, passend zum Format; die Tasten der aktuellen Seite kommen mit.
    func seite(aus plugin: PluginVorlage) {
        let jetzt = store.config.grundLayout.alleSeiten[seite]
        var vorlage = Layout(plugin)
        // Feldgröße und erste Zeile wie auf der aktuellen Seite.
        if let feld = jetzt.bausteine.first(where: { $0.kachel.typ == .tasten })?.kachel {
            for i in vorlage.bausteine.indices where vorlage.bausteine[i].kachel.typ == .tasten { vorlage.bausteine[i].kachel = feld }
        }
        anhaengen([Seite(bausteine: vorlage.bausteine, tasten: jetzt.tasten).kopie()])
    }

    /// Seiten aus einem Layout oder einer Vorlage; bei mehreren wird gefragt, welche.
    func seiteAus(_ quelle: Layout) {
        waehlenUndAnhaengen(quelle.mitFormat(layout.format).ganzeSeiten.enumerated().map { ("Seite \($0 + 1): \($1.beschreibung)", $1) },
                            aus: quelle.name, vorbelegt: true)
    }

    /// Seiten aus einer Sicherungsdatei.
    func seiteAusDatei() {
        let wahl = NSOpenPanel()
        wahl.message = "Sicherung von TouchDeck wählen"
        wahl.allowedContentTypes = [.json]
        Dialog.vorn(wahl)
        guard wahl.runModal() == .OK, let url = wahl.url else { return }
        struct Inhalt: Decodable {
            var layouts: [Layout]
            var vorlagen: [Layout]?
        }
        guard let daten = try? Data(contentsOf: url), let ausgepackt = try? store.auspacken(daten),
              let inhalt = try? JSONDecoder().decode(Inhalt.self, from: ausgepackt)
        else { return Dialog.melden("Das ist keine Sicherung von TouchDeck.") }
        let seiten = (inhalt.layouts + (inhalt.vorlagen ?? [])).flatMap { l in
            l.mitGanzenSeiten().mitFormat(layout.format).ganzeSeiten.enumerated().map { ("\(l.name), Seite \($0 + 1): \($1.beschreibung)", $1) }
        }
        waehlenUndAnhaengen(seiten, aus: url.lastPathComponent, vorbelegt: seiten.count == 1)
    }

    private func waehlenUndAnhaengen(_ seiten: [(name: String, seite: Seite)], aus quelle: String, vorbelegt: Bool) {
        var gewaehlt = Array(seiten.indices)
        if seiten.count > 1 {
            guard let wahl = Dialog.haken("Welche Seiten übernehmen?", "Aus „\(quelle)“", seiten.map(\.name),
                                          knopf: "Übernehmen", vorbelegt: vorbelegt) else { return }
            gewaehlt = wahl
        }
        anhaengen(gewaehlt.map { seiten[$0].seite.kopie() })
    }

    /// Neue Seiten kommen ans Ende; die erste davon wird gezeigt.
    func anhaengen(_ neu: [Seite]) {
        guard !neu.isEmpty else { return }
        let erste = seitenzahl
        // Was auf allen Seiten steht, hat Vorrang vor dem Mitgebrachten.
        let fest = store.config.grundLayout.gemeinsam ?? []
        var verdeckt = 0
        let neu = neu.map { s in
            var s = s
            let vorher = s.bausteine.count
            s.bausteine.removeAll { b in fest.contains { $0.ueberlappt(b) } }
            verdeckt += vorher - s.bausteine.count
            return s
        }
        if verdeckt > 0 { Dialog.melden("\(verdeckt) Kacheln fehlen auf den neuen Seiten: Dort steht schon, was für alle Seiten gilt.") }
        store.aendern { c in
            c.grundAendern { $0.seitenSetzen($0.alleSeiten + neu) }
            c.aktiveSeite = erste
        }
    }

    func seiteLoeschen() {
        let i = seite
        guard seitenzahl > 1, Dialog.bestaetigen("Seite \(i + 1) mit allen Kacheln und Tasten darauf löschen?") else { return }
        auswaehlen(nil)
        store.aendern { c in
            c.aktiveSeite = max(i - 1, 0)
            c.grundAendern { l in
                l.seitenOrdnen { $0.remove(at: i) }
            }
        }
    }

    /// Tauscht die aktuelle Seite mit der davor bzw. dahinter.
    func seiteSchieben(_ um: Int) {
        let von = seite, nach = seite + um
        guard (0..<seitenzahl).contains(nach) else { return }
        store.aendern { c in
            c.grundAendern { l in
                l.seitenOrdnen { $0.swapAt(von, nach) }
            }
            c.aktiveSeite = nach
        }
    }
}

/// Abschnitt „Seiten“ in den Einstellungen des Layouts.
struct SeitenAbschnitt: View {
    @Environment(LayoutEditor.self) private var editor
    @Environment(Tastatur.self) private var tastatur

    var body: some View {
        Section("Seiten") {
            LabeledContent("Seite \(editor.seite + 1) von \(editor.seitenzahl)") {
                HStack {
                    Button("Vorige Seite", systemImage: "chevron.left") { tastatur.blaettern(-1) }
                    Button("Nächste Seite", systemImage: "chevron.right") { tastatur.blaettern(1) }
                }
                .labelStyle(.iconOnly)
                .disabled(editor.seitenzahl < 2)
            }
            SeiteAnlegen(editor: editor)
            SeiteImportieren(editor: editor)
            if editor.seitenzahl > 1 {
                HStack {
                    Button("Nach vorn") { editor.seiteSchieben(-1) }.disabled(editor.seite == 0)
                    Button("Nach hinten") { editor.seiteSchieben(1) }.disabled(editor.seite == editor.seitenzahl - 1)
                    Spacer()
                    Button("Seite löschen …", role: .destructive) { Dialog.nachher { editor.seiteLoeschen() } }
                }
            }
        }
    }
}

struct SeiteAnlegen: View {
    var editor: LayoutEditor

    var body: some View {
        Menu("Neue Seite") {
            Button("Leer") { editor.seiteLeer() }
            Button("Kopie dieser Seite") { editor.seiteKopieren() }
            ForEach(Plugins.vorlagen(hochkant: editor.layout.istHochkant, editor.store.config), id: \.name) { v in
                Button(v.name) { Dialog.nachher { editor.seite(aus: v) } }
            }
        }
    }
}

/// Seiten aus etwas Vorhandenem holen.
struct SeiteImportieren: View {
    var editor: LayoutEditor

    var body: some View {
        Menu("Seite importieren") {
            let andere = editor.layouts.filter { $0.id != editor.layout.id }
            if !andere.isEmpty {
                Section("Aus Layout") { ForEach(andere) { l in Button(l.name + " …") { Dialog.nachher { editor.seiteAus(l) } } } }
            }
            if !editor.vorlagen.isEmpty {
                Section("Aus Vorlage") { ForEach(editor.vorlagen) { v in Button(v.name + " …") { Dialog.nachher { editor.seiteAus(v) } } } }
            }
            Section { Button("Aus Sicherungsdatei …") { Dialog.nachher { editor.seiteAusDatei() } } }
        }
    }
}
