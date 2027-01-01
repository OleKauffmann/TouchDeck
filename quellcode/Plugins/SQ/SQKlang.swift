import Foundation
import TouchDeckKit

/// Gain, Pan, Hochpass und PEQ eines Kanals: Lage im Zustandsblock und Schreibrahmen nach dem SQ-Protokoll
/// (preamp.gain, preamp.trim, mix.pan, hpf.*, peq.*). Bänder: 0 LF, 1 LM, 2 HM, 3 HF.
enum SQParam: Hashable, Sendable {
    case gain, trim, pan(aux: Int), hpfAn, hpfFreq, eqAn
    case eqGain(Int), eqFreq(Int), eqQ(Int), eqForm(Int)
    case dyn(SQDyn)

    /// PEQ haben auch die Ausgänge (gleiche Lage im Block; Schreiben dort erst teilweise geprüft),
    /// einen eigenen Hochpass nur Eingänge und FX-Returns.
    static func hatEQ(_ art: SQArt) -> Bool { hatHPF(art) || art == .group || art == .aux || art == .lr || art == .matrix }
    static func hatHPF(_ art: SQArt) -> Bool { art == .input || art == .fxreturn }

    private static let eqRegister: [[UInt8]] = [[0x0C, 0x0D, 0x0E], [0x10, 0x11, 0x12], [0x13, 0x14, 0x15], [0x16, 0x17, 0x18]]

    private func streifen(_ k: SQKanal) -> Int { 336 * (k.art.index(k.nummer) + 2) }

    /// Gain gehört zur Buchse, nicht zum Kanal; nur lokale Buchsen sind gemessen.
    private func buchse(_ k: SQKanal, _ block: Data) -> Int? {
        guard k.art == .input, block.byte(streifen(k) + 238) == 1, let b = block.byte(streifen(k) + 236) else { return nil }
        return Int(b)
    }

    func lesen(_ k: SQKanal, in block: Data) -> Int? {
        let b = streifen(k)
        switch self {
        case .gain: return buchse(k, block).flatMap { block.wort(80028 + 4 * $0) }
        case .trim: return k.art == .input ? block.wort(b + 536) : nil
        case let .dyn(d): return d.passt(k.art) ? d.lesen(b, in: block) : nil
        case let .pan(aux):
            let ziel = aux == 0 ? 0x20 : 0x10 + aux - 1
            return block.byte(43520 + 300 * k.art.index(k.nummer) + 6 * (ziel - 0x10) + 2).map(Int.init)
        default:
            guard passt(k.art) else { return nil }
            switch self {
            case .hpfAn: return block.byte(b + 299).map(Int.init)
            case .hpfFreq: return block.wort(b + 296)
            case .eqAn: return block.byte(b + 385).map(Int.init)
            case let .eqGain(n): return block.wort(b + 336 + 6 * n)
            case let .eqFreq(n): return block.wort(b + 338 + 6 * n)
            case let .eqQ(n): return block.byte(b + 340 + 6 * n).map(Int.init)
            case let .eqForm(n): return n == 0 ? block.byte(b + 341).map(Int.init) : n == 3 ? block.byte(b + 359).map(Int.init) : nil
            default: return nil
            }
        }
    }

    private func passt(_ art: SQArt) -> Bool {
        switch self {
        case .hpfAn, .hpfFreq: Self.hatHPF(art)
        case .eqAn, .eqGain, .eqFreq, .eqQ, .eqForm: Self.hatEQ(art)
        case let .dyn(d): d.passt(art)
        default: true
        }
    }

