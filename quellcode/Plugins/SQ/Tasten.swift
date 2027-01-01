import SwiftUI
import TouchDeckKit

extension TasteDaten {
    var sqTaste: SQTaste? {
        get { SQText.lesen(werte["sq"]) }
        set { werte["sq"] = newValue.map(SQText.aus) }
    }
}

/// Fläche einer Taste des Mischpults: Name, Wert, Pegel und Stummschaltung.
struct SQTastenBild: View {
    @Environment(\.u) private var u
    var taste: SQTaste
    var titel: String?
    var sq: SQ

    var body: some View { mischpult(sq.aufgeloest(taste)) }

    @ViewBuilder private func mischpult(_ s: SQTaste) -> some View {
        let pegel = s.funktion.hatKanal && s.art.hatPegel
        // Mit Gate rücken die senkrechten Balken über dessen Zeile.
        let gate = pegel && s.kanaele.contains { sq.absenktGerade(SQKanal(art: $0.art, nummer: $0.nummer), gate: true) }
        inhalt(s)
            .padding(.bottom, gate ? 2.2 * u : 0)
            .overlay(alignment: .trailing) {
                if pegel {
                    SQPegelAnzeigen(kanaele: s.kanaele, breite: 0.9 * u)
                        .padding(.top, 2.2 * u).padding(.bottom, gate ? 4.4 * u : 2.2 * u).padding(.trailing, 0.9 * u)
                }
            }
            .overlay(alignment: .leading) {
                if pegel {
                    AbsenkungsSpalte(kanaele: s.kanaele, einheiten: [false])
                        .padding(.top, 2.2 * u).padding(.bottom, gate ? 4.4 * u : 2.2 * u).padding(.leading, 0.9 * u)
                }
            }
            .overlay(alignment: .bottom) {
                if pegel {
                    SQGateZeile(kanaele: s.kanaele).padding(.horizontal, 1.4 * u).padding(.bottom, 2.2 * u)
                }
            }
            .overlay(alignment: .bottom) {
                // Stummschalten zeigt allein diese Linie: grün hörbar, rot stumm.
                let farbe: Color? = s.funktion == .mute || s.funktion == .softKey || s.funktion == .waehlen
                    ? sq.pultKanal(s).flatMap { sq.mute($0) }.map { $0 ? Theme.rot : Theme.gruen } : nil
                if let farbe {
                    Capsule().fill(farbe).frame(height: 0.9 * u).padding(.horizontal, 2.4 * u).padding(.bottom, 0.7 * u)
                }
            }
    }

    @ViewBuilder private func inhalt(_ s: SQTaste) -> some View {
            let an = sq.verbunden
            let titel = self.titel ?? (s.gewaehlt == true ? sq.wahlTitel : nil) ?? (s.funktion.hatKanal ? sq.name(s) : nil)
            switch s.funktion {
            case .fx:
                let code = sq.fxTyp(s.nr - 1)
                wert(self.titel ?? code.map(SQFX.typName) ?? "FX-Gerät", "FX \(s.nr)", Theme.violett, an)
            case .waehlen:
                let ist = sq.istGewaehlt(s)
                wert(titel, ist ? "★ SEL" : "SEL", ist ? Theme.cyan : Theme.gedimmt, an, klein: true)
                    .overlay(RoundedRectangle(cornerRadius: 2.6 * u).strokeBorder(ist ? Theme.cyan : .clear, lineWidth: 3))
            case .sends:
                let ist = sq.ansicht.ziel == s.nr
                let mix = SQAnsichtTaste(art: .mix, nummer: s.nr).bezeichnung
                let name = s.nr > 0 && an ? sq.zielName(s.nr) : ""
                wert(self.titel ?? (name.isEmpty ? mix : name), ist ? "★ " + mix : mix, ist ? SQAnsicht.farbe(s.nr) : Theme.gedimmt, an, klein: true)
                    .overlay(RoundedRectangle(cornerRadius: 2.6 * u).strokeBorder(ist ? SQAnsicht.farbe(s.nr) : .clear, lineWidth: 3))
            case .mute:
                wert(titel, "MUTE", an ? Theme.text.opacity(0.75) : Theme.gedimmt.opacity(0.5), an, klein: true)
            case .lauter, .leiser, .pegelSetzen, .pegel:
                let zeichen = s.funktion == .lauter ? "+ " : s.funktion == .leiser ? "− " : s.funktion == .pegelSetzen ? "→ " : ""
                let oben = zeichen + (titel ?? "") + (s.kanal.aux > 0 ? " › " + sq.name(.aux, s.kanal.aux) : "")
                let jetzt = sq.pegel(s.kanal).map(SQPegel.text) ?? "–"
                let ziel = s.funktion == .pegelSetzen ? SQPegel.text(SQPegel.wert(s.db)) : jetzt
                wert(oben, ziel, s.funktion == .pegel ? Theme.cyan : Theme.text, an)
            case .szene:
                wert(self.titel ?? sq.szenen[s.nr] ?? "Szene", "\(s.nr)", sq.szene == s.nr ? Theme.gruen : Theme.violett, an)
            case .softKey:
                // Name und Zustand kommen aus der Belegung am Pult.
                let k = sq.softKeyBelegung(s.nr)
                let stumm = k?.mute.flatMap { sq.mute($0) }
                let tempo = k?.tempo == true ? sq.tempo.map { "\(Int((60000 / Double($0)).rounded())) BPM" } : nil
                wert(self.titel ?? (k.map { $0.typ == 0 ? "SoftKey \(s.nr)" : $0.mute.map { sq.name($0.art, $0.nummer) } ?? $0.titel } ?? "SoftKey"),
                     tempo ?? (stumm != nil ? "MUTE" : "\(s.nr)"), stumm != nil ? Theme.text.opacity(0.75) : Theme.orange, an, klein: tempo != nil || stumm != nil)
            case .tempo:
                wert(self.titel ?? "Tap Tempo", sq.tempo.map { "\(Int((60000 / Double($0)).rounded())) BPM" } ?? "–", Theme.pink, an, klein: true)
            case .usb:
                EmptyView()
            }
    }

