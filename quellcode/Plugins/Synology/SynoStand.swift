import Foundation

/// Stand der NAS: Aufgaben von Hyper Backup, Volumes und Platten.
struct SynoStand: Equatable, Codable, Sendable {
    struct Aufgabe: Equatable, Codable, Sendable {
        enum Lage: String, Equatable, Codable, Sendable { case laeuft, gut, warnung, fehler, offen }

        var name: String
        var lage: Lage
        /// 0…1, solange gesichert wird.
        var fortschritt: Double?
        var letzterErfolg: Date?
        var naechste: Date?

        func ueberfaellig(_ jetzt: Date, nach tage: Int) -> Bool {
            guard tage > 0, lage != .laeuft, let letzterErfolg else { return false }
            return jetzt.timeIntervalSince(letzterErfolg) > Double(tage) * 86400
        }

        /// DSM schreibt Zeiten als „2027/01/01 12:00“ in Ortszeit.
        static func zeit(_ wert: Any?) -> Date? {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            for muster in ["yyyy/MM/dd HH:mm", "yyyy/MM/dd HH:mm:ss"] {
                format.dateFormat = muster
                if let d = (wert as? String).flatMap(format.date) { return d }
            }
            return nil
        }

        /// `aufgabe` aus `SYNO.Backup.Task list`, `status` aus `status`.
        static func lesen(_ aufgabe: [String: Any], _ status: [String: Any]) -> Aufgabe {
            let ergebnis = (status["last_bkp_result"] as? String ?? "").lowercased()
            let jetzt = (status["status"] as? String ?? aufgabe["status"] as? String ?? "").lowercased()
            let anteil = ((status["progress"] as? [String: Any])?["progress"] as? NSNumber
                ?? (status["last_bkp_progress"] as? [String: Any])?["progress"] as? NSNumber)?.doubleValue
            let laeuft = ergebnis == "backingup" || (jetzt.hasPrefix("backup") && jetzt != "backupable")
            let lage: Lage = laeuft ? .laeuft
                : ergebnis == "done" ? .gut
                : ergebnis.contains("partial") || ergebnis.contains("warn") || ergebnis.contains("suspend") ? .warnung
                : ergebnis.contains("fail") || ergebnis.contains("error") || ergebnis.contains("cancel") ? .fehler
                : .offen
            let erfolg = zeit(status["last_bkp_success_time"])
                ?? (lage == .gut || lage == .warnung ? zeit(status["last_bkp_end_time"]) ?? zeit(status["last_bkp_time"]) : nil)
            return Aufgabe(name: aufgabe["name"] as? String ?? "Aufgabe", lage: lage,
                           fortschritt: laeuft ? anteil.map { min(max($0 / 100, 0), 1) } : nil,
                           letzterErfolg: erfolg, naechste: zeit(status["next_bkp_time"]))
        }
    }

    struct Volume: Equatable, Codable, Sendable {
        var name: String
        var belegt: Double
        var gesamt: Double
        var gesund: Bool
        var anteil: Double { gesamt > 0 ? belegt / gesamt : 0 }

        static func lesen(_ w: [String: Any]) -> Volume? {
            let groesse = w["size"] as? [String: Any]
            func zahl(_ k: String) -> Double? { (groesse?[k] as? String).flatMap(Double.init) ?? (groesse?[k] as? NSNumber)?.doubleValue }
            guard let gesamt = zahl("total"), gesamt > 0 else { return nil }
            let kennung = w["id"] as? String ?? ""
            return Volume(name: "Volume " + (kennung.split(separator: "_").last.map(String.init) ?? ""),
                          belegt: zahl("used") ?? 0, gesamt: gesamt, gesund: (w["status"] as? String ?? "normal") == "normal")
        }
    }

    var aufgaben: [Aufgabe] = []
    var volumes: [Volume] = []
    /// Namen der Platten, deren Zustand nicht „normal“ ist.
    var platten: [String] = []
    var waerme: Int?
    var laeuft: Bool { aufgaben.contains { $0.lage == .laeuft } }
}

/// Alles, was das Frontend vom Backend erfährt.
struct SynoZustand: Codable, Equatable, Sendable {
    var stand: SynoStand?
    var meldung = ""
    var eingerichtet = false
    var adresse = ""
    var nutzer = ""
}

enum SynoAdresse {
    /// „nas.local“ oder eine IP-Adresse wird zu HTTPS auf Port 5001, eine QuickConnect-Adresse bleibt auf 443.
    static func basis(_ eingabe: String) -> URL? {
        var t = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        guard !t.isEmpty else { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard var teile = URLComponents(string: t), let host = teile.host, !host.isEmpty else { return nil }
        // Die Weiterleitung von Synology hört nur auf dem üblichen Port; ein Pfad aus dem Browser stört.
        if host.lowercased().hasSuffix("quickconnect.to") { (teile.scheme, teile.path, teile.query) = ("https", "", nil) }
        else if teile.port == nil { teile.port = teile.scheme == "http" ? 5000 : 5001 }
        return teile.url
    }
}
