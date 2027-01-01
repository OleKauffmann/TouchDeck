import Foundation

/// Auslastung des Claude-Abos: Session (5 Stunden) und Woche, wie sie auch Claude Code kennt.
struct ClaudeStand: Equatable, Codable, Sendable {
    struct Grenze: Equatable, Codable, Sendable {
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

/// Alles, was das Frontend vom Backend erfährt.
struct ClaudeZustand: Codable, Equatable, Sendable {
    var stand: ClaudeStand?
    var meldung = "wird geladen …"
}
