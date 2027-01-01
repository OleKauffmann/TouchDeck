import SwiftUI
import Observation

/// Auslastung des Claude-Abos: Session (5 Stunden) und Woche, wie sie auch Claude Code kennt.
struct ClaudeStand: Equatable, Sendable {
    struct Grenze: Equatable, Sendable {
        /// 0…100.
        var prozent: Double
        var zuruecksetzen: Date?
    }

    var session: Grenze?
    var woche: Grenze?

    /// Antwort von /api/oauth/usage.
    static func lesen(_ daten: Data) -> ClaudeStand? {
        guard let json = try? JSONSerialization.jsonObject(with: daten) as? [String: Any] else { return nil }
        func grenze(_ name: String) -> Grenze? {
            guard let g = json[name] as? [String: Any], let p = g["utilization"] as? NSNumber else { return nil }
            return Grenze(prozent: p.doubleValue, zuruecksetzen: (g["resets_at"] as? String).flatMap(zeit))
        }
        let stand = ClaudeStand(session: grenze("five_hour"), woche: grenze("seven_day"))
        return stand.session == nil && stand.woche == nil ? nil : stand
    }

    private static func zeit(_ text: String) -> Date? {
        // Die Antwort enthält Sekundenbruchteile, die der Parser nicht in jeder Länge annimmt.
        let ohneBruch = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: ohneBruch)
    }

    /// „2d 11h“, „2h 34m“ oder „34m“.
    static func restzeit(bis: Date, ab: Date) -> String {
        let minuten = max(Int(bis.timeIntervalSince(ab) / 60), 0)
        let (t, h, m) = (minuten / 1440, minuten % 1440 / 60, minuten % 60)
        return t > 0 ? "\(t)d \(h)h" : h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}

/// Fragt den Stand alle fünf Minuten ab. Das Anmelde-Token von Claude Code wird nur gelesen,
/// nie erneuert oder gespeichert, und geht ausschließlich an api.anthropic.com.
@MainActor @Observable
final class ClaudeVerbrauch {
    enum Ergebnis: Equatable, Sendable {
        case stand(ClaudeStand)
        case fehler(String, warten: TimeInterval)
    }

    private(set) var stand: ClaudeStand?
    private(set) var meldung = "wird geladen …"

    @ObservationIgnored private var naechste = Date.distantPast
    @ObservationIgnored private var letzterErfolg = Date.distantPast
    @ObservationIgnored private var laeuft = false

    /// Wird jede Sekunde gerufen; fragt nur ab, wenn es an der Zeit ist.
    func pruefen() {
        guard !laeuft, Date() >= naechste else { return }
        laeuft = true
        Task {
            uebernehmen(await Self.abrufen())
            laeuft = false
        }
    }

    func uebernehmen(_ ergebnis: Ergebnis) {
        switch ergebnis {
        case let .stand(s):
            stand = s
            letzterErfolg = Date()
            naechste = Date() + 300
        case let .fehler(text, warten):
            meldung = text
            naechste = Date() + warten
            // Kurze Aussetzer überbrücken, aber keine alten Zahlen als aktuell zeigen.
            if Date().timeIntervalSince(letzterErfolg) > 900 { stand = nil }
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

struct ClaudeKachel: View {
    @Environment(\.u) private var u
    @Environment(ClaudeVerbrauch.self) private var claude
    var kachel: Kachel

    var body: some View {
        Glas {
            TimelineView(.everyMinute) { t in
                VStack(alignment: .leading, spacing: 0) {
                    Ueberschrift(text: kachel.titel ?? "Claude")
                    Spacer(minLength: 0)
                    if let stand = claude.stand {
                        zeile("Session", stand.session, t.date)
                        Spacer(minLength: 0)
                        zeile("Woche", stand.woche, t.date)
                    } else {
                        Text("–").schrift(u, 6, .bold)
                        Text(claude.meldung).schrift(u, 1.8).foregroundStyle(Theme.gedimmt)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func zeile(_ name: String, _ grenze: ClaudeStand.Grenze?, _ jetzt: Date) -> some View {
        let anteil = min(max((grenze?.prozent ?? 0) / 100, 0), 1)
        return VStack(spacing: 0.4 * u) {
            HStack(alignment: .firstTextBaseline) {
                Text(grenze.map { "\(Int($0.prozent.rounded()))%" } ?? "–").schrift(u, 2.6, .bold)
                Spacer()
                Text(name).schrift(u, 1.7).foregroundStyle(Theme.gedimmt)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.09)
                    (anteil >= 0.9 ? Theme.rot : Theme.claude).frame(width: g.size.width * anteil)
                    Text(grenze?.zuruecksetzen.map { ClaudeStand.restzeit(bis: $0, ab: jetzt) } ?? "–")
                        .schrift(u, 2, .bold)
                        .shadow(color: .black.opacity(0.6), radius: 0.3 * u)
                        .frame(maxWidth: .infinity)
                }
                .clipShape(RoundedRectangle(cornerRadius: 0.8 * u))
            }
            .frame(height: 3.3 * u)
        }
        .lineLimit(1)
    }
}
