import Foundation
import Testing
@testable import SQPlugin
@testable import TouchDeck

/// „Nur Einstellungen übertragen“ lässt Ziel und Titel unberührt.
@MainActor @Test func uebertragenLaesstDasZiel() throws {
    pultAnmelden()
    let vorlage = pultTaste(SQTaste(funktion: .pegel, nummer: 1, halten: .nichts), titel: "Mic 1")
    let ziel = pultTaste(SQTaste(funktion: .mute, nummer: 2), titel: "Mic 2")
    let neu = try #require(ziel.mitEinstellungen(von: vorlage))
    #expect(neu.titel == "Mic 2" && neu.pult?.nummer == 2 && neu.pult?.funktion == .pegel && neu.pult?.halten == .nichts)
    #expect(Taste(art: .text).mitEinstellungen(von: vorlage) == nil)

    let k = pultKachel(.sqFader, SQRegler(nummer: 1, gain: false), farbe: "rot")
    let alt = pultKachel(.sqFader, SQRegler(nummer: 7), titel: "Bass")
    let kachel = try #require(alt.mitEinstellungen(von: k))
    #expect(kachel.titel == "Bass" && kachel.regler?.nummer == 7 && kachel.regler?.gain == false && kachel.farbe == "rot")
}

/// Fundstellen auch in Ordnern; übertragen wird nur an die gewählten.
@MainActor @Test func aufAlleUebertragen() {
    pultAnmelden()
    var c = Config.standard
    let eintrag = Bibliothekseintrag(id: "v", name: "Licht", taste: Taste(art: .ha, ziel: "light.a", befehl: "off"))
    let stelle = Taste(art: .ha, ziel: "light.b", vorlage: "v")
    c.layouts[0].tasten = [["5": stelle, "6": Taste(art: .ordner, tasten: ["1": stelle])]]
    let funde = c.fundstellen("v").filter { $0.layout == c.layouts[0].id }
    #expect(funde.map(\.weg) == [[5], [6, 1]])
    c.uebertragen(eintrag, auf: [funde[1]])
    #expect(c.layouts[0].tasten?[0]["5"]?.befehl == nil)
    #expect(c.layouts[0].tasten?[0]["6"]?.tasten?["1"]?.befehl == "off")
    #expect(c.layouts[0].tasten?[0]["6"]?.tasten?["1"]?.ziel == "light.b")
}

/// Eigene Symbole reisen mit der Sicherung; alte Sicherungen ohne sie bleiben ladbar.
@MainActor @Test func sicherungMitSymbolen() throws {
    let ordner = FileManager.default.temporaryDirectory.appending(path: "td-sicherung-\(UUID())")
    defer { try? FileManager.default.removeItem(at: ordner) }
    let bild = ordner.appending(path: "quelle/eigen-x.png")
    try FileManager.default.createDirectory(at: bild.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("symbol".utf8).write(to: bild)
    let store = ConfigStore(datei: ordner.appending(path: "a/config.json"))
    store.aendern { $0.bibliothek = [Bibliothekseintrag(name: "T", taste: Taste(art: .kuerzel, bild: bild.path))] }
    let sicherung = ordner.appending(path: "sicherung.json")
    try store.sichern(nach: sicherung)
    try FileManager.default.removeItem(at: bild)

    let anderer = ConfigStore(datei: ordner.appending(path: "b/config.json"))
    try anderer.wiederherstellen(aus: sicherung)
    let pfad = try #require(anderer.config.bibliothek.first?.taste?.bild)
    #expect(pfad == ordner.appending(path: "b/Icons/eigen-x.png").path)
    #expect(try Data(contentsOf: URL(fileURLWithPath: pfad)) == Data("symbol".utf8))

    try anderer.sichern(nach: sicherung)
    try store.wiederherstellen(aus: ordner.appending(path: "b/config.json"))
    #expect(store.config.bibliothek.count == 1)
}
