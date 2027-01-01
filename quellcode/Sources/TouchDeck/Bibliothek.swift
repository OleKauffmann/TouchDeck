import Foundation

/// Eine gespeicherte Taste oder ein Modul.
struct Bibliothekseintrag: Codable, Equatable, Identifiable, Sendable {
    var id = UUID().uuidString
    var name: String
    var taste: Taste?
    var kachel: Kachel?
    var w: Int?
    var h: Int?
    /// Beim Tastenfeld auf Wunsch die sichtbaren Tasten.
    var tasten: Tastenfeld?
}

extension Taste {
    /// Verhalten und Aussehen der Vorlage; Ziel und Titel bleiben. `nil`, wenn die Art nicht passt.
    func mitEinstellungen(von q: Taste) -> Taste? {
        guard art == q.art else { return nil }
        var t = self
        (t.bild, t.zeichen, t.befehl, t.grad, t.stufe) = (q.bild, q.zeichen, q.befehl, q.grad, q.stufe)
        t.zeichenfarbe = q.zeichenfarbe
        if var s = sq, let v = q.sq {
            (s.funktion, s.aux, s.db, s.tippen, s.doppelt, s.halten) = (v.funktion, v.aux, v.db, v.tippen, v.doppelt, v.halten)
            t.sq = s.passend
        }
        return t
    }
}

extension Kachel {
    func mitEinstellungen(von q: Kachel) -> Kachel? {
        guard typ == q.typ else { return nil }
        var k = self
        (k.farbe, k.darstellung, k.tastenSpalten, k.tastenZeilen) = (q.farbe, q.darstellung, q.tastenSpalten, q.tastenZeilen)
        if let v = q.sq {
            var s = sq ?? SQRegler()
            (s.meter, s.mute, s.gesperrt, s.eq, s.gain, s.pan) = (v.meter, v.mute, v.gesperrt, v.eq, v.gain, v.pan)
            (s.tippen, s.doppelt, s.halten, s.aux) = (v.tippen, v.doppelt, v.halten, v.aux)
            (s.mon, s.fx, s.namen, s.proZeile) = (v.mon, v.fx, v.namen, v.proZeile)
            k.sq = s
        }
        return k
    }
}

/// Eine Stelle, an der etwas aus der Bibliothek steckt.
struct Fundstelle: Equatable {
    var layout: String
    /// Baustein-ID oder, bei Tasten, Seite und Plätze durch die Ordner.
    var baustein: String?
    var seite = 0
    var weg: [Int] = []
    var name: String
}

extension Config {
    func fundstellen(_ vorlage: String) -> [Fundstelle] {
        var alle: [Fundstelle] = []
        for l in layouts {
            for b in l.gemeinsam ?? [] where b.kachel.vorlage == vorlage {
                alle.append(Fundstelle(layout: l.id, baustein: b.id, name: "\(l.name), alle Seiten: Kachel \(b.kachel.titel ?? b.kachel.typ.rawValue)"))
            }
            for (seite, s) in l.alleSeiten.enumerated() {
                let ort = l.seitenzahl > 1 ? "\(l.name), Seite \(seite + 1)" : l.name
                for b in s.bausteine where b.kachel.vorlage == vorlage {
                    alle.append(Fundstelle(layout: l.id, baustein: b.id, name: "\(ort): Kachel \(b.kachel.titel ?? b.kachel.typ.rawValue)"))
                }
                func suchen(_ feld: Tastenfeld, _ weg: [Int]) {
                    for (schluessel, t) in feld.sorted(by: { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }) {
                        guard let platz = Int(schluessel) else { continue }
                        if t.vorlage == vorlage {
                            alle.append(Fundstelle(layout: l.id, seite: seite, weg: weg + [platz],
                                                   name: "\(ort): \(t.titel ?? "Taste \(platz + 1)")"))
                        }
                        if let innen = t.tasten { suchen(innen, weg + [platz]) }
                    }
                }
                suchen(s.tasten, [])
            }
        }
        return alle
    }

    /// Überträgt Verhalten und Aussehen an diese Stellen; Ziele bleiben.
    mutating func uebertragen(_ eintrag: Bibliothekseintrag, auf stellen: [Fundstelle]) {
        for f in stellen {
            guard let i = layouts.firstIndex(where: { $0.id == f.layout }) else { continue }
            var seiten = layouts[i].alleSeiten
            if let id = f.baustein, let vorlage = eintrag.kachel {
                if let j = layouts[i].gemeinsam?.firstIndex(where: { $0.id == id }),
                   let neu = layouts[i].gemeinsam?[j].kachel.mitEinstellungen(von: vorlage) { layouts[i].gemeinsam?[j].kachel = neu }
                for n in seiten.indices {
                    if let j = seiten[n].bausteine.firstIndex(where: { $0.id == id }),
                       let neu = seiten[n].bausteine[j].kachel.mitEinstellungen(von: vorlage) { seiten[n].bausteine[j].kachel = neu }
                }
            } else if let platz = f.weg.last, seiten.indices.contains(f.seite), let vorlage = eintrag.taste {
                var felder = [seiten[f.seite].tasten]
                Tastenplan.aendern(&felder, seite: 0, ordner: Array(f.weg.dropLast())) {
                    if let neu = $0[String(platz)]?.mitEinstellungen(von: vorlage) { $0[String(platz)] = neu }
                }
                seiten[f.seite].tasten = felder[0]
            }
            layouts[i].seitenSetzen(seiten)
        }
    }
}
