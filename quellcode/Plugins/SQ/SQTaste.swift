import Observation
import SwiftUI
import TouchDeckKit

/// Was eine SQ-Taste tut.
struct SQTaste: Codable, Equatable {
    enum Funktion: String, Codable, CaseIterable {
        case mute, lauter, leiser, pegelSetzen, pegel, szene, softKey, tempo, usb, fx, waehlen, sends

        var name: String {
            switch self {
            case .mute: "Mute"
            case .lauter: "Pegel lauter"
            case .leiser: "Pegel leiser"
            case .pegelSetzen: "Pegel auf Wert"
            case .pegel: "Pegel anzeigen"
            case .szene: "Szene laden"
            case .softKey: "SoftKey"
            case .tempo: "Tap Tempo"
            case .usb: "USB-Player"
            case .fx: "FX-Gerät öffnen"
            case .waehlen: "Sel (Kanal wählen)"
            case .sends: "Mix (Sends on Fader)"
            }
        }

        var hatKanal: Bool { [.mute, .lauter, .leiser, .pegelSetzen, .pegel, .waehlen].contains(self) }
    }

    /// Befehle des USB-Players in der Reihenfolge des Pults.
    static let usbBefehle = ["Zurück", "Stop", "Play/Pause", "Aufnahme", "Weiter"]

    var funktion = Funktion.mute
    var art = SQArt.input
    var nummer = 1
    var aux = 0
    /// Zweiter Kanal gleicher Art: Stereo-Paar, beide werden gemeinsam bedient.
    var zweiter: Int?
    /// Schrittweite bzw. Zielwert in dB.
    var db = 3.0
    /// Szene 1–300 oder SoftKey 1–16.
    var nr = 1
    var befehl = 2
    var multitrack = false
    var tippen: SQGeste?
    var doppelt: SQGeste?
    var halten: SQGeste?
    /// Wirkt auf den Kanal, den zuletzt eine Taste „Kanal wählen“ bestimmt hat.
    var gewaehlt: Bool?

    var kanal: SQKanal { SQKanal(art: art, nummer: nummer, aux: art.hatSends ? aux : 0) }

    /// Beim Stereo-Paar beide, sonst einer.
    var kanaele: [SQKanal] {
        [kanal] + (zweiter.map { [SQKanal(art: art, nummer: $0, aux: kanal.aux)] } ?? [])
    }

    /// Bereinigt Angaben, die zur gewählten Funktion nicht passen.
    var passend: SQTaste {
        var t = self
        if t.funktion != .mute && !t.art.hatPegel { t.art = .input }
        t.nummer = min(max(t.nummer, 1), t.art.anzahl)
        if !t.art.hatSends || t.funktion == .mute || t.funktion == .waehlen { t.aux = 0 }
        if !t.funktion.hatKanal || t.funktion == .waehlen { t.gewaehlt = nil }
        if let z = t.zweiter, !t.funktion.hatKanal || t.art == .lr || z == t.nummer || z > t.art.anzahl { t.zweiter = nil }
        if t.funktion == .fx { t.nr = min(max(t.nr, 1), SQFX.plaetze) }
        if t.funktion == .softKey { t.nr = min(max(t.nr, 1), 16) }
        if t.funktion == .sends { t.nr = min(max(t.nr, 0), 16) }
        if t.funktion == .szene { t.nr = min(max(t.nr, 1), 300) }
        if !t.funktion.hatKanal { (t.tippen, t.doppelt, t.halten) = (nil, nil, nil) }
        return t
    }

    /// Kurzbeschreibung, z. B. für die Liste einer Mehrfachaktion.
    var kurz: String {
        if gewaehlt == true { return "\(funktion.name): gewählter Kanal" }
        return switch funktion {
        case .szene: "Szene \(nr) laden"
        case .softKey: "SoftKey \(nr)"
        case .sends: "Mix " + SQAnsichtTaste(art: .mix, nummer: nr).bezeichnung
        case .tempo: "Tap Tempo"
        case .fx: "FX \(nr) öffnen"
        case .usb: "USB \(Self.usbBefehle.indices.contains(befehl) ? Self.usbBefehle[befehl] : "?")"
        default: "\(funktion.name): \(art.name) \(art == .lr ? "" : String(nummer))\(zweiter.map { "+\($0)" } ?? "")\(aux > 0 ? " → Aux \(aux)" : "")"
        }
    }
}

