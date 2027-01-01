import CryptoKit
import SwiftUI

/// Lädt die mitgelieferten Plugins aus `Contents/PlugIns` der App. Fremde Ordner werden noch nicht gelesen.
@MainActor
enum Plugins {
    private(set) static var geladen: [String: TouchDeckPlugin] = [:]
    /// Alle gefundenen Plugin-Dateien, für die Verwaltung in den Einstellungen.
    private(set) static var eintraege: [Eintrag] = []

    struct Eintrag: Identifiable {
        var datei: URL
        var mitgeliefert: Bool
        var name: String
        var hinweis: String
        /// Liegt im eigenen Ordner, wartet aber noch auf die Zustimmung.
        var gesperrt = false
        var id: String { datei.path }
    }

    /// Selbst hinzugefügte Plugins. Geladen wird nur, was mit genau diesem Inhalt erlaubt wurde.
    static let eigenerOrdner = URL.applicationSupportDirectory.appending(path: "TouchDeck/Plugins")
    private static let erlaubtSchluessel = "pluginsErlaubt"

    /// Muss vor dem ersten Lesen der Konfiguration laufen, damit Menü und Module vollständig sind.
    static func einrichten() {
        guard eintraege.isEmpty else { return }
        for datei in dateien(in: ordner) { aufnehmen(datei, mitgeliefert: true) }
        let erlaubt = Set(UserDefaults.standard.stringArray(forKey: erlaubtSchluessel) ?? [])
        for datei in dateien(in: eigenerOrdner) {
            if let abdruck = abdruck(datei), erlaubt.contains(abdruck) {
                aufnehmen(datei, mitgeliefert: false)
            } else {
                eintraege.append(Eintrag(datei: datei, mitgeliefert: false, name: datei.lastPathComponent,
                                         hinweis: "noch nicht erlaubt oder geändert", gesperrt: true))
            }
        }
    }

    private static func aufnehmen(_ datei: URL, mitgeliefert: Bool) {
        var eintrag = Eintrag(datei: datei, mitgeliefert: mitgeliefert, name: datei.lastPathComponent, hinweis: "")
        do {
            let p = try laden(datei)
            // Ein fremdes Plugin darf kein vorhandenes Modul ersetzen.
            if geladen[p.kennung] != nil || (!mitgeliefert && Modul.allCases.contains { $0.rawValue == p.kennung }) {
                eintrag.hinweis = "nicht benutzt: Kennung „\(p.kennung)“ ist vergeben"
            } else {
                anmelden(p)
                (eintrag.name, eintrag.hinweis) = (p.name, "geladen")
            }
        } catch {
            eintrag.hinweis = error.localizedDescription
            NSLog("TouchDeck Plugin: %@: %@", datei.lastPathComponent, error.localizedDescription)
        }
        eintraege.append(eintrag)
    }

    static func dateien(in ordner: URL) -> [URL] {
        let alle = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
        return alle.filter { $0.lastPathComponent.hasPrefix("lib") && $0.lastPathComponent.hasSuffix("Plugin.dylib") }
            .sorted { $0.path < $1.path }
    }

    static func abdruck(_ datei: URL) -> String? {
        (try? Data(contentsOf: datei)).map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
    }

    private static func merken(_ datei: URL) {
        guard let abdruck = abdruck(datei) else { return }
        let erlaubt = UserDefaults.standard.stringArray(forKey: erlaubtSchluessel) ?? []
        UserDefaults.standard.set(Array(Set(erlaubt + [abdruck])), forKey: erlaubtSchluessel)
    }

    /// Erlaubt eine Datei im eigenen Ordner; geladen wird sie beim nächsten Start.
    static func erlauben(_ datei: URL) {
        merken(datei)
        if let i = eintraege.firstIndex(where: { $0.datei == datei }) {
            (eintraege[i].gesperrt, eintraege[i].hinweis) = (false, "wird nach dem Neustart geladen")
        }
    }

    static func hinzufuegen(_ quelle: URL, nach ordner: URL = eigenerOrdner) throws {
        let name = quelle.lastPathComponent
        guard name.hasPrefix("lib"), name.hasSuffix("Plugin.dylib") else {
            throw Fehler(errorDescription: "Ein Plugin heißt „lib…Plugin.dylib“.")
        }
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let ziel = ordner.appending(path: name)
        // Wer die Datei im eigenen Ordner wählt, erlaubt sie nur.
        if quelle.resolvingSymlinksInPath().path != ziel.resolvingSymlinksInPath().path {
            // Erst löschen und neu anlegen: Ein geladenes Programmstück darf nicht überschrieben werden.
            try? FileManager.default.removeItem(at: ziel)
            try FileManager.default.copyItem(at: quelle, to: ziel)
        }
        erlauben(ziel)
        if !eintraege.contains(where: { $0.datei.path == ziel.path }) {
            eintraege.append(Eintrag(datei: ziel, mitgeliefert: false, name: name, hinweis: "wird nach dem Neustart geladen"))
        }
    }

