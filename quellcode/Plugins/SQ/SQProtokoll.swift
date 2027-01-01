import Foundation
import TouchDeckKit

/// Natives Netzwerkprotokoll des Allen & Heath SQ (TCP 51326, inoffiziell). Rahmen und Speicherlagen stammen aus
/// ~/Applications/Allen-Heath-SQ/SQ-Protokoll und dem Stream-Deck-Plugin; dort gemessen am SQ5.
/// Das erste Byte 0x38 darf nie gesendet werden (Absturz des Pults).

enum SQArt: String, Codable, CaseIterable, Sendable {
    case input, fxreturn, group, aux, lr, matrix, fxsend, dca, mutegroup

    var name: String {
        switch self {
        case .input: "Eingang"
        case .fxreturn: "FX-Return"
        case .group: "Gruppe"
        case .aux: "Aux"
        case .lr: "Main LR"
        case .matrix: "Matrix"
        case .fxsend: "FX-Send"
        case .dca: "DCA"
        case .mutegroup: "Mute-Gruppe"
        }
    }

    var stereo: Bool { self == .lr || self == .matrix }

    var anzahl: Int {
        switch self {
        case .input: 48
        case .fxreturn, .dca, .mutegroup: 8
        case .group, .aux: 12
        case .lr: 1
        case .matrix: 3
        case .fxsend: 4
        }
    }

    /// Kanalindex in den Rahmen (bei DCA und Mute-Gruppen eine eigene Zählung).
    func index(_ n: Int) -> Int {
        switch self {
        case .input, .dca, .mutegroup: n - 1
        case .fxreturn: 63 + n
        case .group: 71 + n
        case .aux: 87 + n
        case .lr: 104
        case .matrix: 114 + n
        case .fxsend: 0x6A + n
        }
    }

    var hatPegel: Bool { self != .mutegroup }
    /// Nur diese haben einen eigenen Anteil auf den Aux-Wegen.
    var hatSends: Bool { self == .input || self == .fxreturn || self == .group }
}

/// Ein Kanal und, bei Pegeln, das Ziel: 0 = sein eigener Fader, 1…12 = Anteil auf diesem Aux, 13…16 = auf FX-Send 1…4.
struct SQKanal: Hashable, Sendable {
    var art: SQArt
    var nummer: Int
    var aux = 0

    /// DCA und Mute-Gruppen haben keinen eigenen Pegel.
    var hatSignal: Bool { art != .dca && art != .mutegroup }

    var gueltig: Bool { (1...art.anzahl).contains(nummer) && (aux == 0 || art.hatSends && aux <= 16) }
    private var ziel: UInt8 { UInt8(aux == 0 ? 0x20 : aux <= 12 ? 0x10 + aux - 1 : 0x23 + aux - 13) }
    static func aux(ziel: UInt8) -> Int { ziel == 0x20 ? 0 : ziel >= 0x23 ? Int(ziel) - 0x23 + 13 : Int(ziel) - 0x10 + 1 }

    /// Ob der Kanal dem Weg überhaupt zugewiesen ist (send.on).
    func sendAn(in block: Data) -> Bool? {
        guard aux > 0, art.hatSends else { return nil }
        return block.byte(43520 + 300 * art.index(nummer) + 6 * (Int(ziel) - 0x10) + 4).map { $0 & 2 != 0 }
    }

    func muteRahmen(_ an: Bool) -> [UInt8] {
        let reg: UInt8 = art == .dca ? 0x1C : art == .mutegroup ? 0x1A : 0x0C
        return [0xF7, 0x07, 0x07, reg, UInt8(art.index(nummer)), 0, an ? 1 : 0, 0]
    }

    func pegelRahmen(_ wert: Int) -> [UInt8] {
        let lo = UInt8(wert & 0xFF), hi = UInt8(wert >> 8 & 0xFF)
        if art == .dca { return [0xF7, 0x07, 0x07, 0x1E, UInt8(art.index(nummer)), 0, lo, hi] }
        return [0xF7, 0x07, 0x07, 0x0E, UInt8(art.index(nummer)), ziel, lo, hi]
    }

    func mute(in block: Data) -> Bool? {
        let i = art.index(nummer)
        switch art {
        case .dca: return block.byte(41880 + 24 * i + 10).map { $0 != 0 }
        case .mutegroup: return block.byte(42650 + 24 * i + 10).map { $0 != 0 }
        default: return block.byte(336 * (i + 2) + 544).map { $0 >> 1 & 1 == 1 }
        }
    }

