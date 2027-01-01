import AppKit
import Testing
@testable import TouchDeck

private let haupt = NSRect(x: 0, y: 0, width: 3200, height: 1800)

@Test func weggezogenesHochkantFensterBleibtGross() throws {
    // So klein gibt macOS das Fenster beim Wegziehen zurück.
    let klein = NSRect(x: 1075, y: 1300, width: 1200, height: 478)
    let neu = try #require(Fensterlage.nachZiehen(klein, voll: haupt, sichtbar: haupt, hochkant: true, verdeckt: true))
    #expect(neu.size == NSSize(width: 1125, height: 1800))
    #expect(haupt.contains(neu))
    #expect(Fensterlage.nachZiehen(neu, voll: haupt, sichtbar: haupt, hochkant: true, verdeckt: true) == nil)
}

@Test func eigeneGroesseBleibt() {
    let schmal = NSRect(x: 100, y: 100, width: 600, height: 960), quer = NSRect(x: 100, y: 100, width: 1200, height: 478)
    #expect(Fensterlage.nachZiehen(schmal, voll: haupt, sichtbar: haupt, hochkant: true, verdeckt: false) == nil)
    #expect(Fensterlage.nachZiehen(quer, voll: haupt, sichtbar: haupt, hochkant: false, verdeckt: false) == nil)
    #expect(Fensterlage.nachZiehen(quer, voll: haupt, sichtbar: haupt, hochkant: false, verdeckt: true) == haupt)
}