    func rahmen(_ k: SQKanal, _ wert: Int, in block: Data) -> [UInt8]? {
        guard passt(k.art) else { return nil }
        let kanal = UInt8(k.art.index(k.nummer)), lo = UInt8(wert & 0xFF), hi = UInt8(wert >> 8 & 0xFF)
        switch self {
        case .gain: return buchse(k, block).map { [0xF7, 0x0C, 0x0C, 0x0C, UInt8($0), 1, lo, hi] }
        case let .dyn(d):
            let cat: UInt8 = d.istGate ? 0x0F : 0x13
            return [0xF7, cat, cat, d.register, kanal, 0, lo, hi]
        case .trim: return [0xF7, 0x0C, 0x0C, 0x0F, kanal, 0, lo, hi]
        case let .pan(aux): return [0xF7, 0x07, 0x07, 0x10, kanal, UInt8(aux == 0 ? 0x20 : 0x10 + aux - 1), lo, 0]
        case .hpfAn: return [0xF7, 0x0E, 0x0E, 0x0C, kanal, 0, lo, 0]
        case .hpfFreq: return [0xF7, 0x0E, 0x0E, 0x0D, kanal, 0, lo, hi]
        case .eqAn: return [0xF7, 0x11, 0x11, 0x1A, kanal, 0, lo, 0]
        case let .eqGain(n): return [0xF7, 0x11, 0x11, Self.eqRegister[n][0], kanal, 0, lo, hi]
        case let .eqFreq(n): return [0xF7, 0x11, 0x11, Self.eqRegister[n][1], kanal, 0, lo, hi]
        case let .eqQ(n): return [0xF7, 0x11, 0x11, Self.eqRegister[n][2], kanal, 0, lo, 0]
        case let .eqForm(n): return n == 0 || n == 3 ? [0xF7, 0x11, 0x11, n == 0 ? 0x0F : 0x19, kanal, 0, lo, 0] : nil
        }
    }
}

/// Umrechnungen und der gerechnete Frequenzgang für die Kurve.
enum SQKlang {
    static func hz(_ roh: Int) -> Double { pow(10, Double(roh + 9215) / 15308) }
    static func roh(hz: Double) -> Int { max(0, min(0xFFFF, Int((15308 * log10(hz) - 9215).rounded()))) }
    static func db(_ roh: Int) -> Double { Double(roh - 0x8000) / 256 }
    static func roh(db: Double) -> Int { max(0, min(0xFFFF, Int((0x8000 + 256 * db).rounded()))) }

    /// Q aus dem Byte 1…25 (aus der Kurvenbreite in MixPad bestimmt).
    static func q(_ roh: Int) -> Double {
        let breite = max(0.05, 3.17 - 0.1205 * Double(min(max(roh, 1), 25)))
        return 1 / (2 * sinh(breite * log(2) / 2))
    }

    static func frequenz(_ hz: Double) -> String {
        hz >= 1000 ? (hz / 1000).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "de_DE"))) + " kHz"
            : "\(Int(hz.rounded())) Hz"
    }

    struct Band: Equatable { var gain: Double; var hz: Double; var q: Double; var form: Int }

    /// Betrag eines Filters in dB bei `f` (Formeln nach R. Bristow-Johnson, 48 kHz).
    static func gang(_ b: Band, bei f: Double) -> Double {
        let fs = 48000.0, w0 = 2 * .pi * b.hz / fs, c = cos(w0), alpha = sin(w0) / (2 * b.q), a = pow(10, b.gain / 40)
        let z: (Double, Double, Double), n: (Double, Double, Double)
        switch b.form {
        case 6, 7: // Kuhschwanz unten bzw. oben
            let s = b.form == 6 ? 1.0 : -1.0, wurzel = 2 * a.squareRoot() * sin(w0) / 2 * 2.0.squareRoot()
            z = (a * ((a + 1) - s * (a - 1) * c + wurzel), s * 2 * a * ((a - 1) - s * (a + 1) * c), a * ((a + 1) - s * (a - 1) * c - wurzel))
            n = ((a + 1) + s * (a - 1) * c + wurzel, -s * 2 * ((a - 1) + s * (a + 1) * c), (a + 1) + s * (a - 1) * c - wurzel)
        case 10, 11: // Tiefpass bzw. Hochpass, 12 dB je Oktave
            let k = sin(w0) / 2.0.squareRoot()
            z = b.form == 10 ? ((1 - c) / 2, 1 - c, (1 - c) / 2) : ((1 + c) / 2, -(1 + c), (1 + c) / 2)
            n = (1 + k, -2 * c, 1 - k)
        default:
            guard abs(b.gain) > 0.01 else { return 0 }
            z = (1 + alpha * a, -2 * c, 1 - alpha * a)
            n = (1 + alpha / a, -2 * c, 1 - alpha / a)
        }
        let w = 2 * .pi * f / fs
        func quadrat(_ k: (Double, Double, Double)) -> Double {
            let re = k.0 + k.1 * cos(w) + k.2 * cos(2 * w), im = -(k.1 * sin(w) + k.2 * sin(2 * w))
            return re * re + im * im
        }
        return 10 * log10(max(quadrat(z) / quadrat(n), 1e-12))
    }

    static func hochpass(_ grenze: Double, bei f: Double) -> Double { -10 * log10(1 + pow(grenze / f, 4)) }
}
