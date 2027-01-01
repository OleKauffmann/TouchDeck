import AppKit
import TouchDeckKit

@MainActor
final class NachrichtenDienst: Dienst {
    static let aktuell = NachrichtenDienst()

    let kanal = Kanal()
    private var zustand = NachrichtenZustand() { didSet { kanal.veroeffentlichen(zustand) } }

    init() { kanal.dienst = self }

    func laufen() async {
        let namen = await Task.detached { Chatquellen.kontakte() }.value
        while !Task.isCancelled {
            let neu = await Task.detached { Chatquellen.alle() }.value
            let benannt = neu.chats.map { c in
                var c = c
                if c.name.isEmpty {
                    c.name = c.teilnehmer.map { namen[Chatquellen.schluessel($0)] ?? $0 }.joined(separator: ", ")
                }
                return c
            }
            zustand = NachrichtenZustand(chats: benannt, hinweis: neu.hinweis, gesperrt: neu.gesperrt, geladen: true)
            try? await Task.sleep(for: .seconds(5))
        }
    }

    /// Geöffnet wird auf dem Rechner, auf dem das Backend läuft.
    func ausfuehren(_ befehl: String, _ werte: [String: String]) async {
        guard befehl == "oeffnen", !Sperre.aktiv, let c = zustand.chats.first(where: { $0.id == werte["chat"] }) else { return }
        if let url = c.adresse, NSWorkspace.shared.open(url) { return }
        let kennung = c.quelle == .whatsapp ? "net.whatsapp.WhatsApp" : "com.apple.MobileSMS"
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: kennung) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: .init(), completionHandler: nil)
    }
}
