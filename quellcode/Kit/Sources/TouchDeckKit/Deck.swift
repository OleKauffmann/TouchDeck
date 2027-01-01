import SwiftUI

/// Gesten einer Taste, die ihr Plugin selbst auswertet.
public struct TastenBedienung {
    /// Finger bewegt: Weg seit dem Auflegen; `einheit` ist 1 % der Fensterhöhe.
    public var bewegt: @MainActor (_ weg: CGSize, _ einheit: CGFloat) -> Void
    public var loslassen: @MainActor () -> Void
    /// Ohne Folgen beenden, etwa weil die Seite gewischt wird.
    public var abbrechen: @MainActor () -> Void
    /// Wird gerade ein Regler gezogen? Dann wird nicht geblättert.
    public var regelt: @MainActor () -> Bool

    public init(bewegt: @escaping @MainActor (CGSize, CGFloat) -> Void, loslassen: @escaping @MainActor () -> Void,
                abbrechen: @escaping @MainActor () -> Void, regelt: @escaping @MainActor () -> Bool = { false }) {
        (self.bewegt, self.loslassen, self.abbrechen, self.regelt) = (bewegt, loslassen, abbrechen, regelt)
    }
}

/// Eine Kachel an ihrem Platz im Raster.
public struct DeckBaustein: Sendable, Equatable, Identifiable {
    public var id: String
    public var typ: String
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int
    public var daten: KachelDaten

    public init(id: String, typ: String, x: Int, y: Int, w: Int, h: Int, daten: KachelDaten) {
        (self.id, self.typ, self.x, self.y, self.w, self.h, self.daten) = (id, typ, x, y, w, h, daten)
    }
}

/// Was gerade auf dem Deck liegt, für alles, was ein Plugin darüber zeichnet.
public struct DeckLage {
    /// Fläche des Rasters.
    public var groesse: CGSize
    /// Ein Rasterfeld.
    public var zelle: CGSize
    public var rand: CGFloat
    public var hochkant: Bool
    public var spalten: Int
    public var bearbeiten: Bool
    public var bausteine: [DeckBaustein]
    public var extras: [String: String] = [:]

    public init(groesse: CGSize, zelle: CGSize, rand: CGFloat, hochkant: Bool, spalten: Int, bearbeiten: Bool, bausteine: [DeckBaustein]) {
        (self.groesse, self.zelle, self.rand, self.hochkant) = (groesse, zelle, rand, hochkant)
        (self.spalten, self.bearbeiten, self.bausteine) = (spalten, bearbeiten, bausteine)
    }
}

/// Eine Kachel in einer fertigen Anordnung; `typ` „tasten“ ist das Tastenfeld.
public struct VorlageBaustein: Sendable, Equatable {
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int
    public var typ: String
    public var daten: KachelDaten

    public init(x: Int, y: Int, w: Int, h: Int, typ: String, daten: KachelDaten = KachelDaten()) {
        (self.x, self.y, self.w, self.h, self.typ, self.daten) = (x, y, w, h, typ, daten)
    }
}

public struct PluginVorlage: Sendable, Equatable {
    public var name: String
    public var hochkant: Bool
    public var bausteine: [VorlageBaustein]

    public init(name: String, hochkant: Bool = false, bausteine: [VorlageBaustein]) {
        (self.name, self.hochkant, self.bausteine) = (name, hochkant, bausteine)
    }
}

/// Ein Eintrag im Menü „+ Neu“; liefert die Anordnung (quer), `nil`: abgebrochen.
public struct PluginBefehl {
    public var name: String
    public var bausteine: @MainActor () -> [VorlageBaustein]?

    public init(name: String, bausteine: @escaping @MainActor () -> [VorlageBaustein]?) {
        (self.name, self.bausteine) = (name, bausteine)
    }
}
