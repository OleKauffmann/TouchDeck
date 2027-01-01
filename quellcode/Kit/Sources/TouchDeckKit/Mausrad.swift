import AppKit
import SwiftUI

/// Scroll-Ereignisse über der eigenen Fläche. Eine Ansicht hinter SwiftUI-Inhalt bekommt sie nicht von
/// selbst (der Treffer geht an die SwiftUI-Fläche), deshalb werden sie mitgelesen.
open class ScrollFang: NSView {
    private var beobachter: Any?
    /// Gibt `true` zurück, wenn das Ereignis verbraucht ist.
    public var fangen: ((NSEvent) -> Bool)?

    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let beobachter { NSEvent.removeMonitor(beobachter) }
        beobachter = nil
        guard window != nil else { return }
        beobachter = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            let verbraucht = MainActor.assumeIsolated {
                guard let self, e.window === self.window, !self.isHiddenOrHasHiddenAncestor,
                      self.visibleRect.contains(self.convert(e.locationInWindow, from: nil)) else { return false }
                return self.fangen?(e) == true
            }
            return verbraucht ? nil : e
        }
    }

    private static var achseQuer: Bool?

    /// Die Richtung einer Geste steht mit ihrem ersten Ausschlag fest, damit ein Wischen zur Seite nichts verstellt.
    public static func quer(_ e: NSEvent) -> Bool {
        let x = abs(e.scrollingDeltaX), y = abs(e.scrollingDeltaY)
        // Mausräder ohne Gesten: jedes Ereignis zählt für sich.
        if e.phase == [] && e.momentumPhase == [] { return x > y }
        if e.phase.contains(.began) || e.phase.contains(.mayBegin) { achseQuer = nil }
        if achseQuer == nil && x != y { achseQuer = x > y }
        return achseQuer ?? false
    }
}

/// Nimmt nur das senkrechte Scrollen entgegen; Klicks gehen an die Ansicht darüber.
public struct Mausrad: NSViewRepresentable {
    public var drehen: (Double) -> Void

    public init(drehen: @escaping (Double) -> Void) { self.drehen = drehen }

    public func makeNSView(context: Context) -> ScrollFang { ScrollFang() }
    public func updateNSView(_ ansicht: ScrollFang, context: Context) {
        ansicht.fangen = { [drehen] e in
            guard !ScrollFang.quer(e) else { return false }
            let weg = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 600 : e.scrollingDeltaY / 50
            if weg != 0 { drehen(weg) }
            return true
        }
    }
}
