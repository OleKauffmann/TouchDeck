import Foundation
import Testing
@testable import SQPlugin
@testable import TouchDeck

private func tempDatei() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "touchdeck-test-\(UUID())/config.json")
}

@MainActor
@Test func legtStandardAnUndLiestSieWiederEin() {
    let datei = tempDatei()
    let store = ConfigStore(datei: datei)
    #expect(FileManager.default.fileExists(atPath: datei.path))
    #expect(store.fehler == nil)
    #expect(store.config == .erststart)
    #expect(store.config.layouts.map(\.name) == ["Standard"])
    #expect(store.config.kacheln.count == 6)
}

@MainActor
@Test func aenderungVonAussenWirdGeladen() throws {
    pultAnmelden()
    let datei = tempDatei()
    let store = ConfigStore(datei: datei)
    try Data(#"{"version":1,"profile":[{"name":"Klein","zeilen":[[{"typ":"uhr","breite":9}]]}]}"#.utf8).write(to: datei)
    store.laden()
    #expect(store.fehler == nil)
    // Alte Fassung: in Bausteine umgesetzt, Original als Kopie aufgehoben.
    #expect(store.config.layouts.map(\.name) == ["Klein", "SQ Mischen"])
    #expect(store.config.kacheln.map(\.typ) == [.uhr, .tasten])
    #expect(FileManager.default.fileExists(atPath: datei.deletingLastPathComponent().appending(path: "config-v1.json").path))
}

@MainActor
@Test func fehlerhafteDateiBleibtUnangetastet() throws {
    let datei = tempDatei()
    let store = ConfigStore(datei: datei)
    let kaputt = Data("{ kaputt".utf8)
    try kaputt.write(to: datei)
    store.aendern { $0.animationen = false }
    #expect(store.fehler != nil)
    #expect(store.config == .erststart)
    #expect(try Data(contentsOf: datei) == kaputt)
}

@MainActor
@Test func neuereVersionWirdAbgelehnt() throws {
    let datei = tempDatei()
    let store = ConfigStore(datei: datei)
    try Data(#"{"version":99,"profile":[]}"#.utf8).write(to: datei)
    store.laden()
    #expect(store.fehler != nil)
}

@Test func bausteineUeberlappenNicht() {
    for layout in Config.standard.layouts {
        for b in layout.bausteine { #expect(layout.frei(b), "\(layout.name): \(b.kachel.typ)") }
    }
    var layout = Layout(name: "Test")
    layout.bausteine = [Baustein(x: 0, y: 0, w: 38, h: 10, kachel: Kachel(typ: .wetter))]
    #expect(layout.platz(fuer: Kachel(typ: .uhr), w: 4, h: 5)?.y == 10)
    layout.bausteine.append(Baustein(x: 0, y: 10, w: 38, h: 10, kachel: Kachel(typ: .wetter)))
    #expect(layout.platz(fuer: Kachel(typ: .uhr), w: 4, h: 5) == nil)
    layout.bausteine[0].w = 24
    #expect(layout.platz(fuer: Kachel(typ: .uhr), w: 4, h: 5)?.x == 24)
}

@Test func faderwegUndZurueck() {
    #expect(Faderweg.db(0.75) == 0 && Faderweg.weg(0) == 0.75)
    #expect(Faderweg.db(0) == -.infinity && Faderweg.weg(-.infinity) == 0)
    #expect(Faderweg.db(1) == 10)
    for db in [-50.0, -12, -3, 4] { #expect(abs(Faderweg.db(Faderweg.weg(db)) - db) < 0.001) }
}
