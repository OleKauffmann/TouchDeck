import SwiftUI

/// Lädt die mitgelieferten Plugins aus `Contents/PlugIns` der App. Fremde Ordner werden noch nicht gelesen.
@MainActor
enum Plugins {
    static let geladen: [String: TouchDeckPlugin] = laden(aus: ordner).plugins

    /// In der App `Contents/PlugIns`; bei `swift run` liegen die Bibliotheken neben dem Programm.
    static var ordner: URL {
        Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.builtInPlugInsURL ?? Bundle.main.bundleURL
            : Bundle.main.bundleURL
    }

    static subscript(_ kennung: String) -> TouchDeckPlugin? { geladen[kennung] }

    static func laden(aus ordner: URL) -> (plugins: [String: TouchDeckPlugin], fehler: [String]) {
        var plugins: [String: TouchDeckPlugin] = [:]
        var fehler: [String] = []
        let dateien = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
        for datei in dateien.filter({ $0.lastPathComponent.hasSuffix("Plugin.dylib") }).sorted(by: { $0.path < $1.path }) {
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

/// Eine Kachel, die von einem Plugin kommt. Dessen Kennung ist die des Moduls.
struct PluginKachel: View {
    var kachel: Kachel

    var body: some View {
        let modul = Modul(kachel.typ)
        if let p = modul.flatMap({ Plugins[$0.rawValue] }) {
            p.kachel(KachelDaten(titel: kachel.titel, warnTage: kachel.warnTage ?? KachelDaten.warnTageVorgabe,
                                 datei: kachel.datei, darstellung: kachel.darstellung))
        } else {
            PluginFehlt(name: modul?.name ?? kachel.typ.rawValue)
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
