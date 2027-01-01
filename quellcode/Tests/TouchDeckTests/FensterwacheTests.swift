import AppKit
import Testing
@testable import TouchDeck

@Test func hinweiseLiegenUeberDemDeck() {
    for deck in [NSWindow.Level.normal, .floating, .statusBar] {
        let ebene = Fensterwache.ebene(ueber: deck)
        #expect(ebene.rawValue > deck.rawValue && ebene.rawValue > NSWindow.Level.modalPanel.rawValue)
    }
}
