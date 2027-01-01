import Foundation
import Testing
@testable import SQPlugin
@testable import TouchDeck

@MainActor private func frisch() -> (ConfigStore, LayoutEditor, URL) {
    let ordner = FileManager.default.temporaryDirectory.appending(path: "touchdeck-\(UUID())")
    let store = ConfigStore(datei: ordner.appending(path: "config.json"))
    return (store, LayoutEditor(store: store), ordner)
}

/// Rückgängig, Wiederholen und Verwerfen gelten auch für Tasten.
@MainActor @Test func bearbeitenNimmtAuchTastenZurueck() {
    let (store, editor, ordner) = frisch()
    defer { editor.fertig(); try? FileManager.default.removeItem(at: ordner) }
    let vorher = store.config.layouts
    editor.beginnen()
    store.aendern { $0.tasten[0]["0"] = Taste(art: .medien, titel: "Neu", ziel: "stumm") }
    let neu = store.config.layouts
    #expect(neu != vorher && editor.schritte.count == 1)
    editor.rueckgaengig()
    #expect(store.config.layouts == vorher && editor.wiederholbar.count == 1)
    editor.wiederholen()
    #expect(store.config.layouts == neu)
}

/// Schnelles Tippen mit gleicher Kennung ist ein Schritt.
@MainActor @Test func bearbeitenSammeltEingaben() {
    let (store, editor, ordner) = frisch()
    defer { editor.fertig(); try? FileManager.default.removeItem(at: ordner) }
    editor.beginnen()
    for name in ["A", "Ab", "Abc"] {
        editor.sammeln = "name"
        store.aendern { $0.layoutAendern { $0.name = name } }
    }
    #expect(editor.schritte.count == 1)
}

/// Nur beim Bearbeiten ist gesperrt; kein Steuerbefehl geht hinaus.
@MainActor @Test func bearbeitenSperrtSteuerbefehle() {
    let (_, editor, ordner) = frisch()
    defer { editor.fertig(); try? FileManager.default.removeItem(at: ordner) }
    let sq = SQ()
    let kanal = SQKanal(art: .input, nummer: 1)
    editor.beginnen()
    #expect(Sperre.aktiv)
    #expect(!sq.muteUmschalten(kanal) && !sq.pegelSetzen(kanal, 0) && !sq.szeneLaden(1) && !sq.softKey(1) && !sq.tap())
    #expect(sq.usb(1, multitrack: false) == nil)
    editor.fertig()
    #expect(!Sperre.aktiv)
}

@Test func hochkantUndZurueck() {
    for quer in Config.standard.layouts {
        let hoch = quer.mitFormat(Layout.hochkant)
        #expect(hoch.spalten == 24 && hoch.zeilen == 48)
        #expect(hoch.bausteine.allSatisfy { hoch.frei($0) })
        let zurueck = hoch.mitFormat(nil)
        #expect(zurueck.bausteine.allSatisfy { zurueck.frei($0) })
    }
}
