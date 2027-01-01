import SwiftUI
import TouchDeckKit

final class SynologyErweiterung: TouchDeckPlugin {
    override var kennung: String { "synology" }

    override func kachel(_ daten: KachelDaten) -> AnyView {
        AnyView(SynologyKachel(daten: daten, kanal: Synology.aktuell.kanal))
    }

    override func einstellungen() -> AnyView { AnyView(SynologyVerbindung(kanal: Synology.aktuell.kanal)) }
    override var status: String { Synology.aktuell.zustand.eingerichtet ? "eingerichtet" : "nicht verbunden" }
    override var ziel: String? { SynoAdresse.basis(Synology.aktuell.zustand.adresse)?.absoluteString }
}

@_cdecl("touchDeckSchnittstelle_SynologyPlugin")
public func touchDeckSchnittstelle() -> Int32 { 1 }

@MainActor @_cdecl("touchDeck_SynologyPlugin")
public func touchDeckPlugin() -> UnsafeMutableRawPointer {
    Unmanaged.passRetained(SynologyErweiterung()).toOpaque()
}
