import AppKit
import SwiftUI

/// Kanalzug wie im Mischpult: Name, EQ-Bild, Gain und Pan, Fader mit Pegelanzeige daneben, dB-Wert und Mute.
struct FaderKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    @Environment(SQFenster.self) private var fenster
    @Environment(SQAnsicht.self) private var ansicht
    var kachel: Kachel

    var body: some View {
        let regler = sq.aufgeloest(kachel.sq ?? SQRegler())
        // Ohne festes Ziel folgt der Zug der gewählten Ansicht.
        let k = ansicht.kanal(regler)
        let farbe = SQFarbe.von(sq, k.art, k.nummer, wahl: kachel.farbe)
        let stumm = sq.mute(k) == true
        let partner = regler.paar.map { SQKanal(art: k.art, nummer: $0, aux: k.aux) }
        let titel = kachel.titel ?? (regler.gewaehlt == true ? sq.wahlTitel : nil) ?? partner.map { SQ.paarName(sq.name(k.art, k.nummer), sq.name($0.art, $0.nummer)) } ?? sq.name(k.art, k.nummer)
        let beide = [k] + (partner.map { [$0] } ?? [])
        GeometryReader { g in
            // Kleine Züge zeigen nur, was lesbar bleibt.
            let hoch = g.size.height > 45 * u
            let schmal = g.size.width < 14 * u
            let eng = g.size.width < 11 * u
            // Ab hier muss alles verkleinert werden.
            let winzig = g.size.width < 7.5 * u
            VStack(spacing: (schmal ? 0.7 : 1) * u) {
                VStack(spacing: 0) {
                    // Ohne eigenen Namen reicht im schmalen Zug die Nummer.
                    Text(winzig && titel == "\(k.art.name) \(k.nummer)" ? "\(k.nummer)" : titel).schrift(u, winzig ? 1.4 : eng ? 1.8 : 2.2, .heavy)
                        .foregroundStyle(.white).shadow(color: .black.opacity(0.9), radius: 1, y: 1)
                    if k.aux > 0 {
                        let zu = sq.sendAn(k) == false
                        Text("› " + sq.zielName(k.aux) + (zu ? " · aus" : "")).schrift(u, 1.4, .bold)
                            .foregroundStyle(zu ? .white.opacity(0.5) : .white)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, (winzig ? 0.15 : 0.4) * u)
                .frame(maxWidth: .infinity, minHeight: 5 * u)
                .background(Vertieft(farbe: farbe.opacity(0.55)))
                .overlay(Glanz())
                if regler.eq && SQParam.hatEQ(k.art) && hoch {
                    Button { fenster.oeffnen(k, partner: partner, .eq) } label: {
                        EQKurve(kanal: k)
                            .frame(height: (schmal ? 6 : 10) * u)
                            .background(Vertieft())
                            .overlay(Glanz())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if hoch && regler.eq { dynamik(k, partner, schmal: schmal) }
                if hoch { knoepfe(regler, k, partner, farbe, schmal: schmal, eng: eng, knopf: min(4.8, max(2.5, g.size.width / u - 1))) }
                if k.art.hatPegel {
                    Fader(regler: regler, schmal: schmal, k: k, partner: partner, farbe: k.aux > 0 ? SQAnsicht.farbe(k.aux) : farbe)
                        .id(k)
                } else {
                    Spacer(minLength: 0)
                }
                if regler.selTaste == true {
                    let ich = SQTaste(funktion: .waehlen, art: k.art, nummer: k.nummer, zweiter: partner?.nummer)
                    kleineTaste("SEL", sq.istGewaehlt(ich), Theme.cyan, schmal: schmal) { sq.waehlen(ich) }
                }
                if regler.sendsTaste == true, let mix = SQAnsicht.mix(k) {
                    kleineTaste(schmal ? "SOF" : "SENDS", ansicht.ziel == mix && mix > 0, SQAnsicht.farbe(mix), schmal: schmal) { ansicht.umschalten(mix) }
                }
                if regler.mute {
                    Button { sq.muteUmschalten(beide) } label: {
                        Text(k.art == .lr || schmal ? "MUTE" : "\(k.nummer)\(partner.map { "/\($0.nummer)" } ?? "")  MUTE").schrift(u, winzig ? 1.3 : 2, .bold).lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(stumm ? .white : Theme.gedimmt)
                            .frame(maxWidth: .infinity, minHeight: (schmal ? 5.4 : 6.4) * u)
                            .background(Erhaben(radius: 1, farbe: stumm ? Color(hex: 0xFF4D1C) : Color(hex: 0x3A3F4E)))
                            .shadow(color: stumm ? Color(hex: 0xFF4D1C, alpha: 0.8) : .clear, radius: 1.2 * u)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding((winzig ? 0.25 : schmal ? 0.5 : 0.9) * u)
        }
        .background(Erhaben(radius: 1.4))
    }

    private func kleineTaste(_ titel: String, _ an: Bool, _ farbe: Color, schmal: Bool, _ tun: @escaping () -> Void) -> some View {
        Button { if !Sperre.aktiv { tun() } } label: {
            Text(titel).schrift(u, schmal ? 1.3 : 1.6, .bold).lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(an ? .black : Theme.gedimmt)
                .frame(maxWidth: .infinity, minHeight: (schmal ? 3.6 : 4.4) * u)
                .background(Erhaben(radius: 0.8, farbe: an ? farbe : Color(hex: 0x2C303D), hoehe: 0.3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Gate und Kompressor: leuchtet, wenn eingeschaltet; Antippen öffnet die Regler.
    @ViewBuilder private func dynamik(_ k: SQKanal, _ partner: SQKanal?, schmal: Bool) -> some View {
        let gate = SQDyn.hatGate(k.art), comp = SQDyn.hatComp(k.art)
        if gate || comp {
            HStack(spacing: 0.4 * u) {
                if gate { dynTaste(schmal ? "G" : "GATE", .gate, sq.wert(.dyn(.gateAn), k) == 1, Theme.gate, k, partner) }
                if comp { dynTaste(schmal ? "C" : "COMP", .comp, sq.wert(.dyn(.compAn), k) == 1, Theme.orange, k, partner) }
            }
        }
    }

    private func dynTaste(_ titel: String, _ reiter: SQFenster.Reiter, _ an: Bool, _ farbe: Color, _ k: SQKanal, _ partner: SQKanal?) -> some View {
        Button { fenster.oeffnen(k, partner: partner, reiter) } label: {
            Text(titel).schrift(u, 1.3, .bold).lineLimit(1)
                .foregroundStyle(an ? .black : Theme.gedimmt)
                .frame(maxWidth: .infinity, minHeight: 3.6 * u)
                .background(Erhaben(radius: 0.7, farbe: an ? farbe : Color(hex: 0x2C303D), hoehe: 0.3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func knoepfe(_ regler: SQRegler, _ k: SQKanal, _ partner: SQKanal?, _ farbe: Color, schmal: Bool, eng: Bool, knopf: CGFloat) -> some View {
        let gain = regler.gain && k.art == .input
        // Pan nur zum Hauptweg; die Monitorwege sind meist mono.
        let pan = regler.pan && partner == nil && k.art != .lr && k.art != .dca && k.aux == 0
        if gain || pan {
            // In sehr schmalen Zügen stehen die Knöpfe untereinander.
            let lage = eng ? AnyLayout(VStackLayout(spacing: 0.4 * u)) : AnyLayout(HStackLayout(spacing: 0.4 * u))
            lage {
                if gain {
                    let w = sq.wert(.gain, k)
                    // Bereich wie im Plugin: 5 bis 60 dB.
                    Drehregler(titel: "Gain", text: w.map { "\(Int(SQKlang.db($0).rounded()))" } ?? "–",
                               anteil: regler.gesperrt ? nil : w.map { min(max((SQKlang.db($0) - 5) / 55, 0), 1) },
                               farbe: Color(hex: 0xFF4D1C), groesse: eng ? knopf : schmal ? 4.6 : 7, kurz: eng) { a in
                        for z in [k] + (partner.map { [$0] } ?? []) { sq.setzen(.gain, z, SQKlang.roh(db: (5 + a * 55).rounded())) }
                    }
                }
                if pan {
                    let w = sq.wert(.pan(aux: k.aux), k)
                    let text = w.map { $0 == 37 ? "Mitte" : $0 < 37 ? "L \((37 - $0) * 100 / 37)" : "R \(($0 - 37) * 100 / 37)" } ?? "–"
                    Drehregler(titel: "Pan", text: text, anteil: regler.gesperrt ? nil : w.map { Double($0) / 74 },
                               farbe: farbe, mitte: true, groesse: eng ? knopf : schmal ? 4.6 : 7, kurz: eng) { a in sq.setzen(.pan(aux: k.aux), k, Int((a * 74).rounded())) }
                }
            }
        }
    }
}

/// Faderkappe mit Griffrillen und farbiger Mittellinie.
struct Faderkappe: View {
    @Environment(\.u) private var u
    var farbe: Color

    var body: some View {
        ZStack {
            Erhaben(radius: 0.8, farbe: Color(hex: 0x5B6272), hoehe: 1)
            VStack(spacing: 0.55 * u) {
                rille; rille
                Rectangle().fill(farbe).frame(height: 0.55 * u).shadow(color: farbe, radius: 0.5 * u)
                rille; rille
            }
            .padding(.horizontal, 0.5 * u)
        }
    }

    private var rille: some View {
        VStack(spacing: 0) {
            Color.black.opacity(0.55).frame(height: 1)
            Color.white.opacity(0.28).frame(height: 1)
        }
    }
}

/// Eigene Wahl, sonst die Kanalfarbe vom Pult; Schwarz wäre auf dunklem Grund unsichtbar.
@MainActor
enum SQFarbe {
    static func von(_ sq: SQ, _ art: SQArt, _ nummer: Int, wahl: String?) -> Color {
        if let wahl { return Theme.farbe(wahl) }
        return sq.farbe(art, nummer).flatMap { $0 == 0 ? nil : Color(hex: $0) } ?? Theme.cyan
    }
}

/// Pegel vieler Kanäle in einer Zeile: die Abschnitte (Layer vom Pult oder eigene Bereiche) nebeneinander.
struct MeterbridgeKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    @Environment(LayoutEditor.self) private var editor
    @Environment(SQZuweisung.self) private var zuweisung
    @Environment(SQAnsicht.self) private var ansicht
    @Environment(\.bausteinID) private var id
    var kachel: Kachel
    /// Abschnitt, dessen Layer gerade gewählt wird.
    @State private var wahl: Int?

    var body: some View {
        let regler = kachel.sq ?? SQRegler()
        // Auf Wunsch zeigt die Meterbridge den Layer, den die Layer-Tasten wählen.
        let bereiche = regler.folgtLayer == true && !editor.aktiv ? ansicht.ebene.map { [SQBereich(ebene: $0)] } ?? regler.bereiche : regler.bereiche
        // Je Layer eine Platte, wie die Kanalzüge darunter.
        HStack(spacing: 0.5 * u) {
            ForEach(bereiche.indices, id: \.self) { i in
                gruppe(bereiche[i], i)
                    .padding(0.8 * u)
                    .frame(maxHeight: .infinity)
                    .background(Erhaben(radius: 1.4))
            }
        }
    }

    private func gruppe(_ bereich: SQBereich, _ nummer: Int) -> some View {
        // DCA und Mute-Gruppen haben kein Signal.
        let kanaele = bereich.kanaele(sq).filter { $0.art != .dca && $0.art != .mutegroup }
        // Ein Layer hat 16 Plätze; so sind beide Hälften gleich breit.
        let plaetze = bereich.ebene == nil ? max(kanaele.count, 1) : max(kanaele.count, 16)
        let layer = bereich.ebene.map { "Layer " + SQLayer.namen[min(max($0, 0), 5)] }
        let titel = layer ?? (bereich.wahl != nil ? "Auswahl" : "\(bereich.art.name) \(bereich.von)–\(bereich.bis)")
        return VStack(spacing: 0.4 * u) {
            kopf(titel, bereich.ebene, nummer)
            HStack(spacing: 0.2 * u) {
                ForEach(0..<plaetze, id: \.self) { i in
                    let k = i < kanaele.count ? kanaele[i] : nil
                    VStack(spacing: 0.3 * u) {
                        ZStack {
                            Vertieft(radius: 0.4, farbe: .black)
                            if let k { Pegel(sq: sq, kanal: k, glatt: true).padding(0.2 * u).id(k) }
                        }
                        .frame(maxWidth: 4 * u)
                        // Hochkant, damit der Name auch in schmalen Spalten lesbar bleibt.
                        Text(k.map { sq.name($0.art, $0.nummer) } ?? " ").schrift(u, 1.4, .bold)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: 7 * u, alignment: .leading)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 1.8 * u, height: 7 * u)
                        Capsule().fill(k.map { SQFarbe.von(sq, $0.art, $0.nummer, wahl: kachel.farbe) } ?? .clear).frame(height: 0.5 * u)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .overlay {
                if kanaele.isEmpty {
                    Text(!sq.verbunden ? "–" : layer.map { $0 + " ist am Pult leer" } ?? "leer")
                        .schrift(u, 1.6, .bold).foregroundStyle(Theme.gedimmt)
                        .padding(.horizontal, u).background(Capsule().fill(.black.opacity(0.85)))
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Antippen zeigt die Layer A–F (beim Bearbeiten auch „Einzeln“), ein weiterer Tipp übernimmt.
    @ViewBuilder private func kopf(_ titel: String, _ ebene: Int?, _ nummer: Int) -> some View {
        if wahl == nummer {
            HStack(spacing: 0.4 * u) {
                ForEach(0..<SQLayer.namen.count, id: \.self) { n in
                    Button {
                        editor.layerSetzen(id, abschnitt: nummer, ebene: n)
                        wahl = nil
                    } label: {
                        Text(SQLayer.namen[n]).schrift(u, 2.2, .bold)
                            .foregroundStyle(n == ebene ? .black : Theme.text)
                            .frame(maxWidth: .infinity, minHeight: 5 * u)
                            .background(Erhaben(radius: 0.8, farbe: n == ebene ? Theme.cyan : Color(hex: 0x3A3F4E), hoehe: 0.4))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if editor.aktiv { Button {
                    editor.einzeln(id, abschnitt: nummer, sq: sq)
                    zuweisung.bruecke = id
                    zuweisung.abschnitt = nummer
                    zuweisung.bank = nil
                    wahl = nil
                } label: {
                    Text("Einzeln").schrift(u, 1.8, .bold).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, minHeight: 5 * u)
                        .background(Erhaben(radius: 0.8, farbe: ebene == nil ? Theme.cyan : Color(hex: 0x3A3F4E), hoehe: 0.4))
                        .foregroundStyle(ebene == nil ? .black : Theme.text)
                        .layoutPriority(1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain) }
            }
        } else {
            Button { wahl = nummer } label: {
                Text(titel + " ▾").schrift(u, 1.8, .bold).foregroundStyle(Theme.cyan)
                    .frame(maxWidth: .infinity, minHeight: 3.4 * u)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Welchen Weg die Fader gerade zeigen.
@MainActor @Observable
final class SQAnsicht {
    var ziel = 0
    /// Gewählter Layer; `nil`: Faderbank und Meterbridge zeigen ihre eigene Belegung.
    var ebene: Int?

    func kanal(_ regler: SQRegler) -> SQKanal {
        var k = regler.kanal
        if regler.aux == 0 && k.art.hatSends { k.aux = ziel }
        return k
    }

    static func farbe(_ aux: Int) -> Color { aux > 12 ? Theme.violett : Theme.orange }

    /// Mix-Nummer eines Master-Kanals (0 = LR, 1…12 Aux, 13…16 FX-Send); andere Kanäle sind kein Mix.
    static func mix(_ k: SQKanal) -> Int? {
        switch k.art {
        case .lr: 0
        case .aux: k.nummer
        case .fxsend: k.nummer <= 4 ? 12 + k.nummer : nil
        default: nil
        }
    }

    /// Wie die Mix-Taste am Pult: ein zweiter Druck führt zurück zu LR.
    func umschalten(_ mix: Int) { ziel = ziel == mix ? 0 : mix }
}

/// Tasten zum Umschalten (Monitorwege, FX-Wege) und zum direkten Öffnen der Effektgeräte.
struct AnsichtKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    @Environment(SQAnsicht.self) private var ansicht
    @Environment(SQFenster.self) private var fenster
    var kachel: Kachel

    private struct Knopf: Identifiable {
        var id: String
        var titel: String
        var unten: String?
        var farbe: Color
        var an: Bool
        var grund = Color(hex: 0x333849)
        var tun: () -> Void
    }

    var body: some View {
        let regler = kachel.sq ?? SQRegler()
        let reihen = reihen(regler)
        let luecke = 0.5 * u
        GeometryReader { g in
            let hoehe = (g.size.height - CGFloat(max(reihen.count - 1, 0)) * luecke) / CGFloat(max(reihen.count, 1))
            VStack(spacing: luecke) {
                ForEach(reihen.indices, id: \.self) { r in
                    HStack(spacing: luecke) {
                        // Die zweite Zeile nur, wenn die Taste hoch genug ist.
                        ForEach(reihen[r]) { taste($0, zweizeilig: hoehe > 4.6 * u) }
                    }
                }
            }
        }
        .padding(0.6 * u)
        .background(Erhaben(radius: 1.4))
        .onChange(of: sq.pultEbene) { _, neu in
            if let neu, (kachel.sq ?? SQRegler()).pultFolgen != false { ansicht.ebene = neu }
        }
    }

    /// Jede Gruppe beginnt eine eigene Reihe und bricht bei Bedarf um.
    private func reihen(_ regler: SQRegler) -> [[Knopf]] {
        let belegt = (0..<SQFX.plaetze).filter { (sq.fxTyp($0) ?? 0) != 0 }
        let je = min(max(regler.proZeile, 2), 12)
        var reihen: [[Knopf]] = [], vorige: Int?
        for t in regler.ansichtTasten(belegt: belegt) {
            if t.gruppe != vorige || reihen[reihen.count - 1].count == je { reihen.append([]) }
            vorige = t.gruppe
            reihen[reihen.count - 1].append(knopf(t, regler))
        }
        return reihen
    }

    private func knopf(_ t: SQAnsichtTaste, _ regler: SQRegler) -> Knopf {
        let id = "\(t.art.rawValue)\(t.nummer)"
        switch t.art {
        case .geraet:
            let slot = t.nummer, code = sq.fxTyp(slot) ?? 0
            return Knopf(id: id, titel: t.titel ?? (code == 0 ? "FX \(slot + 1)" : SQFX.kurz(code)), unten: regler.namen ? "FX \(slot + 1)" : nil,
                         farbe: .white, an: fenster.fx == slot, grund: SQFX.farbe(SQFX.art(code))) {
                if fenster.fx == slot { fenster.schliessen() } else { fenster.fxOeffnen(slot) }
            }
        case .softkey:
            let n = t.nummer
            return Knopf(id: id, titel: t.titel ?? t.bezeichnung, farbe: Theme.orange, an: false) {
                if n == 0 { _ = sq.tap() } else { _ = sq.softKey(n) }
            }
        case .layer:
            let n = t.nummer
            return Knopf(id: id, titel: t.titel ?? SQLayer.namen[min(max(n, 0), 5)], unten: regler.namen ? "Layer" : nil,
                         farbe: Theme.cyan, an: ansicht.ebene == n) {
                // Ein zweiter Tipp führt zurück zur eigenen Belegung.
                ansicht.ebene = ansicht.ebene == n ? nil : n
                if regler.pultSchalten == true { sq.pultEbeneSetzen(n) }
            }
        case .mix:
            let ziel = t.nummer
            let name = ziel > 0 && sq.verbunden ? sq.zielName(ziel) : ""
            let unten = !regler.namen ? nil : ziel == 0 ? "Main" : name.isEmpty || name == t.bezeichnung ? "Sends" : name
            // Ein zweiter Tipp auf den gewählten Mix führt zurück zu LR.
            return Knopf(id: id, titel: t.titel ?? t.bezeichnung, unten: unten,
                         farbe: ziel == 0 ? Theme.cyan : SQAnsicht.farbe(ziel), an: ansicht.ziel == ziel) {
                ansicht.ziel = ansicht.ziel == ziel ? 0 : ziel
            }
        }
    }

    private func taste(_ k: Knopf, zweizeilig: Bool) -> some View {
        // Geräte tragen die Farbe ihres Effekts immer, Wege nur im gewählten Zustand.
        let geraet = k.id.hasPrefix("geraet")
        return Button(action: k.tun) {
            VStack(spacing: 0) {
                Text(k.titel).schrift(u, 1.8, .bold)
                if zweizeilig, let unten = k.unten { Text(unten).schrift(u, 1.1).opacity(0.7) }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 0.3 * u)
            .foregroundStyle(k.an && !geraet ? .black : Theme.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Erhaben(radius: 0.8, farbe: k.an && !geraet ? k.farbe : k.grund, hoehe: 0.4))
            .overlay {
                if geraet && k.an { RoundedRectangle(cornerRadius: 0.8 * u).strokeBorder(.white, lineWidth: 2) }
            }
            .overlay(alignment: .bottom) {
                if !geraet && !k.an { Capsule().fill(k.farbe.opacity(0.8)).frame(height: 0.4 * u).padding(.horizontal, 0.8 * u).padding(.bottom, 0.4 * u) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct Fader: View {
    @Environment(\.u) private var u
    @Environment(SQFenster.self) private var fenster
    @Environment(SQ.self) private var sq
    var regler: SQRegler
    var schmal: Bool
    var k: SQKanal
    var partner: SQKanal?
    var farbe: Color
    /// Stellung während des Ziehens.
    @State private var zug: (weg: Double, y: CGFloat)?
    @State private var gesendet = Date.distantPast

    var body: some View {
        let pegel = sq.pegel(k)
        let weg = zug?.weg ?? pegel.map { Faderweg.weg(SQPegel.db($0)) }
        VStack(spacing: 0.6 * u) {
            GeometryReader { g in
                let knopf = 6 * u
                let strecke = max(g.size.height - knopf, 1)
                let breite = g.size.width
                let bahn = (schmal ? 2.4 : 3.2) * u
                ZStack(alignment: .top) {
                    // In der Mitte der Schlitz mit der Pegelanzeige, darüber Skala und Kappe.
                    Vertieft(radius: 0.6, farbe: .black).frame(width: bahn)
                    if regler.meter {
                        // Beim Stereo-Fader zwei schmale Anzeigen nebeneinander.
                        HStack(spacing: 0.2 * u) {
                            Pegel(sq: sq, kanal: SQKanal(art: k.art, nummer: k.nummer))
                            if let partner { Pegel(sq: sq, kanal: SQKanal(art: partner.art, nummer: partner.nummer)) }
                        }
                        .frame(width: bahn - 0.6 * u).padding(.vertical, 0.4 * u)
                    }
                    // Neben dem Schlitz: links das Gate, rechts der Kompressor.
                    ForEach([true, false], id: \.self) { gate in
                        if sq.absenktGerade(k, gate: gate) {
                            Absenkung(sq: sq, kanal: SQKanal(art: k.art, nummer: k.nummer), gate: gate, partner: partner)
                                .id("\(k.nummer)-\(gate)")
                                .background(Color.black.opacity(0.7))
                                .frame(width: 0.7 * u)
                                .padding(.vertical, 0.4 * u)
                                .offset(x: (gate ? -1 : 1) * (bahn / 2 + 0.5 * u))
                        }
                    }
                    // Skala beiderseits; die helle Marke ist 0 dB.
                    ForEach([10.0, 5, 0, -5, -10, -20, -30, -40, -60], id: \.self) { db in
                        HStack(spacing: bahn + 0.4 * u) {
                            marke(db, platz: (breite - bahn - 0.4 * u) / 2)
                            marke(db, platz: (breite - bahn - 0.4 * u) / 2)
                        }
                        .offset(y: knopf / 2 + strecke * (1 - Faderweg.weg(db)))
                    }
                    if let weg {
                        Faderkappe(farbe: farbe)
                            .opacity(regler.gesperrt ? 0.3 : 0.62)
                            .frame(width: min(breite, 7.5 * u), height: knopf)
                            .offset(y: strecke * (1 - weg))
                    }
                }
                .frame(width: breite, height: g.size.height, alignment: .top)
                .contentShape(Rectangle())
                // Relativ ziehen: Antippen allein springt nicht.
                .gesture(DragGesture(minimumDistance: 2).onChanged { d in
                    ziehen(von: d.startLocation, nach: d.location, strecke: strecke)
                }.onEnded { _ in loslassen() })
                .simultaneousGesture(TapGesture(count: 2).onEnded { aufNull() })
                // Finger vom Touch-Display, auch mehrere Fader zugleich.
                .background(TouchZiel(
                    bereit: { !regler.gesperrt && !Sperre.aktiv && (!fenster.offen || fenster.oben) },
                    ziehen: { start, ort, hoehe in ziehen(von: start, nach: ort, strecke: max(hoehe - knopf, 1)) },
                    los: loslassen, doppelt: aufNull))
                .background(Mausrad { delta in
                    guard !regler.gesperrt, let alt = sq.pegel(k) else { return }
                    senden(min(max(Faderweg.weg(SQPegel.db(alt)) + delta, 0), 1))
                })
            }
            Text(zug.map { SQPegel.text(SQPegel.wert(Faderweg.db($0.weg))) } ?? pegel.map(SQPegel.text) ?? "–")
                .schrift(u, 2.4, .bold).lineLimit(1).minimumScaleFactor(0.4)
        }
    }

    /// In schmalen Zügen werden die Striche kürzer, damit nichts übersteht.
    private func marke(_ db: Double, platz: CGFloat) -> some View {
        Rectangle().fill(.white.opacity(db == 0 ? 0.75 : 0.25))
            .frame(width: max(0, min((db == 0 ? 2 : 1.4) * u, platz)), height: db == 0 ? 2 : 1)
    }

    private func ziehen(von start: CGPoint, nach ort: CGPoint, strecke: CGFloat) {
        guard !regler.gesperrt, let alt = sq.pegel(k) else { return }
        let stand = zug ?? (Faderweg.weg(SQPegel.db(alt)), start.y)
        // Seitlich weggezogen geht es feiner.
        let fein = 1 / (1 + max(0, abs(ort.x - start.x) - 6 * u) / (8 * u))
        let neu = min(max(stand.weg + Double((stand.y - ort.y) / strecke * fein), 0), 1)
        zug = (neu, ort.y)
        if Date().timeIntervalSince(gesendet) > 0.04 { senden(neu) }
    }

    private func loslassen() {
        if let z = zug { senden(z.weg) }
        zug = nil
    }

    private func aufNull() {
        if !regler.gesperrt { setzen(SQPegel.wert(0)) }
    }

    private func senden(_ weg: Double) {
        gesendet = Date()
        setzen(SQPegel.wert(Faderweg.db(weg)))
    }

    private func setzen(_ wert: Int) {
        for z in [k] + (partner.map { [$0] } ?? []) { _ = sq.pegelSetzen(z, wert) }
    }
}

/// Pegelanzeige als eigene Ebene, damit 20 Bilder je Sekunde die Oberfläche nicht neu aufbauen.
/// Pegelanzeige eines Kanals; Main LR und Matrix sind stereo und bekommen zwei Balken.
struct Pegel: View {
    var sq: SQ
    var kanal: SQKanal
    var glatt = false

    var body: some View {
        if kanal.art.stereo {
            HStack(spacing: 1) {
                Meter(sq: sq, kanal: kanal, seite: 0, glatt: glatt)
                Meter(sq: sq, kanal: kanal, seite: 1, glatt: glatt)
            }
        } else {
            Meter(sq: sq, kanal: kanal, glatt: glatt)
        }
    }
}

struct Meter: NSViewRepresentable {
    var sq: SQ
    var kanal: SQKanal
    /// 0 links, 1 rechts; ohne Angabe der höhere Wert.
    var seite: Int?
    /// Durchgehender Balken statt der LED-Kette.
    var glatt = false
    /// Von links nach rechts statt von unten nach oben.
    var quer = false

    func makeNSView(context: Context) -> MeterAnsicht { MeterAnsicht() }

    func updateNSView(_ ansicht: MeterAnsicht, context: Context) {
        ansicht.lesen = { [sq, kanal, seite] in sq.meter(kanal, seite: seite) }
        ansicht.glatt = glatt
        ansicht.quer = quer
    }
}

final class MeterAnsicht: NSView, Getaktet {
    var lesen: (() -> Double?)?
    private let farben = CAGradientLayer()
    private let maske = CALayer()
    private var anteil = 0.0
    private var gezeichnet: [Double] = []
    private var spitze = 0.0
    private var spitzeSeit = Date.distantPast
    private let marke = CALayer()
    /// Dunkle Fugen machen aus dem Balken eine LED-Kette.
    private let fugen = CAShapeLayer()
    var glatt = false {
        didSet { fugen.isHidden = glatt }
    }
    var quer = false {
        didSet {
            farben.startPoint = quer ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
            farben.endPoint = quer ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Von unten: grün, ab etwa +3 gelb, oben rot (Skala −48…+18, 0 = Nennpegel).
        farben.colors = [NSColor.systemGreen, .systemGreen, .systemYellow, .systemRed].map(\.cgColor)
        farben.locations = [0, 0.72, 0.84, 0.97]
        farben.startPoint = CGPoint(x: 0.5, y: 0)
        farben.endPoint = CGPoint(x: 0.5, y: 1)
        maske.backgroundColor = NSColor.black.cgColor
        farben.mask = maske
        layer?.addSublayer(farben)
        marke.backgroundColor = NSColor.white.cgColor
        fugen.fillColor = NSColor.black.withAlphaComponent(0.85).cgColor
        layer?.addSublayer(fugen)
        layer?.addSublayer(marke)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Klicks gehören dem Fader dahinter.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        if window != nil { Takt.anmelden(self) } else { Takt.abmelden(self) }
    }

    override func layout() {
        super.layout()
        farben.frame = bounds
        let pfad = CGMutablePath()
        for y in stride(from: 3.0, to: bounds.height, by: 4.0) { pfad.addRect(CGRect(x: 0, y: y, width: bounds.width, height: 1.2)) }
        fugen.path = pfad
        zeichnen()
    }

    func zeichnen() {
        let db = lesen?() ?? -.infinity
        let neu = min(max((db + 48) / 66, 0), 1)
        // Sofort hoch, langsam zurück.
        anteil = max(neu, anteil - 0.04)
        // Spitzenwert eine Sekunde stehen lassen.
        if neu >= spitze || Date().timeIntervalSince(spitzeSeit) > 1 {
            spitze = neu
            spitzeSeit = Date()
        }
        let stand = [anteil, spitze, bounds.width, bounds.height]
        guard stand != gezeichnet else { return }
        gezeichnet = stand
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maske.frame = CGRect(x: 0, y: 0, width: quer ? bounds.width * anteil : bounds.width,
                             height: quer ? bounds.height : bounds.height * anteil)
        let da = spitze > 0.01
        marke.frame = quer ? CGRect(x: bounds.width * spitze - 1, y: 0, width: da ? 2 : 0, height: bounds.height)
            : CGRect(x: 0, y: bounds.height * spitze - 1, width: bounds.width, height: da ? 2 : 0)
        CATransaction.commit()
    }
}

/// Scroll-Ereignisse über der eigenen Fläche. Eine Ansicht hinter SwiftUI-Inhalt bekommt sie nicht von
/// selbst (der Treffer geht an die SwiftUI-Fläche), deshalb werden sie mitgelesen.
class ScrollFang: NSView {
    private var beobachter: Any?
    /// Gibt `true` zurück, wenn das Ereignis verbraucht ist.
    var fangen: ((NSEvent) -> Bool)?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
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
    static func quer(_ e: NSEvent) -> Bool {
        let x = abs(e.scrollingDeltaX), y = abs(e.scrollingDeltaY)
        // Mausräder ohne Gesten: jedes Ereignis zählt für sich.
        if e.phase == [] && e.momentumPhase == [] { return x > y }
        if e.phase.contains(.began) || e.phase.contains(.mayBegin) { achseQuer = nil }
        if achseQuer == nil && x != y { achseQuer = x > y }
        return achseQuer ?? false
    }
}

/// Nimmt nur das senkrechte Scrollen entgegen; Klicks gehen an die Ansicht darüber.
struct Mausrad: NSViewRepresentable {
    var drehen: (Double) -> Void

    func makeNSView(context: Context) -> ScrollFang { ScrollFang() }
    func updateNSView(_ ansicht: ScrollFang, context: Context) {
        ansicht.fangen = { [drehen] e in
            guard !ScrollFang.quer(e) else { return false }
            let weg = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 600 : e.scrollingDeltaY / 50
            if weg != 0 { drehen(weg) }
            return true
        }
    }
}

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