/// Die drei Gesten; „Vorgabe“ zeigt, was ohne eigene Wahl gilt.
struct SQGestenWahl: View {
    @Binding var tippen: SQGeste?
    @Binding var doppelt: SQGeste?
    @Binding var halten: SQGeste?
    var vorgabe: SQTaste

    var body: some View {
        let ohne = SQTaste(funktion: vorgabe.funktion, art: vorgabe.art)
        wahl("Antippen", $tippen, ohne.tippenGeste)
        wahl("Doppeltipp", $doppelt, ohne.doppeltGeste)
        wahl("Halten", $halten, ohne.haltenGeste)
    }

    private func wahl(_ titel: String, _ geste: Binding<SQGeste?>, _ sonst: SQGeste) -> some View {
        Picker(titel, selection: geste) {
            Text("Vorgabe: \(sonst.name)").tag(SQGeste?.none)
            ForEach(SQGeste.allCases.filter { $0 != .regler || titel == "Halten" }, id: \.self) { Text($0.name).tag(Optional($0)) }
        }
    }
}

/// Auswahl des zweiten Kanals eines Stereo-Paars; der nächste steht als Vorschlag oben.
struct SQZweiterKanal: View {
    var sq: SQ
    var art: SQArt
    var erster: Int
    @Binding var zweiter: Int?

    var body: some View {
        Picker("Stereo mit", selection: $zweiter) {
            Text("nur ein Kanal").tag(Int?.none)
            let naechster = erster < art.anzahl ? erster + 1 : nil
            if let naechster { Text("\(naechster)  \(sq.name(art, naechster))").tag(Optional(naechster)) }
            Divider()
            ForEach((1...art.anzahl).filter { $0 != erster && $0 != naechster }, id: \.self) {
                Text("\($0)  \(sq.name(art, $0))").tag(Optional($0))
            }
        }
    }
}

extension SQ {
    /// Setzt bei „gewählter Kanal“ den zuletzt gewählten ein.
    func aufgeloest(_ t: SQTaste) -> SQTaste {
        guard t.gewaehlt == true else { return t }
        var neu = t
        (neu.art, neu.nummer, neu.zweiter) = (wahl.art ?? .input, wahl.nummer, wahl.zweiter)
        return neu
    }

    func aufgeloest(_ r: SQRegler) -> SQRegler {
        guard r.gewaehlt == true else { return r }
        var neu = r
        (neu.art, neu.nummer, neu.zweiter) = (wahl.art ?? .input, wahl.nummer, wahl.zweiter)
        return neu
    }

    func waehlen(_ t: SQTaste, titel: String? = nil) {
        wahlTitel = titel
        wahl = SQPlatz(art: t.art, nummer: t.nummer, zweiter: t.zweiter)
    }

    func istGewaehlt(_ t: SQTaste) -> Bool { wahl == SQPlatz(art: t.art, nummer: t.nummer, zweiter: t.zweiter) }

    /// Aus „MacL“ und „MacR“ wird „Mac L/R“, sonst stehen beide Namen da.
    nonisolated static func paarName(_ a: String, _ b: String) -> String {
        guard a.count > 1, a.count == b.count, a.dropLast() == b.dropLast(), let x = a.last, let y = b.last else { return "\(a) + \(b)" }
        return "\(a.dropLast().trimmingCharacters(in: .whitespaces)) \(x)/\(y)"
    }

    func name(_ t: SQTaste) -> String {
        t.zweiter.map { Self.paarName(name(t.art, t.nummer), name(t.art, $0)) } ?? name(t.art, t.nummer)
    }

    /// Schaltet alle auf den Gegenstand des ersten, damit ein Paar nicht auseinanderläuft.
    @discardableResult func muteUmschalten(_ kanaele: [SQKanal]) -> Bool {
        let ohneZiel = kanaele.map { SQKanal(art: $0.art, nummer: $0.nummer) }
        guard let erster = ohneZiel.first, let stumm = mute(erster) else { return false }
        return ohneZiel.filter { mute($0) == stumm }.map { muteUmschalten($0) }.allSatisfy { $0 }
    }
}
