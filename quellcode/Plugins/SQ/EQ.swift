import SwiftUI
import TouchDeckKit

/// Der gerechnete Frequenzgang aus PEQ und Hochpass; `gewaehlt` hebt ein Band hervor (4 = Hochpass).
struct EQKurve: View {
    @Environment(SQ.self) private var sq
    var kanal: SQKanal
    var punkte = false
    var gewaehlt = -1

    static let tief = 20.0, hoch = 20000.0, bereich = 15.0
    static let farben: [Color] = [Color(hex: 0xE040FB), Color(hex: 0x26C6DA), Color(hex: 0x4C8DFF), Color(hex: 0xFF5A3C), Theme.gruen]

    static func x(_ f: Double, _ breite: Double) -> Double { breite * log(f / tief) / log(hoch / tief) }
    static func f(_ x: Double, _ breite: Double) -> Double { tief * pow(hoch / tief, min(max(x / breite, 0), 1)) }
    static func y(_ db: Double, _ hoehe: Double) -> Double { hoehe / 2 - min(max(db, -bereich), bereich) / bereich * hoehe / 2 }

    var body: some View {
        let baender = sq.baender(kanal)
        let an = sq.wert(.eqAn, kanal) == 1
        let hpf = sq.wert(.hpfAn, kanal) == 1 ? sq.wert(.hpfFreq, kanal).map(SQKlang.hz) : nil
        Canvas { ctx, g in
            var raster = Path()
            for f in [100.0, 1000, 10000] {
                raster.move(to: CGPoint(x: Self.x(f, g.width), y: 0))
                raster.addLine(to: CGPoint(x: Self.x(f, g.width), y: g.height))
            }
            raster.move(to: CGPoint(x: 0, y: g.height / 2))
            raster.addLine(to: CGPoint(x: g.width, y: g.height / 2))
            ctx.stroke(raster, with: .color(.white.opacity(0.16)), lineWidth: 1)
            guard let baender else { return }
            var linie = Path()
            for i in 0...120 {
                let f = Self.f(Double(i) / 120 * g.width, g.width)
                var db = an ? baender.reduce(0) { $0 + SQKlang.gang($1, bei: f) } : 0
                if let hpf { db += SQKlang.hochpass(hpf, bei: f) }
                let p = CGPoint(x: Double(i) / 120 * g.width, y: Self.y(db, g.height))
                if i == 0 { linie.move(to: p) } else { linie.addLine(to: p) }
            }
            var flaeche = linie
            flaeche.addLine(to: CGPoint(x: g.width, y: g.height / 2))
            flaeche.addLine(to: CGPoint(x: 0, y: g.height / 2))
            ctx.fill(flaeche, with: .color(Theme.orange.opacity(an ? 0.22 : 0.08)))
            ctx.stroke(linie, with: .color(an || hpf != nil ? Theme.orange : Theme.gedimmt), lineWidth: 2)
            guard punkte else { return }
            var marken = baender.map { (CGPoint(x: Self.x($0.hz, g.width), y: Self.y($0.form >= 10 ? 0 : $0.gain, g.height))) }
            if let f = sq.wert(.hpfFreq, kanal).map(SQKlang.hz) { marken.append(CGPoint(x: Self.x(f, g.width), y: g.height - 14)) }
            for (i, p) in marken.enumerated() {
                let r = i == gewaehlt ? 15.0 : 11.0
                let kreis = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.fill(kreis, with: .color(Self.farben[i].opacity(i == gewaehlt ? 0.9 : 0.35)))
                ctx.stroke(kreis, with: .color(Self.farben[i]), lineWidth: 2)
                ctx.draw(Text(["1", "2", "3", "4", "H"][i]).font(.system(size: 12, weight: .bold)).foregroundStyle(.white), at: p)
            }
        }
    }
}

