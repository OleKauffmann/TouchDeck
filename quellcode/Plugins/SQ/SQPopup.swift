import Observation
import SwiftUI
import TouchDeckKit

/// Was gerade im großen Fenster liegt: ein Kanal (EQ, Gate, Comp) oder ein Effekt aus dem FX-Rack.
@MainActor @Observable
final class SQFenster {
    enum Reiter: String { case eq = "EQ", gate = "Gate", comp = "Comp" }

    private(set) var kanal: SQKanal?
    private(set) var partner: SQKanal?
    var reiter = Reiter.eq
    /// Platz im FX-Rack, 0…7.
    private(set) var fx: Int?
    private var letzter = 0
    /// Oben an der Stelle der Meterbridge statt über alles.
    var oben = UserDefaults.standard.bool(forKey: "popupOben") {
        didSet { UserDefaults.standard.set(oben, forKey: "popupOben") }
    }

    var offen: Bool { kanal != nil || fx != nil }

    func oeffnen(_ k: SQKanal, partner: SQKanal?, _ reiter: Reiter) {
        kanal = SQKanal(art: k.art, nummer: k.nummer)
        self.partner = partner.map { SQKanal(art: $0.art, nummer: $0.nummer) }
        self.reiter = reiter
        fx = nil
    }

    func fxOeffnen(_ slot: Int? = nil) {
        letzter = min(max(slot ?? letzter, 0), SQFX.plaetze - 1)
        fx = letzter
        kanal = nil
        partner = nil
    }

    func schliessen() {
        kanal = nil
        partner = nil
        fx = nil
    }
}

