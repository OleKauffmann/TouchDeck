import Foundation
import Observation

/// Backend eines Plugins: holt Daten und führt Befehle aus, ohne Oberfläche.
@MainActor public protocol Dienst: AnyObject {
    var kanal: Kanal { get }
    /// Läuft, solange mindestens eine Kachel zuschaut, und wird danach abgebrochen.
    func laufen() async
    func ausfuehren(_ befehl: String, _ werte: [String: String]) async
}

/// Einzige Verbindung zwischen Backend und Frontend. Es gehen nur Daten hindurch (Zustand als JSON,
/// Befehle als Text), damit später dazwischen ein Netz liegen kann.
@MainActor @Observable public final class Kanal {
    public private(set) var zustand = Data()
    @ObservationIgnored public weak var dienst: (any Dienst)?
    @ObservationIgnored private var zuschauer = 0
    @ObservationIgnored private var lauf: Task<Void, Never>?

    public init() {}

    public func veroeffentlichen(_ wert: some Encodable) {
        let neu = (try? Self.kodierer.encode(wert)) ?? Data()
        // Unverändertes nicht melden, sonst zeichnet jede Abfrage die Kacheln neu.
        if neu != zustand { zustand = neu }
    }

    public func lesen<Wert: Decodable>(_ typ: Wert.Type) -> Wert? {
        try? JSONDecoder().decode(typ, from: zustand)
    }

    public func senden(_ befehl: String, _ werte: [String: String] = [:]) {
        Task { await dienst?.ausfuehren(befehl, werte) }
    }

    /// Für `.task` einer Kachel: kehrt erst zurück, wenn die Kachel verschwindet.
    public func zuschauen() async {
        zuschauer += 1
        if zuschauer == 1 { lauf = Task { await dienst?.laufen() } }
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
        zuschauer -= 1
        if zuschauer == 0 { lauf?.cancel() }
    }

    private static let kodierer: JSONEncoder = {
        let k = JSONEncoder()
        k.outputFormatting = .sortedKeys
        return k
    }()
}
