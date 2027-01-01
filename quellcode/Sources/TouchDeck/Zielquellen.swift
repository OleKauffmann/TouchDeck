import Foundation

/// Wofür ein Home-Assistant-Ziel gebraucht wird; danach richtet sich, was erscheint.
enum HAVerwendung {
    case taste, gruppe, thermostat, schalten, alles
}

@MainActor
enum Zielquellen {
    /// Reihenfolge, Symbol und Überschrift je Entitätsbereich.
    private nonisolated static let arten: [(bereich: String, gruppe: String, symbol: String)] = [
        ("light", "Licht", "lightbulb.fill"), ("switch", "Steckdosen und Schalter", "powerplug.fill"),
        ("input_boolean", "Steckdosen und Schalter", "switch.2"), ("fan", "Ventilatoren", "fan.fill"),
        ("climate", "Thermostate", "thermometer.medium"), ("scene", "Szenen", "sparkles"), ("script", "Skripte", "play.rectangle.fill"),
        ("button", "Knöpfe", "hand.tap.fill"), ("input_button", "Knöpfe", "hand.tap.fill"),
        ("sensor", "Messwerte", "gauge.with.dots.needle.50percent"), ("binary_sensor", "Melder", "sensor.fill"),
        ("lock", "Schlösser, Tore, Rollläden (nur Anzeige)", "lock.fill"),
        ("cover", "Schlösser, Tore, Rollläden (nur Anzeige)", "blinds.horizontal.closed"),
    ]

    nonisolated static func passt(_ id: String, _ verwendung: HAVerwendung) -> Bool {
        let bereich = String(id.prefix { $0 != "." })
        return switch verwendung {
        case .taste, .alles: true
        case .gruppe, .schalten: HomeAssistant.schaltbar.contains(bereich)
        case .thermostat: bereich == "climate"
        }
    }

    /// Steht der Raum vorn im Gerätenamen, ist er als Titel überflüssig.
    nonisolated static func kurzName(_ name: String, raum: String?) -> String {
        guard let raum, name.count > raum.count + 1, name.lowercased().hasPrefix(raum.lowercased() + " ") else { return name }
        return String(name.dropFirst(raum.count + 1))
    }

    nonisolated static func ha(zustaende: [String: HAZustand], verzeichnis v: HAVerzeichnis, verwendung: HAVerwendung,
                               titel: String, imLayout: Set<String>) -> Zielliste {
        let ziele = zustaende.filter { passt($0.key, verwendung) }.map { id, z -> Ziel in
            let bereich = String(id.prefix { $0 != "." })
            let art = arten.first { $0.bereich == bereich }
            let raum = v.raum(id)
            let eintrag = v.eintraege[id]
            let geraet = eintrag?.geraet.flatMap { v.geraete[$0]?.name } ?? ""
            let etage = raum.flatMap { v.raeume[$0]?.etage }.flatMap { v.etagen[$0]?.name } ?? ""
            let gesperrt = art?.gruppe.hasSuffix("(nur Anzeige)") == true
            let raumName: String? = raum.flatMap { v.raeume[$0]?.name }
            return Ziel(id: id, name: kurzName(z.name ?? id, raum: raumName), unter: raumName ?? "",
                        gruppe: art?.gruppe ?? "Sonstiges", ort: raum ?? "ohne", symbol: art?.symbol ?? "questionmark.circle",
                        stand: [z.wert, z.einheit].compactMap { $0 }.joined(separator: " "),
                        suchtext: "\(z.name ?? "") \(geraet) \(etage)", hinweis: gesperrt ? "Wird nur angezeigt, nie geschaltet." : nil,
                        verborgen: eintrag?.versteckt == true || eintrag?.nebensache == true)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        // Räume nach Etage von unten nach oben, „Ohne Raum“ zuletzt.
        let belegt = Set(ziele.map(\.ort))
        var raeume: [(stufe: Int, ort: Zielort)] = []
        for (id, r) in v.raeume where belegt.contains(id) {
            let etage: HAVerzeichnis.Etage? = r.etage.flatMap { v.etagen[$0] }
            let abschnitt: String = etage?.name ?? (v.etagen.isEmpty ? "Räume" : "Ohne Etage")
            raeume.append((etage?.stufe ?? Int.max, Zielort(id: id, name: r.name, abschnitt: abschnitt)))
        }
        raeume.sort { a, b in
            if a.stufe != b.stufe { return a.stufe < b.stufe }
            if a.ort.abschnitt != b.ort.abschnitt { return a.ort.abschnitt < b.ort.abschnitt }
            return a.ort.name.localizedStandardCompare(b.ort.name) == .orderedAscending
        }
        var orte = raeume.map(\.ort)
        if belegt.contains("ohne") && !orte.isEmpty { orte.append(Zielort(id: "ohne", name: "Ohne Raum", abschnitt: "Sonstige")) }

        var gruppen: [String] = []
        for a in arten where !gruppen.contains(a.gruppe) { gruppen.append(a.gruppe) }
        // Das Home-Assistant-Modul zeigt meist Werte: diese zuerst.
        if verwendung == .alles { gruppen = ["Messwerte", "Melder"] + gruppen.filter { $0 != "Messwerte" && $0 != "Melder" } }
        return Zielliste(art: "ha", titel: titel, ziele: ziele, orte: orte, gruppen: gruppen, imLayout: imLayout)
    }

    static func ha(_ ha: HomeAssistant, _ verwendung: HAVerwendung, titel: String, imLayout: Set<String> = []) -> Zielliste {
        var l = Self.ha(zustaende: ha.zustaende, verzeichnis: ha.verzeichnis, verwendung: verwendung, titel: titel, imLayout: imLayout)
        if !ha.verbunden {
            l.leer = "Home Assistant ist nicht verbunden: \(ha.meldung)"
            l.verbinden = { ha.neuVerbinden() }
        }
        return l
    }
}

extension Zielquellen {
    /// Kennung eines Kanals in der Auswahl.
    static func kanalID(_ art: SQArt, _ nummer: Int) -> String { "\(art.rawValue):\(nummer)" }

