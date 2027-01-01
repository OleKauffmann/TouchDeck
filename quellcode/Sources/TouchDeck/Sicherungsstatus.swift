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
    /// In der Reihenfolge der Verarbeitung; leer, wenn das Programm keine Liste schreibt.
    var datenbanken: [Datenbank] = []

    struct Datenbank: Equatable, Sendable {
        var name: String
        /// Größe im Verhältnis zu allen Datenbanken des Laufs.
        var anteil: Double
        var schritt: String
    }

    enum Stufe: Equatable { case gesichert, laeuft, wartet, offen }

    /// Nach dem Lauf gilt alles, was nicht fertig wurde, als nicht gesichert.
    func stufe(_ d: Datenbank, _ lage: Lage) -> Stufe {
        if d.schritt == "fertig" { return .gesichert }
        if d.schritt == "fehler" || d.schritt == "uebersprungen" || lage != .laeuft { return .offen }
        return d.schritt == "wartet" ? .wartet : .laeuft
    }

    static func schrittName(_ schritt: String, _ stufe: Stufe) -> String {
        switch schritt {
        case "fertig": "gesichert"
        case "fehler": "Fehler"
        case "uebersprungen": "übersprungen"
        case _ where stufe == .offen: "nicht gesichert"
        case "wartet": "wartet"
        case "pruefen": "wird geprüft"
        case "archivieren": "wird archiviert"
        case "export": "Dateiexport"
        default: schritt
        }
    }

    /// Gesamtstand 0…1: während des Laufs die Meldung des Programms, sonst der Anteil der gesicherten.
    func gesamt(_ lage: Lage) -> Double {
        if lage == .laeuft, let fortschritt { return fortschritt }
        let alle = datenbanken.reduce(0) { $0 + $1.anteil }
        guard alle > 0 else { return 0 }
        return datenbanken.filter { $0.schritt == "fertig" }.reduce(0) { $0 + $1.anteil } / alle
    }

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
                                fortschritt: (w["fortschritt"] as? NSNumber).map { min(max($0.doubleValue, 0), 1) },
                                datenbanken: (w["datenbanken"] as? [[String: Any]] ?? []).compactMap { d in
                                    (d["name"] as? String).map {
                                        Datenbank(name: $0, anteil: max((d["anteil"] as? NSNumber)?.doubleValue ?? 0, 0),
                                                  schritt: d["schritt"] as? String ?? "wartet")
                                    }
                                })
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
                if let status, !status.datenbanken.isEmpty {
                    DatenbankAnsicht(status: status, titel: kachel.titel ?? status.name, lage: lage,
                                     text: text, zeichen: zeichen, farbe: farbe)
                } else {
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

/// Alle Datenbanken mit ihrem Stand, darüber der Gesamtstand. In flachen Kacheln nur der Gesamtstand.
private struct DatenbankAnsicht: View {
    @Environment(\.u) private var u
    var status: Sicherungsstatus
    var titel: String
    var lage: Sicherungsstatus.Lage
    var text: String
    var zeichen: String
    var farbe: Color

    private func farbe(_ s: Sicherungsstatus.Stufe) -> Color {
        switch s {
        case .gesichert: Theme.gruen
        case .laeuft: Theme.cyan
        case .wartet: .white.opacity(0.16)
        case .offen: Theme.rot
        }
    }

    var body: some View {
        let fertig = status.datenbanken.count { $0.schritt == "fertig" }
        GeometryReader { g in
            VStack(spacing: 0.7 * u) {
                Ueberschrift(text: titel)
                HStack(spacing: 0.8 * u) {
                    Image(systemName: zeichen).foregroundStyle(farbe)
                    Text(text).foregroundStyle(farbe)
                    Spacer(minLength: 0)
                    Text("\(Int((status.gesamt(lage) * 100).rounded())) %").monospacedDigit()
                }
                .schrift(u, 2.2, .bold)
                balken
                Text("\(fertig) von \(status.datenbanken.count) Datenbanken gesichert").schrift(u, 1.6, .bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if g.size.height > 24 * u {
                    let zeile = max(min((g.size.height - 20 * u) / CGFloat(status.datenbanken.count), 4.2 * u), 2.6 * u)
                    Schiebeliste(elemente: status.datenbanken, abstand: 0.3 * u, hoehe: { _ in zeile }) { d in
                        // Rechts bleibt Platz für den Rollbalken.
                        eintrag(d).padding(.trailing, u)
                    }
                } else {
                    Spacer(minLength: 0)
                }
                Text([status.letzterErfolg.map { "zuletzt " + $0.formatted(.relative(presentation: .named)) }, status.meldung]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .schrift(u, 1.3).foregroundStyle(Theme.gedimmt)
            }
            .lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    /// Ein Abschnitt je Datenbank, so breit wie ihr Anteil.
    private var balken: some View {
        GeometryReader { g in
            let alle = max(status.datenbanken.reduce(0) { $0 + $1.anteil }, 0.000_1)
            // Auch winzige Datenbanken bleiben sichtbar.
            let mindest = 0.6 * u, luecke = 0.3 * u
            let n = CGFloat(status.datenbanken.count)
            let frei = max(g.size.width - n * mindest - (n - 1) * luecke, 0)
            HStack(spacing: luecke) {
                ForEach(status.datenbanken.indices, id: \.self) { i in
                    let d = status.datenbanken[i]
                    Rectangle().fill(farbe(status.stufe(d, lage))).frame(width: mindest + frei * d.anteil / alle)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 1.4 * u)
    }

    private func eintrag(_ d: Sicherungsstatus.Datenbank) -> some View {
        let s = status.stufe(d, lage)
        return HStack(spacing: 0.8 * u) {
            Image(systemName: s == .gesichert ? "checkmark.circle.fill" : s == .laeuft ? "arrow.triangle.2.circlepath" : s == .wartet ? "circle" : "xmark.circle.fill")
                .foregroundStyle(s == .wartet ? Theme.gedimmt : farbe(s))
            Text(d.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0.5 * u)
            Text(Sicherungsstatus.schrittName(d.schritt, s)).foregroundStyle(s == .wartet ? Theme.gedimmt : farbe(s))
                .lineLimit(1).fixedSize()
        }
        .schrift(u, 1.6, s == .laeuft ? .heavy : .regular)
        .frame(maxHeight: .infinity)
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
