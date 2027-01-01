import AppKit
import SwiftUI

/// Unterer Teil der Seite „Plugins“: eigene hinzufügen und entfernen, Ladefehler zeigen.
struct PluginVerwaltung: View {
    /// `Plugins` ist nicht beobachtbar; nach jeder Änderung neu lesen.
    @State private var eintraege = Plugins.eintraege

    var body: some View {
        let defekt = eintraege.filter { $0.mitgeliefert && $0.hinweis != "geladen" }
        if !defekt.isEmpty {
            Section("Nicht geladen") {
                ForEach(defekt) { e in LabeledContent(e.name) { Text(e.hinweis).foregroundStyle(Theme.orange) } }
            }
        }
        Section("Eigene Plugins") {
            ForEach(eintraege.filter { !$0.mitgeliefert }) { e in
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent(e.name) { Text(e.hinweis).foregroundStyle(.secondary) }
                    HStack {
                        if e.gesperrt { Button("Erlauben …") { Dialog.nachher { if zustimmen() { Plugins.erlauben(e.datei); neu() } } } }
                        Spacer()
                        Button("Entfernen") { Dialog.nachher { tun { try Plugins.entfernen(e.datei) } } }
                    }
                }
            }
            Button("Hinzufügen …") { Dialog.nachher { waehlen() } }
            Button("Ordner im Finder zeigen") {
                try? FileManager.default.createDirectory(at: Plugins.eigenerOrdner, withIntermediateDirectories: true)
                NSWorkspace.shared.open(Plugins.eigenerOrdner)
            }
            Text("Änderungen gelten nach einem Neustart von TouchDeck.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func neu() { eintraege = Plugins.eintraege }

    private func zustimmen() -> Bool {
        Dialog.fragen("Ein Plugin läuft mit allen Rechten von TouchDeck, auch Eingaben steuern und, falls erteilt, alle Dateien lesen. Nur laden, wenn Du der Herkunft vertraust.",
                      knopf: "Erlauben")
    }

    private func waehlen() {
        let wahl = NSOpenPanel()
        wahl.message = "Plugin wählen (lib…Plugin.dylib)"
        Dialog.vorn(wahl)
        guard wahl.runModal() == .OK, let url = wahl.url, zustimmen() else { return }
        tun { try Plugins.hinzufuegen(url) }
    }

    private func tun(_ etwas: () throws -> Void) {
        do { try etwas() } catch { Dialog.melden(error.localizedDescription) }
        neu()
    }
}
