import Testing
@testable import TouchDeck

@MainActor @Test func jederPlatzImFeldIstEineFeldtaste() {
    // Auch große Felder (10 × 10, ab Zeile 20) dürfen nicht als Einzeltaste gelten.
    for zeile in 0..<30 {
        for spalte in 0..<10 { #expect(Tastenplan.platz(zeile, spalte) < Tastatur.einzeln) }
    }
}
