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
    /// 0…1, solange gesichert wird; `nil`, wenn das Programm nichts meldet.
    var fortschritt: Double?

    enum Lage: Equatable { case nie, laeuft, gut, warnung, fehler, abgebrochen, ueberfaellig, unlesbar }

    static let vorgabe = "~/Library/Application Support/DTBackup/status.json"

    static func lesen(_ daten: Data) -> Sicherungsstatus? {
        guard let w = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any],
              let zustand = w["zustand"] as? String else { return nil }
        let format = ISO8601DateFormatter()
        func zeit(_ k: String) -> Date? { (w[k] as? String).flatMap(format.date) }
        return Sicherungsstatus(name: w["name"] as? String ?? "Backup", zustand: zustand, beginn: zeit("beginn"),
                                letzterErfolg: zeit("letzterErfolg"), meldung: w["meldung"] as? String ?? "",
                                gueltigTage: (w["gueltigTage"] as? NSNumber)?.intValue ?? 8,
                                fortschritt: (w["fortschritt"] as? NSNumber).map { min(max($0.doubleValue, 0), 1) })
    }

    /// Die letzte erfolgreiche Sicherung ist älter als `tage`; 0 schaltet das ab. Ohne je eine Sicherung: nein.
    func alarm(_ jetzt: Date, nach tage: Int) -> Bool {
        guard tage > 0, zustand != "laeuft", let letzterErfolg else { return false }
        return jetzt.timeIntervalSince(letzterErfolg) > Double(tage) * 86400
    }

    static let warnTage = 14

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
            let alarm = status?.alarm(t.date, nach: kachel.warnTage ?? Sicherungsstatus.warnTage) == true
            Glas(ausrichtung: .center) {
                VStack(spacing: 0.6 * u) {
                    Ueberschrift(text: kachel.titel ?? status?.name ?? "DEVONthink-Backup")
                    Image(systemName: zeichen).schrift(u, 4, .bold).foregroundStyle(farbe)
                    Text(text).schrift(u, 2.2, .bold).foregroundStyle(farbe)
                    if lage == .laeuft, let anteil = status?.fortschritt {
                        HStack(spacing: u) {
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.12))
                                    Capsule().fill(Theme.cyan).frame(width: g.size.width * anteil)
                                }
                            }
                            .frame(height: 1.2 * u)
                            Text("\(Int((anteil * 100).rounded())) %").schrift(u, 1.8, .bold).monospacedDigit()
                        }
                    }
                    if let erfolg = status?.letzterErfolg {
                        Text("zuletzt " + erfolg.formatted(.relative(presentation: .named))).schrift(u, 1.6)
                    }
                    if let m = status?.meldung, !m.isEmpty {
                        Text(m).schrift(u, 1.4).foregroundStyle(Theme.gedimmt).lineLimit(2)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.5).multilineTextAlignment(.center)
            }
            .overlay { if alarm { Blinken() } }
        }
        .task(id: kachel.datei) {
            let pfad = ((kachel.datei ?? Sicherungsstatus.vorgabe) as NSString).expandingTildeInPath
            while !Task.isCancelled {
                let daten = FileManager.default.contents(atPath: pfad)
                vorhanden = daten != nil
                status = daten.flatMap(Sicherungsstatus.lesen)
                try? await Task.sleep(for: .seconds(status?.zustand == "laeuft" ? 3 : 15))
            }
        }
    }
}

/// Rot, das im Sekundentakt an- und ausgeht.
struct Blinken: View {
    @Environment(\.u) private var u

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.8)) { t in
            let an = Int(t.date.timeIntervalSinceReferenceDate / 0.8) % 2 == 0
            RoundedRectangle(cornerRadius: 2.4 * u)
                .fill(Theme.rot.opacity(an ? 0.35 : 0))
                .strokeBorder(Theme.rot.opacity(an ? 1 : 0.25), lineWidth: 0.6 * u)
        }
        .allowsHitTesting(false)
    }
}
