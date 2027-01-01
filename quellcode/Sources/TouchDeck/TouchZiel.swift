import AppKit
import SwiftUI

/// Fläche, die Finger direkt bekommt statt über den Mauszeiger – so lassen sich mehrere Fader zugleich ziehen.
/// Gehört als Hintergrund hinter das Bedienelement; für die Maus ist sie durchlässig.
struct TouchZiel: NSViewRepresentable {
    /// Nimmt die Fläche gerade Finger an?
    var bereit: () -> Bool
    /// Finger bewegt: Start und Ort, Ursprung oben links in der Fläche; dazu deren Höhe.
    var ziehen: (_ start: CGPoint, _ ort: CGPoint, _ hoehe: CGFloat) -> Void
    var los: () -> Void
    var doppelt: () -> Void

    func makeNSView(context: Context) -> Ansicht {
        let a = Ansicht()
        Ansicht.alle.add(a)
        return a
    }

    func updateNSView(_ a: Ansicht, context: Context) { a.ziel = self }

    final class Ansicht: NSView {
        @MainActor static let alle = NSHashTable<Ansicht>.weakObjects()
        var ziel: TouchZiel?
        var letzterTipp = Date.distantPast

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        /// Ort auf dem Bildschirm (Ursprung oben links, wie bei Mausereignissen) in Koordinaten der Fläche.
        func lokal(_ p: CGPoint) -> CGPoint? {
            guard let window, let oben = NSScreen.screens.first?.frame.maxY else { return nil }
            return convert(window.convertPoint(fromScreen: NSPoint(x: p.x, y: oben - p.y)), from: nil)
        }

        /// Liegt der Punkt auf der Fläche und verdeckt nichts Fremdes das Fenster?
        func trifft(_ p: CGPoint) -> Bool {
            guard let window, window.isVisible, ziel?.bereit() == true, !isHiddenOrHasHiddenAncestor,
                  let l = lokal(p), bounds.contains(l), let oben = NSScreen.screens.first?.frame.maxY
            else { return false }
            return NSWindow.windowNumber(at: NSPoint(x: p.x, y: oben - p.y), belowWindowWithWindowNumber: 0) == window.windowNumber
        }
    }
}

/// Ein Finger auf einer `TouchZiel`-Fläche, vom Auflegen bis zum Abheben.
@MainActor
struct TouchZug {
    private let flaeche: TouchZiel.Ansicht
    private let start: CGPoint
    private let beginn = Date()
    private var bewegt = Merker()

    private final class Merker { var ja = false }

    init?(bei p: CGPoint) {
        guard let a = TouchZiel.Ansicht.alle.allObjects.first(where: { $0.trifft(p) }), let l = a.lokal(p) else { return nil }
        flaeche = a
        start = l
    }

    func weiter(_ p: CGPoint) {
        guard let l = flaeche.lokal(p), let ziel = flaeche.ziel, ziel.bereit() else { return }
        // Ein ruhig liegender Finger verstellt nichts.
        if !bewegt.ja && hypot(l.x - start.x, l.y - start.y) < 4 { return }
        bewegt.ja = true
        ziel.ziehen(start, l, flaeche.bounds.height)
    }

    func ende(_ p: CGPoint?) {
        if let p { weiter(p) }
        guard let ziel = flaeche.ziel else { return }
        if bewegt.ja { return ziel.los() }
        guard Date().timeIntervalSince(beginn) < 0.3, ziel.bereit() else { return }
        if Date().timeIntervalSince(flaeche.letzterTipp) < NSEvent.doubleClickInterval {
            flaeche.letzterTipp = .distantPast
            ziel.doppelt()
        } else {
            flaeche.letzterTipp = Date()
        }
    }
}
