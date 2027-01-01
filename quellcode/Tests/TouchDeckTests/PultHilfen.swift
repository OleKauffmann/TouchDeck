import Foundation
@testable import SQPlugin
@testable import TouchDeck

// Das Mischpult ist ein Plugin; so bauen die Tests seine Kacheln und Tasten.

extension Kachel.Typ {
    static let sqFader: Self = "sqFader", sqBridge: Self = "sqBridge", sqBank: Self = "sqBank", sqKachel: Self = "sqKachel"
}

@MainActor func pultAnmelden() {
    Plugins.anmelden(SQErweiterung())
}

func pultKachel(_ typ: Kachel.Typ, _ regler: SQRegler? = nil, titel: String? = nil, farbe: String? = nil) -> Kachel {
    var kachel = Kachel(typ: typ)
    (kachel.titel, kachel.farbe) = (titel, farbe)
    kachel.sq = regler.flatMap { JSONWert(json: SQText.aus($0)) }
    return kachel
}

func pultTaste(_ sq: SQTaste, titel: String? = nil) -> Taste {
    var taste = Taste(art: .init(rawValue: "sq"), titel: titel)
    taste.sq = JSONWert(json: SQText.aus(sq))
    return taste
}

extension Kachel {
    var regler: SQRegler? { SQText.lesen(sq?.json) }
}

extension Taste {
    var pult: SQTaste? { SQText.lesen(sq?.json) }
}

@MainActor func mischLayout() -> Layout {
    Layout(SQVorlagen.mischen(hochkant: false))
}
