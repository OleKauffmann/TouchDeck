import Observation
import SwiftUI
import TouchDeckKit

/// Ein Platz der Faderbank; ohne Art ist er leer.
struct SQPlatz: Codable, Equatable, Hashable, Sendable {
    var art: SQArt?
    var nummer = 1
    /// Zweiter Kanal gleicher Art: Stereo-Fader.
    var zweiter: Int?

    var kanal: SQKanal? { art.map { SQKanal(art: $0, nummer: min(max(nummer, 1), $0.anzahl)) } }
}

extension SQPlatz {
    init(_ k: SQKanal?, zweiter: Int? = nil) { self.init(art: k?.art, nummer: k?.nummer ?? 1, zweiter: zweiter) }
}

extension SQRegler {
    /// Legt `kanal` auf den Platz, hinter dem letzten kommt er dazu; `nil` entfernt den Platz.
    /// `bisher` ist, was die Bank gerade zeigt.
    mutating func belegen(_ platz: Int, mit kanal: SQKanal?, bisher: [SQPlatz]) {
        var neu = bisher
        if neu.indices.contains(platz) {
            neu[platz] = SQPlatz(kanal)
        } else {
            neu.append(SQPlatz(kanal))
        }
        plaetze = neu.filter { $0.art != nil }
    }

    /// Der Platz wandert an die Stelle des Ziels, die übrigen rücken nach; hinter dem letzten ist das Ende.
    mutating func verschieben(_ von: Int, nach: Int, bisher: [SQPlatz]) {
        guard bisher.indices.contains(von) else { return }
        var neu = bisher
        let p = neu.remove(at: von)
        neu.insert(p, at: min(max(nach, 0), neu.count))
        plaetze = neu
    }
}

/// Welcher Platz welcher Bank gerade belegt wird.
@MainActor @Observable
final class SQZuweisung {
    /// Baustein-ID der Faderbank; `nil`: nicht im Zuweisen.
    var bank: String?
    var platz = 0
    /// Meterbridge, deren Kanäle gerade gewählt werden.
    var bruecke: String?
    var abschnitt = 0

    func beginnen(_ bank: String, platz: Int) {
        self.bank = bank
        self.platz = platz
    }
}

extension PultEditor {
    /// Was die Plätze der Bank zeigen; einzeln zugewiesen oder aus den Bereichen.
    func inhalt(_ regler: SQRegler, _ sq: SQ) -> [SQKanal?] {
        belegung(regler, sq).map(\.kanal)
    }

    func belegung(_ regler: SQRegler, _ sq: SQ) -> [SQPlatz] {
        return (regler.plaetze ?? regler.bereiche.flatMap { $0.kanaele(sq) }.map { SQPlatz($0) }).filter { $0.art != nil }
    }

    func bankAendern(_ id: String, _ block: (inout SQRegler) -> Void) {
        guard var daten = Wirt.kachelDaten(id) else { return }
        var regler: SQRegler = SQText.lesen(daten.werte["sq"]) ?? SQRegler()
        block(&regler)
        daten.werte["sq"] = SQText.aus(regler)
        Wirt.kachelSetzen(id, daten)
    }

    /// Nimmt, was auf einen Platz gezogen wurde: „kanal:art:nummer“ oder „platz:n“ (verschieben).
    func ablegen(_ text: String, auf platz: Int, bank: String, sq: SQ) -> Bool {
        guard let daten = Wirt.kachelDaten(bank) else { return false }
        let bisher = belegung(SQText.lesen(daten.werte["sq"]) ?? SQRegler(), sq), teile = text.split(separator: ":")
        if teile.count == 3, teile[0] == "kanal", let art = SQArt(rawValue: String(teile[1])), let n = Int(teile[2]) {
            bankAendern(bank) { $0.belegen(platz, mit: SQKanal(art: art, nummer: n), bisher: bisher) }
        } else if teile.count == 2, teile[0] == "platz", let von = Int(teile[1]), von != platz {
            bankAendern(bank) { $0.verschieben(von, nach: platz, bisher: bisher) }
        } else {
            return false
        }
        return true
    }
}