/// EQ im gemeinsamen Fenster: Punkte ziehen (Frequenz und Gain), darunter Güte und Form.
struct EQFeld: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var kanal: SQKanal
    var partner: SQKanal?
    @State private var band = 0
    @State private var gezogen = false
    /// Aus, bis man es will: Das Einschalten stellt die RTA-Quelle am Pult um.
    @AppStorage("eqSpektrum") private var mitSpektrum = false

    /// Beim Stereo-Paar gilt jede Änderung für beide.
    private func setzen(_ p: SQParam, _ wert: Int) {
        for k in [kanal] + (partner.map { [$0] } ?? []) { sq.setzen(p, k, wert) }
    }

    var body: some View {
        VStack(spacing: 1.2 * u) {
            HStack(spacing: 2 * u) {
                if kanal.art == .input {
                    schalter("Spektrum", mitSpektrum, Theme.cyan) { mitSpektrum.toggle() }
                    if mitSpektrum, let hinweis = spektrumHinweis {
                        Text(hinweis).schrift(u, 1.7).foregroundStyle(Theme.gedimmt).lineLimit(1)
                    }
                }
                Spacer()
                if SQParam.hatHPF(kanal.art) {
                    let an = sq.wert(.hpfAn, kanal) == 1
                    schalter("HPF", an, Theme.gruen) { setzen(.hpfAn, an ? 0 : 1) }
                }
                let an = sq.wert(.eqAn, kanal) == 1
                schalter("PEQ", an, Theme.orange) { setzen(.eqAn, an ? 0 : 1) }
            }
            GeometryReader { g in
                EQKurve(kanal: kanal, punkte: true, gewaehlt: band)
                    .background { if mitSpektrum && kanal.art == .input { Spektrum(kanal: kanal) } }
                    .background(Color.black.opacity(0.55))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                        if !gezogen { band = naechstes(d.startLocation, g.size); gezogen = true }
                        // Erst eine echte Bewegung verstellt etwas; Antippen wählt nur aus.
                        guard abs(d.translation.width) + abs(d.translation.height) > 6 else { return }
                        let f = EQKurve.f(d.location.x, g.size.width)
                        if band == 4 {
                            setzen(.hpfFreq, SQKlang.roh(hz: min(max(f, 20), 2000)))
                        } else {
                            setzen(.eqFreq(band), SQKlang.roh(hz: f))
                            let db = (g.size.height / 2 - d.location.y) / (g.size.height / 2) * EQKurve.bereich
                            setzen(.eqGain(band), SQKlang.roh(db: (min(max(db, -15), 15) * 2).rounded() / 2))
                        }
                    }.onEnded { _ in gezogen = false })
            }
            leiste.frame(height: 12 * u)
        }
        // Die Quelle folgt dem gezeigten Kanal; der erste Zustand kommt womöglich erst später.
        .onChange(of: [mitSpektrum ? kanal.nummer : 0, sq.rtaQuelle?.kanal ?? -1], initial: true) {
            if mitSpektrum { sq.rtaSetzen(kanal) }
        }
    }

    private var spektrumHinweis: String? {
        guard let q = sq.rtaQuelle else { return "SQ nicht verbunden" }
        return q.pafl ? "RTA am Pult folgt PAFL – zeigt nicht diesen Kanal" : nil
    }

    private func naechstes(_ p: CGPoint, _ g: CGSize) -> Int {
        var marken = (sq.baender(kanal) ?? []).map {
            CGPoint(x: EQKurve.x($0.hz, g.width), y: EQKurve.y($0.form >= 10 ? 0 : $0.gain, g.height))
        }
        if let f = sq.wert(.hpfFreq, kanal).map(SQKlang.hz) { marken.append(CGPoint(x: EQKurve.x(f, g.width), y: g.height - 14)) }
        return marken.indices.min { hypot(marken[$0].x - p.x, marken[$0].y - p.y) < hypot(marken[$1].x - p.x, marken[$1].y - p.y) } ?? 0
    }

    private var leiste: some View {
        HStack(spacing: 2.4 * u) {
            ForEach(0..<(SQParam.hatHPF(kanal.art) ? 5 : 4), id: \.self) { n in
                schalter(["LF", "LM", "HM", "HF", "HPF"][n], band == n, EQKurve.farben[n]) { band = n }
            }
            Spacer()
            if band == 4 {
                let f = sq.wert(.hpfFreq, kanal).map(SQKlang.hz)
                Text(f.map(SQKlang.frequenz) ?? "–").schrift(u, 3, .bold)
            } else if let b = sq.baender(kanal)?[band] {
                VStack(spacing: 0) {
                    Text(SQKlang.frequenz(b.hz)).schrift(u, 2.6, .bold)
                    Text(b.gain.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))
                        .locale(Locale(identifier: "de_DE"))) + " dB").schrift(u, 2)
                }
                Drehregler(titel: "Güte", text: b.q.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))),
                           anteil: sq.wert(.eqQ(band), kanal).map { Double($0 - 1) / 24 }, farbe: EQKurve.farben[band]) { a in
                    setzen(.eqQ(band), 1 + Int((a * 24).rounded()))
                }
                .frame(width: 13 * u)
                if band == 0 || band == 3 {
                    let formen = band == 0 ? [(6, "Shelf"), (0, "Glocke"), (11, "Hochpass")] : [(0, "Glocke"), (7, "Shelf"), (10, "Tiefpass")]
                    ForEach(formen, id: \.0) { wert, name in
                        schalter(name, b.form == wert, EQKurve.farben[band]) { setzen(.eqForm(band), wert) }
                    }
                }
            }
        }
    }

    private func schalter(_ titel: String, _ an: Bool, _ farbe: Color, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Text(titel).schrift(u, 2.2, .bold)
                .padding(.horizontal, 2 * u).frame(height: 7 * u)
                .background(RoundedRectangle(cornerRadius: 1.4 * u).fill(an ? farbe.opacity(0.85) : .white.opacity(0.09)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Das Spektrum des Pults hinter der Kurve. Fläche = Spitzen, die sofort folgen; Linie = der geglättete Mittelwert.
struct Spektrum: View {
    @Environment(SQ.self) private var sq
    var kanal: SQKanal

    /// Pegelbereich des Bildes in dB der Pult-Meter.
    static let unten = -72.0, oben = 6.0

    var body: some View {
        // Das Pult liefert etwa 25 Werte je Sekunde.
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in
            Canvas { ctx, g in
                // Ohne passende Quelle nichts zeichnen, statt das Spektrum eines anderen Kanals.
                guard let q = sq.rtaQuelle, !q.pafl, q.kanal == kanal.nummer - 1,
                      let mittel = sq.spektrum(), let spitzen = sq.spektrum(spitzen: true) else { return }
                func punkt(_ i: Int, _ db: Double) -> CGPoint {
                    let f = EQKurve.tief * pow(EQKurve.hoch / EQKurve.tief, Double(i) / 30)
                    let anteil = min(max((db - Self.unten) / (Self.oben - Self.unten), 0), 1)
                    return CGPoint(x: EQKurve.x(f, g.width), y: g.height * (1 - anteil))
                }
                var flaeche = Path()
                flaeche.move(to: CGPoint(x: 0, y: g.height))
                for (i, db) in spitzen.enumerated() { flaeche.addLine(to: punkt(i, db)) }
                flaeche.addLine(to: CGPoint(x: g.width, y: g.height))
                ctx.fill(flaeche, with: .color(Theme.cyan.opacity(0.3)))
                var linie = Path()
                linie.addLines(mittel.enumerated().map { punkt($0.offset, $0.element) })
                ctx.stroke(linie, with: .color(Theme.cyan.opacity(0.6)), lineWidth: 1)
            }
        }
    }
}
