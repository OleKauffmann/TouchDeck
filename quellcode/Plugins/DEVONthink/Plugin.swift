import SwiftUI
import TouchDeckKit

final class DevonthinkErweiterung: TouchDeckPlugin {
    override var kennung: String { "devonthink" }

    override func kachel(_ daten: KachelDaten) -> AnyView {
        AnyView(SicherungsstatusKachel(daten: daten, kanal: SicherungsDienst.fuer(daten.datei).kanal))
    }
}

@_cdecl("touchDeckSchnittstelle_DevonthinkPlugin")
public func touchDeckSchnittstelle() -> Int32 { 1 }

@MainActor @_cdecl("touchDeck_DevonthinkPlugin")
public func touchDeckPlugin() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(DevonthinkErweiterung()).toOpaque()
}
