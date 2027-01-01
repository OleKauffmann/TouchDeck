import Foundation
import TouchDeckKit

/// Gate und Kompressor eines Kanals: Register und Lage im Zustandsblock nach dem SQ-Protokoll (gate.*, comp.*).
enum SQDyn: Hashable, Sendable, CaseIterable {
    case gateAn, gateThr, gateDepth, gateAttack, gateHold, gateRelease
    case compAn, compRMS, compThr, compRatio, compGain, compAttack, compRelease, compKnee

    var istGate: Bool { [.gateAn, .gateThr, .gateDepth, .gateAttack, .gateHold, .gateRelease].contains(self) }

    static func hatGate(_ art: SQArt) -> Bool { art == .input }
    static func hatComp(_ art: SQArt) -> Bool { [.input, .group, .aux, .lr, .matrix].contains(art) }
    func passt(_ art: SQArt) -> Bool { istGate ? Self.hatGate(art) : Self.hatComp(art) }

    var register: UInt8 {
        switch self {
        case .gateAn, .compAn: 0x0C
        case .compRMS: 0x0D
        case .gateThr, .compThr: 0x0E
        case .gateDepth, .compRatio: 0x0F
        case .gateAttack, .compGain: 0x10
        case .gateRelease, .compAttack: 0x11
        case .gateHold, .compRelease: 0x12
        case .compKnee: 0x13
        }
    }

    /// Lage relativ zum Kanalstreifen.
    func lesen(_ streifen: Int, in block: Data) -> Int? {
        func byte(_ i: Int) -> Int? { block.byte(streifen + i).map(Int.init) }
        return switch self {
        case .gateAn: byte(333)
        case .gateThr: block.wort(streifen + 310)
        case .gateDepth: block.wort(streifen + 312)
        case .gateAttack: block.wort(streifen + 304)
        case .gateHold: block.wort(streifen + 308)
        case .gateRelease: block.wort(streifen + 306)
        case .compAn: byte(514)
        case .compRMS: byte(513).map { $0 & 1 }
        case .compThr: block.wort(streifen + 460)
        case .compRatio: byte(479)
        case .compGain: block.wort(streifen + 462)
        case .compAttack: block.wort(streifen + 456)
        case .compRelease: block.wort(streifen + 458)
        case .compKnee: byte(484).map { $0 & 1 }
        }
    }

    /// Mit geladenem Ducker gelten andere Register; dann wird nichts angeboten.
    static func ducker(_ streifen: Int, in block: Data) -> Bool { block.byte(streifen + 513) == 5 }

    static let ratios = ["1", "1,03", "1,05", "1,07", "1,1", "1,15", "1,2", "1,25", "1,3", "1,35", "1,4", "1,5", "1,6", "1,7", "1,8", "1,9",
                         "2", "2,3", "2,5", "2,7", "3", "3,3", "3,5", "3,7", "4", "4,3", "4,5", "4,7", "5", "5,3", "5,5", "5,7",
                         "6", "7", "8", "10", "12", "16", "20", "40", "∞"]

    static func ms(_ roh: Int) -> Double { exp(-6.911963 + 0.000386629 * Double(roh)) }
    static func roh(ms: Double) -> Int { Int(((log(ms) + 6.911963) / 0.000386629).rounded()) }

    /// Wertebereich (Rohwert) für die Regler.
    var bereich: ClosedRange<Int> {
        func db(_ a: Double, _ b: Double) -> ClosedRange<Int> { SQKlang.roh(db: a)...SQKlang.roh(db: b) }
        func zeit(_ a: Double, _ b: Double) -> ClosedRange<Int> { Self.roh(ms: a)...Self.roh(ms: b) }
        return switch self {
        case .gateThr: db(-72, 18)
        case .gateDepth: db(0, 80)
        case .gateAttack: zeit(0.05, 300)
        case .gateHold: zeit(10, 5000)
        case .gateRelease: zeit(2, 5000)
        case .compThr: db(-46, 18)
        case .compRatio: 0...40
        case .compGain: db(0, 18)
        case .compAttack: zeit(0.03, 300)
        case .compRelease: zeit(50, 2000)
        case .gateAn, .compAn, .compRMS, .compKnee: 0...1
        }
    }
}
