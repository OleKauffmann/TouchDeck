import AppKit
import SwiftUI

/// Ergebnis der letzten Sicherung aus einer kleinen Statusdatei, die das Backup-Programm schreibt
/// (Format in der Hilfe). Ohne Angabe die von DTBackup.
struct Sicherungsstatus: Equatable, Sendable {
    var name = "Backup"
    var zustand = ""
    var beginn: Date?
    var letzterErfolg: Date?
    var meldung = ""
    var gueltigTage = 8

    enum Lage: Equatable { case nie, laeuft, gut, warnung, fehler, abgebrochen, ueberfaellig, unlesbar }

    static let vorgabe = "~/Library/Application Support/DTBackup/status.json"

    static func lesen(_ daten: Data) -> Sicherungsstatus? {
        guard let w = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any],
              let zustand = w["zustand"] as? String else { return nil }
        let format = ISO8601DateFormatter()
        func zeit(_ k: String) -> Date? { (w[k] as? String).flatMap(format.date) }
        return Sicherungsstatus(name: w["name"] as? String ?? "Backup", zustand: zustand, beginn: zeit("beginn"),
                                letzterErfolg: zeit("letzterErfolg"), meldung: w["meldung"] as? String ?? "",
                                gueltigTage: (w["gueltigTage"] as? NSNumber)?.intValue ?? 8)
    }

    func lage(_ jetzt: Date) -> Lage {
        if zustand == "laeuft" {
            return jetzt.timeIntervalSince(beginn ?? .distantPast) > 12 * 3600 ? .abgebrochen : .laeuft
        }
        if zustand == "fehler" { return .fehler }
        guard let letzterErfolg else { return .nie }
        if jetzt.timeIntervalSince(letzterErfolg) > Double(gueltigTage) * 86400 { return .ueberfaellig }
        return zustand == "warnung" ? .warnung : .gut
    }
}

struct SicherungsstatusKachel: View {
    @Environment(\.u) private var u
    var kachel: Kachel
    @State private var status: Sicherungsstatus?
    @State private var vorhanden = false

    var body: some View {
        TimelineView(.everyMinute) { t in
            let lage = status?.lage(t.date) ?? (vorhanden ? .unlesbar : .nie)
            let (text, zeichen, farbe): (String, String, Color) = switch lage {
            case .nie: ("noch nie gesichert", "questionmark.circle", Theme.gedimmt)
            case .laeuft: ("sichert gerade", "arrow.triangle.2.circlepath", Theme.cyan)
            case .gut: ("in Ordnung", "checkmark.circle.fill", Theme.gruen)
            case .warnung: ("mit Warnungen", "exclamationmark.triangle.fill", Theme.orange)
            case .fehler: ("fehlgeschlagen", "xmark.octagon.fill", Theme.rot)
            case .abgebrochen: ("abgebrochen", "xmark.octagon.fill", Theme.rot)
            case .ueberfaellig: ("überfällig", "clock.badge.exclamationmark.fill", Theme.rot)
            case .unlesbar: ("Datei unlesbar", "questionmark.circle", Theme.orange)
            }
            Glas(ausrichtung: .center) {
                VStack(spacing: 0.6 * u) {
                    Ueberschrift(text: kachel.titel ?? status?.name ?? "Backup")
                    Image(systemName: zeichen).schrift(u, 4, .bold).foregroundStyle(farbe)
                    Text(text).schrift(u, 2.2, .bold).foregroundStyle(farbe)
                    if let erfolg = status?.letzterErfolg {
                        Text("zuletzt " + erfolg.formatted(.relative(presentation: .named))).schrift(u, 1.6)
                    }
                    if let m = status?.meldung, !m.isEmpty {
                        Text(m).schrift(u, 1.4).foregroundStyle(Theme.gedimmt).lineLimit(2)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.5).multilineTextAlignment(.center)
            }
        }
        .task(id: kachel.datei) {
            let pfad = ((kachel.datei ?? Sicherungsstatus.vorgabe) as NSString).expandingTildeInPath
            while !Task.isCancelled {
                let daten = FileManager.default.contents(atPath: pfad)
                vorhanden = daten != nil
                status = daten.flatMap(Sicherungsstatus.lesen)
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }
}
