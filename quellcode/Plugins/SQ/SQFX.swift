import Foundation
import TouchDeckKit

/// Ein Regler eines Effekts. Bedeutung und Wertebereich gelten nur für den Effekttyp, an dem sie gemessen wurden.
struct FXRegler: Identifiable, Sendable {
    var index: Int
    var name: String
    var min: Int
    var max: Int
    var text: @Sendable (Int) -> String
    /// Schalter: Beschriftung für 0x8000 und 0x8010.
    var schalter: [String]?
    /// Rohwert je Feinschritt; mit Angabe gibt es −/+.
    var schritt: Int?
    var id: Int { index }
}

/// Effekte im FX-Rack: Typcodes und Reglerlisten aus ~/Applications/Allen-Heath-SQ/SQ-Protokoll (fx.*, am SQ5 gemessen).
enum SQFX {
    static let plaetze = 8
    static func lage(_ slot: Int) -> Int { 87404 + 154 * slot }

    enum Art { case hall, chorus, doppler, delay, kompressor, subbass, gate, flanger, phaser, unbekannt }

    static func typName(_ code: Int) -> String {
        switch code {
        case 0: "leer"
        case 2: "Classic Reverb"
        case 3: "Hall"
        case 4: "EMT Reverb"
        case 5: "Room"
        case 7: "Flanger"
        case 8: "Chorus"
        case 9: "ADT Doubler"
        case 12: "Symphonic Chorus"
        case 13: "Sub Harmonics"
        case 14: "Gated Verb"
        case 16: "Phaser"
        case 29: "Multiband-Kompressor 4"
        case 30: "Multiband-Kompressor 3"
        case 35: "Stereo Tap Delay"
        default: "Effekt \(code)"
        }
    }

    /// Kurzform für kleine Tasten.
    static func kurz(_ code: Int) -> String {
        switch code {
        case 2: "Classic"
        case 4: "EMT"
        case 9: "ADT"
        case 12: "Symph."
        case 13: "Sub"
        case 14: "Gated"
        case 29: "Multi 4"
        case 30: "Multi 3"
        case 35: "Delay"
        default: typName(code)
        }
    }

    static func art(_ code: Int) -> Art {
        switch code {
        case 2...5: .hall
        case 8, 12: .chorus
        case 9: .doppler
        case 7: .flanger
        case 16: .phaser
        case 14: .gate
        case 35, 34, 36: .delay
        case 29, 30: .kompressor
        case 13: .subbass
        default: .unbekannt
        }
    }

    private static let hz: @Sendable (Int) -> String = { SQKlang.frequenz(SQKlang.hz($0)) }
    private static func prozent(_ a: Int, _ b: Int) -> @Sendable (Int) -> String {
        { "\(Int((Double($0 - a) / Double(b - a) * 100).rounded())) %" }
    }
    private static func teil(_ durch: Double, _ einheit: String, _ stellen: Int = 0) -> @Sendable (Int) -> String {
        { (Double($0 - 0x8000) / durch).formatted(.number.precision(.fractionLength(stellen)).locale(Locale(identifier: "de_DE"))) + einheit }
    }
    private static func zeit(_ ref: Int, _ ms0: Double) -> @Sendable (Int) -> String {
        { roh in
            let ms = ms0 * pow(10, Double(roh - ref) / 5955)
            let de = Locale(identifier: "de_DE")
            return ms >= 1000 ? (ms / 1000).formatted(.number.precision(.fractionLength(2)).locale(de)) + " s"
                : ms.formatted(.number.precision(.fractionLength(ms < 10 ? 1 : 0)).locale(de)) + " ms"
        }
    }

    private static func r(_ i: Int, _ n: String, _ a: Int, _ b: Int, _ t: (@Sendable (Int) -> String)? = nil, schritt: Int? = nil) -> FXRegler {
        FXRegler(index: i, name: n, min: a, max: b, text: t ?? prozent(a, b), schritt: schritt)
    }
    private static func s(_ i: Int, _ n: String, _ aus: String = "Aus", _ an: String = "Ein") -> FXRegler {
        FXRegler(index: i, name: n, min: 0x8000, max: 0x8010, text: { $0 >= 0x8008 ? an : aus }, schalter: [aus, an])
    }