    func pegel(in block: Data) -> Int? {
        let i = art.index(nummer)
        switch art {
        case .mutegroup: return nil
        case .dca: return block.wort(41880 + 24 * i + 8)
        default: return block.wort(43520 + 300 * i + 6 * (Int(ziel) - 0x10))
        }
    }

    /// Kanalfarbe als 0xRRGGBB; `nil`, wenn das Pult die Standardfarbe zeigt.
    func farbe(in block: Data) -> UInt32? {
        let lage: Int
        switch art {
        case .dca: lage = 41880 + 24 * (nummer - 1)
        case .mutegroup, .fxsend: return nil
        default: lage = 336 * (art.index(nummer) + 2) + 228
        }
        guard let r = block.byte(lage), let g = block.byte(lage + 1), let b = block.byte(lage + 2), let eigen = block.byte(lage + 4),
              eigen == 1 || r > 0 || g > 0 || b > 0 else { return nil }
        return UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
    }

    /// Am Pult vergebener Name (bis 8 Zeichen).
    func name(in block: Data) -> String? {
        let lage: Int
        switch art {
        case .dca: lage = 41891 + 24 * (nummer - 1)
        case .mutegroup: lage = 42661 + 24 * (nummer - 1)
        case .fxsend: return nil
        default: lage = 212 + 336 * (art.index(nummer) + 2)
        }
        return SQProtokoll.text(block, lage, 8)
    }
}

/// Pegel als 16 Bit: 0x8000 + 256 · dB, 0 = −∞.
enum SQPegel {
    static func db(_ wert: Int) -> Double { wert == 0 ? -.infinity : Double(wert - 0x8000) / 256 }

    static func wert(_ db: Double) -> Int {
        db <= -89 ? 0 : max(1, min(0xFFFF, Int((0x8000 + 256 * min(db, 10)).rounded())))
    }

    /// Schritt nach oben oder unten; aus „−∞“ geht es bei −60 dB los.
    static func schritt(_ alt: Int, um: Double) -> Int {
        if alt == 0 { return um > 0 ? wert(-60) : 0 }
        return wert(db(alt) + um)
    }

    static func text(_ wert: Int) -> String {
        guard wert != 0 else { return "−∞" }
        let z = (db(wert) * 10).rounded() / 10 + 0 // keine „-0,0“
        let zahl = z.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE")))
        return (z > 0 ? "+" : "") + zahl
    }
}

/// Zerlegt den Datenstrom des Pults und führt die Anmeldung; ohne eigene Netzwerkzugriffe.
struct SQProtokoll {
    enum Ereignis: Equatable {
        /// An das Pult schicken.
        case senden([UInt8])
        case firmware(String, geprueft: Bool, usb: Bool)
        case angemeldet
        case block(Data)
        case meldung([UInt8])
        case szenenliste([Int: String])
        case usbTitel(String)
        /// Art 0x12 Stereo-Player, 0x13 Stereo-Recorder, 0x17 Mehrspur-Player, 0x18 Mehrspur-Recorder.
        case usbStatus(art: UInt8, zustand: UInt8, datei: String)
    }

    static let blockLaenge = 97376
    private var puffer: [UInt8] = []
    private var schritt = 0
    private let udpPort: UInt16

    init(udpPort: UInt16) { self.udpPort = udpPort }

    static func rahmen(_ typ: UInt8, _ inhalt: [UInt8] = []) -> [UInt8] {
        let n = UInt32(inhalt.count)
        return [0x7F, typ, UInt8(n & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n >> 16 & 0xFF), UInt8(n >> 24)] + inhalt
    }

    /// Erster Rahmen nach dem Verbinden: der eigene UDP-Port.
    var anmeldung: [UInt8] { Self.rahmen(0x00, [UInt8(udpPort & 0xFF), UInt8(udpPort >> 8)]) }

    mutating func empfangen(_ daten: Data) -> [Ereignis] {
        puffer.append(contentsOf: daten)
        var ereignisse: [Ereignis] = []
        var o = 0
        while o < puffer.count {
            if puffer[o] == 0xF7 {
                if puffer.count - o < 8 { break }
                ereignisse.append(.meldung(Array(puffer[o..<o + 8])))
                o += 8
                continue
            }
            if puffer[o] != 0x7F { o += 1; continue }
            if puffer.count - o < 6 { break }
            let laenge = (2..<6).reduce(0) { $0 | Int(puffer[o + $1]) << (8 * ($1 - 2)) }
            if laenge > 4_000_000 { o += 1; continue } // kein gültiger Rahmen
            if puffer.count - o < 6 + laenge { break }
            blockrahmen(puffer[o + 1], Array(puffer[(o + 6)..<(o + 6 + laenge)]), &ereignisse)
            o += 6 + laenge
        }
        puffer.removeFirst(o)
        return ereignisse
    }

