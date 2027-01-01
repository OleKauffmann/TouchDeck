import SwiftUI
import TouchDeckKit

/// Die Kanäle des Pults in der Zielauswahl.
@MainActor
enum SQKanaele {
    /// Kennung eines Kanals in der Auswahl.
    static func kanalID(_ art: SQArt, _ nummer: Int) -> String { "\(art.rawValue):\(nummer)" }

    static func kanal(_ id: String) -> (art: SQArt, nummer: Int)? {
        let teile = id.split(separator: ":")
        guard teile.count == 2, let art = SQArt(rawValue: String(teile[0])), let n = Int(teile[1]) else { return nil }
        return (art, n)
    }

    static func liste(_ sq: SQ, arten: [SQArt], titel: String) -> Zielliste {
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
}

/// Kanal, Stereo-Partner und Ziel; gleich für Tasten und Module.
struct KanalFelder: View {
    @Environment(SQ.self) private var sq
    @Binding var art: SQArt
    @Binding var nummer: Int
    @Binding var zweiter: Int?
    var aux: Binding<Int>?
    var arten = SQArt.allCases.filter(\.hatPegel)
    /// Was „kein Aux“ heißt.
    var hauptweg = "Hauptfader"
    /// Schalter „folgt der Taste Kanal wählen“; ohne ihn gilt immer der feste Kanal.
    var gewaehlt: Binding<Bool>?

    var body: some View {
        if let gewaehlt { Toggle("Gewählter Kanal (Sel)", isOn: gewaehlt) }
        let fest = gewaehlt?.wrappedValue != true
        if fest { ZielZeile(titel: "Kanal", wert: sq.name(art, nummer)) {
            guard let id = ZielWahl.waehlen(vorher: [SQKanaele.kanalID(art, nummer)], {
                SQKanaele.liste(sq, arten: arten, titel: "Kanal wählen")
            })?.first, let k = SQKanaele.kanal(id) else { return }
            if k.art != art { zweiter = nil; aux?.wrappedValue = 0 }
            art = k.art
            nummer = k.nummer
        } }
        if fest && art != .lr { SQZweiterKanal(sq: sq, art: art, erster: nummer, zweiter: $zweiter) }
        if let aux, art.hatSends {
            Picker("Regelt", selection: aux) {
                Text(hauptweg).tag(0)
                ForEach(1...16, id: \.self) { Text(sq.zielName($0)).tag($0) }
            }
        }
    }
}