/// Viele Kanalzüge nebeneinander als ein Baustein. Antippen des Namens öffnet das Zuweisen.
struct FaderbankKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    private var editor: PultEditor { PultEditor() }
    @Environment(SQZuweisung.self) private var zuweisung
    @Environment(\.bausteinID) private var id
    @Environment(SQAnsicht.self) private var ansicht
    var kachel: PultKachel
    /// Zug, der gerade gezogen wird: woher, wo der Finger ist und wohin er fiele.
    @State private var zieht: (von: Int, ort: CGPoint, nach: Int)?
    /// Platz, über dem ein Kanal aus dem Zuweisfeld schwebt.
    @State private var ueber: Int?

    var body: some View {
        let regler = kachel.sq ?? SQRegler()
        let zuweisen = zuweisung.bank == id
        // Ein gewählter Layer ersetzt die eigene Belegung, solange nicht eingerichtet wird.
        let ebene = regler.folgtLayer != false && !zuweisen && !editor.aktiv ? ansicht.ebene : nil
        var plaetze = ebene.map { sq.layer($0).map { SQPlatz($0) } } ?? editor.belegung(regler, sq)
        let belegt = plaetze.count
        // Beim Zuweisen und ohne Kanäle steht dahinter ein freier Platz zum Anfügen.
        if zuweisen || (plaetze.isEmpty && ebene == nil) { plaetze.append(SQPlatz()) }
        let alle = plaetze
        return GeometryReader { g in
            // Unter etwa 5u je Zug wird es zu schmal: dann zwei oder drei Reihen.
            let reihen = max(1, min(3, Int((Double(alle.count) * 5 * u / max(g.size.width, 1)).rounded(.up))))
            let je = max(1, (alle.count + reihen - 1) / reihen)
            let luecke = 0.5 * u
            let breite = min(30 * u, (g.size.width - CGFloat(je - 1) * luecke) / CGFloat(je))
            let hoehe = (g.size.height - CGFloat(reihen - 1) * luecke) / CGFloat(reihen)
            // Die Züge liegen im festen Raster, so ergibt sich das Ziel aus dem Ort.
            let ziel = { (ort: CGPoint) -> Int in
                let r = min(max(Int(ort.y / (hoehe + luecke)), 0), reihen - 1)
                let sp = min(max(Int(ort.x / (breite + luecke)), 0), je - 1)
                return min(r * je + sp, max(belegt - 1, 0))
            }
            VStack(spacing: luecke) {
                ForEach(0..<reihen, id: \.self) { r in
                    HStack(spacing: luecke) {
                        ForEach(r * je..<(r + 1) * je, id: \.self) { i in
                            if i < alle.count {
                                platz(i, alle[i], regler, id, zuweisen, ziel).frame(width: breite)
                            } else {
                                Color.clear.frame(width: breite)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .coordinateSpace(.named("bank"))
            .overlay {
                if let ebene, alle.isEmpty {
                    Text("Layer \(SQLayer.namen[ebene]) ist am Pult leer oder nicht verbunden").schrift(u, 2, .bold).foregroundStyle(Theme.gedimmt)
                }
            }
            // Unter dem Finger hängt ein Schild mit dem Namen.
            .overlay(alignment: .topLeading) {
                if let z = zieht, alle.indices.contains(z.von), let k = alle[z.von].kanal {
                    Text(sq.name(k.art, k.nummer)).schrift(u, 2.4, .heavy).lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 2 * u).padding(.vertical, 1.4 * u)
                        .background(Erhaben(radius: 1, farbe: SQFarbe.von(sq, k.art, k.nummer, wahl: kachel.farbe).opacity(0.95)))
                        .shadow(color: .black.opacity(0.8), radius: 2 * u, y: u)
                        .fixedSize()
                        .position(x: z.ort.x, y: max(z.ort.y - 5 * u, 3 * u))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func platz(_ i: Int, _ p: SQPlatz, _ regler: SQRegler, _ id: String, _ zuweisen: Bool,
                       _ ziel: @escaping (CGPoint) -> Int) -> some View {
        let k = p.kanal
        return Group {
            if let k {
                FaderKachel(kachel: zug(regler, k, p.zweiter)).id(p)
            } else {
                Image(systemName: "plus").schrift(u, 3, .bold).foregroundStyle(Theme.gedimmt)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Vertieft(radius: 1.4))
            }
        }
        .overlay(alignment: .top) {
            // Im Zuweisen deckt das Feld den ganzen Zug ab: kein Fader verstellt sich aus Versehen.
            Color.clear
                .frame(maxHeight: zuweisen || k == nil ? .infinity : 6 * u)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !editor.aktiv { editor.beginnen(id) }
                    zuweisung.beginnen(id, platz: i)
                }
                .gesture(DragGesture(minimumDistance: 1.2 * u, coordinateSpace: .named("bank")).onChanged { d in
                    guard k != nil else { return }
                    zieht = (i, d.location, ziel(d.location))
                }.onEnded { d in
                    if k != nil { _ = editor.ablegen("platz:\(i)", auf: ziel(d.location), bank: id, sq: sq) }
                    zieht = nil
                })
                .dropDestination(for: String.self) { dinge, _ in
                    guard let text = dinge.first else { return false }
                    return editor.ablegen(text, auf: i, bank: id, sq: sq)
                } isTargeted: { drin in
                    if drin { ueber = i } else if ueber == i { ueber = nil }
                }
                // Beim Mischen lässt sich nichts umordnen; nur der freie Platz führt ins Einrichten.
                .allowsHitTesting(editor.aktiv || k == nil)
        }
        // Woher: der gezogene Zug verblasst und bekommt einen gestrichelten Rand.
        .opacity(zieht?.von == i ? 0.3 : 1)
        .overlay {
            if zieht?.von == i {
                RoundedRectangle(cornerRadius: 1.4 * u)
                    .strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [1.2 * u, u]))
                    .allowsHitTesting(false)
            }
        }
        // Wohin: die Fläche leuchtet, der Balken zeigt, auf welcher Seite er einrückt.
        .overlay {
            let landet = zieht.map { $0.nach == i && $0.von != i } == true
            if landet || ueber == i {
                RoundedRectangle(cornerRadius: 1.4 * u)
                    .fill(Theme.cyan.opacity(0.18))
                    .strokeBorder(Theme.cyan, lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: (zieht?.von ?? 0) < i ? .trailing : .leading) {
            if let z = zieht, z.nach == i, z.von != i {
                Capsule().fill(Theme.cyan).frame(width: 0.9 * u)
                    .shadow(color: Theme.cyan, radius: 1.2 * u)
                    .offset(x: (z.von < i ? 1 : -1) * 0.7 * u)
                    .allowsHitTesting(false)
            }
        }
        .zIndex(zieht?.nach == i ? 1 : 0)
        .overlay {
            if zuweisen {
                RoundedRectangle(cornerRadius: 1.4 * u)
                    .strokeBorder(zuweisung.platz == i ? Theme.cyan : .white.opacity(0.25), lineWidth: zuweisung.platz == i ? 3 : 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private func zug(_ regler: SQRegler, _ k: SQKanal, _ zweiter: Int?) -> PultKachel {
        var r = regler
        r.zweiter = zweiter
        r.plaetze = nil
        r.art = k.art
        r.nummer = k.nummer
        r.aux = 0
        return PultKachel(typ: .sqFader, farbe: kachel.farbe, sq: r)
    }
}

/// Alle Kanäle des Pults zum Ziehen oder Antippen; liegt beim Zuweisen über der Meterbridge.
struct ZuweisFeld: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    private var editor: PultEditor { PultEditor() }
    @Environment(SQZuweisung.self) private var zuweisung
    var bank: PultBaustein
    @State private var gruppe = 0

    private static let gruppen: [(name: String, arten: [SQArt])] = [
        ("Eingänge", [.input]), ("FX · Gruppen", [.fxreturn, .fxsend, .group]),
        ("Aux · Matrix · LR", [.aux, .matrix, .lr]), ("DCA", [.dca]),
    ]

    var body: some View {
        let regler = bank.kachel.sq ?? SQRegler()
        let belegt = Set(editor.inhalt(regler, sq).compactMap { $0 })
        let kanaele = Self.gruppen[gruppe].arten.flatMap { art in (1...art.anzahl).map { SQKanal(art: art, nummer: $0) } }
        VStack(spacing: 0.8 * u) {
            HStack(spacing: 0.6 * u) {
                ForEach(Self.gruppen.indices, id: \.self) { i in
                    knopf(Self.gruppen[i].name, an: gruppe == i) { gruppe = i }
                }
                Spacer(minLength: u)
                Text("Layer dazu:").schrift(u, 1.5).foregroundStyle(Theme.gedimmt)
                ForEach(0..<SQLayer.namen.count, id: \.self) { n in
                    knopf(SQLayer.namen[n], an: false) { layer(n) }
                }
                Spacer(minLength: u)
                knopf("◀", an: false) { ruecken(-1) }
                knopf("▶", an: false) { ruecken(1) }
                knopf("Stereo", an: stereo) { stereoUmschalten() }
                knopf("Entfernen", an: false) { setzen(nil) }
                knopf("Alle weg", an: false) {
                    editor.bankAendern(bank.id) { $0.plaetze = [] }
                    zuweisung.platz = 0
                }
                knopf("Fertig", an: true) { zuweisung.bank = nil }
            }
            // 16 je Reihe: Die 48 Eingänge passen ohne Blättern.
            let reihen = stride(from: 0, to: kanaele.count, by: 16).map { Array(kanaele[$0..<min($0 + 16, kanaele.count)]) }
            VStack(spacing: 0.5 * u) {
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 0.5 * u) {
                        ForEach(0..<16, id: \.self) { i in
                            if r < reihen.count && i < reihen[r].count {
                                eintrag(reihen[r][i], belegt: belegt.contains(reihen[r][i]))
                            } else {
                                Color.clear
                            }
                        }
                    }
                }
            }
        }
        .padding(u)
        .background(Erhaben(radius: 1.6, farbe: Color(hex: 0x1C202B)))
        .onChange(of: editor.layoutKennung) { zuweisung.bank = nil }
    }

    private func eintrag(_ k: SQKanal, belegt: Bool) -> some View {
        let name = sq.name(k.art, k.nummer)
        return VStack(spacing: 0) {
            Text(name.hasPrefix(k.art.name) ? "\(k.nummer)" : name).schrift(u, 1.8, .bold)
            Text(k.art == .lr ? "LR" : "\(k.art.name) \(k.nummer)").schrift(u, 1.1).opacity(0.7)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Erhaben(radius: 0.8, farbe: SQFarbe.von(sq, k.art, k.nummer, wahl: nil).opacity(belegt ? 0.2 : 0.55), hoehe: 0.3))
        .contentShape(Rectangle())
        .onTapGesture { setzen(k) }
        .draggable("kanal:\(k.art.rawValue):\(k.nummer)")
    }

    private var stereo: Bool {
        let p = editor.belegung(bank.kachel.sq ?? SQRegler(), sq)
        return p.indices.contains(zuweisung.platz) && p[zuweisung.platz].zweiter != nil
    }

    /// Koppelt den markierten (oder gerade belegten) Platz mit dem nächsten Kanal gleicher Art.
    private func stereoUmschalten() {
        let bisher = editor.belegung(bank.kachel.sq ?? SQRegler(), sq)
        // Nach dem Belegen steht die Markierung schon auf dem nächsten, noch leeren Platz.
        var i = zuweisung.platz
        if !bisher.indices.contains(i) || bisher[i].art == nil { i -= 1 }
        guard bisher.indices.contains(i), let art = bisher[i].art, art.anzahl > 1 else { return }
        var neu = bisher
        neu[i].zweiter = neu[i].zweiter != nil ? nil : neu[i].nummer < art.anzahl ? neu[i].nummer + 1 : neu[i].nummer - 1
        editor.bankAendern(bank.id) { $0.plaetze = neu }
    }

    /// Schiebt den markierten Zug nach links oder rechts; die Markierung geht mit.
    private func ruecken(_ um: Int) {
        let bisher = editor.belegung(bank.kachel.sq ?? SQRegler(), sq)
        let von = zuweisung.platz, nach = von + um
        guard bisher.indices.contains(von), bisher.indices.contains(nach) else { return }
        editor.bankAendern(bank.id) { $0.verschieben(von, nach: nach, bisher: bisher) }
        zuweisung.platz = nach
    }

    /// Belegt den markierten Platz und rückt zum nächsten.
    private func setzen(_ k: SQKanal?) {
        let platz = zuweisung.platz
        let bisher = editor.belegung(bank.kachel.sq ?? SQRegler(), sq)
        editor.bankAendern(bank.id) { $0.belegen(platz, mit: k, bisher: bisher) }
        // Entfernen lässt die Markierung stehen, sonst rückt sie weiter.
        if k != nil { zuweisung.platz = platz + 1 }
    }

    /// Hängt die Kanäle des Layers an, die noch fehlen.
    private func layer(_ n: Int) {
        let kanaele = sq.layer(n)
        guard !kanaele.isEmpty else { return Dialog.melden("Layer \(SQLayer.namen[n]) ist am Pult leer.") }
        let bisher = editor.belegung(bank.kachel.sq ?? SQRegler(), sq)
        let neu = kanaele.filter { k in !bisher.contains { $0.kanal == k } }.map { SQPlatz($0) }
        editor.bankAendern(bank.id) { $0.plaetze = bisher + neu }
    }
    private func knopf(_ titel: String, an: Bool, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Text(titel).schrift(u, 1.6, .bold).lineLimit(1)
                .foregroundStyle(an ? .black : Theme.text)
                .padding(.horizontal, 1.2 * u).frame(minWidth: 3.6 * u, minHeight: 4.6 * u)
                .background(Erhaben(radius: 0.8, farbe: an ? Theme.cyan : Color(hex: 0x3A3F4E), hoehe: 0.3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Kanäle eines Meterbridge-Abschnitts antippen: an oder aus, die Zahl zeigt die Reihenfolge.
struct BrueckenFeld: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    private var editor: PultEditor { PultEditor() }
    @Environment(SQZuweisung.self) private var zuweisung
    var baustein: PultBaustein

    var body: some View {
        let bereiche = (baustein.kachel.sq ?? SQRegler()).bereiche
        let i = min(zuweisung.abschnitt, max(bereiche.count - 1, 0))
        let gewaehlt = bereiche.indices.contains(i) && bereiche[i].ebene == nil ? (bereiche[i].wahl ?? []).compactMap(\.kanal) : []
        let alle: [[SQArt]] = [[.input], [.fxreturn, .fxsend, .group], [.aux, .matrix, .lr]]
        VStack(spacing: 0.7 * u) {
            HStack(spacing: 0.6 * u) {
                Text("Abschnitt").schrift(u, 1.6).foregroundStyle(Theme.gedimmt)
                ForEach(bereiche.indices, id: \.self) { n in
                    knopf("\(n + 1)", an: n == i) {
                        editor.einzeln(baustein.id, abschnitt: n, sq: sq)
                        zuweisung.abschnitt = n
                    }
                }
                knopf("+", an: false) {
                    editor.bruecke(baustein.id) { $0.append(SQBereich(wahl: [])) }
                    zuweisung.abschnitt = bereiche.count
                }
                if bereiche.count > 1 {
                    knopf("Abschnitt entfernen", an: false) {
                        editor.bruecke(baustein.id) { if $0.indices.contains(i) { $0.remove(at: i) } }
                        zuweisung.abschnitt = max(i - 1, 0)
                    }
                }
                Spacer(minLength: u)
                Text("Layer dazu:").schrift(u, 1.6).foregroundStyle(Theme.gedimmt)
                ForEach(0..<SQLayer.namen.count, id: \.self) { n in
                    knopf(SQLayer.namen[n], an: false) {
                        setzen(i, gewaehlt + sq.layer(n).filter { $0.hatSignal && !gewaehlt.contains($0) })
                    }
                }
                Spacer(minLength: u)
                knopf("Leeren", an: false) { setzen(i, []) }
                knopf("Fertig", an: true) { zuweisung.bruecke = nil }
            }
            VStack(spacing: 0.4 * u) {
                ForEach(alle.indices, id: \.self) { gruppe in
                    let kanaele = alle[gruppe].flatMap { art in (1...art.anzahl).map { SQKanal(art: art, nummer: $0) } }
                    // 16 je Reihe; die 48 Eingänge brauchen drei.
                    ForEach(Array(stride(from: 0, to: kanaele.count, by: 16)), id: \.self) { ab in
                        HStack(spacing: 0.4 * u) {
                            ForEach(0..<16, id: \.self) { s in
                                if ab + s < kanaele.count {
                                    eintrag(kanaele[ab + s], gewaehlt, i)
                                } else {
                                    Color.clear
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(u)
        .background(Erhaben(radius: 1.6, farbe: Color(hex: 0x1C202B)))
        .onChange(of: editor.layoutKennung) { zuweisung.bruecke = nil }
    }

    private func eintrag(_ k: SQKanal, _ gewaehlt: [SQKanal], _ abschnitt: Int) -> some View {
        let name = sq.name(k.art, k.nummer)
        let stelle = gewaehlt.firstIndex(of: k)
        return Button {
            setzen(abschnitt, stelle == nil ? gewaehlt + [k] : gewaehlt.filter { $0 != k })
        } label: {
            VStack(spacing: 0) {
                Text(name.hasPrefix(k.art.name) ? "\(k.nummer)" : name).schrift(u, 1.7, .bold)
                Text(k.art == .lr ? "LR" : "\(k.art.name) \(k.nummer)").schrift(u, 1).opacity(0.7)
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Erhaben(radius: 0.7, farbe: SQFarbe.von(sq, k.art, k.nummer, wahl: nil).opacity(stelle == nil ? 0.2 : 0.85), hoehe: 0.3))
            .overlay {
                if stelle != nil { RoundedRectangle(cornerRadius: 0.7 * u).strokeBorder(.white, lineWidth: 2) }
            }
            .overlay(alignment: .topTrailing) {
                if let stelle { Text("\(stelle + 1)").schrift(u, 1.1, .heavy).padding(0.3 * u) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func setzen(_ abschnitt: Int, _ kanaele: [SQKanal]) {
        editor.bruecke(baustein.id) { bereiche in
            guard bereiche.indices.contains(abschnitt) else { return }
            bereiche[abschnitt].ebene = nil
            bereiche[abschnitt].wahl = kanaele.map { SQPlatz($0) }
        }
    }

    private func knopf(_ titel: String, an: Bool, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Text(titel).schrift(u, 1.6, .bold).lineLimit(1)
                .foregroundStyle(an ? .black : Theme.text)
                .padding(.horizontal, 1.2 * u).frame(minWidth: 3.6 * u, minHeight: 4.6 * u)
                .background(Erhaben(radius: 0.8, farbe: an ? Theme.cyan : Color(hex: 0x3A3F4E), hoehe: 0.3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
