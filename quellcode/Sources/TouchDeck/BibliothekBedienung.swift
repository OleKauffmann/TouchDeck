import AppKit
import SwiftUI

/// Speichern, Einfügen, Kopieren und Übertragen.
extension LayoutEditor {
    var bibliothek: [Bibliothekseintrag] { store.config.bibliothek }

    func eintrag(_ id: String?) -> Bibliothekseintrag? { bibliothek.first { $0.id == id } }

    /// Fragt nach dem Namen; gibt die Kennung zurück, `nil` bei Abbruch.
    private func ablegenInBibliothek(_ neu: Bibliothekseintrag) -> String? {
        guard let name = Dialog.text("In Bibliothek", "Name", neu.name), !name.isEmpty else { return nil }
        var e = neu
        e.name = name
        if let da = bibliothek.first(where: { $0.name == name && ($0.taste == nil) == (e.taste == nil) }),
           Dialog.fragen("„\(name)“ gibt es schon.", knopf: "Ersetzen", sonst: "Als neu speichern") {
            e.id = da.id
        }
        store.aendern { c in
            if let i = c.bibliothek.firstIndex(where: { $0.id == e.id }) { c.bibliothek[i] = e } else { c.bibliothek.append(e) }
        }
        return e.id
    }

    // MARK: Tasten

    func tasteSpeichern(_ platz: Int) {
        guard let tastatur, var t = tastatur.feld[String(platz)] else { return }
        t.vorlage = nil
        guard let id = ablegenInBibliothek(Bibliothekseintrag(name: t.titel ?? Tastenart(t.art)?.name ?? "Taste", taste: t)) else { return }
        t.vorlage = id
        tastatur.setzen(platz, t)
    }

    func tasteKopieren(_ platz: Int) {
        ablage = tastatur?.feld[String(platz)].map { Bibliothekseintrag(name: $0.titel ?? "", taste: $0) }
    }

    /// Ersetzt die Taste auf dem Platz, belegte nur nach Rückfrage.
    func tasteEinfuegen(_ taste: Taste, auf platz: Int) {
        guard let tastatur else { return }
        let alt = tastatur.feld[String(platz)]
        if alt?.art == .zurueck && !tastatur.ordner.isEmpty { return }
        if alt != nil && !Dialog.fragen("Die Taste „\(alt?.titel ?? "")“ ersetzen?", knopf: "Ersetzen") { return }
        tastatur.setzen(platz, taste)
    }

    // MARK: Module

    func modulEintrag(_ b: Baustein, mitTasten: Bool = false) -> Bibliothekseintrag {
        var k = b.kachel
        k.vorlage = nil
        var tasten: Tastenfeld?
        if mitTasten, let tastatur {
            let sichtbar = Self.plaetze(k)
            tasten = tastatur.feld.filter { sichtbar.contains(Int($0.key) ?? -1) && $0.value.art != .zurueck }
        }
        return Bibliothekseintrag(name: k.titel ?? Self.name(k), kachel: k, w: b.w, h: b.h, tasten: tasten)
    }

    private static func plaetze(_ k: Kachel) -> Set<Int> {
        var p: Set<Int> = []
        for zeile in 0..<(k.tastenZeilen ?? 5) {
            for spalte in 0..<(k.tastenSpalten ?? 5) { p.insert(Tastenplan.platz(zeile + (k.tastenAb ?? 0), spalte)) }
        }
        return p
    }

    func modulSpeichern(_ b: Baustein) {
        let mit = b.kachel.typ == .tasten && Dialog.fragen("Auch die sichtbaren Tasten speichern?", knopf: "Mit Tasten", sonst: "Nur das Feld")
        guard let id = ablegenInBibliothek(modulEintrag(b, mitTasten: mit)) else { return }
        var neu = b
        neu.kachel.vorlage = id
        setzen(neu)
    }

