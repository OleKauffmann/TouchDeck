import Foundation

/// Ergebnis der letzten Sicherung aus einer kleinen Statusdatei, die das Backup-Programm schreibt
/// (Format in der Hilfe). Ohne Angabe die von DTBackup.
struct Sicherungsstatus: Equatable, Codable, Sendable {
    var name = "Backup"
    var zustand = ""
    var beginn: Date?
    var letzterErfolg: Date?
    var meldung = ""
    var gueltigTage = 8
    /// 0…1, solange gesichert wird; `nil`, wenn das Programm nichts meldet.
    var fortschritt: Double?
    /// In der Reihenfolge der Verarbeitung; leer, wenn das Programm keine Liste schreibt.
    var datenbanken: [Datenbank] = []

    struct Datenbank: Equatable, Codable, Sendable {
        var name: String
        /// Größe im Verhältnis zu allen Datenbanken des Laufs.
        var anteil: Double
        var schritt: String
    }

    enum Stufe: Equatable { case gesichert, laeuft, wartet, offen }

    /// Nach dem Lauf gilt alles, was nicht fertig wurde, als nicht gesichert.
    func stufe(_ d: Datenbank, _ lage: Lage) -> Stufe {
        if d.schritt == "fertig" { return .gesichert }
        if d.schritt == "fehler" || d.schritt == "uebersprungen" || lage != .laeuft { return .offen }
        return d.schritt == "wartet" ? .wartet : .laeuft
    }

    static func schrittName(_ schritt: String, _ stufe: Stufe) -> String {
        switch schritt {
        case "fertig": "gesichert"
        case "fehler": "Fehler"
        case "uebersprungen": "übersprungen"
        case _ where stufe == .offen: "nicht gesichert"
        case "wartet": "wartet"
        case "pruefen": "wird geprüft"
        case "archivieren": "wird archiviert"
        case "export": "Dateiexport"
        default: schritt
        }
    }

    /// Gesamtstand 0…1: während des Laufs die Meldung des Programms, sonst der Anteil der gesicherten.
    func gesamt(_ lage: Lage) -> Double {
        if lage == .laeuft, let fortschritt { return fortschritt }
        let alle = datenbanken.reduce(0) { $0 + $1.anteil }
        guard alle > 0 else { return 0 }
        return datenbanken.filter { $0.schritt == "fertig" }.reduce(0) { $0 + $1.anteil } / alle
    }

    enum Lage: Equatable { case nie, laeuft, gut, warnung, fehler, abgebrochen, ueberfaellig, unlesbar }

    static let vorgabe = "~/Library/Application Support/DTBackup/status.json"

    static func lesen(_ daten: Data) -> Sicherungsstatus? {
        guard let w = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any],
              let zustand = w["zustand"] as? String else { return nil }
        let format = ISO8601DateFormatter()
        func zeit(_ k: String) -> Date? { (w[k] as? String).flatMap(format.date) }
        return Sicherungsstatus(name: w["name"] as? String ?? "Backup", zustand: zustand, beginn: zeit("beginn"),
                                letzterErfolg: zeit("letzterErfolg"), meldung: w["meldung"] as? String ?? "",
                                gueltigTage: (w["gueltigTage"] as? NSNumber)?.intValue ?? 8,
                                fortschritt: (w["fortschritt"] as? NSNumber).map { min(max($0.doubleValue, 0), 1) },
                                datenbanken: (w["datenbanken"] as? [[String: Any]] ?? []).compactMap { d in
                                    (d["name"] as? String).map {
                                        Datenbank(name: $0, anteil: max((d["anteil"] as? NSNumber)?.doubleValue ?? 0, 0),
                                                  schritt: d["schritt"] as? String ?? "wartet")
                                    }
                                })
    }

    /// Die letzte erfolgreiche Sicherung ist älter als `tage`; 0 schaltet das ab. Ohne je eine Sicherung: nein.
    func alarm(_ jetzt: Date, nach tage: Int) -> Bool {
        guard tage > 0, zustand != "laeuft", let letzterErfolg else { return false }
        return jetzt.timeIntervalSince(letzterErfolg) > Double(tage) * 86400
    }

    func lage(_ jetzt: Date) -> Lage {
        if zustand == "laeuft" {
            return jetzt.timeIntervalSince(beginn ?? .distantPast) > 12 * 3600 ? .abgebrochen : .laeuft
        }
        if zustand == "fehler" { return .fehler }
        guard let letzterErfolg else { return .nie }
        if jetzt.timeIntervalSince(letzterErfolg) > Double(gueltigTage) * 86400 { return .ueberfaellig }
        return zustand == "warnung" ? .warnung : .gut
    }
}

/// Alles, was das Frontend vom Backend erfährt.
struct SicherungsZustand: Codable, Equatable, Sendable {
    var status: Sicherungsstatus?
    var vorhanden = false
}
