import SwiftUI

/// Nebelverlauf und Sternenfeld. Nur wenige Sterne funkeln.
struct Hintergrund: View {
    var animiert: Bool

    fileprivate struct Stern {
        var x, y, radius, deckkraft, phase: Double
    }

    private static let sterne: [Stern] = {
        var zufall = Zufall(seed: 7)
        return (0..<190).map { _ in
            Stern(x: zufall.naechste(), y: zufall.naechste(), radius: [0.6, 0.6, 0.8, 1, 1.6][Int(zufall.naechste() * 5)],
                  deckkraft: 0.16 + zufall.naechste() * 0.54, phase: zufall.naechste() * .pi * 2)
        }
    }()

    var body: some View {
        ZStack {
            Theme.hintergrund
            GeometryReader { g in
                nebel(Color(hex: 0x2A1260), UnitPoint(x: 0.2, y: 0), g.size)
                nebel(Color(hex: 0x063B5C), UnitPoint(x: 0.7, y: 1), g.size)
            }
            sterne(Self.sterne.dropFirst(animiert ? 30 : 0))
            if animiert {
                Funkelsterne(sterne: Array(Self.sterne.prefix(30))).allowsHitTesting(false)
            }
        }
    }

    private func nebel(_ farbe: Color, _ mitte: UnitPoint, _ groesse: CGSize) -> some View {
        EllipticalGradient(colors: [farbe, farbe.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: groesse.width * 1.1, height: groesse.height * 1.4)
            .position(x: groesse.width * mitte.x, y: groesse.height * mitte.y)
    }

    private func sterne(_ liste: some Collection<Stern>) -> some View {
        Canvas { ctx, groesse in
            for s in liste {
                let rechteck = CGRect(x: s.x * groesse.width - s.radius, y: s.y * groesse.height - s.radius,
                                      width: s.radius * 2, height: s.radius * 2)
                ctx.fill(Path(ellipseIn: rechteck), with: .color(.white.opacity(s.deckkraft)))
            }
        }
    }

    private struct Zufall {
        var seed: UInt64
        mutating func naechste() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
    }
}

/// Funkeln in wenigen Schritten je Sekunde. Eine fortlaufende Animation ließe den Mac das ganze Fenster
/// sechzigmal je Sekunde neu zusammensetzen; das kostete rund 30 % GPU-Zeit.
private struct Funkelsterne: NSViewRepresentable {
    var sterne: [Hintergrund.Stern]

    func makeNSView(context: Context) -> Ansicht { Ansicht(sterne: sterne) }
    func updateNSView(_ view: Ansicht, context: Context) {}

    final class Ansicht: NSView {
        private let sterne: [Hintergrund.Stern]
        private var punkte: [CALayer] = []
        private var takt: Timer?

        init(sterne: [Hintergrund.Stern]) {
            self.sterne = sterne
            super.init(frame: .zero)
            wantsLayer = true
            for s in sterne {
                let punkt = CALayer()
                punkt.backgroundColor = .white
                punkt.bounds = CGRect(x: 0, y: 0, width: s.radius * 2, height: s.radius * 2)
                punkt.cornerRadius = s.radius
                punkt.opacity = Float(s.deckkraft)
                layer?.addSublayer(punkt)
                punkte.append(punkt)
            }
        }

        required init?(coder: NSCoder) { nil }

        override var isFlipped: Bool { true }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (s, punkt) in zip(sterne, punkte) {
                punkt.position = CGPoint(x: s.x * bounds.width, y: s.y * bounds.height)
            }
            CATransaction.commit()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            takt?.invalidate()
            takt = nil
            guard window != nil else { return }
            let neu = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.funkeln() }
            }
            neu.tolerance = 0.05
            RunLoop.main.add(neu, forMode: .common)
            takt = neu
        }

        private func funkeln() {
            guard window?.occlusionState.contains(.visible) == true else { return }
            // Eine Welle dauert 7 s, je Stern versetzt.
            let zeit = CACurrentMediaTime() * 2 * .pi / 7
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (s, punkt) in zip(sterne, punkte) {
                let welle = (1 - cos(zeit + s.phase)) / 2
                punkt.opacity = Float(s.deckkraft * 0.1 + (min(s.deckkraft * 1.2, 1) - s.deckkraft * 0.1) * welle)
            }
            CATransaction.commit()
        }
    }
}
