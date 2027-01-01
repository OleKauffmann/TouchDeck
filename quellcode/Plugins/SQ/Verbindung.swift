import SwiftUI
import TouchDeckKit

/// Adresse des Mischpults eintragen oder im Netz suchen.
struct SQVerbindung: View {
    var sq: SQ
    @State private var adresse = ""
    @State private var gefunden: [String] = []
    @State private var sucht = false
    @State private var hinweis = ""

    var body: some View {
        Section("SQ-Mischpult") {
            TextField("IP-Adresse", text: $adresse, prompt: Text("192.168.1.50")).onSubmit(verbinden)
            LabeledContent("Status", value: sq.meldung)
            HStack {
                Button(sucht ? "Suche läuft …" : "Im Netz suchen", action: suchen).disabled(sucht)
                Spacer()
                Button("Verbinden", action: verbinden)
            }
            ForEach(gefunden, id: \.self) { ip in
                Button(ip) { adresse = ip; verbinden() }.buttonStyle(.link)
            }
            if !hinweis.isEmpty { Text(hinweis).foregroundStyle(.secondary) }
        }
        .onAppear { adresse = SQErweiterung.adresse }
    }

    private func verbinden() {
        var werte = Wirt.werte("sq")
        werte["adresse"] = adresse.trimmingCharacters(in: .whitespaces)
        Wirt.werteSetzen("sq", werte)
        sq.verbinden(SQErweiterung.adresse)
    }

    private func suchen() {
        sucht = true
        gefunden = []
        hinweis = ""
        Task {
            gefunden = await SQ.suchen()
            sucht = false
            if gefunden.isEmpty { hinweis = "Kein Pult gefunden. Ist es eingeschaltet und im selben Netz?" }
        }
    }
}
