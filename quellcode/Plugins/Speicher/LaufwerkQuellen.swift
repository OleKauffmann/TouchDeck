import Foundation
import IOKit

/// Füllstand und Durchsatz eines Laufwerks; `nil`, wenn nichts zu lesen ist.
enum LaufwerkQuellen {
    static func fuellstand(_ pfad: String) -> (name: String, anteil: Double)? {
        let url = URL(fileURLWithPath: pfad)
        guard let w = try? url.resourceValues(forKeys: [.volumeNameKey, .volumeTotalCapacityKey,
                                                        .volumeAvailableCapacityKey,
                                                        .volumeAvailableCapacityForImportantUsageKey,
                                                        .volumeURLKey]),
              // Ein nicht eingehängtes /Volumes/… würde sonst die Werte des Startvolumes liefern.
              w.volume?.path == url.path,
              let gesamt = w.volumeTotalCapacity, gesamt > 0 else { return nil }
        let wichtig = w.volumeAvailableCapacityForImportantUsage ?? 0
        let frei = wichtig > 0 ? Double(wichtig) : Double(w.volumeAvailableCapacity ?? 0)
        return (w.volumeName ?? url.lastPathComponent, 1 - frei / Double(gesamt))
    }

    /// Gelesene und geschriebene Bytes des Geräts, auf dem das Volume liegt.
    static func transfer(_ pfad: String) -> (gelesen: UInt64, geschrieben: UInt64)? {
        var fs = statfs()
        guard statfs(pfad, &fs) == 0 else { return nil }
        let geraet = withUnsafeBytes(of: fs.f_mntfromname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        guard geraet.hasPrefix("/dev/"),
              let suche = IOBSDNameMatching(kIOMainPortDefault, 0, String(geraet.dropFirst(5))) else { return nil }
        var dienst = IOServiceGetMatchingService(kIOMainPortDefault, suche)
        // Vom Volume aufwärts bis zum Gerätetreiber (bei APFS liegen Container dazwischen).
        while dienst != 0 {
            if IOObjectConformsTo(dienst, "IOBlockStorageDriver") != 0 {
                defer { IOObjectRelease(dienst) }
                let s = eigenschaft(dienst, "Statistics") as? [String: Any]
                guard let r = s?["Bytes (Read)"] as? NSNumber, let w = s?["Bytes (Write)"] as? NSNumber else { return nil }
                return (r.uint64Value, w.uint64Value)
            }
            var eltern: io_registry_entry_t = 0
            let ok = IORegistryEntryGetParentEntry(dienst, kIOServicePlane, &eltern) == KERN_SUCCESS
            IOObjectRelease(dienst)
            dienst = ok ? eltern : 0
        }
        return nil
    }

    // MARK: IOKit

    private static func dienste(_ klasse: String) -> [io_service_t] {
        var liste: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(klasse), &liste) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(liste) }
        var ergebnis: [io_service_t] = []
        while case let d = IOIteratorNext(liste), d != 0 { ergebnis.append(d) }
        return ergebnis
    }

    private static func eigenschaft(_ dienst: io_registry_entry_t, _ name: String) -> Any? {
        IORegistryEntryCreateCFProperty(dienst, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
