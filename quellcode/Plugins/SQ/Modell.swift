import Foundation
import TouchDeckKit

/// Eine Taste des Bausteins „SQ-Mix & Layer“.
struct SQAnsichtTaste: Codable, Equatable, Hashable, Sendable {
    enum Art: String, Codable, Sendable { case mix, geraet, layer, softkey }
    var art: Art
    /// SoftKey: 0 = Tap Tempo, 1…16.
    /// Mix: 0 = LR, 1…12 Aux, 13…16 FX-Send. Gerät: Platz im FX-Rack 0…7. Layer: 0 = A … 5 = F.
    var nummer: Int
    var titel: String?

    var bezeichnung: String {
        switch art {
        case .mix: nummer == 0 ? "LR" : nummer > 12 ? "FX \(nummer - 12)" : "Aux \(nummer)"
        case .geraet: "FX-Gerät \(nummer + 1)"
        case .layer: "Layer " + SQLayer.namen[min(max(nummer, 0), 5)]
        case .softkey: nummer == 0 ? "Tap Tempo" : "SoftKey \(nummer)"
        }
    }

    /// Tasten derselben Gruppe stehen zusammen in einer Reihe.
    var gruppe: Int { art == .mix ? (nummer > 12 ? 1 : 0) : art == .layer ? 2 : art == .geraet ? 3 : 4 }

    /// Alle, die es gibt, in der Reihenfolge am Pult.
    static var alle: [SQAnsichtTaste] {
        (0...16).map { .init(art: .mix, nummer: $0) } + (0..<6).map { .init(art: .layer, nummer: $0) }
            + (0..<8).map { .init(art: .geraet, nummer: $0) }
    }
}

/// Einstellungen eines Faders.
struct SQRegler: Codable, Equatable {
    var art = SQArt.input
    var nummer = 1
    /// 0 = Hauptfader, 1…12 = Anteil auf diesem Aux.
    var aux = 0
    var meter = true
    var mute = true
    /// Gesperrte Fader zeigen nur an.
    var gesperrt = false
    var eq = true
    var gain = true
    var pan = true
    /// Meterbridge: was sie abbildet, der Reihe nach.
    var bereiche = [SQBereich(ebene: 4), SQBereich(ebene: 5)]
    /// SQ-Kachel: zweiter Kanal eines Stereo-Paars.
    var zweiter: Int?
    /// SQ-Kachel: Gesten; ohne Angabe gelten die Vorgaben.
    var tippen: SQGeste?
    var doppelt: SQGeste?
    var halten: SQGeste?
    /// Faderbank: einzeln zugewiesene Plätze; ohne sie gelten die Bereiche.
    var plaetze: [SQPlatz]?
    /// Ansichtstasten: so viele Monitor- und FX-Wege.
    var mon = 4
    var fx = 4
    /// Ansichtstasten: Namen vom Pult, Tasten je Reihe.
    var namen = true
    var proZeile = 6
    /// Ansichtstasten: Plätze im FX-Rack (0…7) als Direkttasten; ohne Angabe alle belegten.
    var geraete: [Int]?
    /// Mix- und Layer-Tasten: Taste für LR und Anzahl der Layer-Tasten.
    var lr = true
    var ebenen = 6
    /// Einzeln belegte Tasten; ohne sie gelten die Anzahlen.
    var ansichten: [SQAnsichtTaste]?
    /// Layer-Tasten schalten auch die Ebene am Pult; eine Ebenenwahl am Pult wird übernommen.
    var pultSchalten: Bool?
    var pultFolgen: Bool?
    /// Faderbank und Meterbridge zeigen den gewählten Layer.
    var folgtLayer: Bool?
    /// Kanalzug, Bank: zusätzliche Tasten Sel und (bei Mix-Mastern) Sends on Fader.
    var selTaste: Bool?
    var sendsTaste: Bool?
    /// Kanalzug und SQ-Kachel: folgt der Taste „Kanal wählen“.
    var gewaehlt: Bool?

    var kanal: SQKanal { SQKanal(art: art, nummer: min(max(nummer, 1), art.anzahl), aux: art.hatSends ? aux : 0) }
    /// Der zweite Kanal, wenn er zur Art passt.
    var paar: Int? { zweiter.flatMap { art != .lr && $0 != nummer && (1...art.anzahl).contains($0) ? $0 : nil } }
}

extension SQRegler {
    /// Die gezeigten Mix- und Layer-Tasten; `belegt` sind die FX-Plätze mit einem Effekt.
    func ansichtTasten(belegt: [Int]) -> [SQAnsichtTaste] {
        if let ansichten { return ansichten }
        let mixe = (lr ? [0] : []) + (0..<min(max(mon, 0), 12)).map { $0 + 1 } + (0..<min(max(fx, 0), 4)).map { $0 + 13 }
        return mixe.map { .init(art: .mix, nummer: $0) }
            + (0..<min(max(ebenen, 0), 6)).map { .init(art: .layer, nummer: $0) }
            + (geraete ?? belegt).filter { (0..<8).contains($0) }.map { .init(art: .geraet, nummer: $0) }
    }

