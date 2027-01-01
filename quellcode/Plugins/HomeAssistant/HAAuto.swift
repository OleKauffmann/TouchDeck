import SwiftUI
import TouchDeckKit

/// Ein Auto, wie die Volvo-Integration von Home Assistant es liefert. Die Entitäten heißen je nach Auto anders,
/// deshalb werden sie über Gerät und Kennung der Integration gefunden.
struct HAAuto: Equatable {
    struct Messwert: Equatable {
        var zahl: Double
        var einheit: String

        var text: String {
            zahl.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "de_DE"))) + (einheit.isEmpty ? "" : " " + einheit)
        }
    }

    static let plattform = "volvo"

    var name: String
    var ladung: Double?
    var reichweite: Messwert?
    var tankReichweite: Messwert?
    var laden: String?
    var restzeit: Messwert?
    var angesteckt = false
    var kilometer: Messwert?
    var verriegelt: Bool?
    var offen: [String] = []
    var warnungen: [String] = []
    var schloss: String?
    var klimaAn: String?
    var klimaAus: String?

    private static let oeffnungen = [("door_front_left", "Tür vorn links"), ("door_front_right", "Tür vorn rechts"),
                                     ("door_rear_left", "Tür hinten links"), ("door_rear_right", "Tür hinten rechts"),
                                     ("window_front_left", "Fenster vorn links"), ("window_front_right", "Fenster vorn rechts"),
                                     ("window_rear_left", "Fenster hinten links"), ("window_rear_right", "Fenster hinten rechts"),
                                     ("sunroof", "Schiebedach"), ("hood", "Motorhaube"), ("tailgate", "Heckklappe"), ("tank_lid", "Tankklappe")]
    private static let meldungen = [("tire_front_left", "Reifen vorn links"), ("tire_front_right", "Reifen vorn rechts"),
                                    ("tire_rear_left", "Reifen hinten links"), ("tire_rear_right", "Reifen hinten rechts"),
                                    ("brake_fluid_level_warning", "Bremsflüssigkeit"), ("coolant_level_warning", "Kühlmittel"),
                                    ("oil_level_warning", "Ölstand"), ("washer_fluid_level_warning", "Wischwasser")]

    /// Geräte mit Volvo-Werten: Kennung und Name.
    static func autos(_ verzeichnis: HAVerzeichnis) -> [(id: String, name: String)] {
        Set(verzeichnis.eintraege.values.filter { $0.plattform == plattform }.compactMap(\.geraet))
            .map { (id: $0, name: verzeichnis.geraete[$0]?.name ?? "Volvo") }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// `geraet` leer oder unbekannt: das erste Auto. `nil`: keines eingerichtet.
    init?(geraet: String, _ verzeichnis: HAVerzeichnis, _ zustaende: [String: HAZustand]) {
        let alle = Self.autos(verzeichnis)
        guard let auto = alle.first(where: { $0.id == geraet }) ?? alle.first else { return nil }
        name = auto.name
        var ids: [String: String] = [:]
        for (id, e) in verzeichnis.eintraege where e.plattform == Self.plattform && e.geraet == auto.id {
            if let s = e.schluessel { ids[String(id.prefix { $0 != "." }) + "." + s] = id }
        }
        func zustand(_ schluessel: String) -> HAZustand? {
            ids[schluessel].flatMap { zustaende[$0] }.flatMap { ["unavailable", "unknown"].contains($0.wert) ? nil : $0 }
        }
        func wert(_ schluessel: String) -> Messwert? {
            zustand("sensor." + schluessel).flatMap { z in Double(z.wert).map { Messwert(zahl: $0, einheit: z.einheit ?? "") } }
        }
        ladung = wert("battery_charge_level")?.zahl
        reichweite = wert("distance_to_empty_battery")
        tankReichweite = wert("distance_to_empty_tank")
        laden = zustand("sensor.charging_status")?.wert
        restzeit = wert("estimated_charging_time")
        angesteckt = zustand("sensor.charger_connection_status")?.wert == "connected"
        kilometer = wert("odometer")
        verriegelt = zustand("lock.lock").map { $0.wert == "locked" }
        offen = Self.oeffnungen.filter { zustand("binary_sensor." + $0.0)?.wert == "on" }.map(\.1)
        warnungen = Self.meldungen.filter { zustand("binary_sensor." + $0.0)?.wert == "on" }.map(\.1)
        schloss = ids["lock.lock"]
        klimaAn = ids["button.climatization_start"]
        klimaAus = ids["button.climatization_stop"]
    }

    var ladeText: String? {
        if laden == "charging" {
            guard let minuten = restzeit.map({ Int($0.zahl) }), minuten > 0 else { return "lädt" }
            return "lädt · noch " + (minuten >= 60 ? "\(minuten / 60) Std \(minuten % 60) Min" : "\(minuten) Min")
        }
        if laden == "error" { return "Ladefehler" }
        if laden == "done" { return "geladen" }
        if laden == "scheduled" { return "Laden geplant" }
        return angesteckt ? "angesteckt" : nil
    }
}