    private mutating func blockrahmen(_ typ: UInt8, _ p: [UInt8], _ ereignisse: inout [Ereignis]) {
        switch (schritt, typ) {
        case (0, 0x00):
            schritt = 1
            ereignisse.append(.senden(Self.rahmen(0x01)))
        case (1, 0x02) where p.count >= 6:
            let stand = "\(p[1]).\(p[2]).\(p[3])"
            let geprueft = p[1] == 1 && p[2] == 6 && (3...5).contains(p[3])
            // Player und Recorder: auf 1.6.5 am 22.12.2026 mit Console Lab gesendet, das Pult meldete jeweils „läuft“.
            ereignisse.append(.firmware(stand, geprueft: geprueft, usb: geprueft))
            // Bei ungeprüfter Firmware nichts weiter senden.
            guard geprueft else { return }
            schritt = 2
            ereignisse.append(.senden(Self.rahmen(0x14)))
        case (2, 0x15):
            schritt = 3
            ereignisse.append(.senden(Self.rahmen(0x0B, [2, 0])))
        case (3, 0x0C):
            schritt = 4
            ereignisse.append(.senden(Self.rahmen(0x0A, [UInt8](repeating: 0xFF, count: 8192))))
            for t: UInt8 in [0x0D, 0x11, 0x0F] { ereignisse.append(.senden(Self.rahmen(t))) }
            ereignisse.append(.senden([0xF7, 0x02, 0x02, 0x20, 0xFF, 0xFF, 0xFF, 0xFF])) // Szenenliste
            ereignisse.append(.angemeldet)
        case (_, 0x04) where p.count == Self.blockLaenge:
            ereignisse.append(.block(Data(p)))
        case (_, 0x08) where p.count == 55 && Array(p[0..<3]) == [0x19, 0x1A, 0x1B]:
            var o = 8
            while o < p.count && p[o] == 0 { o += 1 }
            ereignisse.append(.usbTitel(Self.text(Data(p), o, p.count - o) ?? ""))
        case (_, 0x08) where p.count == 283 && p[0] == 0x19 && p[1] == 0x1A && [0x12, 0x13, 0x17, 0x18].contains(p[2]):
            ereignisse.append(.usbStatus(art: p[2], zustand: p[3], datei: Self.text(Data(p), 27, p.count - 27) ?? ""))
        // 7 Byte Kopf, dann 300 Einträge zu 18 Byte mit dem Namen ab Byte 1.
        case (_, 0x08) where p.count == 7 + 300 * 18 && Array(p[0..<3]) == [0x02, 0x02, 0x21]:
            let daten = Data(p)
            var namen: [Int: String] = [:]
            for i in 0..<300 { namen[i + 1] = Self.text(daten, 7 + i * 18 + 1, 16) }
            ereignisse.append(.szenenliste(namen))
        default:
            break
        }
    }

    /// Text aus einem Feld fester Länge bis zum ersten Null- oder Steuerzeichen; `nil`, wenn leer.
    static func text(_ daten: Data, _ lage: Int, _ laenge: Int) -> String? {
        guard lage >= 0, laenge > 0, lage + laenge <= daten.count else { return nil }
        let feld = daten.dropFirst(lage).prefix(laenge).prefix { $0 >= 0x20 && $0 != 0x7F }
        let t = (String(data: Data(feld), encoding: .utf8) ?? String(data: Data(feld), encoding: .isoLatin1) ?? "")
            .trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }

    static func szene(_ nummer: Int) -> [[UInt8]] {
        let i = min(max(nummer, 1), 300) - 1
        // Erst vormerken, dann „Go“; „Go“ allein lädt die schon vorgemerkte Szene.
        return [[0xF7, 0x00, 0x02, 0x1B, UInt8(i & 0xFF), UInt8(i >> 8), 0xFF, 0xFF],
                [0xF7, 0x00, 0x02, 0x13, UInt8(i & 0xFF), UInt8(0x20 + (i >> 8)), 0, 0]]
    }

