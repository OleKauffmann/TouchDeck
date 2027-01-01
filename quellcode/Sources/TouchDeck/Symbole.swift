import AppKit
import SwiftUI

/// Alle wählbaren Zeichen: SF Symbols vom Mac, dazu Material Design Icons und Simple Icons aus dem Programm.
/// Gespeichert wird der Name, bei den beiden Paketen mit „mdi:“ bzw. „si:“ davor.
@MainActor
enum Symbole {
    struct Eintrag: Identifiable, Sendable {
        var id: String
        /// Name, weitere Namen und Schlagwörter, klein geschrieben.
        var suche: String
        var gruppen: Set<Gruppe>
    }

    enum Quelle: String, CaseIterable, Identifiable {
        case alle = "Alle", sf = "SF Symbols", mdi = "Material", marken = "Marken"
        var id: String { rawValue }
        func passt(_ id: String) -> Bool {
            switch self {
            case .alle: true
            case .sf: !id.contains(":")
            case .mdi: id.hasPrefix("mdi:")
            case .marken: id.hasPrefix("si:")
            }
        }
    }

    /// Gliederung quer über alle Quellen.
    enum Gruppe: String, CaseIterable, Identifiable, Sendable {
        case smartHome = "Smart Home", medien = "Medien", technik = "Technik", buero = "Büro",
             wetter = "Wetter & Natur", verkehr = "Verkehr", menschen = "Menschen",
             sicherheit = "Sicherheit", pfeile = "Pfeile", marken = "Marken"
        var id: String { rawValue }

        /// Kategorien von SF Symbols und Stichwörter der Material Design Icons (klein).
        var kennungen: [String] {
            switch self {
            case .smartHome: ["home", "home automation"]
            case .medien: ["media", "camerasandphotos", "gaming", "audio", "music", "video / movie", "photography", "gaming / rpg"]
            case .technik: ["devices", "connectivity", "keyboard", "device / tech", "cellphone / phone", "hardware / tools", "developer / languages", "battery"]
            case .buero: ["communication", "objectsandtools", "editing", "textformatting", "commerce", "time", "files / folders", "text / content / format", "date / time", "banking", "shopping", "printer"]
            case .wetter: ["weather", "nature", "agriculture", "animal"]
            case .verkehr: ["transportation", "automotive", "transportation + road", "transportation + flying", "transportation + water", "navigation"]
            case .menschen: ["human", "fitness", "health", "accessibility", "account / user", "people / family", "emoji", "medical / hospital", "sport"]
            case .sicherheit: ["privacyandsecurity", "lock", "alert / error"]
            case .pfeile: ["arrows", "arrow"]
            case .marken: ["brand / logo"]
            }
        }

        static func zu(_ kennungen: [String]) -> Set<Gruppe> {
            Set(allCases.filter { g in kennungen.contains { g.kennungen.contains($0) } })
        }
    }

