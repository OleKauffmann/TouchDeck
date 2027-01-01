import Foundation
import IOKit

/// Liest Sensoren aus dem System Management Controller.
/// Aufbau der Anfrage und Schlüssel nach exelban/stats (MIT, siehe Lizenzen/Stats.txt).
final class SMC {
    private var verbindung: io_connect_t = 0
    /// Größe und Typ je Schlüssel; unbekannte Schlüssel werden mit nil gemerkt.
    private var infos: [String: (groesse: UInt32, typ: String)?] = [:]

    init?() {
        let dienst = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard dienst != 0 else { return nil }
        defer { IOObjectRelease(dienst) }
        guard IOServiceOpen(dienst, mach_task_self_, 0, &verbindung) == kIOReturnSuccess else { return nil }
    }

    deinit { IOServiceClose(verbindung) }

    // Die C-Struktur ist 80 Byte groß: Schlüssel 0, Datengröße 28, Datentyp 32, Ergebnis 40, Kommando 42, Daten 48.
    private func rufen(_ schluessel: String, kommando: UInt8, groesse: UInt32 = 0) -> [UInt8]? {
        var ein = [UInt8](repeating: 0, count: 80), aus = ein
        let code = schluessel.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        ein.withUnsafeMutableBytes {
            $0.storeBytes(of: code, toByteOffset: 0, as: UInt32.self)
            $0.storeBytes(of: groesse, toByteOffset: 28, as: UInt32.self)
            $0.storeBytes(of: kommando, toByteOffset: 42, as: UInt8.self)
        }
        var laenge = aus.count
        guard IOConnectCallStructMethod(verbindung, 2, ein, ein.count, &aus, &laenge) == kIOReturnSuccess,
              aus[40] == 0 else { return nil }
        return aus
    }

    func wert(_ schluessel: String) -> Double? {
        if infos[schluessel] == nil {
            infos[schluessel] = .some(rufen(schluessel, kommando: 9).map { a in
                a.withUnsafeBytes {
                    let typ = $0.loadUnaligned(fromByteOffset: 32, as: UInt32.self)
                    let zeichen = [24, 16, 8, 0].map { UInt8(typ >> $0 & 0xFF) }
                    return ($0.loadUnaligned(fromByteOffset: 28, as: UInt32.self), String(decoding: zeichen, as: UTF8.self))
                }
            })
        }
        guard let info = infos[schluessel] ?? nil,
              let a = rufen(schluessel, kommando: 5, groesse: info.groesse) else { return nil }
        let b = Array(a[48..<80])
        switch info.typ {
        case "flt ": return Double(b.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
        case "ui8 ": return Double(b[0])
        case "ui16": return Double(UInt16(b[0]) << 8 | UInt16(b[1]))
        case "sp78": return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
        case "fpe2": return Double(UInt16(b[0]) << 8 | UInt16(b[1])) / 4
        default: return nil
        }
    }
}
