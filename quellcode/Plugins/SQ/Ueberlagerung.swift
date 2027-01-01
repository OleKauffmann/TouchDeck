import SwiftUI
import TouchDeckKit

/// Alles, was über dem Deck liegt: großes Fenster, Felder zum Belegen und der aufgeklappte Regler.
struct SQUeberlagerung: View {
    @Environment(\.u) private var u
    @Environment(SQFenster.self) private var fenster
    @Environment(SQReglerFenster.self) private var regler
    @Environment(SQZuweisung.self) private var zuweisung
    var lage: DeckLage

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !lage.bearbeiten && fenster.offen { popup }
            if lage.bearbeiten, let b = lage.bausteine.first(where: { $0.id == zuweisung.bruecke }) { bruecke(b) }
            if lage.bearbeiten, let b = lage.bausteine.first(where: { $0.id == zuweisung.bank }) { bank(b) }
        }
        .frame(width: lage.groesse.width, height: lage.groesse.height, alignment: .topLeading)
        // Neben dem Tastenfeld, damit der Finger ihn nicht verdeckt.
        .overlay(alignment: .trailing) {
            if let kanal = regler.kanal {
                let tasten = lage.bausteine.first { $0.typ == "tasten" }
                let neben = tasten.map { $0.x >= 8 ? CGFloat(lage.spalten - $0.x) / CGFloat(lage.spalten) : 0 } ?? 0
                SQReglerAnzeige(kanal: kanal, partner: regler.partner, weg: regler.weg)
                    .padding(.trailing, neben * lage.groesse.width)
            }
        }
    }

    /// Fenster für EQ, Gate, Comp und FX: über alles, oder oben an der Stelle der Meterbridge. Passt immer auf den Schirm.
    private var popup: some View {
        let groesse = lage.groesse, zelle = lage.zelle, rand = lage.rand
        // Oben bleibt ein Tastenfeld rechts bedienbar.
        let tasten = lage.bausteine.first { $0.typ == "tasten" && $0.x >= 8 }
        let breite = fenster.oben ? tasten.map { CGFloat($0.x) * zelle.width } ?? groesse.width - 2 * rand : groesse.width - 2 * rand
        let bruecke = lage.bausteine.first { $0.typ == "sqBridge" }.map { CGFloat($0.y + $0.h) * zelle.height } ?? 0
        let hoehe = fenster.oben ? min(max(bruecke, 52 * u), groesse.height - 2 * rand) : groesse.height - 2 * rand
        return SQPopup()
            // Hochkant nicht über die ganze Höhe ziehen.
            .frame(width: breite, height: lage.hochkant ? min(hoehe, 100 * u) : hoehe)
            .offset(x: rand, y: rand)
            .zIndex(3)
    }

    /// Auf der anderen Seite der Meterbridge, damit man das Ergebnis sieht.
    private func bruecke(_ b: DeckBaustein) -> some View {
        let rand = lage.rand
        let oben = CGFloat(b.y) * lage.zelle.height, unten = CGFloat(b.y + b.h) * lage.zelle.height
        let ganz = lage.groesse.height - 2 * rand
        let darunter = ganz - unten >= oben
        let hoehe = min(max(darunter ? ganz - unten : oben, 56 * u), ganz)
        return BrueckenFeld(baustein: PultBaustein(id: b.id, kachel: PultKachel(b.typ, b.daten)))
            .frame(width: lage.groesse.width - 2 * rand, height: hoehe)
            .offset(x: rand, y: darunter ? rand + ganz - hoehe : rand)
            .zIndex(2)
    }

    private func bank(_ b: DeckBaustein) -> some View {
        ZuweisFeld(bank: PultBaustein(id: b.id, kachel: PultKachel(b.typ, b.daten)))
            .frame(width: lage.groesse.width - 2 * lage.rand,
                   height: max(CGFloat(b.y) * lage.zelle.height - 0.8 * u, 34 * u))
            .offset(x: lage.rand, y: lage.rand)
            .zIndex(2)
    }
}