    private static let decay: @Sendable (Int) -> String = {
        (0.4 * pow(4.49 / 0.4, Double($0 - 0x827B) / Double(0x9AD1 - 0x827B)))
            .formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "de_DE"))) + " s"
    }

    private static let baender = ["LF", "LM", "HM", "HF"]

    /// Regler des Effekts; leer, wenn er noch nicht vermessen ist.
    static func regler(_ code: Int) -> [FXRegler] {
        switch code {
        case 2...5: [
            r(2, "Predelay", 0x8008, 0x8A95, teil(16, " ms"), schritt: 16), r(3, "Decay", 0x827B, 0x9AD1, decay),
            r(0, "LF Cut", 0x29B3, 0x7797, hz), r(1, "HF Cut", 0xA16E, 0xDD22, hz),
            r(4, "HF Decay", 0xA16F, 0xDD23, hz), r(5, "HF Slope", 0x8010, 0x80A0, teil(16, "", 1)),
        ]
        case 8: [
            r(2, "Rate", 0x8015, 0x813F), r(3, "Depth", 0x8015, 0x813F), r(8, "Pan Speed", 0x8014, 0x813E),
            r(9, "Pan Depth", 0x8002, 0x93FC), s(1, "LFO Split", "Mono", "Stereo"), s(5, "Multi Voice"),
        ]
        case 9: [
            r(3, "Thickness", 0x8011, 0x813B), r(5, "Separation", 0x8013, 0x813D), r(7, "Pan Speed", 0x8012, 0x813C),
            r(8, "Pan Depth", 0x8004, 0x93FE), s(6, "Spur", "Double", "Quad"),
        ]
        case 35: [
            r(0, "Zeit links", 11, 2693, { "\($0) ms" }, schritt: 1), r(1, "Zeit rechts", 11, 2693, { "\($0) ms" }, schritt: 1),
            r(3, "Feedback", 0x8016, 0x8140), r(4, "Width", 0x8010, 0x813A),
            r(5, "Input tief", 0x29D5, 0xC55F, hz), r(6, "Input hoch", 0x779D, 0xDD2C, hz),
            r(7, "FB-Filter", 0x8F68, 0xDD26, hz), r(8, "FB-Slope", 0x8017, 0x809F),
            s(9, "Link"), s(2, "Scatter"), s(10, "Tap", "Lokal", "Global"), s(13, "Anzeige", "BPM", "ms"),
        ]
        case 29:
            baender.enumerated().map { r($0.offset, "Thr \($0.element)", 0x7D20, 0x8120, teil(16, " dB", 1)) }
            + baender.enumerated().map { r(8 + $0.offset, "Gain \($0.element)", 0x7F44, 0x823F, teil(32, " dB", 1)) }
            + baender.enumerated().map { r(12 + $0.offset, "Ratio \($0.element)", 0x8002, 0x833C) }
            + baender.enumerated().map { r(28 + $0.offset, "Attack \($0.element)", 0x39AA, 0x7F73, zeit(14762, 0.3)) }
            + baender.enumerated().map { r(32 + $0.offset, "Release \($0.element)", 0x6D5D, 0x92A0, zeit(28001, 50)) }
            + baender.enumerated().map { s(4 + $0.offset, "Band \($0.element)") }
            + [r(20, "LF / LM", 0x29D0, 0xDA6B, hz), r(21, "LM / HM", 0x29D0, 0xDA70, hz), r(22, "HM / HF", 0x29D0, 0xDA6B, hz),
               r(24, "Master", 0x7E87, 0x817E, teil(32, " dB", 1)), s(26, "Knee", "Hart", "Weich")]
        case 13: [
            r(0, "LF Input", 0x7FA7, 0x80C0), r(1, "Infra Level", 0x8016, 0x8140), r(2, "Sub Level", 0x8012, 0x813C),
            r(3, "Upper Cut", 0x479B, 0x61D2, hz), s(4, "Modus", "Infra Bass", "Lost Fund."),
        ]
        default: []
        }
    }
}