/// Rahmen und Kopfzeile des großen Fensters.
struct SQPopup: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    @Environment(SQFenster.self) private var fenster

    var body: some View {
        VStack(spacing: 1.2 * u) {
            HStack(spacing: u) {
                if let k = fenster.kanal {
                    Text(name(k)).schrift(u, 3, .heavy).lineLimit(1).minimumScaleFactor(0.5)
                    Spacer(minLength: u)
                    ForEach(reiter(k), id: \.self) { r in
                        knopf(r.rawValue, an: fenster.reiter == r, Theme.cyan) { fenster.reiter = r }
                    }
                } else if fenster.fx != nil {
                    FXWahlReihe()
                }
                Spacer(minLength: u)
                knopf(fenster.oben ? "Groß" : "Oben", an: false, Theme.cyan) { fenster.oben.toggle() }
                knopf("Fertig", an: true, Theme.cyan) { fenster.schliessen() }
            }
            .frame(height: 7 * u)
            inhalt
        }
        .padding(1.6 * u)
        .background(RoundedRectangle(cornerRadius: 3 * u).fill(Color(hex: 0x14161F)))
        .overlay(RoundedRectangle(cornerRadius: 3 * u).strokeBorder((fenster.fx != nil ? Theme.violett : Theme.orange).opacity(0.7), lineWidth: 1))
        // Nichts dahinter darf den Finger abbekommen.
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    @ViewBuilder private var inhalt: some View {
        if let k = fenster.kanal {
            switch reiter(k).contains(fenster.reiter) ? fenster.reiter : .eq {
            case .eq where SQParam.hatEQ(k.art): EQFeld(kanal: k, partner: fenster.partner).id(k)
            case .eq: hinweis("Dieser Kanal hat keinen EQ.")
            case .gate: DynFeld(kanal: k, partner: fenster.partner, gate: true).id(k)
            case .comp: DynFeld(kanal: k, partner: fenster.partner, gate: false).id(k)
            }
        } else if let slot = fenster.fx {
            FXGeraet(slot: slot).id(slot)
        }
    }

    private func reiter(_ k: SQKanal) -> [SQFenster.Reiter] {
        [.eq] + (SQDyn.hatGate(k.art) ? [.gate] : []) + (SQDyn.hatComp(k.art) ? [.comp] : [])
    }

    private func name(_ k: SQKanal) -> String {
        let erster = sq.name(k.art, k.nummer)
        return fenster.partner.map { SQ.paarName(erster, sq.name($0.art, $0.nummer)) } ?? erster
    }

    private func hinweis(_ text: String) -> some View {
        Text(text).schrift(u, 2.4).foregroundStyle(Theme.gedimmt).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func knopf(_ titel: String, an: Bool, _ farbe: Color, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Text(titel).schrift(u, 2.2, .bold).lineLimit(1)
                .padding(.horizontal, 2 * u).frame(height: 6.4 * u)
                .background(RoundedRectangle(cornerRadius: 1.4 * u).fill(an ? farbe.opacity(0.85) : .white.opacity(0.09)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Ein Bedienelement im Raster: Drehknopf oder Schalter.
struct Regelfeld: Identifiable {
    var id: String
    var titel: String
    var text: String
    /// 0…1; `nil`: unbekannt, nicht verstellbar.
    var anteil: Double?
    var farbe: Color
    /// Schalter: an oder aus; `nil` bei Drehknöpfen.
    var an: Bool?
    var setzen: (Double) -> Void = { _ in }
    var schalten: () -> Void = {}
    /// Feinschritt nach unten (−1) oder oben (+1).
    var schritt: ((Int) -> Void)?
}

/// Verteilt die Bedienelemente so, dass alle in die Fläche passen und möglichst groß sind.
struct RegelRaster: View {
    @Environment(\.u) private var u
    var felder: [Regelfeld]

    var body: some View {
        GeometryReader { g in
            let (spalten, groesse) = aufteilung(g.size)
            let zeilen = max(1, (felder.count + spalten - 1) / spalten)
            VStack(spacing: 0) {
                ForEach(0..<zeilen, id: \.self) { z in
                    HStack(spacing: 0) {
                        ForEach(0..<spalten, id: \.self) { s in
                            let i = z * spalten + s
                            Group {
                                if i < felder.count { feld(felder[i], groesse) } else { Color.clear }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
    }

    /// Spaltenzahl mit dem größten Knopf; unter jedem Knopf stehen Name und Wert.
    private func aufteilung(_ flaeche: CGSize) -> (Int, CGFloat) {
        var beste = (spalten: 1, groesse: CGFloat(0))
        for spalten in 1...max(felder.count, 1) {
            let zeilen = (felder.count + spalten - 1) / spalten
            let g = min(flaeche.width / CGFloat(spalten) - 2 * u, flaeche.height / CGFloat(max(zeilen, 1)) - 7 * u)
            if g > beste.groesse { beste = (spalten, g) }
        }
        return (beste.spalten, min(max(beste.groesse / u, 3), 17))
    }

    @ViewBuilder private func feld(_ f: Regelfeld, _ groesse: CGFloat) -> some View {
        if let an = f.an {
            Button(action: f.schalten) {
                VStack(spacing: 0.4 * u) {
                    Text(f.titel).schrift(u, 1.6, .bold).foregroundStyle(.white.opacity(0.8))
                    Text(f.anteil == nil ? "–" : f.text).schrift(u, 1.9, .heavy).foregroundStyle(an ? .black : Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 5.4 * u)
                        .background(Erhaben(radius: 0.8, farbe: an ? f.farbe : Color(hex: 0x3A3F4E), hoehe: 0.4))
                }
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: (groesse + 4) * u)
                .padding(.horizontal, 0.6 * u)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(f.anteil == nil)
        } else {
            HStack(spacing: 0.4 * u) {
                if let schritt = f.schritt { fein("−") { schritt(-1) } }
                Drehregler(titel: f.titel, text: f.anteil == nil ? "–" : f.text, anteil: f.anteil, farbe: f.farbe,
                           groesse: f.schritt == nil ? groesse : max(groesse - 3, 3), setzen: f.setzen)
                if let schritt = f.schritt { fein("+") { schritt(1) } }
            }
        }
    }

    private func fein(_ zeichen: String, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Text(zeichen).schrift(u, 2.4, .bold)
                .frame(width: 3.6 * u, height: 4.6 * u)
                .background(Erhaben(radius: 0.7, hoehe: 0.3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Gate oder Kompressor eines Kanals, bei Eingängen mit Anzeige der Absenkung.
struct DynFeld: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var kanal: SQKanal
    var partner: SQKanal?
    var gate: Bool

    var body: some View {
        if !gate && sq.ducker(kanal) {
            Text("Auf diesem Kanal ist der Ducker geladen; der wird hier noch nicht eingestellt.")
                .schrift(u, 2.2).foregroundStyle(Theme.gedimmt).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(spacing: 2 * u) {
                RegelRaster(felder: felder)
                if kanal.art == .input { absenkung }
            }
        }
    }

    private var absenkung: some View {
        // Die Anzeige rechnet auch bei ausgeschaltetem Gate weiter; dann wird sie nicht gezeigt.
        let an = sq.wert(.dyn(gate ? .gateAn : .compAn), kanal) == 1
        return TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let db = an ? sq.reduktion(kanal, gate: gate) : 0
            VStack(spacing: 0.6 * u) {
                Text("GR").schrift(u, 1.6, .bold)
                GeometryReader { g in
                    ZStack(alignment: .top) {
                        Vertieft(radius: 0.6, farbe: .black)
                        Rectangle().fill(Theme.orange)
                            .frame(height: g.size.height * min(max(-(db ?? 0) / (gate ? 60 : 24), 0), 1))
                    }
                }
                Text(db.map { "\(Int($0.rounded())) dB" } ?? "–").schrift(u, 1.6).lineLimit(1)
            }
            .frame(width: 6 * u)
        }
    }

    private func setzen(_ d: SQDyn, _ wert: Int) {
        for k in [kanal] + (partner.map { [$0] } ?? []) { sq.setzen(.dyn(d), k, wert) }
    }

    private func knopf(_ d: SQDyn, _ titel: String, _ text: (Int) -> String) -> Regelfeld {
        let w = sq.wert(.dyn(d), kanal), b = d.bereich
        return Regelfeld(id: titel, titel: titel, text: w.map(text) ?? "–",
                         anteil: w.map { min(max(Double($0 - b.lowerBound) / Double(b.count - 1), 0), 1) },
                         farbe: gate ? Theme.gate : Theme.orange,
                         setzen: { a in setzen(d, b.lowerBound + Int((a * Double(b.count - 1)).rounded())) })
    }

    private func schalter(_ d: SQDyn, _ titel: String, _ aus: String, _ an: String) -> Regelfeld {
        let w = sq.wert(.dyn(d), kanal)
        return Regelfeld(id: titel, titel: titel, text: w == 1 ? an : aus, anteil: w.map(Double.init),
                         farbe: gate ? Theme.gate : Theme.orange, an: w == 1, schalten: { setzen(d, w == 1 ? 0 : 1) })
    }

    private var felder: [Regelfeld] {
        let de = Locale(identifier: "de_DE")
        func db(_ roh: Int) -> String { SQKlang.db(roh).formatted(.number.precision(.fractionLength(1)).locale(de)) + " dB" }
        func zeit(_ roh: Int) -> String {
            let ms = SQDyn.ms(roh)
            return ms >= 1000 ? (ms / 1000).formatted(.number.precision(.fractionLength(2)).locale(de)) + " s"
                : ms < 1 ? "\(Int((ms * 1000).rounded())) µs"
                : ms.formatted(.number.precision(.fractionLength(ms < 10 ? 1 : 0)).locale(de)) + " ms"
        }
        if gate {
            return [schalter(.gateAn, "Gate", "Aus", "Ein"), knopf(.gateThr, "Threshold", db), knopf(.gateDepth, "Depth", db),
                    knopf(.gateAttack, "Attack", zeit), knopf(.gateHold, "Hold", zeit), knopf(.gateRelease, "Release", zeit)]
        }
        return [schalter(.compAn, "Kompressor", "Aus", "Ein"), knopf(.compThr, "Threshold", db),
                knopf(.compRatio, "Ratio") { SQDyn.ratios[min(max($0, 0), 40)] + ":1" }, knopf(.compGain, "Gain", db),
                knopf(.compAttack, "Attack", zeit), knopf(.compRelease, "Release", zeit),
                schalter(.compKnee, "Knee", "Hart", "Weich"), schalter(.compRMS, "Detektor", "Peak", "RMS")]
    }
}
