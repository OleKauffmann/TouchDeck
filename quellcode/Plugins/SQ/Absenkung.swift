import AppKit
import SwiftUI
import TouchDeckKit

/// Wie stark Gate (violett) oder Kompressor (orange) gerade absenken: Balken von oben nach unten.
struct Absenkung: NSViewRepresentable {
    var sq: SQ
    var kanal: SQKanal
    var gate: Bool
    /// Beim Stereo-Paar zählt die stärkere Absenkung.
    var partner: SQKanal?
    /// Von rechts nach links statt von oben nach unten.
    var quer = false

    func makeNSView(context: Context) -> AbsenkungsAnsicht { AbsenkungsAnsicht() }

    func updateNSView(_ ansicht: AbsenkungsAnsicht, context: Context) {
        ansicht.farbe = gate ? NSColor(Theme.gate) : .systemOrange
        ansicht.quer = quer
        let kanaele = [kanal] + (partner.map { [$0] } ?? [])
        ansicht.lesen = { [sq, gate] in Self.anteil(kanaele.compactMap { sq.reduktion($0, gate: gate) }.min() ?? 0, gate: gate) }
    }

    /// Voller Balken bei 40 dB (Gate) bzw. 12 dB (Kompressor); die Wurzel macht auch 1 dB sichtbar.
    static func anteil(_ db: Double, gate: Bool) -> Double {
        min(max(-db / (gate ? 40 : 12), 0), 1).squareRoot()
    }
}

final class AbsenkungsAnsicht: NSView, Getaktet {
    var lesen: (() -> Double)?
    var quer = false
    var farbe = NSColor.systemOrange {
        didSet { balken.backgroundColor = farbe.cgColor }
    }
    private let balken = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(balken)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        if window != nil { Takt.anmelden(self) } else { Takt.abmelden(self) }
    }

    override func layout() {
        super.layout()
        zeichnen()
    }

    func zeichnen() {
        let a = lesen?() ?? 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        balken.frame = quer ? CGRect(x: bounds.width * (1 - a), y: 0, width: bounds.width * a, height: bounds.height)
            : CGRect(x: 0, y: bounds.height * (1 - a), width: bounds.width, height: bounds.height * a)
        CATransaction.commit()
    }
}

extension SQ {
    /// Ob Gate bzw. Kompressor eingeschaltet ist und eine Absenkung gemessen werden kann.
    func absenktGerade(_ k: SQKanal, gate: Bool) -> Bool {
        k.art == .input && wert(.dyn(gate ? .gateAn : .compAn), k) == 1
    }
}

/// Senkrecht neben den Pegeln: je eingeschalteter Einheit ein Balken mit Buchstaben, auch wenn gerade nichts abgesenkt wird.
struct AbsenkungsSpalte: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var kanaele: [SQKanal]
    /// Welche Einheiten: `true` = Gate, `false` = Kompressor.
    var einheiten = [true, false]

    var body: some View {
        HStack(spacing: 0.3 * u) {
            ForEach(einheiten, id: \.self) { gate in
                let an = kanaele.map { SQKanal(art: $0.art, nummer: $0.nummer) }.filter { sq.absenktGerade($0, gate: gate) }
                if let erster = an.first {
                    VStack(spacing: 0.3 * u) {
                        ZStack {
                            Vertieft(radius: 0.4, farbe: .black)
                            Absenkung(sq: sq, kanal: erster, gate: gate, partner: an.dropFirst().first)
                                .id("\(erster.nummer)-\(gate)")
                                .padding(0.2 * u)
                        }
                        Text(gate ? "G" : "C").schrift(u, 1.2, .heavy).foregroundStyle(gate ? Theme.gate : Theme.orange)
                    }
                    .frame(width: 1.1 * u)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Das Gate auf Tasten: quer unter der Beschriftung, damit es neben Pegel und Kompressor Platz hat.
struct SQGateZeile: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var kanaele: [SQKanal]

    var body: some View {
        let an = kanaele.map { SQKanal(art: $0.art, nummer: $0.nummer) }.filter { sq.absenktGerade($0, gate: true) }
        if let erster = an.first {
            HStack(spacing: 0.4 * u) {
                Text("G").schrift(u, 1.2, .heavy).foregroundStyle(Theme.gate)
                Absenkung(sq: sq, kanal: erster, gate: true, partner: an.dropFirst().first, quer: true)
                    .id(erster.nummer)
                    .padding(0.15 * u)
                    .background(Vertieft(radius: 0.3, farbe: .black))
                    .frame(height: 1.1 * u)
            }
            .allowsHitTesting(false)
        }
    }
}