    /// Name oben, großer Wert darunter; ohne Verbindung steht das dabei.
    /// Der Kanal ist die Hauptsache; `klein` für Wörter wie „MUTE“, groß nur für Zahlen.
    private func wert(_ titel: String?, _ gross: String, _ farbe: Color, _ verbunden: Bool, klein: Bool = false) -> some View {
        VStack(spacing: 0.8 * u) {
            // Lange Namen (Stereo-Paare) brechen um, statt abgeschnitten zu werden.
            Text(titel ?? "").schrift(u, 3, .heavy).lineLimit((titel?.count ?? 0) > 9 ? 2 : 1).multilineTextAlignment(.center)
            Text(gross).schrift(u, klein ? 2.1 : 3, .bold).foregroundStyle(farbe)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        // Seitlich Platz für Pegel und Kompressor.
        .padding(.vertical, 1.3 * u).padding(.horizontal, 3.2 * u)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension SQ {
    /// Kanal, für den die Taste steht; bei SoftKeys der, den sie laut Pult stummschaltet.
    func pultKanal(_ s: SQTaste) -> SQKanal? {
        if s.funktion == .softKey { return softKeyBelegung(s.nr)?.mute }
        return s.funktion.hatKanal ? s.kanal : nil
    }

    func tasteBild(_ daten: TasteDaten) -> TasteBild {
        guard let taste = daten.sqTaste else { return TasteBild(symbol: "slider.vertical.3", farbe: Theme.gedimmt, titel: daten.titel) }
        let s = aufgeloest(taste)
        // Die Kanalfarbe vom Pult, abgedunkelt, damit die Schrift lesbar bleibt.
        let grund = pultKanal(s).flatMap { farbe($0.art, $0.nummer) }.flatMap { $0 == 0 ? nil : Color(hex: $0).mix(with: .black, by: 0.45) }
        var bild: TasteBild
        if s.funktion == .usb {
            let namen = ["backward.end.fill", "stop.fill", "playpause.fill", "record.circle", "forward.end.fill"]
            // Zustand des Players bzw. Recorders, den diese Taste bedient.
            let nimmtAuf = [2, 3].contains(usbZustand[s.multitrack ? 0x18 : 0x13])
            let laeuft = usbZustand[s.multitrack ? 0x17 : 0x12] == 3
            let scharf = s.multitrack && usbScharf
            let farbe = s.befehl == 3 ? (nimmtAuf ? Theme.rot : scharf ? Theme.orange : Theme.gedimmt) : (laeuft && s.befehl == 2 ? Theme.gruen : Theme.text)
            bild = TasteBild(symbol: namen[min(max(s.befehl, 0), 4)], farbe: farbe,
                             titel: daten.titel ?? (!verbunden ? "nicht verbunden" : s.multitrack ? "Multitrack" : "SQ-Player"))
        } else {
            bild = TasteBild(symbol: "slider.vertical.3", farbe: Theme.text)
            bild.ansicht = AnyView(SQTastenBild(taste: taste, titel: daten.titel, sq: self).mitPult())
        }
        bild.grundfarbe = grund
        return bild
    }

    /// `false`, wenn es nicht ging.
    func ausfuehren(_ daten: TasteDaten, fenster: SQFenster) -> Bool {
        guard let t = daten.sqTaste.map(aufgeloest) else { return true }
        // Dass nichts verbunden ist, steht schon auf der Taste.
        switch t.funktion {
        case .mute: return muteUmschalten(t.kanaele)
        case .lauter: return t.kanaele.map { pegelSchritt($0, um: t.db) }.allSatisfy { $0 }
        case .leiser: return t.kanaele.map { pegelSchritt($0, um: -t.db) }.allSatisfy { $0 }
        case .pegelSetzen: return t.kanaele.map { pegelSetzen($0, SQPegel.wert(t.db)) }.allSatisfy { $0 }
        case .pegel: return true
        case .waehlen: waehlen(t, titel: daten.titel)
        case .sends: ansicht.umschalten(t.nr)
        case .szene: return szeneLaden(t.nr)
        case .softKey: return softKey(t.nr)
        case .tempo: return tap()
        case .fx: fenster.fxOeffnen(t.nr - 1)
        case .usb:
            if let grund = usb(t.befehl, multitrack: t.multitrack) {
                Wirt.melden(grund)
                return false
            }
        }
        return true
    }
}
