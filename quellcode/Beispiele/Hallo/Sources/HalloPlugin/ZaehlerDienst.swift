import Foundation
import TouchDeckKit

/// Backend: hält den Stand und führt Befehle aus. Keine Oberfläche.
@MainActor
final class ZaehlerDienst: Dienst {
    static let aktuell = ZaehlerDienst()
    let kanal = Kanal()
    private var stand = 0 { didSet { kanal.veroeffentlichen(stand) } }

    init() {
        kanal.dienst = self
        kanal.veroeffentlichen(stand)
    }

    /// Hier würde regelmäßig abgefragt; läuft nur, solange eine Kachel zu sehen ist.
    func laufen() async {}

    func ausfuehren(_ befehl: String, _ werte: [String: String]) async {
        if befehl == "plus", !Sperre.aktiv { stand += 1 }
    }
}
