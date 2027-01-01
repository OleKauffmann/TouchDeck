import SwiftUI

/// Was eine Kachel aus dem Layout an ihr Plugin weitergibt.
public struct KachelDaten: Sendable {
    /// Alarm, wenn die letzte Sicherung so viele Tage alt ist.
    public static let warnTageVorgabe = 14

    public var titel: String?
    public var warnTage: Int
    public var datei: String?
    public var darstellung: String?

    public init(titel: String? = nil, warnTage: Int = warnTageVorgabe, datei: String? = nil, darstellung: String? = nil) {
        (self.titel, self.warnTage, self.datei, self.darstellung) = (titel, warnTage, datei, darstellung)
    }
}

/// Ein Modul als Plugin. Die Bibliothek `libXyPlugin.dylib` exportiert dazu `touchDeckSchnittstelle_XyPlugin` und `touchDeck_XyPlugin`.
@MainActor open class TouchDeckPlugin: NSObject {
    /// Erhöhen, sobald sich etwas Öffentliches in TouchDeckKit unverträglich ändert.
    public static let schnittstelle: Int32 = 1

    public override init() { super.init() }

    open var kennung: String { "" }
    open func kachel(_ daten: KachelDaten) -> AnyView { AnyView(EmptyView()) }
    /// Abschnitte für die Unterseite in den Einstellungen.
    open func einstellungen() -> AnyView { AnyView(EmptyView()) }
    /// Kurzer Stand für die Übersicht der Einstellungen.
    open var status: String { "" }
    /// Was sich beim Antippen der Kachel öffnet, wenn nichts anderes eingestellt ist.
    open var ziel: String? { nil }
    /// Holt den Stand einmal sofort, für Standbild und Messausgabe.
    open func einmalLaden() async {}
}
