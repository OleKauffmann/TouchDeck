import SwiftUI
import TouchDeckKit

struct LaufwerkeKachel: View {
    @Environment(\.u) private var u
    var daten: KachelDaten

    var body: some View {
        let pfade = Array(Laufwerke.pfade(daten).prefix(2))
        Glas {
            VStack(spacing: 0.6 * u) {
                Ueberschrift(text: daten.titel ?? "Speicher").frame(maxWidth: .infinity, alignment: .leading)
                // Die Ringe richten sich nach dem Platz unter der Überschrift, damit nichts herausragt.
                GeometryReader { g in
                    let breite = g.size.width / CGFloat(max(pfade.count, 1)) / u - 0.6
                    let hoehe = g.size.height / u
                    // Lese- und Schreibrate nur, wenn darüber noch ein lesbarer Ring bleibt.
                    let raten = hoehe >= 10.5
                    let ring = max(0, min(11.5, breite, raten ? hoehe - 4.6 : hoehe))
                    HStack(spacing: 0) {
                        ForEach(pfade, id: \.self) { pfad in
                            laufwerk(Laufwerke.aktuell.laufwerke[pfad], name: (pfad as NSString).lastPathComponent, ring: ring, raten: raten)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(width: g.size.width, height: g.size.height)
                }
            }
        }
    }

    private func laufwerk(_ d: Laufwerke.Laufwerk?, name: String, ring: CGFloat, raten: Bool) -> some View {
        let farbe = (d?.fuellstand ?? 0) > 0.8 ? Theme.orange : Theme.cyan
        let mass = ring / 11.5
        return VStack(spacing: 0.4 * u) {
            Ring(anteil: d?.fuellstand ?? 0, farbe: farbe, durchmesser: ring) {
                VStack(spacing: 0) {
                    Text(d.map { "\(Int(($0.fuellstand * 100).rounded()))%" } ?? "–").schrift(u, max(1.4, 2.4 * mass), .bold)
                    Text(d?.name ?? name).schrift(u, max(0.9, 1.2 * mass)).foregroundStyle(Theme.einheit)
                        .lineLimit(1).minimumScaleFactor(0.6).frame(width: 0.65 * ring * u)
                }
            }
            if raten {
                VStack(spacing: 0) {
                    if let d {
                        Text("▼ \(Laufwerke.rate(d.lesen))").foregroundStyle(Theme.cyan)
                        Text("▲ \(Laufwerke.rate(d.schreiben))").foregroundStyle(Theme.pink)
                    } else {
                        Text("nicht\nverbunden").foregroundStyle(Theme.gedimmt).multilineTextAlignment(.center)
                    }
                }
                .schrift(u, 1.6)
                .lineLimit(d == nil ? 2 : 1)
            }
        }
    }
}

/// Höchstens zwei passen nebeneinander.
struct LaufwerkWahl: View {
    @Binding var daten: KachelDaten

    var body: some View {
        let pfade = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes)?
            .map(\.path) ?? []
        let gewaehlt = Laufwerke.pfade(daten)
        Section("Inhalt") {
            // Nicht angeschlossene bleiben wählbar, um sie abzuwählen.
            ForEach(pfade + gewaehlt.filter { !pfade.contains($0) }, id: \.self) { pfad in
                Toggle(pfad, isOn: Binding {
                    gewaehlt.contains(pfad)
                } set: { an in
                    let neu = gewaehlt.filter { $0 != pfad } + (an ? [pfad] : [])
                    daten.werte["laufwerke"] = neu.isEmpty ? nil : neu.joined(separator: "\n")
                })
                .disabled(gewaehlt.count >= 2 && !gewaehlt.contains(pfad))
            }
        }
    }
}