    /// Deutsche Suchwörter für die englischen Namen.
    static let deutsch: [String: [String]] = [
        "licht": ["light", "lamp", "bulb"], "lampe": ["lamp", "light", "bulb"], "steckdose": ["socket", "outlet", "plug", "powerplug"],
        "stecker": ["plug"], "schalter": ["switch", "toggle"], "heizung": ["radiator", "heater", "heating", "thermostat"],
        "temperatur": ["thermometer", "temperature"], "lüfter": ["fan"], "ventilator": ["fan"], "rollladen": ["shutter", "blind"],
        "fenster": ["window"], "tür": ["door"], "tor": ["gate", "garage"], "haus": ["house", "home"], "küche": ["kitchen", "stove", "fridge"],
        "bett": ["bed"], "sofa": ["sofa", "couch"], "drucker": ["printer"], "bildschirm": ["monitor", "display", "screen"],
        "fernseher": ["tv", "television"], "rechner": ["computer", "desktop", "laptop", "calculator"], "tastatur": ["keyboard"],
        "maus": ["mouse"], "kamera": ["camera", "video"], "mikrofon": ["mic", "microphone"], "lautsprecher": ["speaker"],
        "kopfhörer": ["headphone"], "musik": ["music"], "film": ["film", "movie"], "spiel": ["game", "gamepad"], "foto": ["photo", "image"],
        "bild": ["image", "photo"], "ordner": ["folder"], "datei": ["file", "doc"], "dokument": ["doc", "file"], "brief": ["mail", "envelope", "email"],
        "kalender": ["calendar"], "uhr": ["clock", "watch", "timer"], "wecker": ["alarm"], "telefon": ["phone"], "nachricht": ["message", "chat"],
        "stift": ["pencil", "pen"], "schere": ["scissors", "cut"], "papierkorb": ["trash", "delete"], "suche": ["search", "magnif"],
        "einstellungen": ["gear", "cog", "settings"], "werkzeug": ["wrench", "tool", "hammer"], "schloss": ["lock"], "schlüssel": ["key"],
        "warnung": ["alert", "warning", "exclamation"], "glocke": ["bell"], "stern": ["star"], "herz": ["heart"], "person": ["person", "account"],
        "sonne": ["sun"], "mond": ["moon"], "wolke": ["cloud"], "regen": ["rain"], "schnee": ["snow"], "wind": ["wind"], "feuer": ["fire", "flame"],
        "wasser": ["water", "drop"], "baum": ["tree"], "blume": ["flower"], "auto": ["car"], "fahrrad": ["bike", "bicycle"], "flugzeug": ["airplane", "plane"],
        "drohne": ["drone", "quadcopter"], "zug": ["train"], "kaffee": ["coffee", "cup"], "einkauf": ["cart", "shopping"], "geld": ["cash", "currency", "euro"],
        "netzwerk": ["network", "wifi", "lan"], "wlan": ["wifi"], "akku": ["battery"], "strom": ["power", "lightning", "flash"], "pfeil": ["arrow", "chevron"],
        "roboter": ["robot"], "staubsauger": ["vacuum"], "waschmaschine": ["washing"], "müll": ["trash"],
    ]

    /// Jedes Wort der Eingabe muss passen, auf Deutsch oder Englisch.
    static func filtern(_ liste: [Eintrag], _ text: String) -> [Eintrag] {
        let woerter = text.lowercased().split(separator: " ").map(String.init)
        guard !woerter.isEmpty else { return liste }
        let gesucht = woerter.map { wort in
            [wort] + deutsch.filter { wort.count >= 3 && $0.key.hasPrefix(wort) }.flatMap(\.value)
        }
        let treffer = liste.filter { e in gesucht.allSatisfy { alle in alle.contains { e.suche.contains($0) } } }
        // Was im Namen selbst steht, zuerst.
        let namen = gesucht.flatMap { $0 }
        return treffer.filter { e in namen.contains { e.id.contains($0) } } + treffer.filter { e in !namen.contains { e.id.contains($0) } }
    }

    // MARK: Katalog

    private static var ordner: URL {
        if let r = Bundle.main.resourceURL, FileManager.default.fileExists(atPath: r.appending(path: "Symbole").path) {
            return r.appending(path: "Symbole")
        }
        // Ohne App-Paket (Tests, `swift run`): aus dem Projekt.
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Symbole").standardized
    }

    private static func paket(_ name: String) -> [[String]] {
        guard let daten = try? Data(contentsOf: ordner.appending(path: "\(name).json")) else { return [] }
        return (try? JSONDecoder().decode([[String]].self, from: daten)) ?? []
    }

    private static let mdi = paket("mdi")
    private static let si = paket("si")
    private static let pfade: [String: String] = Dictionary(
        mdi.map { ("mdi:" + $0[0], $0[1]) } + si.map { ("si:" + $0[0], $0[1]) }, uniquingKeysWith: { a, _ in a })

    static let katalog: [Eintrag] = sfSymbole()
        + mdi.map { m in
            Eintrag(id: "mdi:" + m[0], suche: m[0] + " " + m[2],
                    gruppen: Gruppe.zu(Gruppe.allCases.flatMap(\.kennungen).filter { m[2].contains($0) && ($0.count > 4) }))
        }
        + si.map { Eintrag(id: "si:" + $0[0], suche: $0[0] + " " + $0[2], gruppen: [.marken]) }

