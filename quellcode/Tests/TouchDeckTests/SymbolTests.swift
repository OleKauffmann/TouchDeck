import AppKit
import SwiftUI
import Testing
@testable import TouchDeck

@MainActor @Test func katalogAusAllenQuellen() {
    let k = Symbole.katalog
    #expect(k.filter { $0.id.hasPrefix("mdi:") }.count > 6000)
    #expect(k.filter { $0.id.hasPrefix("si:") }.count > 3000)
    #expect(k.filter { !$0.id.contains(":") }.count > 3000)
    #expect(Set(k.map(\.id)).count == k.count)
    for id in ["mdi:lightbulb", "si:github", "house.fill"] { #expect(Symbole.bild(id) != nil, "\(id)") }
    #expect(Symbole.bild("mdi:gibt-es-nicht") == nil)
}

@MainActor @Test func symbolsucheAufDeutsch() {
    let treffer = Symbole.filtern(Symbole.katalog, "drucker").map(\.id)
    #expect(treffer.contains("mdi:printer") && treffer.contains("printer.fill"))
    #expect(Symbole.filtern(Symbole.katalog, "github").first?.id.contains("github") == true)
    for g in Symbole.Gruppe.allCases { #expect(Symbole.katalog.contains { $0.gruppen.contains(g) }, "\(g.rawValue)") }
}

@Test func zeichenWerdenGespeichertUndVollbildWirdZurVerdecktenLeiste() throws {
    let t = Taste(art: .programm, zeichen: "mdi:abacus", zeichenfarbe: 0xFF5A66)
    #expect(try JSONDecoder().decode(Taste.self, from: JSONEncoder().encode(t)) == t)
    var alt = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Config.standard)) as? [String: Any])
    alt["vollbild"] = true
    #expect(try JSONDecoder().decode(Config.self, from: JSONSerialization.data(withJSONObject: alt)).ohneMenueleiste)
}

/// Nur auf Wunsch: Bild des Auswahlfensters (TOUCHDECK_BILD=<Pfad>).
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["TOUCHDECK_BILD"] != nil))
func auswahlfensterAlsBild() throws {
    let pfad = try #require(ProcessInfo.processInfo.environment["TOUCHDECK_BILD"])
    let ansicht = NSHostingView(rootView: SymbolWahl(vorher: Tastenzeichen(zeichen: "mdi:lightbulb", farbe: 0xFFC857)) { _ in }
        .background(Color(nsColor: .windowBackgroundColor)))
    let fenster = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 1100, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
    fenster.appearance = NSAppearance(named: .darkAqua)
    fenster.contentView = ansicht
    fenster.orderBack(nil)
    for _ in 0..<20 { RunLoop.main.run(until: Date() + 0.1) }
    let bild = try #require(ansicht.bitmapImageRepForCachingDisplay(in: ansicht.bounds))
    ansicht.cacheDisplay(in: ansicht.bounds, to: bild)
    try #require(bild.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: pfad))
}
