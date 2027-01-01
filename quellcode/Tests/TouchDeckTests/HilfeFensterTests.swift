import Testing
@testable import TouchDeck

@Test func releaseNotesStehenFuerSich() {
    let themen = Hilfethema.lesen("## Start {#start}\nText\n## Was ist neu {#neu}\nText")
    #expect(Hilfethema.sichtbar(themen, nurNeues: true).map(\.id) == ["neu"])
    #expect(Hilfethema.sichtbar(themen, nurNeues: false).map(\.id) == ["start"])
}
