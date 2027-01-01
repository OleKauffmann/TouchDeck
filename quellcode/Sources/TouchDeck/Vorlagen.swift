import Foundation

extension Layout {
    /// Läuft auf jedem Mac: Auslastung, Wetter und Tasten für mitgelieferte Programme und die Medienwiedergabe.
    static func standardProfil() -> Layout {
        let links = Raster.nebenTasten
        let werte = [
            Kachel(typ: .sensor, titel: "CPU", haupt: "cpu.last", zweit: "cpu.temperatur", farbe: "cyan"),
            Kachel(typ: .sensor, titel: "RAM", haupt: "ram.belegt", zweit: "ram.druck", farbe: "orange"),
            Kachel(typ: .sensor, titel: "Netzwerk", haupt: "netz.empfang", zweit: "netz.senden", farbe: "gruen"),
            Kachel(typ: .laufwerke, titel: "Speicher", laufwerke: ["/"]),
        ]
        let breite = links / werte.count, hoehe = 6
        var bausteine = werte.enumerated().map { i, k in Baustein(x: i * breite, y: 0, w: breite, h: hoehe, kachel: k) }
        bausteine.append(Baustein(x: 0, y: hoehe, w: links, h: Raster.zeilen - hoehe, kachel: Kachel(typ: .wetter, darstellung: "allgemein")))
        var tasten = Raster.tastenfeld()
        (tasten.kachel.tastenSpalten, tasten.kachel.tastenZeilen) = (4, 3)
        bausteine.append(tasten)

        func programm(_ titel: String, _ pfad: String) -> Taste { Taste(art: .programm, titel: titel, ziel: pfad) }
        let reihen: [[Taste]] = [
            [programm("Safari", "/Applications/Safari.app"), programm("Mail", "/System/Applications/Mail.app"),
             programm("Kalender", "/System/Applications/Calendar.app"), programm("Notizen", "/System/Applications/Notes.app")],
            [.medien(.zurueck), .medien(.playpause), .medien(.vor), .medien(.stumm)],
            [programm("Finder", "/System/Library/CoreServices/Finder.app"), programm("Fotos", "/System/Applications/Photos.app"),
             programm("Rechner", "/System/Applications/Calculator.app"),
             programm("Einstellungen", "/System/Applications/System Settings.app")],
        ]
        var feld: Tastenfeld = [:]
        for (zeile, reihe) in reihen.enumerated() {
            for (spalte, taste) in reihe.enumerated() { feld[String(Tastenplan.platz(zeile, spalte))] = taste }
        }
        for i in bausteine.indices { bausteine[i].id = "standard-\(i + 1)" }
        return Layout(id: "standard", name: "Standard", bausteine: bausteine, tasten: [feld])
    }

    /// Die Bausteine einer Vorlage mit neuen Kennungen.
    mutating func uebernehmen(_ vorlage: Layout) {
        format = vorlage.format
        ohnePult = vorlage.ohnePult
        var seiten = vorlage.mitGanzenSeiten().alleSeiten.map { $0.kopie() }
        // Vorlagen ohne eigene Tasten lassen die vorhandenen stehen.
        if vorlage.tasten == nil { seiten[0].tasten = tasten?.first ?? [:] }
        seitenSetzen(seiten)
        gemeinsam = vorlage.gemeinsam?.map {
            var b = $0
            b.id = UUID().uuidString
            return b
        }
    }

    /// Kein Platz frei: den größten passenden Baustein verkleinern und den neuen daneben oder darunter setzen.
    func mitPlatz(fuer kachel: Kachel, w: Int, h: Int) -> (layout: Layout, verkleinert: Baustein, neu: Baustein)? {
        let klein = 4
        for b in bausteine.sorted(by: { $0.w * $0.h > $1.w * $1.h }) {
            var alt = b
            let neu: Baustein
            if b.w - w >= klein && b.h >= klein {
                alt.w = b.w - w
                neu = Baustein(x: b.x + alt.w, y: b.y, w: w, h: min(h, b.h), kachel: kachel)
            } else if b.h - h >= klein && b.w >= klein {
                alt.h = b.h - h
                neu = Baustein(x: b.x, y: b.y + alt.h, w: min(w, b.w), h: h, kachel: kachel)
            } else {
                continue
            }
            var l = self
            guard let i = l.bausteine.firstIndex(where: { $0.id == b.id }) else { continue }
            l.bausteine[i] = alt
            guard l.frei(neu) else { continue }
            l.bausteine.append(neu)
            return (l, b, neu)
        }
        return nil
    }
}
