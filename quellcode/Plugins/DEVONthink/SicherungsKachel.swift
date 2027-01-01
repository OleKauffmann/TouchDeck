import SwiftUI
import TouchDeckKit

struct SicherungsstatusKachel: View {
    @Environment(\.u) private var u
    var daten: KachelDaten
    let kanal: Kanal

    var body: some View {
        let zustand = kanal.lesen(SicherungsZustand.self) ?? SicherungsZustand()
        let (status, vorhanden) = (zustand.status, zustand.vorhanden)
        return TimelineView(.everyMinute) { t in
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
            let alarm = status?.alarm(t.date, nach: daten.warnTageWirksam) == true
            Glas(ausrichtung: .center) {
                if let status, !status.datenbanken.isEmpty {
                    DatenbankAnsicht(status: status, titel: daten.titel ?? status.name, lage: lage,
                                     text: text, zeichen: zeichen, farbe: farbe)
                } else {
                VStack(spacing: 0.6 * u) {
                    Ueberschrift(text: daten.titel ?? status?.name ?? "DEVONthink-Backup")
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
        .task(id: ObjectIdentifier(kanal)) { await kanal.zuschauen() }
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

struct SicherungsEinstellungen: View {
    @Binding var daten: KachelDaten

    var body: some View {
        Section("Inhalt") {
            LabeledContent("Statusdatei") { Text(daten.datei ?? "DTBackup").lineLimit(1).truncationMode(.middle) }
            Button("Andere Datei wählen …") {
                Wirt.dateiWaehlen("Statusdatei des Backup-Programms wählen", "json") { daten.datei = $0.path }
            }
            if daten.datei != nil { Button("Wieder DTBackup") { daten.datei = nil } }
        }
        WarnungAbschnitt(warnTage: $daten.warnTage, hinweis: "Gezählt ab der letzten erfolgreichen Sicherung.")
    }
}
