import SwiftUI
import TouchDeckKit

/// Wischen zur Seite (Maus, Trackpad, kippbares Rad): einmal je Geste, Nachlauf zählt nicht.
struct Radwischen: NSViewRepresentable {
    var blaettern: (Int) -> Void

    struct Zaehler {
        private var weg = 0.0
        private var erledigt = false
        private var zuletzt = 0.0

        /// +1 nächste Seite (Inhalt wandert nach links), -1 vorige, sonst `nil`.
        mutating func schritt(_ dx: Double, beginn: Bool, geste: Bool, zeit: TimeInterval) -> Int? {
            if beginn || (!geste && zeit - zuletzt > 0.4) { weg = 0; erledigt = false }
            zuletzt = zeit
            weg += dx
            guard !erledigt, abs(weg) >= (geste ? 60 : 1) else { return nil }
            erledigt = true
            return weg < 0 ? 1 : -1
        }
    }

    final class Ansicht: ScrollFang {
        var zaehler = Zaehler()
    }

    func makeNSView(context: Context) -> Ansicht { Ansicht() }
    func updateNSView(_ ansicht: Ansicht, context: Context) {
        ansicht.fangen = { [weak ansicht, blaettern] e in
            guard let ansicht, ScrollFang.quer(e) else { return false }
            if e.momentumPhase == [],
               let s = ansicht.zaehler.schritt(e.scrollingDeltaX, beginn: e.phase.contains(.began), geste: e.phase != [], zeit: e.timestamp) {
                blaettern(s)
            }
            return true
        }
    }
}