    /// Legt die Datei in den Papierkorb; was schon geladen ist, bleibt bis zum Beenden.
    static func entfernen(_ datei: URL) throws {
        try FileManager.default.trashItem(at: datei, resultingItemURL: nil)
        eintraege.removeAll { $0.datei == datei }
    }

    static func anmelden(_ plugin: TouchDeckPlugin) {
        geladen[plugin.kennung] = plugin
        Verzeichnis.anmelden(plugin.kennung, name: plugin.name, kacheln: plugin.kacheln)
    }

    static func fuer(_ typ: Kachel.Typ) -> TouchDeckPlugin? { Verzeichnis.modul(typ).flatMap { geladen[$0] } }

    /// In der App `Contents/PlugIns`; bei `swift run` liegen die Bibliotheken neben dem Programm.
    static var ordner: URL {
        Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.builtInPlugInsURL ?? Bundle.main.bundleURL
            : Bundle.main.bundleURL
    }

    static subscript(_ kennung: String) -> TouchDeckPlugin? { geladen[kennung] }

    static func laden(aus ordner: URL) -> (plugins: [String: TouchDeckPlugin], fehler: [String]) {
        var plugins: [String: TouchDeckPlugin] = [:]
        var fehler: [String] = []
        for datei in dateien(in: ordner) {
            do {
                let p = try laden(datei)
                plugins[p.kennung] = p
            } catch {
                fehler.append("\(datei.lastPathComponent): \(error.localizedDescription)")
                NSLog("TouchDeck Plugin: %@", fehler.last ?? "")
            }
        }
        return (plugins, fehler)
    }

    private struct Fehler: LocalizedError {
        var errorDescription: String?
    }

    private static func laden(_ datei: URL) throws -> TouchDeckPlugin {
        guard let h = dlopen(datei.path, RTLD_NOW) else { throw Fehler(errorDescription: String(cString: dlerror())) }
        typealias Stand = @convention(c) () -> Int32
        typealias Erzeugen = @convention(c) () -> UnsafeMutableRawPointer
        // Die Einstiege tragen den Namen der Bibliothek („libXyPlugin.dylib“ → „XyPlugin“).
        let name = String(datei.deletingPathExtension().lastPathComponent.dropFirst(3))
        guard let stand = dlsym(h, "touchDeckSchnittstelle_" + name), let erzeugen = dlsym(h, "touchDeck_" + name) else {
            throw Fehler(errorDescription: "ist kein TouchDeck-Plugin")
        }
        // Erst die Fassung prüfen: Ein unpassendes Plugin darf gar nicht erst etwas bauen.
        let fassung = unsafeBitCast(stand, to: Stand.self)()
        guard fassung == TouchDeckPlugin.schnittstelle else {
            throw Fehler(errorDescription: "passt nicht zu dieser Version (Schnittstelle \(fassung))")
        }
        let objekt = Unmanaged<AnyObject>.fromOpaque(unsafeBitCast(erzeugen, to: Erzeugen.self)()).takeRetainedValue()
        guard let plugin = objekt as? TouchDeckPlugin else {
            throw Fehler(errorDescription: "benutzt eine andere TouchDeckKit-Bibliothek")
        }
        return plugin
    }
}

extension Kachel {
    /// Was ein Plugin von den Einstellungen der Kachel sieht.
    var daten: KachelDaten {
        get { KachelDaten(titel: titel, warnTage: warnTage, datei: datei, darstellung: darstellung, werte: werte ?? [:]) }
        set {
            (titel, warnTage, datei, darstellung) = (newValue.titel, newValue.warnTage, newValue.datei, newValue.darstellung)
            werte = newValue.werte.isEmpty ? nil : newValue.werte
        }
    }
}

/// Eine Kachel, die von einem Plugin kommt.
struct PluginKachel: View {
    var kachel: Kachel

    var body: some View {
        if let p = Plugins.fuer(kachel.typ) {
            p.kachel(kachel.typ.rawValue, kachel.daten)
        } else {
            PluginFehlt(name: kachel.typ.rawValue)
        }
    }
}

/// Steht anstelle einer Kachel, deren Plugin nicht geladen ist. Die Einstellungen der Kachel bleiben erhalten.
struct PluginFehlt: View {
    @Environment(\.u) private var u
    var name: String

    var body: some View {
        Glas(ausrichtung: .center) {
            Text("Plugin „\(name)“ fehlt").schrift(u, 1.7).foregroundStyle(Theme.gedimmt)
        }
    }
}
