import Foundation
import IOKit

/// Takt und Stromverbrauch der GPU über IOReport, ohne Administratorrechte.
/// Verfahren nach exelban/stats (MIT, siehe Lizenzen/Stats.txt). Fehlt etwas, gibt es keine Werte.
final class GPUTakt {
    struct Wert: Equatable {
        /// Beschäftigte Zeit, gewichtet mit dem Takt: 0…1 von der Höchstleistung.
        var last: Double
        /// Mittlerer Takt, solange die GPU arbeitete.
        var mhz: Double
        var watt: Double?
    }

    private typealias Kanaele = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
    private typealias Abonnieren = @convention(c) (UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> OpaquePointer?
    private typealias Proben = @convention(c) (OpaquePointer, CFMutableDictionary?, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias Differenz = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias Text = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias Anzahl = @convention(c) (CFDictionary) -> Int32
    private typealias Zustand = @convention(c) (CFDictionary, Int32) -> Unmanaged<CFString>?
    private typealias Zahl = @convention(c) (CFDictionary, Int32) -> Int64

    private struct Abo {
        var abo: OpaquePointer
        var kanaele: CFMutableDictionary
        var letzte: CFDictionary?
    }

    private let proben: Proben
    private let differenz: Differenz
    private let kanalName: Text
    private let einheit: Text
    private let anzahl: Anzahl
    private let zustand: Zustand
    private let verweildauer: Zahl
    private let ganzzahl: Zahl
    private let takte: [Double]
    private var zustaende: Abo
    private var energie: Abo?
    private var zeit = Date()

    init?() {
        guard let h = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW) else { return nil }
        func f<T>(_ name: String, _ typ: T.Type) -> T? { dlsym(h, name).map { unsafeBitCast($0, to: T.self) } }
        guard let kanaele = f("IOReportCopyChannelsInGroup", Kanaele.self),
              let abonnieren = f("IOReportCreateSubscription", Abonnieren.self),
              let proben = f("IOReportCreateSamples", Proben.self),
              let differenz = f("IOReportCreateSamplesDelta", Differenz.self),
              let kanalName = f("IOReportChannelGetChannelName", Text.self),
              let einheit = f("IOReportChannelGetUnitLabel", Text.self),
              let anzahl = f("IOReportStateGetCount", Anzahl.self),
              let zustand = f("IOReportStateGetNameForIndex", Zustand.self),
              let verweildauer = f("IOReportStateGetResidency", Zahl.self),
              let ganzzahl = f("IOReportSimpleGetIntegerValue", Zahl.self) else { return nil }
        func abo(_ gruppe: String, _ untergruppe: String?) -> Abo? {
            guard let k = kanaele(gruppe as CFString, untergruppe as CFString?, 0, 0, 0)?.takeRetainedValue() else { return nil }
            var gewaehlt: Unmanaged<CFMutableDictionary>?
            guard let a = abonnieren(nil, k, &gewaehlt, 0, nil), let g = gewaehlt?.takeRetainedValue() else { return nil }
            return Abo(abo: a, kanaele: g)
        }
        let takte = Self.taktstufen()
        guard !takte.isEmpty, let z = abo("GPU Stats", "GPU Performance States") else { return nil }
        (self.proben, self.differenz, self.kanalName, self.einheit, self.anzahl) = (proben, differenz, kanalName, einheit, anzahl)
        (self.zustand, self.verweildauer, self.ganzzahl, self.takte) = (zustand, verweildauer, ganzzahl, takte)
        zustaende = z
        energie = abo("Energy Model", nil)
    }

    /// Die Taktstufen des Chips in MHz, aufsteigend.
    private static func taktstufen() -> [Double] {
        var liste: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleARMIODevice"), &liste) == kIOReturnSuccess else { return [] }
        defer { IOObjectRelease(liste) }
        var takte: [Double] = []
        while case let e = IOIteratorNext(liste), e != 0 {
            defer { IOObjectRelease(e) }
            guard let d = IORegistryEntryCreateCFProperty(e, "voltage-states9-sram" as CFString, nil, 0)?.takeRetainedValue() as? Data else { continue }
            // Paare aus Takt (Hz) und Spannung.
            takte = stride(from: 0, to: d.count - 7, by: 8)
                .map { i in Double(d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: i, as: UInt32.self) }) / 1_000_000 }
                .filter { $0 > 0 }
        }
        return takte
    }

    /// Verweildauer je Stufe (ohne „OFF“ in der Reihenfolge der Takte) zu Last und mittlerem Takt.
    static func rechnen(aus: Int64, stufen: [Int64], takte: [Double]) -> (last: Double, mhz: Double)? {
        let paare = zip(stufen, takte)
        let aktiv = paare.reduce(0.0) { $0 + Double($1.0) }
        let gesamt = Double(aus) + aktiv
        guard gesamt > 0, let hoechst = takte.max(), hoechst > 0 else { return nil }
        let summe = paare.reduce(0.0) { $0 + Double($1.0) * $1.1 }
        return (summe / gesamt / hoechst, aktiv > 0 ? summe / aktiv : 0)
    }

    /// Mittel seit dem letzten Aufruf; beim ersten `nil`.
    func lesen() -> Wert? {
        let jetzt = Date()
        let dauer = jetzt.timeIntervalSince(zeit)
        zeit = jetzt
        var energieAbo = energie
        let verbrauch = energieAbo.map { _ in kanaeleSeit(&energieAbo!) } ?? []
        energie = energieAbo
        var watt: Double?
        for k in verbrauch where kanalName(k)?.takeUnretainedValue() as String? == "GPU Energy" {
            let teiler: Double = switch einheit(k)?.takeUnretainedValue() as String? {
            case "mJ": 1e3
            case "uJ": 1e6
            default: 1e9
            }
            if dauer > 0 { watt = Double(ganzzahl(k, 0)) / teiler / dauer }
        }
        for k in kanaeleSeit(&zustaende) where kanalName(k)?.takeUnretainedValue() as String? == "GPUPH" {
            var aus: Int64 = 0
            var stufen: [Int64] = []
            for i in 0..<anzahl(k) {
                let name = zustand(k, i)?.takeUnretainedValue() as String? ?? ""
                if name == "OFF" { aus += verweildauer(k, i) } else { stufen.append(verweildauer(k, i)) }
            }
            return Self.rechnen(aus: aus, stufen: stufen, takte: takte).map { Wert(last: $0.last, mhz: $0.mhz, watt: watt) }
        }
        return nil
    }

    private func kanaeleSeit(_ abo: inout Abo) -> [CFDictionary] {
        guard let neu = proben(abo.abo, abo.kanaele, nil)?.takeRetainedValue() else { return [] }
        defer { abo.letzte = neu }
        guard let alt = abo.letzte, let d = differenz(alt, neu, nil)?.takeRetainedValue() as? [String: Any],
              let kanaele = d["IOReportChannels"] as? [NSDictionary] else { return [] }
        return kanaele.map { $0 as CFDictionary }
    }
}
