import SwiftUI
import TouchDeckKit

// Was die Oberfläche des Mischpults von der App braucht, über `Wirt` und `KachelDaten`.

/// Einstellungen als Text, so wie sie in `KachelDaten.werte["sq"]` bzw. `TasteDaten.werte["sq"]` liegen.
enum SQText {
    static func aus<W: Encodable>(_ wert: W) -> String {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = .sortedKeys
        return (try? kodierer.encode(wert)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    static func lesen<W: Decodable>(_ text: String?) -> W? {
        text.flatMap { try? JSONDecoder().decode(W.self, from: Data($0.utf8)) }
    }
}

/// Eine Kachel des Mischpults.
struct PultKachel: Equatable {
    struct Typ: RawRepresentable, Hashable, Sendable {
        var rawValue: String
        static let sqFader = Typ(rawValue: "sqFader"), sqBridge = Typ(rawValue: "sqBridge"), sqAnsicht = Typ(rawValue: "sqAnsicht")
        static let sqBank = Typ(rawValue: "sqBank"), sqKachel = Typ(rawValue: "sqKachel"), sqFXWahl = Typ(rawValue: "sqFXWahl")
        static let sqFX = Typ(rawValue: "sqFX"), sqSoftKeys = Typ(rawValue: "sqSoftKeys"), sqPlayer = Typ(rawValue: "sqPlayer")
        static let sqMehrspur = Typ(rawValue: "sqMehrspur"), sqSzenen = Typ(rawValue: "sqSzenen")
    }

    var typ: Typ
    /// Alles, was die App sonst noch mitgibt; bleibt beim Zurückschreiben erhalten.
    private var rest: KachelDaten
    var titel: String? {
        get { rest.titel }
        set { rest.titel = newValue }
    }
    var farbe: String? {
        get { rest.farbe }
        set { rest.farbe = newValue }
    }
    var sq: SQRegler? {
        didSet { rest.werte["sq"] = sq.map(SQText.aus) }
    }
    var daten: KachelDaten { rest }

    init(typ: Typ, titel: String? = nil, farbe: String? = nil, sq: SQRegler? = nil) {
        self.typ = typ
        self.sq = sq
        rest = KachelDaten(titel: titel, farbe: farbe, werte: sq.map { ["sq": SQText.aus($0)] } ?? [:])
    }

    init(_ typ: String, _ daten: KachelDaten) {
        self.typ = Typ(rawValue: typ)
        rest = daten
        sq = SQText.lesen(daten.werte["sq"])
    }
}

/// Eine Kachel an ihrem Platz.
struct PultBaustein {
    var id: String
    var kachel: PultKachel
}

/// Das Bearbeiten des Layouts, soweit das Mischpult es braucht.
@MainActor
struct PultEditor {
    var aktiv: Bool { Wirt.bearbeitet() }
    var layoutKennung: String { Wirt.layoutKennung() }

    func beginnen(_ baustein: String) { Wirt.bearbeiten(baustein) }

    /// Layer-Wechsel direkt in der Meterbridge.
    func layerSetzen(_ id: String, abschnitt: Int, ebene: Int) {
        bankAendern(id) { regler in
            guard regler.bereiche.indices.contains(abschnitt) else { return }
            regler.bereiche[abschnitt].ebene = ebene
        }
    }

    /// Alle Abschnitte einer Meterbridge ändern.
    func bruecke(_ id: String, _ block: (inout [SQBereich]) -> Void) {
        bankAendern(id) { block(&$0.bereiche) }
    }

    /// Stellt einen Abschnitt auf eigene Auswahl um; ohne frühere Wahl mit dem, was er gerade zeigt.
    func einzeln(_ id: String, abschnitt: Int, sq: SQ) {
        bruecke(id) { bereiche in
            guard bereiche.indices.contains(abschnitt) else { return }
            if bereiche[abschnitt].wahl == nil {
                bereiche[abschnitt].wahl = bereiche[abschnitt].kanaele(sq).filter(\.hatSignal).map { SQPlatz($0) }
            }
            bereiche[abschnitt].ebene = nil
        }
    }
}
