import SwiftUI
import TouchDeckKit

extension SQFX {
    /// Grundton je Effektart.
    static func farbe(_ art: Art) -> Color {
        switch art {
        case .hall: Color(hex: 0x2B5C8A)
        case .chorus: Color(hex: 0x1F7A6D)
        case .doppler: Color(hex: 0x7A5A1F)
        case .delay: Color(hex: 0x8A3B2B)
        case .kompressor: Color(hex: 0x4A4F63)
        case .subbass: Color(hex: 0x5B2B7A)
        case .gate: Color(hex: 0x2F6B35)
        case .flanger: Color(hex: 0x1F5F8A)
        case .phaser: Color(hex: 0x6B2F5C)
        case .unbekannt: Color(hex: 0x3A3F4E)
        }
    }
}

/// Gezeichnete Gerätefront je Effektart (eigene Grafik).
struct FXHintergrund: View {
    var art: SQFX.Art

    var body: some View {
        Canvas { ctx, g in
            let flaeche = CGRect(origin: .zero, size: g)
            let farbe = SQFX.farbe(art)
            ctx.fill(Path(flaeche), with: .linearGradient(Gradient(colors: [farbe.opacity(0.75), Color(hex: 0x10121A)]),
                                                          startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
            let strich = GraphicsContext.Shading.color(.white.opacity(0.13))
            func welle(_ mitte: Double, _ hoehe: Double, _ perioden: Double, _ phase: Double) {
                var p = Path()
                for x in stride(from: 0.0, through: g.width, by: 3) {
                    let y = mitte + sin(x / g.width * perioden * 2 * .pi + phase) * hoehe
                    if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.stroke(p, with: strich, lineWidth: 2)
            }
            switch art {
            case .hall: // Raum in Fluchtperspektive mit Bögen
                for i in 0..<9 {
                    let f = pow(0.78, Double(i))
                    let w = g.width * f, h = g.height * 1.5 * f, x = (g.width - w) / 2, y = g.height * 0.62 - h * 0.6
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: y + h))
                    p.addLine(to: CGPoint(x: x, y: y + h * 0.45))
                    p.addQuadCurve(to: CGPoint(x: x + w, y: y + h * 0.45), control: CGPoint(x: g.width / 2, y: y - h * 0.15))
                    p.addLine(to: CGPoint(x: x + w, y: y + h))
                    ctx.stroke(p, with: strich, lineWidth: 2)
                }
            case .delay: // Bandspulen und abklingende Echos
                for x in [g.width * 0.16, g.width * 0.84] {
                    let r = g.height * 0.34, m = CGPoint(x: x, y: g.height * 0.42)
                    for f in [1.0, 0.82, 0.2] {
                        ctx.stroke(Path(ellipseIn: CGRect(x: m.x - r * f, y: m.y - r * f, width: 2 * r * f, height: 2 * r * f)), with: strich, lineWidth: 3)
                    }
                    for n in 0..<3 {
                        let w = Double(n) * 2.094
                        var p = Path()
                        p.move(to: CGPoint(x: m.x + cos(w) * r * 0.2, y: m.y + sin(w) * r * 0.2))
                        p.addLine(to: CGPoint(x: m.x + cos(w) * r * 0.82, y: m.y + sin(w) * r * 0.82))
                        ctx.stroke(p, with: strich, lineWidth: 6)
                    }
                }
                for i in 0..<14 {
                    let h = g.height * 0.5 * pow(0.82, Double(i))
                    let x = g.width * 0.3 + Double(i) * g.width * 0.03
                    ctx.fill(Path(CGRect(x: x, y: g.height - h, width: g.width * 0.008, height: h)), with: strich)
                }
            case .chorus, .flanger, .phaser:
                for i in 0..<6 { welle(g.height * 0.5, g.height * (0.32 - Double(i) * 0.03), art == .phaser ? 4 : 2, Double(i) * 0.55) }
            case .doppler:
                welle(g.height * 0.42, g.height * 0.2, 3, 0)
                welle(g.height * 0.52, g.height * 0.2, 3, 0.7)
                welle(g.height * 0.62, g.height * 0.2, 3, 1.4)
            case .kompressor: // vier Bänder mit Kennlinie
                for (i, c) in [Theme.violett, Theme.cyan, Theme.gruen, Theme.orange].enumerated() {
                    let w = g.width / 4
                    ctx.fill(Path(CGRect(x: w * Double(i), y: g.height * 0.55, width: w - 2, height: g.height * 0.45)), with: .color(c.opacity(0.14)))
                }
                var p = Path()
                p.move(to: CGPoint(x: 0, y: g.height))
                p.addLine(to: CGPoint(x: g.width * 0.5, y: g.height * 0.45))
                p.addLine(to: CGPoint(x: g.width, y: g.height * 0.3))
                ctx.stroke(p, with: strich, lineWidth: 3)
            case .subbass:
                for i in 1..<10 {
                    let r = Double(i) * g.width * 0.06
                    ctx.stroke(Path(ellipseIn: CGRect(x: g.width / 2 - r, y: g.height - r * 0.6, width: 2 * r, height: r * 1.2)), with: strich, lineWidth: 4)
                }
            case .gate:
                for i in 0..<40 {
                    let h = g.height * 0.5 * (i % 10 < 6 ? 0.9 - Double(i % 10) * 0.05 : 0.05)
                    ctx.fill(Path(CGRect(x: Double(i) * g.width / 40, y: g.height - h, width: g.width / 60, height: h)), with: strich)
                }
            case .unbekannt:
                break
            }
            // Schrauben in den Ecken
            for x in [14.0, g.width - 14] {
                for y in [14.0, g.height - 14] {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 6, y: y - 6, width: 12, height: 12)), with: .color(.white.opacity(0.35)))
                    var kreuz = Path()
                    kreuz.move(to: CGPoint(x: x - 4, y: y)); kreuz.addLine(to: CGPoint(x: x + 4, y: y))
                    ctx.stroke(kreuz, with: .color(.black.opacity(0.7)), lineWidth: 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Die acht Wähltasten des FX-Racks mit dem, was das Pult gerade geladen hat.
struct FXWahlReihe: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    @Environment(SQFenster.self) private var fenster
    /// Eigene Belegung; ohne sie alle Plätze des Racks.
    var tasten: [SQAnsichtTaste]?

    var body: some View {
        let liste = tasten?.filter { $0.art == .geraet } ?? (0..<SQFX.plaetze).map { SQAnsichtTaste(art: .geraet, nummer: $0) }
        HStack(spacing: 0.6 * u) {
            ForEach(liste, id: \.self) { t in
                let slot = t.nummer
                let code = sq.fxTyp(slot)
                let an = fenster.fx == slot
                Button { fenster.fxOeffnen(slot) } label: {
                    VStack(spacing: 0) {
                        Text(t.titel ?? "FX \(slot + 1)").schrift(u, 2, .heavy)
                        Text(code.map(SQFX.typName) ?? "–").schrift(u, 1.2).opacity(0.85)
                    }
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 0.4 * u)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Erhaben(radius: 1, farbe: code.map { $0 == 0 ? Color(hex: 0x23262F) : SQFX.farbe(SQFX.art($0)) } ?? Color(hex: 0x2C303D), hoehe: 0.4))
                    .overlay(RoundedRectangle(cornerRadius: u).strokeBorder(.white, lineWidth: an ? 2.5 : 0))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Baustein nur mit den Wähltasten.
struct FXWahlKachel: View {
    @Environment(\.u) private var u
    var kachel: PultKachel

    var body: some View {
        FXWahlReihe(tasten: kachel.sq?.ansichten)
            .padding(0.8 * u)
            .background(Erhaben(radius: 1.4))
    }
}

/// Baustein mit Wähltasten und Gerät, z. B. anstelle der Meterbridge.
struct FXKachel: View {
    @Environment(\.u) private var u
    @Environment(SQFenster.self) private var fenster
    @State private var slot = 0

    var body: some View {
        VStack(spacing: 0.6 * u) {
            HStack(spacing: 0.5 * u) {
                ForEach(0..<SQFX.plaetze, id: \.self) { n in
                    Button { slot = n } label: {
                        Text("FX \(n + 1)").schrift(u, 1.6, .bold)
                            .foregroundStyle(n == slot ? .black : Theme.text)
                            .frame(maxWidth: .infinity, minHeight: 4 * u)
                            .background(Erhaben(radius: 0.8, farbe: n == slot ? Theme.violett : Color(hex: 0x3A3F4E), hoehe: 0.3))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            FXGeraet(slot: slot).id(slot)
        }
        .padding(0.8 * u)
        .background(Erhaben(radius: 1.4))
    }
}

/// Die Front eines Effekts: Typ und Preset vom Pult, darunter seine Regler und der Return.
struct FXGeraet: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var slot: Int

    var body: some View {
        let code = sq.fxTyp(slot)
        let art = code.map(SQFX.art) ?? .unbekannt
        let liste = code.map(SQFX.regler) ?? []
        VStack(spacing: 0.6 * u) {
            HStack(spacing: 1.6 * u) {
                Text(code.map(SQFX.typName) ?? "FX \(slot + 1)").schrift(u, 2.8, .heavy)
                if let p = sq.fxPreset(slot), code != 0 {
                    Text(p).schrift(u, 1.8, .bold).padding(.horizontal, u).padding(.vertical, 0.3 * u)
                        .background(Capsule().fill(.black.opacity(0.6))).foregroundStyle(Theme.cyan)
                }
                Spacer(minLength: 0)
                if code == 35 {
                    Button { _ = sq.tap() } label: {
                        Text("TAP  " + (sq.tempo.map { "\(Int((60000 / Double($0)).rounded())) BPM" } ?? "–")).schrift(u, 1.8, .bold)
                            .padding(.horizontal, 1.6 * u).frame(height: 5 * u)
                            .background(Erhaben(radius: 0.8, farbe: Color(hex: 0x8A3B2B), hoehe: 0.4))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 2 * u)
            if code == nil {
                hinweis("SQ nicht verbunden")
            } else if code == 0 {
                hinweis("Dieser Platz im FX-Rack ist leer.")
            } else {
                let felder = liste.map { feld($0) } + rueckweg
                if liste.isEmpty { hinweis("Die Regler dieses Effekts sind noch nicht am Pult vermessen.") }
                if !felder.isEmpty { RegelRaster(felder: felder) }
            }
        }
        .padding(.vertical, u)
        .padding(.horizontal, u)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FXHintergrund(art: art))
        .clipShape(RoundedRectangle(cornerRadius: 1.6 * u))
        .overlay(RoundedRectangle(cornerRadius: 1.6 * u).strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }

    private func hinweis(_ text: String) -> some View {
        Text(text).schrift(u, 2).foregroundStyle(.white.opacity(0.75)).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func feld(_ r: FXRegler) -> Regelfeld {
        let w = sq.fxWert(slot, r.index)
        let farbe = Color.white
        if r.schalter != nil {
            let an = (w ?? 0) >= 0x8008
            return Regelfeld(id: r.name, titel: r.name, text: w.map(r.text) ?? "–", anteil: w.map { _ in an ? 1 : 0 },
                             farbe: Theme.cyan, an: an, schalten: { sq.fxSetzen(slot, r.index, an ? r.min : r.max) })
        }
        return Regelfeld(id: r.name, titel: r.name, text: w.map(r.text) ?? "–",
                         anteil: w.map { min(max(Double($0 - r.min) / Double(r.max - r.min), 0), 1) }, farbe: farbe,
                         setzen: { a in sq.fxSetzen(slot, r.index, r.min + Int((a * Double(r.max - r.min)).rounded())) },
                         schritt: r.schritt.map { s in { richtung in
                             if let alt = sq.fxWert(slot, r.index) { sq.fxSetzen(slot, r.index, min(max(alt + richtung * s, r.min), r.max)) }
                         } })
    }

    /// Return-Pegel und -Mute; Insert-Effekte haben keinen.
    private var rueckweg: [Regelfeld] {
        guard !sq.fxInsert(slot) else { return [] }
        let k = SQKanal(art: .fxreturn, nummer: slot + 1)
        let pegel = sq.pegel(k), stumm = sq.mute(k)
        return [
            Regelfeld(id: "return", titel: "Return", text: pegel.map { SQPegel.text($0) + " dB" } ?? "–",
                      anteil: pegel.map { Faderweg.weg(SQPegel.db($0)) }, farbe: Theme.cyan,
                      setzen: { a in _ = sq.pegelSetzen(k, SQPegel.wert(Faderweg.db(a))) }),
            Regelfeld(id: "mute", titel: "Return-Mute", text: stumm == true ? "MUTE" : "offen", anteil: stumm.map { $0 ? 1 : 0 },
                      farbe: Theme.rot, an: stumm == true, schalten: { _ = sq.muteUmschalten(k) }),
        ]
    }
}