    /// Fehlende Angaben (ältere Fassung) bekommen die Vorgaben.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        art = try c.decodeIfPresent(SQArt.self, forKey: .art) ?? .input
        nummer = try c.decodeIfPresent(Int.self, forKey: .nummer) ?? 1
        aux = try c.decodeIfPresent(Int.self, forKey: .aux) ?? 0
        meter = try c.decodeIfPresent(Bool.self, forKey: .meter) ?? true
        mute = try c.decodeIfPresent(Bool.self, forKey: .mute) ?? true
        gesperrt = try c.decodeIfPresent(Bool.self, forKey: .gesperrt) ?? false
        eq = try c.decodeIfPresent(Bool.self, forKey: .eq) ?? true
        gain = try c.decodeIfPresent(Bool.self, forKey: .gain) ?? true
        pan = try c.decodeIfPresent(Bool.self, forKey: .pan) ?? true
        bereiche = try c.decodeIfPresent([SQBereich].self, forKey: .bereiche) ?? SQRegler().bereiche
        plaetze = try c.decodeIfPresent([SQPlatz].self, forKey: .plaetze)
        zweiter = try c.decodeIfPresent(Int.self, forKey: .zweiter)
        tippen = try c.decodeIfPresent(SQGeste.self, forKey: .tippen)
        doppelt = try c.decodeIfPresent(SQGeste.self, forKey: .doppelt)
        halten = try c.decodeIfPresent(SQGeste.self, forKey: .halten)
        mon = try c.decodeIfPresent(Int.self, forKey: .mon) ?? 4
        fx = try c.decodeIfPresent(Int.self, forKey: .fx) ?? 4
        namen = try c.decodeIfPresent(Bool.self, forKey: .namen) ?? true
        proZeile = try c.decodeIfPresent(Int.self, forKey: .proZeile) ?? 6
        geraete = try c.decodeIfPresent([Int].self, forKey: .geraete)
        lr = try c.decodeIfPresent(Bool.self, forKey: .lr) ?? true
        ebenen = try c.decodeIfPresent(Int.self, forKey: .ebenen) ?? 6
        ansichten = try c.decodeIfPresent([SQAnsichtTaste].self, forKey: .ansichten)
        pultSchalten = try c.decodeIfPresent(Bool.self, forKey: .pultSchalten)
        pultFolgen = try c.decodeIfPresent(Bool.self, forKey: .pultFolgen)
        folgtLayer = try c.decodeIfPresent(Bool.self, forKey: .folgtLayer)
        selTaste = try c.decodeIfPresent(Bool.self, forKey: .selTaste)
        sendsTaste = try c.decodeIfPresent(Bool.self, forKey: .sendsTaste)
        gewaehlt = try c.decodeIfPresent(Bool.self, forKey: .gewaehlt)
    }
}

/// Faderweg (0 unten, 1 oben) zu dB und zurück; um 0 dB herum am feinsten, wie am Pult.
enum Faderweg {
    private static let punkte: [(weg: Double, db: Double)] = [
        (0, -90), (0.06, -60), (0.17, -40), (0.25, -30), (0.36, -20), (0.51, -10), (0.63, -5), (0.75, 0), (0.875, 5), (1, 10),
    ]

    static func db(_ weg: Double) -> Double {
        let w = min(max(weg, 0), 1)
        guard w > 0.01 else { return -.infinity }
        let i = punkte.firstIndex { $0.weg >= w }!
        let a = punkte[max(i - 1, 0)], b = punkte[max(i, 1)]
        return a.db + (w - a.weg) / (b.weg - a.weg) * (b.db - a.db)
    }

    static func weg(_ db: Double) -> Double {
        if db <= -90 { return 0 }
        if db >= 10 { return 1 }
        let i = punkte.firstIndex { $0.db >= db }!
        let a = punkte[max(i - 1, 0)], b = punkte[max(i, 1)]
        return a.weg + (db - a.db) / (b.db - a.db) * (b.weg - a.weg)
    }
}


/// Ein Abschnitt der Meterbridge: ein Layer vom Pult, eine eigene Auswahl oder ein Kanalbereich.
struct SQBereich: Codable, Equatable {
    var ebene: Int?
    var art: SQArt = .input
    var von = 1
    var bis = 12
    /// Einzeln gewählte Kanäle; bleibt beim Wechsel auf einen Layer erhalten.
    var wahl: [SQPlatz]?

    @MainActor func kanaele(_ sq: SQ) -> [SQKanal] {
        if let ebene { return sq.layer(ebene) }
        if let wahl { return wahl.compactMap(\.kanal) }
        let erste = min(max(von, 1), art.anzahl)
        return (erste...min(max(bis, erste), art.anzahl)).map { SQKanal(art: art, nummer: $0) }
    }
}