    func einfuegen(_ e: Bibliothekseintrag, platz: Int? = nil) {
        if var t = e.taste {
            guard let platz else { return Dialog.melden("Erst eine Taste antippen, dann die Vorlage einfügen.") }
            if bibliothek.contains(where: { $0.id == e.id }) { t.vorlage = e.id }
            return tasteEinfuegen(t, auf: platz)
        }
        guard var k = e.kachel else { return }
        if bibliothek.contains(where: { $0.id == e.id }) { k.vorlage = e.id }
        guard neuerBaustein(k, w: e.w ?? 4, h: e.h ?? 5), let tasten = e.tasten, !tasten.isEmpty, let tastatur else { return }
        let belegt = tasten.keys.filter { tastatur.feld[$0] != nil }
        let ersetzen = !belegt.isEmpty && Dialog.fragen("\(belegt.count) Plätze sind schon belegt.", knopf: "Ersetzen", sonst: "Behalten")
        for (schluessel, t) in tasten {
            guard let p = Int(schluessel), ersetzen || tastatur.feld[schluessel] == nil else { continue }
            if tastatur.feld[schluessel]?.art == .zurueck { continue }
            tastatur.setzen(p, t)
        }
    }

    // MARK: Übertragen

    /// Alle Stellen mit dieser Herkunft zum Anhaken; geändert wird erst danach.
    func aufAlleUebertragen(_ id: String) {
        guard let e = eintrag(id) else { return }
        let stellen = store.config.fundstellen(id)
        guard !stellen.isEmpty else { return Dialog.melden("„\(e.name)“ wird nirgends verwendet.") }
        guard let wahl = Dialog.haken("Verhalten und Aussehen von „\(e.name)“ übertragen", "Ziele und Titel bleiben.",
                                      stellen.map(\.name)), !wahl.isEmpty else { return }
        store.aendern { $0.uebertragen(e, auf: wahl.map { stellen[$0] }) }
    }

    /// Der Stand dieser Stelle wird zur Vorlage.
    func vorlageAktualisieren(_ id: String, taste: Taste? = nil, baustein: Baustein? = nil) {
        guard var e = eintrag(id), Dialog.fragen("Vorlage „\(e.name)“ mit diesem Stand überschreiben?", knopf: "Aktualisieren") else { return }
        if var t = taste { t.vorlage = nil; e.taste = t }
        if let b = baustein {
            var k = b.kachel
            k.vorlage = nil
            (e.kachel, e.w, e.h) = (k, b.w, b.h)
        }
        store.aendern { c in
            if let i = c.bibliothek.firstIndex(where: { $0.id == id }) { c.bibliothek[i] = e }
        }
    }

    // MARK: Fenster

    /// Zeigt die Bibliothek; das Gewählte landet auf `platz` bzw. im Layout.
    func bibliothekZeigen(platz: Int? = nil) {
        Dialog.nachher { self.bibliothekOeffnen(platz: platz) }
    }

    private func bibliothekOeffnen(platz: Int?) {
        var gewaehlt: Bibliothekseintrag?
        var layout: Layout?
        Vollfenster.zeigen("Bibliothek") { schliessen in
            BibliothekAnsicht(store: store, editor: self, reiter: platz == nil ? .module : .tasten) { e, v in
                (gewaehlt, layout) = (e, v)
                schliessen()
            }
        }
        if let gewaehlt { einfuegen(gewaehlt, platz: platz) }
        if let layout { neu(aus: layout) }
    }
}

struct BibliothekAnsicht: View {
    enum Reiter: String, CaseIterable { case tasten = "Tasten", module = "Kacheln", layouts = "Layouts" }

    var store: ConfigStore
    var editor: LayoutEditor
    @State var reiter: Reiter
    var fertig: (Bibliothekseintrag?, Layout?) -> Void
    @State private var suche = ""
    @State private var gewaehlt: String?

