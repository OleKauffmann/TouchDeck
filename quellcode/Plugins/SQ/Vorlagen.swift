import TouchDeckKit

/// Fertige Anordnungen zum Mischen.
@MainActor
enum SQVorlagen {
    static let spalten = 38, zeilen = 20, zeilenHochkant = 48, nebenTasten = 24

    private static func kachel(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ k: PultKachel) -> VorlageBaustein {
        VorlageBaustein(x: x, y: y, w: w, h: h, typ: k.typ.rawValue, daten: k.daten)
    }

    /// Oben Meterbridge und Ansichtstasten, darunter die Faderbank. Bis 16 Züge bleiben
    /// die Tasten rechts, darüber gibt es das Layout ohne sie.
    static func kanalzuege(_ erste: Int, _ anzahl: Int) -> [VorlageBaustein] {
        let tasten = anzahl <= 16
        let platz = tasten ? nebenTasten : spalten
        let kopf = 7, wahl = 6
        let bank = SQRegler(bereiche: [SQBereich(von: erste, bis: erste + anzahl - 1)])
        return [
            kachel(0, 0, platz - wahl, kopf, PultKachel(typ: .sqBridge, sq: SQRegler())),
            kachel(platz - wahl, 0, wahl, kopf, PultKachel(typ: .sqAnsicht, sq: SQRegler())),
            kachel(0, kopf, platz, zeilen - kopf, PultKachel(typ: .sqBank, sq: bank)),
        ] + (tasten ? [VorlageBaustein(x: nebenTasten, y: 0, w: spalten - nebenTasten, h: zeilen, typ: "tasten")] : [])
    }

    /// Ausgangslayout zum Mischen: die Eingänge 1 bis 16.
    static func mischen(hochkant: Bool) -> PluginVorlage {
        guard hochkant else { return PluginVorlage(name: "SQ Mischen", bausteine: kanalzuege(1, 16)) }
        // Hochkant: Fader hoch, die Tasten darunter statt daneben.
        let kopf = 7, wahl = 6, tastenAb = 35
        let bank = SQRegler(bereiche: [SQBereich(von: 1, bis: 16)])
        return PluginVorlage(name: "SQ Mischen", hochkant: true, bausteine: [
            kachel(0, 0, nebenTasten - wahl, kopf, PultKachel(typ: .sqBridge, sq: SQRegler())),
            kachel(nebenTasten - wahl, 0, wahl, kopf, PultKachel(typ: .sqAnsicht, sq: SQRegler())),
            kachel(0, kopf, nebenTasten, tastenAb - kopf, PultKachel(typ: .sqBank, sq: bank)),
            VorlageBaustein(x: 0, y: tastenAb, w: nebenTasten, h: zeilenHochkant - tastenAb, typ: "tasten"),
        ])
    }

    /// Fragt nach den Eingängen und liefert Meterbridge und Kanalzüge dazu.
    static func fragen() -> [VorlageBaustein]? {
        guard let text = Dialog.text("Meterbridge und Kanalzüge", "Eingänge von–bis, z. B. 1-16. Ersetzt die Bausteine dieses Layouts.", "1-16") else { return nil }
        let zahlen = text.split { !$0.isNumber }.compactMap { Int($0) }
        guard let erste = zahlen.first, (1...48).contains(erste) else {
            Dialog.melden("Bitte so eingeben: 1-16")
            return nil
        }
        let letzte = min(max(zahlen.count > 1 ? zahlen[1] : erste, erste), 48)
        return kanalzuege(erste, letzte - erste + 1)
    }
}
