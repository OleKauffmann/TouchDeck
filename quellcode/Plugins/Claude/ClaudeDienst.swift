import Foundation
import TouchDeckKit

/// Fragt den Stand alle fünf Minuten ab. Das Anmelde-Token von Claude Code wird nur gelesen,
/// nie erneuert oder gespeichert, und geht ausschließlich an api.anthropic.com.
@MainActor
final class ClaudeDienst: Dienst {
    static let aktuell = ClaudeDienst()

    enum Ergebnis: Equatable, Sendable {
        case stand(ClaudeStand)
        case fehler(String, warten: TimeInterval)
    }

    let kanal = Kanal()
    private(set) var zustand = ClaudeZustand() { didSet { kanal.veroeffentlichen(zustand) } }
    private var naechste = Date.distantPast
    private var letzterErfolg = Date.distantPast

    init() {
        kanal.dienst = self
        kanal.veroeffentlichen(zustand)
    }

    func laufen() async {
        while !Task.isCancelled {
            if Date() >= naechste { await abfragen() }
            try? await Task.sleep(for: .seconds(max(naechste.timeIntervalSinceNow, 1)))
        }
    }

    func ausfuehren(_ befehl: String, _ werte: [String: String]) async {}

    func abfragen() async {
        let ergebnis = await Self.abrufen()
        // Eine beim Seitenwechsel abgebrochene Abfrage ist kein Fehler.
        if !Task.isCancelled { uebernehmen(ergebnis) }
    }

    func uebernehmen(_ ergebnis: Ergebnis) {
        switch ergebnis {
        case let .stand(s):
            zustand.stand = s
            letzterErfolg = Date()
            naechste = Date() + 300
        case let .fehler(text, warten):
            zustand.meldung = text
            naechste = Date() + warten
            // Kurze Aussetzer überbrücken, aber keine alten Zahlen als aktuell zeigen.
            if Date().timeIntervalSince(letzterErfolg) > 900 { zustand.stand = nil }
        }
    }

    nonisolated static func abrufen() async -> Ergebnis {
        guard let token = token() else { return .fehler("nicht angemeldet", warten: 60) }
        var anfrage = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 10)
        anfrage.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        anfrage.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        let sitzung = URLSession(configuration: .ephemeral)
        defer { sitzung.finishTasksAndInvalidate() }
        guard let (daten, antwort) = try? await sitzung.data(for: anfrage),
              let status = (antwort as? HTTPURLResponse)?.statusCode else { return .fehler("keine Verbindung", warten: 60) }
        switch status {
        case 200: return ClaudeStand.lesen(daten).map { .stand($0) } ?? .fehler("Antwort unbekannt", warten: 300)
        case 401, 403: return .fehler("Anmeldung abgelaufen", warten: 60)
        case 429: return .fehler("zu viele Abfragen", warten: 600)
        default: return .fehler("Fehler \(status)", warten: 300)
        }
    }

    /// Liest wie das Stream-Deck-Plugin über das macOS-Werkzeug „security“ aus dem Schlüsselbund.
    private nonisolated static func token() -> String? {
        let prozess = Process()
        prozess.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        prozess.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let ausgabe = Pipe()
        prozess.standardOutput = ausgabe
        prozess.standardError = FileHandle.nullDevice
        guard (try? prozess.run()) != nil else { return nil }
        let daten = ausgabe.fileHandleForReading.readDataToEndOfFile()
        prozess.waitUntilExit()
        let json = try? JSONSerialization.jsonObject(with: daten) as? [String: Any]
        return (json?["claudeAiOauth"] as? [String: Any])?["accessToken"] as? String
    }
}
