import AppKit

/// Wird vom gemeinsamen Takt neu gezeichnet.
@MainActor
public protocol Getaktet: NSView {
    func zeichnen()
}

/// Ein Takt für alle Pegelanzeigen: 20 Bilder je Sekunde, nur solange welche zu sehen sind.
@MainActor
public enum Takt {
    private static let ansichten = NSHashTable<NSView>.weakObjects()
    private static var uhr: Timer?

    public static func anmelden(_ ansicht: any Getaktet) {
        ansichten.add(ansicht)
        guard uhr == nil else { return }
        let neu = Timer(timeInterval: 0.05, repeats: true) { _ in
            MainActor.assumeIsolated { schlag() }
        }
        neu.tolerance = 0.01
        RunLoop.main.add(neu, forMode: .common) // auch während des Ziehens
        uhr = neu
    }

    public static func abmelden(_ ansicht: any Getaktet) {
        ansichten.remove(ansicht)
    }

    private static func schlag() {
        let alle = ansichten.allObjects
        if alle.isEmpty {
            uhr?.invalidate()
            uhr = nil
        }
        // Verdeckte Fenster brauchen kein neues Bild.
        for ansicht in alle where ansicht.window?.occlusionState.contains(.visible) == true {
            (ansicht as? any Getaktet)?.zeichnen()
        }
    }
}
