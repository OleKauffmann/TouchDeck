import SwiftUI
import TouchDeckKit

/// Flache Taste in den SQ-Modulen.
private struct ModulTaste<Inhalt: View>: View {
    @Environment(\.u) private var u
    var farbe: Color = Color(hex: 0x3A3F4E)
    var hell = false
    var tun: () -> Void
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        Button(action: tun) {
            inhalt
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.horizontal, 0.4 * u)
                .foregroundStyle(hell ? .black : Theme.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Erhaben(radius: 0.9, farbe: farbe, hoehe: 0.4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private func bpm(_ ms: Int?) -> String { ms.map { "\(Int((60000 / Double($0)).rounded())) BPM" } ?? "–" }

/// Die am Pult belegten SoftKeys, dazu immer Tap Tempo.
struct SoftKeyKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var kachel: PultKachel

    var body: some View {
        // Eigene Belegung, sonst die am Pult belegten SoftKeys und Tap Tempo.
        let eigene = kachel.sq?.ansichten?.filter { $0.art == .softkey }
        let liste = eigene ?? (1...16).filter { (sq.softKeyBelegung($0)?.typ ?? 0) != 0 }.map { SQAnsichtTaste(art: .softkey, nummer: $0) }
            + [SQAnsichtTaste(art: .softkey, nummer: 0)]
        let anzahl = liste.count
        GeometryReader { g in
            // So viele Spalten, dass die Tasten möglichst breit und nicht zu flach sind.
            let spalten = max(1, min(max(anzahl, 1), Int((g.size.width / max(g.size.height, 1)).squareRoot() * Double(anzahl).squareRoot() / 1.2 + 0.5)))
            let reihen = stride(from: 0, to: anzahl, by: spalten).map { Array(liste[$0..<min($0 + spalten, anzahl)]) }
            VStack(spacing: 0.5 * u) {
                ForEach(reihen.indices, id: \.self) { r in
                    HStack(spacing: 0.5 * u) {
                        ForEach(reihen[r], id: \.self) { t in
                            if t.nummer == 0 { tap(t.titel) }
                            else if let k = sq.softKeyBelegung(t.nummer) { taste(k, t.titel) }
                            else { ModulTaste(tun: {}) { Text(t.titel ?? t.bezeichnung).schrift(u, 1.6).foregroundStyle(Theme.gedimmt) } }
                        }
                    }
                }
            }
        }
        .padding(0.6 * u)
        .background(Erhaben(radius: 1.4))
    }

    private func taste(_ k: SQ.SoftKey, _ titel: String?) -> some View {
        let stumm = k.mute.flatMap { sq.mute($0) } == true
        let laeuft = (k.typ == 13 && sq.usbLaeuft) || (k.typ == 14 && sq.usbAufnahme)
        return ModulTaste(farbe: stumm || (k.typ == 14 && laeuft) ? Theme.rot : laeuft ? Theme.gruen : Color(hex: 0x3A3F4E),
                          tun: { _ = sq.softKey(k.nummer) }) {
            VStack(spacing: 0) {
                Text(titel ?? k.mute.map { sq.name($0.art, $0.nummer) } ?? k.titel).schrift(u, 1.7, .bold)
                Text(k.tempo ? bpm(sq.tempo) : "SK \(k.nummer)").schrift(u, 1.1).opacity(0.7)
            }
        }
    }

    private func tap(_ titel: String?) -> some View {
        ModulTaste(farbe: Color(hex: 0x5A2E4A), tun: { _ = sq.tap() }) {
            VStack(spacing: 0) {
                Text(titel ?? "TAP").schrift(u, 1.9, .heavy)
                Text(sq.verbunden ? sq.tempo.map { "\($0) ms · " + bpm($0) } ?? "–" : "nicht verbunden").schrift(u, 1.1).opacity(0.8)
            }
        }
    }
}

/// SQ-Drive: Stereo-Player mit Recorder oder Mehrspur.
struct PlayerKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    var multitrack: Bool
    @State private var meldung: String?
    /// Zweiter Tipp nötig, damit eine Aufnahme nicht versehentlich endet.
    @State private var stoppFrage = false

    private static let modi = ["Alle", "Einzeln", "Alle ↻", "Einen ↻"]

    var body: some View {
        let nimmtAuf = [2, 3].contains(sq.usbZustand[multitrack ? 0x18 : 0x13])
        let laeuft = sq.usbZustand[multitrack ? 0x17 : 0x12] == 3
        let pause = sq.usbZustand[multitrack ? 0x17 : 0x12] == 4
        let scharf = multitrack && sq.usbScharf
        VStack(spacing: 0.6 * u) {
            HStack(spacing: 0.8 * u) {
                Text(multitrack ? "Multitrack" : "SQ-Player").schrift(u, 1.6, .heavy)
                Text(meldung ?? zustand(nimmtAuf, laeuft, pause, scharf))
                    .schrift(u, 1.4)
                    .foregroundStyle(meldung != nil ? Theme.orange : nimmtAuf ? Theme.rot : laeuft ? Theme.gruen : Theme.gedimmt)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .lineLimit(1)
            HStack(spacing: 0.5 * u) {
                taste("backward.end.fill", 0)
                ModulTaste(tun: { senden(2) }) { symbol(laeuft ? "pause.fill" : "play.fill") }
                ModulTaste(farbe: stoppFrage ? Theme.orange : Color(hex: 0x3A3F4E), hell: stoppFrage, tun: {
                    if nimmtAuf && !stoppFrage { fragen() } else { stoppFrage = false; senden(1) }
                }) { symbol("stop.fill") }
                taste("forward.end.fill", 4)
                ModulTaste(farbe: nimmtAuf ? Theme.rot : scharf ? Theme.orange : Color(hex: 0x3A3F4E), tun: {
                    // Scharf oder schon laufend: nichts erneut auslösen; die Mehrspur startet mit Play.
                    if !nimmtAuf && !scharf { senden(3) }
                }) {
                    symbol("record.circle").foregroundStyle(nimmtAuf || scharf ? .white : Theme.rot)
                }
                if !multitrack {
                    ModulTaste(tun: { if let m = sq.usbModus { sq.usbModusSetzen((m + 1) % 4) } }) {
                        Text(sq.usbModus.map { Self.modi[$0 & 3] } ?? "–").schrift(u, 1.4, .bold)
                    }
                }
            }
        }
        .padding(0.9 * u)
        .background(Erhaben(radius: 1.4))
    }

    private func zustand(_ nimmtAuf: Bool, _ laeuft: Bool, _ pause: Bool, _ scharf: Bool) -> String {
        // Läuft etwas, nennt die Statusmeldung die Datei; sonst gilt die Auswahl des Players.
        let datei = sq.usbDatei[multitrack ? (nimmtAuf ? 0x18 : 0x17) : (nimmtAuf ? 0x13 : 0x12)]
        let titel = datei ?? (multitrack || sq.usbTitel.isEmpty ? nil : sq.usbTitel)
        if !sq.verbunden { return "nicht verbunden" }
        if stoppFrage { return "Stop nochmal tippen beendet die Aufnahme" }
        if nimmtAuf { return "Aufnahme läuft" + (datei.map { " · " + $0 } ?? "") }
        if scharf { return "scharf – Play startet die Aufnahme" }
        if laeuft { return titel ?? "Wiedergabe läuft" }
        if pause { return "Pause" + (titel.map { " · " + $0 } ?? "") }
        return titel ?? (multitrack ? "bereit" : "kein Titel")
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 2.4 * u, weight: .bold))
    }

