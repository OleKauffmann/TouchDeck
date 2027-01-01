import Foundation

/// Regeln für Sequenzen, Gruppen und Thermostate, wie im Stream-Deck-Plugin „Home Control“.
enum Sequenz {
    /// Halten: von hinten nach vorn, „an“ wird „aus“, Umschalten bleibt; „aus“, Temperaturen und alles
    /// außer Home Assistant entfällt, Pausen bleiben.
    static func rueckwaerts(_ schritte: [Taste]) -> [Taste] {
        schritte.reversed().compactMap { s in
            if s.art == .pause { return s }
            guard s.art == .ha, s.grad == nil else { return nil }
            var neu = s
            switch s.befehl {
            case "on": neu.befehl = "off"
            case "off": return nil
            default: break
            }
            return neu
        }
    }

    /// Was nach dem Ablauf an oder aus sein soll; umgeschaltete Geräte lassen sich nicht prüfen.
    static func soll(_ schritte: [Taste]) -> [String: Bool] {
        var soll: [String: Bool] = [:], unklar: Set<String> = []
        for s in schritte where s.art == .ha && s.grad == nil {
            guard let id = s.ziel, HomeAssistant.schaltbar.contains(String(id.prefix { $0 != "." })) else { continue }
            if s.befehl == "on" || s.befehl == "off" { soll[id] = s.befehl == "on" } else { unklar.insert(id) }
        }
        for id in unklar { soll[id] = nil }
        return soll
    }
}

enum Temperatur {
    /// Auf die Schrittweite des Thermostats gerundet und in seinen Grenzen.
    static func naechste(_ basis: Double, um delta: Double, min tief: Double, max hoch: Double, raster: Double) -> Double {
        let r = raster > 0 ? raster : 0.5
        return Swift.min(hoch, Swift.max(tief, ((basis + delta) / r).rounded() * r))
    }

    static func text(_ grad: Double?) -> String {
        grad.map { $0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) } ?? "–"
    }
}

/// Stand einer laufenden Sequenz, für die Anzeige auf der Taste.
struct Ablauf: Equatable {
    var taste: Taste
    var text: String
}