struct HAAutoKachel: View {
    @Environment(\.u) private var u
    var daten: KachelDaten
    /// Nur für Tests: statt der Werte aus Home Assistant.
    var beispiel: HAAuto?
    private var ha: HomeAssistant { .aktuell }

    var body: some View {
        let auto = beispiel ?? HAAuto(geraet: daten.werte["auto"] ?? "", ha.verzeichnis, ha.zustaende)
        Glas {
            VStack(spacing: 0.8 * u) {
                Ueberschrift(text: daten.titel.flatMap { $0.isEmpty ? nil : $0 } ?? auto?.name ?? "Auto")
                if let auto {
                    ViewThatFits(in: .vertical) {
                        inhalt(auto, alles: true)
                        inhalt(auto, alles: false)
                    }
                } else {
                    Text(ha.verbunden ? "Keine Volvo-Daten in Home Assistant" : "Home Assistant nicht verbunden")
                        .schrift(u, 1.8).foregroundStyle(Theme.gedimmt).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func inhalt(_ a: HAAuto, alles: Bool) -> some View {
        VStack(spacing: 0.8 * u) {
            HStack(spacing: 2 * u) {
                if let ladung = a.ladung {
                    Ring(anteil: ladung / 100, farbe: ladung < 20 ? Theme.orange : Theme.gruen, durchmesser: 10) {
                        Text("\(Int(ladung.rounded())) %").schrift(u, 2.4, .bold)
                    }
                }
                VStack(alignment: .leading, spacing: 0.2 * u) {
                    if let r = a.reichweite { Text(r.text).schrift(u, 3.4, .heavy) }
                    if let t = a.tankReichweite, t.zahl > 0 {
                        Label(t.text, systemImage: "fuelpump.fill").schrift(u, a.reichweite == nil ? 3.4 : 1.8, .bold)
                    }
                    if let text = a.ladeText {
                        Text(text).schrift(u, 1.7).foregroundStyle(a.laden == "error" ? Theme.rot : Theme.cyan)
                    }
                }
            }
            VStack(spacing: 0.3 * u) {
                if let zu = a.verriegelt {
                    Label(zu ? "verriegelt" : "entriegelt", systemImage: zu ? "lock.fill" : "lock.open.fill")
                        .foregroundStyle(zu ? Theme.gruen : Theme.orange)
                }
                if !a.offen.isEmpty {
                    Text("Offen: " + a.offen.joined(separator: ", ")).foregroundStyle(Theme.orange)
                }
                if !a.warnungen.isEmpty {
                    Text("Prüfen: " + a.warnungen.joined(separator: ", ")).foregroundStyle(Theme.rot)
                }
            }
            .schrift(u, 1.8, .bold).multilineTextAlignment(.center).lineLimit(2)
            if alles, let km = a.kilometer { Text(km.text + " gefahren").schrift(u, 1.5).foregroundStyle(Theme.gedimmt) }
            Spacer(minLength: 0)
            if daten.werte["tasten"] != "0" { tasten(a) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
    }

    private func tasten(_ a: HAAuto) -> some View {
        HStack(spacing: u) {
            if let id = a.schloss, let zu = a.verriegelt {
                knopf(zu ? "lock.open.fill" : "lock.fill", zu ? "Entriegeln" : "Verriegeln") {
                    // Aufschließen nur mit Rückfrage: Ein Streifen über das Display darf das Auto nicht öffnen.
                    guard !zu || Dialog.fragen("\(a.name) wirklich entriegeln?", knopf: "Entriegeln") else { return }
                    ha.rufen("lock", zu ? "unlock" : "lock", [id])
                }
            }
            if let id = a.klimaAn { knopf("fan.fill", "Klima an") { ha.rufen("button", "press", [id]) } }
            if let id = a.klimaAus { knopf("fan.slash.fill", "Klima aus") { ha.rufen("button", "press", [id]) } }
        }
    }

    private func knopf(_ zeichen: String, _ titel: String, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            VStack(spacing: 0.2 * u) {
                Image(systemName: zeichen).schrift(u, 2.4)
                Text(titel).schrift(u, 1.4)
            }
            .frame(maxWidth: .infinity, minHeight: 6 * u)
            .background(RoundedRectangle(cornerRadius: 1.4 * u).fill(.white.opacity(0.1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Welches Auto, und ob die Kachel schalten darf.
struct HAAutoWahl: View {
    @Binding var daten: KachelDaten

    var body: some View {
        let autos = HAAuto.autos(HomeAssistant.aktuell.verzeichnis)
        Section("Inhalt") {
            if autos.isEmpty {
                Text("Noch kein Auto gefunden. Zuerst in Home Assistant die Integration „Volvo“ einrichten.").foregroundStyle(.secondary)
            } else {
                Picker("Auto", selection: Binding { daten.werte["auto"] ?? autos[0].id } set: { daten.werte["auto"] = $0 }) {
                    ForEach(autos, id: \.id) { Text($0.name).tag($0.id) }
                }
            }
        }
        Section("Verhalten") {
            Toggle("Tasten für Schloss und Klima", isOn: Binding { daten.werte["tasten"] != "0" } set: { daten.werte["tasten"] = $0 ? nil : "0" })
        }
    }
}
