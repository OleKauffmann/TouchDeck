import Foundation
import IOKit

/// Die Systemquellen. Jede liefert nil, wenn der Wert nicht gelesen werden kann.
enum Quellen {
    // MARK: CPU

    /// Summe über alle Kerne seit dem Start.
    static func cpuTakte() -> (aktiv: UInt64, gesamt: UInt64)? {
        var anzahl: natural_t = 0, laenge: mach_msg_type_number_t = 0
        var info: processor_info_array_t?
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &anzahl, &info, &laenge) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(laenge) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        var aktiv: UInt64 = 0, gesamt: UInt64 = 0
        for kern in 0..<Int(anzahl) {
            let t = (0..<Int(CPU_STATE_MAX)).map { UInt64(UInt32(bitPattern: info[kern * Int(CPU_STATE_MAX) + $0])) }
            let summe = t.reduce(0, +)
            gesamt += summe
            aktiv += summe - t[Int(CPU_STATE_IDLE)]
        }
        return (aktiv, gesamt)
    }

    // MARK: GPU

    static func gpuLast() -> Double? {
        dienste("IOAccelerator").compactMap { dienst -> Double? in
            defer { IOObjectRelease(dienst) }
            let s = eigenschaft(dienst, "PerformanceStatistics") as? [String: Any]
            return (s?["Device Utilization %"] as? NSNumber)?.doubleValue
        }.max()
    }

    // MARK: RAM

    /// Belegter Speicher in Byte, gerechnet wie in Stats.
    static func ramBelegt() -> Double? {
        var s = vm_statistics64()
        var anzahl = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ergebnis = withUnsafeMutablePointer(to: &s) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(anzahl)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &anzahl)
            }
        }
        guard ergebnis == KERN_SUCCESS else { return nil }
        let seiten = Int64(s.active_count) + Int64(s.inactive_count) + Int64(s.speculative_count)
            + Int64(s.wire_count) + Int64(s.compressor_page_count)
            - Int64(s.purgeable_count) - Int64(s.external_page_count)
        return Double(seiten) * Double(sysconf(_SC_PAGESIZE))
    }

    static func sysctl(_ name: String) -> Int? {
        var wert: Int32 = 0
        var laenge = MemoryLayout<Int32>.size
        return sysctlbyname(name, &wert, &laenge, nil, 0) == 0 ? Int(wert) : nil
    }

    // MARK: Netzwerk

    /// Empfangene und gesendete Bytes je Netzwerkanschluss (en…). VPN-Tunnel zählen nicht doppelt.
    static func netz() -> [String: (empfangen: UInt64, gesendet: UInt64)] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var laenge = 0
        guard Darwin.sysctl(&mib, 6, nil, &laenge, nil, 0) == 0, laenge > 0 else { return [:] }
        var puffer = [UInt8](repeating: 0, count: laenge)
        guard Darwin.sysctl(&mib, 6, &puffer, &laenge, nil, 0) == 0 else { return [:] }
        var ergebnis: [String: (empfangen: UInt64, gesendet: UInt64)] = [:]
        puffer.withUnsafeBytes { p in
            var stelle = 0
            while stelle + MemoryLayout<if_msghdr>.size <= laenge {
                let kopf = p.loadUnaligned(fromByteOffset: stelle, as: if_msghdr.self)
                guard kopf.ifm_msglen > 0 else { break }
                if Int32(kopf.ifm_type) == RTM_IFINFO2, stelle + MemoryLayout<if_msghdr2>.size <= laenge {
                    let m = p.loadUnaligned(fromByteOffset: stelle, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(m.ifm_index), &name) != nil {
                        let text = String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                        if text.hasPrefix("en") { ergebnis[text] = (m.ifm_data.ifi_ibytes, m.ifm_data.ifi_obytes) }
                    }
                }
                stelle += Int(kopf.ifm_msglen)
            }
        }
        return ergebnis
    }

    // MARK: Laufwerke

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