    /// Apple hat keine Schnittstelle für die Namensliste; sie steht in einem Systempaket. Fehlt es, bleibt eine kleine Auswahl.
    private static func sfSymbole() -> [Eintrag] {
        let paket = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/"
        func liste<T>(_ name: String) -> T? {
            NSDictionary(contentsOfFile: paket + name) as? T
        }
        let verfuegbar: [String: Any]? = liste("name_availability.plist")
        let namen = (verfuegbar?["symbols"] as? [String: Any]).map { Array($0.keys) } ?? ersatz
        let suche: [String: [String]] = liste("symbol_search.plist") ?? [:]
        let kategorien: [String: [String]] = liste("symbol_categories.plist") ?? [:]
        // Fassungen für andere Schriftsysteme wären nur Dubletten.
        let fremd: Set<Substring> = ["ar", "hi", "he", "ja", "ko", "th", "zh", "bn", "gu", "kn", "ml", "mr", "or", "pa", "ta", "te", "km", "my", "mni", "sat", "si", "am", "el", "ru"]
        return namen.filter { n in !n.split(separator: ".").contains { fremd.contains($0) } }
            // Die vielen Zahlensymbole ans Ende.
            .sorted { ($0.first?.isNumber == true ? 1 : 0, $0) < ($1.first?.isNumber == true ? 1 : 0, $1) }.map {
            Eintrag(id: $0, suche: $0 + " " + (suche[$0] ?? []).joined(separator: " ").lowercased(),
                    // Apple führt Währungszeichen (Energiepreise) unter „home“; die suchen dort die wenigsten.
                    gruppen: Gruppe.zu(kategorien[$0] ?? []).subtracting($0.contains("sign.") ? [.smartHome] : []))
        }
    }

    private static let ersatz = ["house.fill", "lightbulb.fill", "lightbulb.2.fill", "power", "fan.fill", "flame.fill", "thermometer.medium",
                                 "tv.fill", "desktopcomputer", "laptopcomputer", "printer.fill", "music.note", "play.fill", "pause.fill",
                                 "speaker.wave.2.fill", "mic.fill", "camera.fill", "video.fill", "phone.fill", "envelope.fill", "message.fill",
                                 "calendar", "clock.fill", "folder.fill", "doc.fill", "gearshape.fill", "lock.fill", "star.fill", "heart.fill",
                                 "sun.max.fill", "moon.fill", "cloud.fill", "car.fill", "airplane", "slider.vertical.3", "square.stack.3d.up.fill"]

    // MARK: Bilder

    private static var bilder: [String: NSImage] = [:]

    /// Das Zeichen als einfarbige Vorlage; `nil`, wenn es den Namen nicht gibt.
    static func bild(_ id: String) -> NSImage? {
        if let b = bilder[id] { return b }
        let neu: NSImage?
        if let d = pfade[id] {
            let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"240\" height=\"240\" viewBox=\"0 0 24 24\"><path d=\"\(d)\"/></svg>"
            neu = NSImage(data: Data(svg.utf8))
        } else {
            neu = NSImage(systemSymbolName: id, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 96, weight: .regular))
        }
        neu?.isTemplate = true
        bilder[id] = neu
        return neu
    }
}

/// Selbst gewähltes Zeichen und Farbe einer Taste.
struct Tastenzeichen: Equatable {
    var zeichen: String?
    var farbe: Int?
}

extension EnvironmentValues {
    @Entry var tastenzeichen = Tastenzeichen()
}

/// Das Zeichen einer Taste: das gewählte, sonst `standard`. Ohne gewählte Farbe gilt die von außen (Zustand).
struct ZeichenBild: View {
    @Environment(\.tastenzeichen) private var wahl
    var standard: String
    init(_ standard: String) { self.standard = standard }

    var body: some View {
        let bild = wahl.zeichen.flatMap(Symbole.bild) ?? Symbole.bild(standard)
        Group {
            if let bild {
                Image(nsImage: bild).renderingMode(.template).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .modifier(Faerbung(farbe: wahl.farbe))
    }

    private struct Faerbung: ViewModifier {
        var farbe: Int?
        func body(content: Content) -> some View {
            if let farbe { content.foregroundStyle(Color(hex: UInt32(farbe))) } else { content }
        }
    }
}
