import SwiftUI
import TouchDeckKit

struct SynologyKachel: View {
    @Environment(\.u) private var u
    var daten: KachelDaten
    let kanal: Kanal

    var body: some View {
        let nas = kanal.lesen(SynoZustand.self) ?? SynoZustand()
        return TimelineView(.everyMinute) { t in
            let tage = daten.warnTageWirksam
            let stand = nas.stand
            let schlecht = stand.map { s in
                s.aufgaben.contains { $0.lage == .fehler || $0.ueberfaellig(t.date, nach: tage) }
                    || s.volumes.contains { !$0.gesund } || !s.platten.isEmpty
            } ?? false
            Glas {
                VStack(spacing: 0.7 * u) {
                    Ueberschrift(text: daten.titel ?? "Synology")
                    if let stand {
                        kopf(stand, nas.meldung, t.date, tage)
                        Schiebeliste(elemente: stand.aufgaben, abstand: 0.5 * u, hoehe: { _ in 5 * u }) { a in
                            // Rechts bleibt Platz für den Rollbalken.
                            aufgabe(a, t.date, tage).padding(.trailing, u)
                        }
                        // Die Volumes stehen fest unten, damit der Füllstand ohne Schieben zu sehen ist.
                        ForEach(stand.volumes, id: \.name) { v in volume(v).frame(height: 3.6 * u).padding(.trailing, u) }
                    } else {
                        Text(nas.eingerichtet ? nas.meldung : "Verbinden unter „App → Plugins → Synology“")
                            .schrift(u, 1.7).foregroundStyle(Theme.gedimmt).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .lineLimit(2).minimumScaleFactor(0.6)
            }
            .overlay { if schlecht { Blinken() } }
        }
        .task { await kanal.zuschauen() }
    }

    private func kopf(_ s: SynoStand, _ meldung: String, _ jetzt: Date, _ tage: Int) -> some View {
        let gut = s.aufgaben.count { $0.lage == .gut && !$0.ueberfaellig(jetzt, nach: tage) }
        var teile = s.aufgaben.isEmpty ? ["keine Backup-Aufgabe"] : ["\(gut) von \(s.aufgaben.count) Backups in Ordnung"]
        if !s.platten.isEmpty { teile.append("Platte prüfen: " + s.platten.joined(separator: ", ")) }
        else if let w = s.waerme { teile.append("Platten \(w)°") }
        if meldung != "verbunden" { teile.append(meldung) }
        return Text(teile.joined(separator: " · ")).schrift(u, 1.6, .bold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func aufgabe(_ a: SynoStand.Aufgabe, _ jetzt: Date, _ tage: Int) -> some View {
        let alt = a.ueberfaellig(jetzt, nach: tage)
        let (zeichen, farbe, text): (String, Color, String) = switch a.lage {
        case .laeuft: ("arrow.triangle.2.circlepath", Theme.cyan, a.fortschritt.map { "\(Int(($0 * 100).rounded())) %" } ?? "läuft")
        case .gut: alt ? ("clock.badge.exclamationmark.fill", Theme.rot, "überfällig") : ("checkmark.circle.fill", Theme.gruen, "in Ordnung")
        case .warnung: ("exclamationmark.triangle.fill", Theme.orange, "mit Warnungen")
        case .fehler: ("xmark.octagon.fill", Theme.rot, "fehlgeschlagen")
        case .offen: ("questionmark.circle", Theme.gedimmt, "noch nie gesichert")
        }
        let wann = [a.letzterErfolg.map { "zuletzt " + $0.formatted(.relative(presentation: .named)) },
                    a.naechste.map { "nächstes " + $0.formatted(.dateTime.weekday(.abbreviated).hour().minute()) }]
            .compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0.2 * u) {
            HStack(spacing: 0.8 * u) {
                Image(systemName: zeichen).foregroundStyle(farbe)
                Text(a.name).lineLimit(1)
                Spacer(minLength: 0.5 * u)
                Text(text).foregroundStyle(farbe).lineLimit(1).fixedSize()
            }
            .schrift(u, 1.7, .bold)
            if let anteil = a.fortschritt {
                leiste(anteil, Theme.cyan)
            } else if !wann.isEmpty {
                Text(wann).schrift(u, 1.3).foregroundStyle(Theme.gedimmt).lineLimit(1)
            }
        }
        .padding(.horizontal, 0.6 * u).frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: u).fill(a.lage == .fehler || alt ? Theme.rot.opacity(0.3) : .clear))
        .overlay { if a.lage == .fehler || alt { RoundedRectangle(cornerRadius: u).strokeBorder(Theme.rot, lineWidth: 0.3 * u) } }
    }

    private func volume(_ v: SynoStand.Volume) -> some View {
        func tb(_ b: Double) -> String { (b / 1e12).formatted(.number.precision(.fractionLength(1))) }
        return VStack(spacing: 0.3 * u) {
            HStack {
                Text(v.name)
                Spacer()
                Text("\(tb(v.belegt)) von \(tb(v.gesamt)) TB").monospacedDigit()
            }
            .schrift(u, 1.4, .bold).lineLimit(1)
            leiste(v.anteil, !v.gesund || v.anteil > 0.9 ? Theme.rot : v.anteil > 0.8 ? Theme.orange : Theme.gruen)
        }
        .frame(maxHeight: .infinity)
    }

    private func leiste(_ anteil: Double, _ farbe: Color) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(farbe).frame(width: g.size.width * min(max(anteil, 0), 1))
            }
        }
        .frame(height: 0.9 * u)
    }
}

/// Unterseite „Synology“ in den Einstellungen.
struct SynologyVerbindung: View {
    let kanal: Kanal
    @State private var adresse = ""
    @State private var nutzer = ""
    @State private var passwort = ""
    @State private var code = ""

    var body: some View {
        let nas = kanal.lesen(SynoZustand.self) ?? SynoZustand()
        Section("Anmeldung") {
            TextField("Adresse", text: $adresse, prompt: Text("nas.local oder IP-Adresse"))
            TextField("Benutzer", text: $nutzer)
            SecureField("Passwort", text: $passwort)
            TextField("Bestätigungscode", text: $code, prompt: Text("nur mit Zwei-Faktor"))
            LabeledContent("Status", value: nas.meldung.isEmpty ? (nas.eingerichtet ? "eingerichtet" : "nicht verbunden") : nas.meldung)
            HStack {
                if nas.eingerichtet { Button("Trennen") { kanal.senden("trennen") } }
                Spacer()
                Button("Verbinden") {
                    kanal.senden("verbinden", ["adresse": adresse, "nutzer": nutzer, "passwort": passwort, "code": code])
                    (passwort, code) = ("", "")
                }
                .disabled(SynoAdresse.basis(adresse) == nil || nutzer.isEmpty || passwort.isEmpty)
            }
        }
        .onAppear { (adresse, nutzer) = (nas.adresse, nas.nutzer) }
        Section {
            Text("Für Hyper Backup braucht das Konto Administratorrechte. Das Passwort liegt nur auf diesem Mac, lesbar allein für dich, und geht nur an deine NAS. Ohne „http://“ wird verschlüsselt über Port 5001 verbunden. Im Heimnetz ist die IP-Adresse der NAS der schnellste Weg; eine QuickConnect-Adresse geht auch.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}