    var body: some View {
        let namen: [(id: String, name: String, art: String, symbol: String)] = switch reiter {
        case .tasten: store.config.bibliothek.compactMap { e in
            e.taste.map { (e.id, e.name, Tastenart($0.art)?.name ?? "", Tastenart($0.art)?.symbol ?? "square") } }
        case .module: store.config.bibliothek.compactMap { e in
            e.kachel.map { (e.id, e.name, LayoutEditor.name($0), "square.grid.2x2") } }
        case .layouts: store.config.vorlagen.map { ($0.id, $0.name, "\($0.kacheln.count) Kacheln", "rectangle.3.group") }
        }
        let treffer = namen.filter { suche.isEmpty || "\($0.name) \($0.art)".localizedCaseInsensitiveContains(suche) }
        let eintrag = namen.first { $0.id == gewaehlt }
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button("Schließen", systemImage: "chevron.left") { fertig(nil, nil) }.keyboardShortcut(.cancelAction)
                Picker("", selection: $reiter) {
                    ForEach(Reiter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).fixedSize()
                TextField("Suchen", text: $suche).textFieldStyle(.roundedBorder).frame(maxWidth: 300)
                Spacer()
            }
            .padding(12)
            Divider()
            ScrollView {
                if treffer.isEmpty {
                    Text(namen.isEmpty ? "Noch nichts gespeichert. „In Bibliothek“ steht unten im Panel." : "Nichts gefunden.")
                        .foregroundStyle(.secondary).padding(30)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 8)], spacing: 8) {
                    ForEach(treffer, id: \.id) { e in
                        Button { if gewaehlt == e.id { uebernehmen() } else { gewaehlt = e.id } } label: {
                            HStack(spacing: 10) {
                                Image(systemName: e.symbol).font(.title2).frame(width: 30).foregroundStyle(Theme.cyan)
                                VStack(alignment: .leading) {
                                    Text(e.name).lineLimit(1)
                                    Text(e.art).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).frame(minHeight: 56)
                            .background(RoundedRectangle(cornerRadius: 10).fill(gewaehlt == e.id ? Color.accentColor.opacity(0.4) : .white.opacity(0.07)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
            }
            Divider()
            HStack {
                if let eintrag {
                    Text(reiter == .layouts ? eintrag.name : "\(eintrag.name) · \(store.config.fundstellen(eintrag.id).count)-mal verwendet")
                }
                Spacer()
                Group {
                    Button(reiter == .layouts ? "Neues Layout daraus" : "Einfügen", action: uebernehmen).buttonStyle(.borderedProminent)
                    Button("Umbenennen", action: umbenennen)
                    if reiter != .layouts {
                        Button("Duplizieren", action: duplizieren)
                        Button("Auf alle übertragen …") { if let gewaehlt { editor.aufAlleUebertragen(gewaehlt) } }
                    } else {
                        Button("Durch aktuelles ersetzen") { if let v = vorlage { editor.vorlageUeberschreiben(v) } }
                    }
                    Button("Löschen", role: .destructive, action: loeschen)
                }
                .disabled(eintrag == nil)
            }
            .padding(12)
        }
        .controlSize(.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x1C202B))
        .environment(\.colorScheme, .dark)
        .onChange(of: reiter) { gewaehlt = nil }
    }

    private var vorlage: Layout? { store.config.vorlagen.first { $0.id == gewaehlt } }

    private func uebernehmen() {
        if reiter == .layouts { fertig(nil, vorlage) } else { fertig(store.config.bibliothek.first { $0.id == gewaehlt }, nil) }
    }

    private func umbenennen() {
        if let v = vorlage { return editor.vorlageUmbenennen(v) }
        guard let e = store.config.bibliothek.first(where: { $0.id == gewaehlt }),
              let name = Dialog.text("Umbenennen", "Name", e.name), !name.isEmpty else { return }
        store.aendern { c in if let i = c.bibliothek.firstIndex(where: { $0.id == e.id }) { c.bibliothek[i].name = name } }
    }

    private func duplizieren() {
        guard var e = store.config.bibliothek.first(where: { $0.id == gewaehlt }) else { return }
        e.id = UUID().uuidString
        e.name += " Kopie"
        store.aendern { $0.bibliothek.append(e) }
    }

    private func loeschen() {
        if let v = vorlage { return editor.vorlageEntfernen(v) }
        guard let e = store.config.bibliothek.first(where: { $0.id == gewaehlt }),
              Dialog.bestaetigen("„\(e.name)“ aus der Bibliothek löschen? Eingefügte Tasten und Kacheln bleiben.") else { return }
        store.aendern { $0.bibliothek.removeAll { $0.id == e.id } }
        gewaehlt = nil
    }
}
