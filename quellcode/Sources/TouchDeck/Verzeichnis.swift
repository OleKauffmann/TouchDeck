import os

/// Was die geladenen Plugins anbieten, von überall lesbar (auch beim Rechnen mit der Konfiguration).
enum Verzeichnis {
    private struct Inhalt: Sendable {
        var module: [String: String] = [:]
        var kacheln: [String: (modul: String, art: KachelArt)] = [:]
        /// Arten in der Reihenfolge ihrer Anmeldung, nach Modulkennung sortiert.
        var arten: [(modul: String, art: KachelArt)] {
            kacheln.values.sorted { ($0.modul, $0.art.typ) < ($1.modul, $1.art.typ) }
        }
    }

    private static let inhalt = OSAllocatedUnfairLock(initialState: Inhalt())

    static func anmelden(_ modul: String, name: String, kacheln: [KachelArt]) {
        inhalt.withLock { i in
            i.module[modul] = name
            for art in kacheln { i.kacheln[art.typ] = (modul, art) }
        }
    }

    static var module: [String: String] { inhalt.withLock { $0.module } }
    static var arten: [KachelArt] { inhalt.withLock { $0.arten.map(\.art) } }
    static func kachel(_ typ: Kachel.Typ) -> KachelArt? { inhalt.withLock { $0.kacheln[typ.rawValue]?.art } }
    static func modul(_ typ: Kachel.Typ) -> String? { inhalt.withLock { $0.kacheln[typ.rawValue]?.modul } }
}