    static func softKey(_ nummer: Int, gedrueckt: Bool) -> [UInt8] {
        [0xF7, 0x20, 0x20, 0x0D, UInt8(min(max(nummer, 1), 16) - 1), 0, 0, gedrueckt ? 1 : 0]
    }

    /// Player des SQ-Drive: Befehl 0 zurück, 1 Stop, 2 Play/Pause, 3 Aufnahme, 4 weiter.
    /// Der Recorder hat ein eigenes Register; bei der Mehrspur macht 3 ihn scharf und 2 startet.
    static func usb(_ befehl: Int, multitrack: Bool, recorder: Bool? = nil) -> [UInt8] {
        let register = (multitrack ? 0x10 : 0x0E) + ((recorder ?? (befehl == 3)) ? 1 : 0)
        return [0xF7, 0x19, 0x19, UInt8(register), UInt8(befehl), 0xFF, 0, 0]
    }

    /// Globales Tap-Tempo in Millisekunden.
    static func tempo(_ ms: Int) -> [UInt8] {
        let w = min(max(ms, 1), 0xFFFF)
        return [0xF7, 0x15, 0x15, 0x22, UInt8(w & 0xFF), UInt8(w >> 8), 0, 0]
    }

    static let tempoLage = 89868

    /// Wiedergabemodus des SQ-Drive: 0 alle, 1 einzeln, 2 alle wiederholen, 3 einen wiederholen.
    static func wiedergabeModus(_ modus: Int) -> [UInt8] { [0xF7, 0x19, 0x19, 0x0E, 0x07, UInt8(modus & 3), 0, 0] }
    static let modusLage = 84577
}

/// Lage der Pegel im Meterstrom (SQ-Protokoll udp.in, udp.lr, udp.aux, udp.rest, udp.fxret).
enum SQMeter {
    static func lage(_ k: SQKanal, gruppen: Int, aux: Int) -> (typ: UInt8, stellen: [Int])? {
        let n = k.nummer - 1
        // Je Bus 18 Werte, der Pegel nach dem Fader links an Stelle 6, rechts an 15.
        func bus(_ basis: Int) -> (UInt8, [Int]) { (0x07, [basis + 6, basis + 15]) }
        let busseStimmen = gruppen + aux <= 12
        switch k.art {
        case .input: return (0x16, [3 * n]) // nach dem Kompressor, vor Fader und Mute
        case .lr: return (0x07, [222, 231])
        case .group: return busseStimmen && n < gruppen ? bus(18 * n) : nil
        case .aux: return busseStimmen && n < aux ? bus(18 * (gruppen + n)) : nil
        case .matrix: return bus(234 + 18 * n)
        case .fxsend: return (0x07, (0...2).map { 468 + 18 * n + $0 })
        case .fxreturn: return (0x07, (3...6).map { 468 + 18 * n + $0 })
        case .dca, .mutegroup: return nil
        }
    }

    static func db(_ roh: Int) -> Double { roh < 5000 ? -.infinity : Double(roh - 0x8000) / 256 }
}

extension Data {
    func byte(_ i: Int) -> UInt8? { i >= 0 && i < count ? self[startIndex + i] : nil }
    func wort(_ i: Int) -> Int? {
        guard let lo = byte(i), let hi = byte(i + 1) else { return nil }
        return Int(lo) | Int(hi) << 8
    }
}

/// Belegung der Pult-Layer A…F: ab Byte 105 je Layer 97 Byte, 32 Plätze zu 3 Byte (Art, Nummer, 0).
/// Art 1 = Kanal (Kanalindex wie in den Rahmen), 2 = DCA, 0 = leer. Am Pult ausgelesen am 24.12.2026.
enum SQLayer {
    static let namen = ["A", "B", "C", "D", "E", "F"]

    static func kanaele(_ ebene: Int, in block: Data) -> [SQKanal] {
        guard (0..<namen.count).contains(ebene) else { return [] }
        return (0..<32).compactMap { platz in
            let lage = 105 + 97 * ebene + 3 * platz
            guard let art = block.byte(lage), let index = block.byte(lage + 1) else { return nil }
            switch art {
            case 1:
                for a in [SQArt.input, .fxreturn, .group, .aux, .lr, .fxsend, .matrix] {
                    for n in 1...a.anzahl where a.index(n) == Int(index) { return SQKanal(art: a, nummer: n) }
                }
                return nil
            case 2: return index < 8 ? SQKanal(art: .dca, nummer: Int(index) + 1) : nil
            default: return nil
            }
        }
    }
}
