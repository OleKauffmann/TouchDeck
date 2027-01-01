import SwiftUI
import TouchDeckKit

final class NachrichtenErweiterung: TouchDeckPlugin {
    override var kennung: String { "nachrichten" }

    override func kachel(_ daten: KachelDaten) -> AnyView {
        AnyView(NachrichtenKachel(daten: daten, kanal: NachrichtenDienst.aktuell.kanal))
    }
}

@_cdecl("touchDeckSchnittstelle_NachrichtenPlugin")
public func touchDeckSchnittstelle() -> Int32 { 1 }

@MainActor @_cdecl("touchDeck_NachrichtenPlugin")
public func touchDeckPlugin() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(NachrichtenErweiterung()).toOpaque()
}
