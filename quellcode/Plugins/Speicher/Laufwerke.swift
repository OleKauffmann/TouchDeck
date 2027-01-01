import Foundation
import Observation
import TouchDeckKit

/// Liest jede Sekunde die Laufwerke, die in einer Kachel stehen.
@MainActor @Observable
final class Laufwerke {
    static let aktuell = Laufwerke()

    struct Laufwerk: Equatable {
        var name: String
        var fuellstand: Double
        var lesen: Double?
        var schreiben: Double?
    }

    private(set) var laufwerke: [String: Laufwerk] = [:]

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var transfers: [String: (gelesen: UInt64, geschrieben: UInt64, zeit: Date)] = [:]
    @ObservationIgnored private var fuellstaende: [String: (name: String, anteil: Double)] = [:]
    @ObservationIgnored private var fuellstandZeit = Date.distantPast

    /// Läuft nur, solange es eine Speicher-Kachel gibt.
    func sammeln(_ an: Bool) {
        guard an != (timer != nil) else { return }
        timer?.invalidate()
        timer = an ? Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.messen() }
        } : nil
        timer?.tolerance = 0.1
        if an { messen() }
    }

    static func pfade(_ daten: KachelDaten) -> [String] {
        (daten.werte["laufwerke"] ?? "").split(separator: "\n").map(String.init)
    }

    func messen() {
        let pfade = Set(Wirt.kacheln().filter { $0.typ == "laufwerke" }.flatMap { Laufwerke.pfade($0.daten) })
        // Füllstand nur alle 60 s, außer ein Laufwerk ist neu dazugekommen.
        let zeit = Date()
        let auffrischen = zeit.timeIntervalSince(fuellstandZeit) >= 60
        if auffrischen { fuellstandZeit = zeit }
        var neu: [String: Laufwerk] = [:]
        for pfad in pfade {
            let transfer = LaufwerkQuellen.transfer(pfad)
            // Abgezogene Laufwerke sofort bemerken, neu eingesteckte sofort lesen.
            if !FileManager.default.fileExists(atPath: pfad) { fuellstaende[pfad] = nil; transfers[pfad] = nil; continue }
            if auffrischen || fuellstaende[pfad] == nil { fuellstaende[pfad] = LaufwerkQuellen.fuellstand(pfad) }
            guard let f = fuellstaende[pfad] else { continue }
            var l = Laufwerk(name: f.name, fuellstand: f.anteil)
            if let t = transfer {
                if let alt = transfers[pfad], t.gelesen >= alt.gelesen, t.geschrieben >= alt.geschrieben {
                    let dauer = max(zeit.timeIntervalSince(alt.zeit), 0.1)
                    l.lesen = Double(t.gelesen - alt.gelesen) / dauer
                    l.schreiben = Double(t.geschrieben - alt.geschrieben) / dauer
                }
                transfers[pfad] = (t.gelesen, t.geschrieben, zeit)
            }
            neu[pfad] = l
        }
        if neu != laufwerke { laufwerke = neu }
    }

    /// MB/s wie im Entwurf.
    static func rate(_ bytesJeSekunde: Double?) -> String {
        guard let b = bytesJeSekunde else { return "–" }
        return "\(Int((b / 1_000_000).rounded()).formatted(.number.locale(Locale(identifier: "de_DE")))) MB/s"
    }
}