    static func kanal(_ id: String) -> (art: SQArt, nummer: Int)? {
        let teile = id.split(separator: ":")
        guard teile.count == 2, let art = SQArt(rawValue: String(teile[0])), let n = Int(teile[1]) else { return nil }
        return (art, n)
    }

    static func sqKanaele(_ sq: SQ, arten: [SQArt], titel: String) -> Zielliste {
        var ziele: [Ziel] = []
        for art in arten {
            for n in 1...art.anzahl {
                let name = sq.name(art, n)
                ziele.append(Ziel(id: kanalID(art, n), name: name, unter: art == .lr ? "LR" : "\(art.name) \(n)",
                                  gruppe: art.name, ort: art.rawValue, symbol: "slider.vertical.3", farbe: sq.farbe(art, n)))
            }
        }
        let orte = arten.map { Zielort(id: $0.rawValue, name: $0.name, abschnitt: "Kanäle") }
        return Zielliste(art: "sq", titel: titel, ziele: ziele, orte: orte, gruppen: arten.map(\.name))
    }

    static func messwerte(_ werte: [String: Messwerte.Groesse], titel: String) -> Zielliste {
        let bereiche = [("cpu", "Prozessor"), ("gpu", "Grafik"), ("ram", "Speicher"), ("mac", "Mac"),
                        ("ssd", "Mac"), ("wlan", "Netz"), ("netz", "Netz")]
        let ziele = Messwerte.namen.map { id, name in
            let kurz = String(id.prefix { $0 != "." })
            let gruppe = bereiche.first { $0.0 == kurz }?.1 ?? "Sonstiges"
            let g = werte[id]
            return Ziel(id: id, name: name, gruppe: gruppe, ort: gruppe, symbol: "gauge.with.dots.needle.50percent",
                        stand: g.map { "\($0.zahl) \($0.einheit)" } ?? "")
        }
        .sorted { $0.name < $1.name }
        let gruppen = ["Prozessor", "Grafik", "Speicher", "Netz", "Mac"]
        return Zielliste(art: "messwert", titel: titel, ziele: ziele,
                         orte: gruppen.map { Zielort(id: $0, name: $0) }, gruppen: gruppen)
    }

    /// Installierte Programme; Unterordner eine Ebene tief.
    static func installiert() -> [String] {
        let fm = FileManager.default
        var pfade: Set<String> = []
        func lesen(_ ordner: String, tiefer: Bool) {
            for name in (try? fm.contentsOfDirectory(atPath: ordner)) ?? [] where !name.hasPrefix(".") {
                let pfad = ordner + "/" + name
                if name.hasSuffix(".app") { pfade.insert(pfad) } else if tiefer { lesen(pfad, tiefer: false) }
            }
        }
        for ordner in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] { lesen(ordner, tiefer: true) }
        return Array(pfade)
    }

    static func programme(_ pfade: [String], laufend: Set<String>, andere: @escaping () -> String?) -> Zielliste {
        let ziele = pfade.map { pfad in
            let laeuft = laufend.contains(pfad)
            return Ziel(id: pfad, name: ((pfad as NSString).lastPathComponent as NSString).deletingPathExtension,
                        gruppe: "Programme", ort: laeuft ? "laufend" : "", stand: laeuft ? "läuft" : "", datei: pfad)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var l = Zielliste(art: "programm", titel: "Programm wählen", ziele: ziele,
                          orte: [Zielort(id: "laufend", name: "Laufende")], gruppen: ["Programme"])
        l.andere = andere
        return l
    }
}
