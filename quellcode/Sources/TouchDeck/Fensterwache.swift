import AppKit
import TouchDeckKit

/// Hält Hinweise, Update-Fragen, Dateiauswahl und Hilfe über dem Deck. Einmal beim Öffnen anheben reicht nicht:
/// Das Deck wechselt danach seine Ebene (Vollbild), und macOS setzt manche Fenster von selbst zurück.
@MainActor
enum Fensterwache {
    private static var uhr: Timer?

    static func starten() {
        guard uhr == nil else { return }
        let neu = Timer(timeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { pruefen() }
        }
        // Auch während ein Dialog die App anhält.
        RunLoop.main.add(neu, forMode: .common)
        uhr = neu
    }

    static func pruefen() {
        guard let deck = Dialog.deck else { return }
        let soll = ebene(ueber: deck.level)
        for f in NSApp.windows where f !== deck && f.isVisible && f.styleMask.contains(.titled) && f.level.rawValue < soll.rawValue {
            f.level = soll
            f.orderFrontRegardless()
        }
    }

    /// Über dem Deck und mindestens so hoch wie ein Dialog.
    nonisolated static func ebene(ueber deck: NSWindow.Level) -> NSWindow.Level {
        NSWindow.Level(rawValue: max(NSWindow.Level.modalPanel.rawValue, deck.rawValue) + 1)
    }
}