    private func taste(_ name: String, _ befehl: Int) -> some View {
        ModulTaste(tun: { senden(befehl) }) { symbol(name) }
    }

    private func senden(_ befehl: Int) {
        guard let grund = sq.usb(befehl, multitrack: multitrack) else { return }
        meldung = grund
        Task {
            try? await Task.sleep(for: .seconds(4))
            meldung = nil
        }
    }

    private func fragen() {
        stoppFrage = true
        Task {
            try? await Task.sleep(for: .seconds(4))
            stoppFrage = false
        }
    }
}

/// Die benannten Szenen des Pults; die zuletzt geladene ist markiert. Laden braucht einen zweiten Tipp.
struct SzenenKachel: View {
    @Environment(\.u) private var u
    @Environment(SQ.self) private var sq
    @State private var seite = 0
    @State private var frage: Int?

    var body: some View {
        let nummern = sq.szenen.keys.sorted()
        VStack(spacing: 0.6 * u) {
            GeometryReader { g in
                let spalten = max(1, Int(g.size.width / (15 * u)))
                let reihen = max(1, Int((g.size.height + 0.5 * u) / (6.5 * u)))
                let je = spalten * reihen
                let seiten = max(1, (nummern.count + je - 1) / je)
                let s = min(seite, seiten - 1)
                VStack(spacing: 0.6 * u) {
                    VStack(spacing: 0.5 * u) {
                        ForEach(0..<reihen, id: \.self) { r in
                            HStack(spacing: 0.5 * u) {
                                ForEach(0..<spalten, id: \.self) { sp in
                                    let i = s * je + r * spalten + sp
                                    if i < nummern.count { taste(nummern[i]) } else { Color.clear }
                                }
                            }
                        }
                    }
                    .overlay {
                        if nummern.isEmpty {
                            Text(sq.verbunden ? "keine benannten Szenen" : "–").schrift(u, 1.8, .bold).foregroundStyle(Theme.gedimmt)
                        }
                    }
                    if seiten > 1 {
                        HStack(spacing: 2 * u) {
                            blatt("chevron.left") { seite = max(s - 1, 0) }
                            Text("\(s + 1) / \(seiten)").schrift(u, 1.6, .bold)
                            blatt("chevron.right") { seite = min(s + 1, seiten - 1) }
                        }
                        .frame(height: 4.5 * u)
                    }
                }
            }
        }
        .padding(0.6 * u)
        .background(Erhaben(radius: 1.4))
    }

    private func taste(_ n: Int) -> some View {
        let fragt = frage == n
        return ModulTaste(farbe: fragt ? Theme.orange : sq.szene == n ? Theme.gruen : Color(hex: 0x3A3F4E),
                          hell: fragt || sq.szene == n, tun: { waehlen(n) }) {
            VStack(spacing: 0) {
                Text(fragt ? "Nochmal tippen" : sq.szenen[n] ?? "").schrift(u, 1.8, .bold)
                Text(fragt ? sq.szenen[n] ?? "" : "Szene \(n)").schrift(u, 1.1).opacity(0.75)
            }
        }
    }

    private func blatt(_ zeichen: String, _ tun: @escaping () -> Void) -> some View {
        ModulTaste(tun: tun) { Image(systemName: zeichen).font(.system(size: 2 * u, weight: .bold)) }
            .frame(width: 9 * u)
    }

    private func waehlen(_ n: Int) {
        if frage == n {
            frage = nil
            _ = sq.szeneLaden(n)
            return
        }
        frage = n
        Task {
            try? await Task.sleep(for: .seconds(4))
            if frage == n { frage = nil }
        }
    }
}
