import AppKit
import SwiftUI

/// Was ein Antippen öffnet, wenn eine Kachel selbst nichts damit anfängt. Ein Ziel ist eine Web- oder
/// Systemadresse, „app:<Kennung>“ oder der Pfad zu einer App, einer Datei oder einem Ordner.
enum Oeffnen {
    static func standard(_ kachel: Kachel, haAdresse: String) -> String? {
        switch kachel.typ {
        case .sensor, .programme: "app:com.apple.ActivityMonitor"
        case .laufwerke: "app:com.apple.DiskUtility"
        case .uhr, .timer: "app:com.apple.clock"
        case .kalender, .termin, .countdown: "app:com.apple.iCal"
        case .akku: "x-apple.systempreferences:com.apple.BluetoothSettings"
        case .ton: "x-apple.systempreferences:com.apple.Sound-Settings.extension"
        case .timemachine: "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension"
        case .downloads: NSHomeDirectory() + "/Downloads"
        case .wetter: "https://www.wetteronline.de"
        case .regenradar: "https://www.wetteronline.de/regenradar"
        case .luft: "https://www.wetteronline.de/pollen"
        case .abfahrten: "https://www.bahn.de"
        case .claude: "app:com.anthropic.claudefordesktop"
        case .sicherungsstatus: "app:com.DTBackup.devonthink.backup.manager"
        case .synology: Synology.basis(UserDefaults.standard.string(forKey: Synology.adressSchluessel) ?? "")?.absoluteString
        case .haWert: haSeite(haAdresse)
        // Diese reagieren selbst auf Antippen.
        case .tasten, .einzeltaste, .spotify, .nachrichten, .zwischenablage,
             .sqFader, .sqBridge, .sqAnsicht, .sqBank, .sqKachel, .sqFXWahl, .sqFX, .sqSoftKeys, .sqPlayer, .sqMehrspur, .sqSzenen: nil
        }
    }

    static func haSeite(_ adresse: String) -> String? {
        let t = adresse.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        return t.contains("://") ? t : "http://" + t
    }

    /// Eigene Wahl der Kachel vor dem Standard; leer heißt: nichts öffnen.
    static func ziel(_ kachel: Kachel, haAdresse: String) -> String? {
        guard let eigenes = kachel.oeffnet else { return standard(kachel, haAdresse: haAdresse) }
        return eigenes.isEmpty ? nil : eigenes
    }

    static func name(_ ziel: String) -> String {
        if ziel.hasPrefix("app:") {
            let kennung = String(ziel.dropFirst(4))
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: kennung)?.deletingPathExtension().lastPathComponent ?? kennung
        }
        if ziel.hasPrefix("/") { return URL(fileURLWithPath: ziel).deletingPathExtension().lastPathComponent }
        if ziel.hasPrefix("x-apple.systempreferences:") { return "Systemeinstellungen" }
        return URL(string: ziel)?.host ?? ziel
    }

    @MainActor static func ausfuehren(_ ziel: String) {
        guard !Sperre.aktiv else { return }
        if ziel.hasPrefix("app:") {
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: String(ziel.dropFirst(4))) else { return }
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        } else if ziel.hasPrefix("/") {
            NSWorkspace.shared.open(URL(fileURLWithPath: ziel))
        } else if let url = URL(string: ziel), url.scheme != nil {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Tippt man neben die Bedienelemente einer Kachel, öffnet sich ihr Ziel; eigene Tipp-Flächen haben Vorrang.
struct Antippen: ViewModifier {
    @Environment(ConfigStore.self) private var store
    var kachel: Kachel

    func body(content: Content) -> some View {
        if let ziel = Oeffnen.ziel(kachel, haAdresse: store.config.haAdresse) {
            content.contentShape(Rectangle()).onTapGesture { Oeffnen.ausfuehren(ziel) }
        } else {
            content
        }
    }
}
