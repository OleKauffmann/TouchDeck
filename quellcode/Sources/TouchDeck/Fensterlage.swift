import AppKit

/// Größe und Ebene des Deckfensters.
enum Fensterlage {
    /// Bei verdeckter Menüleiste: über den Streifen, die Menüleisten-Verwalter wie Barbee darüberlegen,
    /// aber weit unter Menüs und Dialogen.
    static let ueberLeisten = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)

    /// Wohin ein gezogenes Fenster gehört; `nil`: so lassen. `voll` und `sichtbar` sind die Flächen seines Bildschirms.
    static func nachZiehen(_ jetzt: NSRect, voll: NSRect, sichtbar: NSRect, hochkant: Bool, verdeckt: Bool) -> NSRect? {
        let platz = verdeckt ? voll : sichtbar
        var soll = platz
        if hochkant {
            // Ein hochkant gebliebenes, selbst verkleinertes Fenster bleibt, wie es ist.
            guard verdeckt || jetzt.width > jetzt.height else { return nil }
            soll.size.width = min(platz.width, (platz.height * 10 / 16).rounded())
            soll.origin.x = min(max(jetzt.midX - soll.width / 2, platz.minX), platz.maxX - soll.width).rounded()
        } else if !verdeckt {
            return nil
        }
        // Nur die Größe zählt: Ein richtig großes Fenster darf liegen, wo es hingezogen wurde.
        return abs(jetzt.width - soll.width) < 2 && abs(jetzt.height - soll.height) < 2 ? nil : soll
    }
}
