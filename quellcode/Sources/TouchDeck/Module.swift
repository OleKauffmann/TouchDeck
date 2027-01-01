/// Besondere Funktionen, die sich ein- und ausschalten lassen. Ausgeschaltet tauchen sie in keiner Auswahl auf,
/// bauen keine Verbindung auf und fragen keine Freigaben ab; vorhandene Kacheln und Tasten bleiben erhalten.
enum Modul: String, CaseIterable, Identifiable {
    case homeAssistant, sq, claude, spotify, teams, drohne, devonthink, synology, nachrichten

    var id: String { rawValue }

    var name: String {
        switch self {
        case .homeAssistant: "Home Assistant"
        case .sq: "Mischpult Allen & Heath SQ"
        case .claude: "Claude-Verbrauch"
        case .spotify: "Spotify"
        case .teams: "Microsoft Teams"
        case .drohne: "Drohnenwetter (Flugampel)"
        case .devonthink: "DEVONthink (Backup mit DTBackup)"
        case .synology: "Synology NAS (Backup und Speicher)"
        case .nachrichten: "Nachrichten und WhatsApp"
        }
    }

    init?(_ kachel: Kachel.Typ) {
        switch kachel {
        case .haWert: self = .homeAssistant
        case .claude: self = .claude
        case .spotify: self = .spotify
        case .sicherungsstatus: self = .devonthink
        case .synology: self = .synology
        case .nachrichten: self = .nachrichten
        default:
            guard kachel.brauchtPult else { return nil }
            self = .sq
        }
    }

    init?(_ art: Tastenart) {
        switch art {
        case .ha: self = .homeAssistant
        case .sq: self = .sq
        case .spotify: self = .spotify
        case .teams: self = .teams
        default: return nil
        }
    }
}

extension Config {
    func aktiv(_ modul: Modul) -> Bool {
        modul == .drohne ? drohnenwetter : !ohneModule.contains(modul.rawValue)
    }

    mutating func schalten(_ modul: Modul, _ an: Bool) {
        if modul == .drohne { drohnenwetter = an }
        else if an { ohneModule.removeAll { $0 == modul.rawValue } }
        else if aktiv(modul) { ohneModule.append(modul.rawValue) }
    }

    var moduleAus: Set<Modul> { Set(Modul.allCases.filter { !aktiv($0) }) }

    func angebot(_ kachel: Kachel.Typ) -> Bool { Modul(kachel).map(aktiv) ?? true }

    /// Arten für eine Taste bzw. für einen Schritt einer Sequenz, ohne ausgeschaltete Module.
    func tastenarten(schritt: Bool) -> [Tastenart] {
        Tastenart.angebot(schritt: schritt).filter { Modul($0).map(aktiv) ?? true }
    }
}
