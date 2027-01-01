import AppKit
import LinkPresentation
import Observation
import UniformTypeIdentifiers

/// Symbole von Webseiten für die Adresstasten. Geholt wird nur bei der Seite selbst (kein Sammeldienst);
/// das Ergebnis bleibt je Rechnername auf der Platte.
@MainActor @Observable
final class WebIcons {
    static let gemeinsam = WebIcons()

    private var bilder: [String: NSImage] = [:]
    @ObservationIgnored private var versucht: Set<String> = []
    @ObservationIgnored private let ordner: URL

    init(ordner: URL = URL.applicationSupportDirectory.appending(path: "TouchDeck/Icons")) {
        self.ordner = ordner
    }

    /// Das bekannte Symbol; beim ersten Mal wird es im Hintergrund geholt, bis dahin `nil`.
    func bild(_ adresse: String?) -> NSImage? {
        guard let adresse, let url = URL(string: adresse), ["http", "https"].contains(url.scheme?.lowercased()),
              let host = url.host()?.lowercased() else { return nil }
        if let b = bilder[host] { return b }
        if !versucht.contains(host) { Task { await holen(url, host) } }
        return nil
    }

    /// Kopiert ein selbst gewähltes Bild in den Symbolordner und gibt den neuen Pfad zurück.
    func uebernehmen(_ von: URL) -> String? {
        guard let daten = try? Data(contentsOf: von), NSImage(data: daten) != nil else { return nil }
        let ziel = ordner.appending(path: "eigen-\(UUID().uuidString).\(von.pathExtension)")
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return (try? daten.write(to: ziel)) != nil ? ziel.path : nil
    }

    /// Hinter einer Anmeldung käme nur das Symbol der Anmeldeseite (z. B. Microsoft); dann lieber keines.
    private static func angemeldetNoetig(_ url: URL) async -> Bool {
        var frage = URLRequest(url: url, timeoutInterval: 10)
        frage.httpMethod = "GET"
        guard let (_, antwort) = try? await URLSession.shared.data(for: frage), let http = antwort as? HTTPURLResponse else { return false }
        if [401, 403].contains(http.statusCode) { return true }
        // Umleitung auf eine ganz andere Adresse ist ebenfalls eine Anmeldung.
        func stamm(_ u: URL?) -> String { (u?.host() ?? "").split(separator: ".").suffix(2).joined(separator: ".") }
        return stamm(http.url) != stamm(url)
    }

    func holen(_ url: URL, _ host: String) async {
        guard versucht.insert(host).inserted else { return }
        let datei = ordner.appending(path: host.replacingOccurrences(of: ":", with: "_"))
        if let b = NSImage(contentsOf: datei) {
            bilder[host] = b
            return
        }
        guard await !Self.angemeldetNoetig(url), let daten = await Self.laden(url), let b = NSImage(data: daten) else { return }
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try? daten.write(to: datei)
        bilder[host] = b
    }

    private static func laden(_ url: URL) async -> Data? {
        let anbieter = LPMetadataProvider()
        anbieter.timeout = 15
        defer { withExtendedLifetime(anbieter) {} }
        return await withCheckedContinuation { fertig in
            anbieter.startFetchingMetadata(for: url) { daten, _ in
                guard let symbol = daten?.iconProvider else { return fertig.resume(returning: nil) }
                _ = symbol.loadDataRepresentation(for: .image) { d, _ in fertig.resume(returning: d) }
            }
        }
    }
}
