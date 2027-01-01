/// Was sich auf eine Taste oder in eine Sequenz legen lässt.
enum Tastenart: String, CaseIterable, Identifiable {
    case ha, sq, programm, datei, adresse, kuerzel, text, mehrfach, spotify, medien, teams, layout, ordner, seiteZurueck, seiteVor, pause

    var id: String { rawValue }

    var name: String {
        switch self {
        case .ha: "Home Assistant"
        case .sq: "SQ-Mischpult"
        case .programm: "Programm"
        case .datei: "Datei oder Ordner"
        case .adresse: "Webseite"
        case .kuerzel: "Tastenkürzel"
        case .text: "Text einfügen"
        case .mehrfach: "Sequenz"
        case .spotify: "Spotify"
        case .medien: "Medien"
        case .teams: "Teams"
        case .layout: "Layout wechseln"
        case .ordner: "Tastenordner"
        case .seiteZurueck: "Seite zurück"
        case .seiteVor: "Seite vor"
        case .pause: "Pause"
        }
    }

    var symbol: String {
        switch self {
        case .ha: "house.fill"
        case .sq: "slider.vertical.3"
        case .programm: "app.fill"
        case .datei: "doc.fill"
        case .adresse: "globe"
        case .kuerzel: "keyboard"
        case .text: "text.cursor"
        case .mehrfach: "square.stack.3d.up.fill"
        case .spotify: "music.note"
        case .medien: "playpause.fill"
        case .teams: "video.fill"
        case .layout: "rectangle.3.group.fill"
        case .ordner: "folder.fill"
        case .seiteZurueck: "chevron.left"
        case .seiteVor: "chevron.right"
        case .pause: "pause.circle"
        }
    }

    /// Für eine Taste bzw. für einen Schritt einer Sequenz.
    static func angebot(schritt: Bool) -> [Tastenart] {
        allCases.filter { schritt ? ![.mehrfach, .ordner, .seiteVor, .seiteZurueck].contains($0) : $0 != .pause }
    }

    init?(_ art: Taste.Art) {
        switch art {
        case .haGruppe, .thermostat: self = .ha
        case .zurueck: return nil
        default: self.init(rawValue: art.rawValue)
        }
    }
}
