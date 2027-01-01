import Foundation
import TouchDeckKit

/// Liest eine Statusdatei; je Datei ein eigener Dienst, weil jede Kachel eine andere zeigen kann.
@MainActor
final class SicherungsDienst: Dienst {
    private static var alle: [String: SicherungsDienst] = [:]

    static func fuer(_ datei: String?) -> SicherungsDienst {
        let pfad = ((datei ?? Sicherungsstatus.vorgabe) as NSString).expandingTildeInPath
        if let d = alle[pfad] { return d }
        let d = SicherungsDienst(pfad: pfad)
        alle[pfad] = d
        return d
    }

    let kanal = Kanal()
    private let pfad: String

    private init(pfad: String) {
        self.pfad = pfad
        kanal.dienst = self
        lesen()
    }

    @discardableResult private func lesen() -> SicherungsZustand {
        let daten = FileManager.default.contents(atPath: pfad)
        let zustand = SicherungsZustand(status: daten.flatMap(Sicherungsstatus.lesen), vorhanden: daten != nil)
        kanal.veroeffentlichen(zustand)
        return zustand
    }

    func laufen() async {
        while !Task.isCancelled {
            let z = lesen()
            try? await Task.sleep(for: .seconds(z.status?.zustand == "laeuft" ? 3 : 15))
        }
    }

    func ausfuehren(_ befehl: String, _ werte: [String: String]) async {}
}
