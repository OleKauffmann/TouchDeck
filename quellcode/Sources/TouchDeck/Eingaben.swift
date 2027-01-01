import AppKit
import CoreGraphics

/// Ein Tastenkürzel, wie es aufgenommen und später gesendet wird.
struct Kuerzel: Codable, Equatable {
    var code: UInt16
    /// Modifikatoren als Bits von `NSEvent.ModifierFlags` (dieselben wie bei `CGEventFlags`).
    var flags: UInt
    var name: String

    static let erlaubt: NSEvent.ModifierFlags = [.command, .option, .control, .shift, .function, .numericPad]

    init(code: UInt16, flags: NSEvent.ModifierFlags, zeichen: String?) {
        self.code = code
        self.flags = flags.intersection(Self.erlaubt).rawValue
        var n = ""
        if flags.contains(.control) { n += "⌃" }
        if flags.contains(.option) { n += "⌥" }
        if flags.contains(.shift) { n += "⇧" }
        if flags.contains(.command) { n += "⌘" }
        name = n + (Self.sondertasten[code] ?? zeichen?.uppercased() ?? "Taste \(code)")
    }

    private static let sondertasten: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Leertaste", 51: "⌫", 53: "⎋", 76: "⌤", 117: "⌦",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
}

/// Medientasten, wie auf der Tastatur. Die Nummern stammen aus `ev_keymap.h`.
enum MedienAktion: String, CaseIterable {
    case zurueck, playpause, vor, stumm, leiser, lauter

    var name: String {
        switch self {
        case .zurueck: "Zurück"
        case .playpause: "Play/Pause"
        case .vor: "Vor"
        case .stumm: "Ton aus/an"
        case .leiser: "Leiser"
        case .lauter: "Lauter"
        }
    }

    var symbol: String {
        switch self {
        case .zurueck: "backward.fill"
        case .playpause: "playpause.fill"
        case .vor: "forward.fill"
        case .stumm: "speaker.slash.fill"
        case .leiser: "speaker.wave.1.fill"
        case .lauter: "speaker.wave.3.fill"
        }
    }

    var nummer: Int {
        switch self {
        case .lauter: 0
        case .leiser: 1
        case .stumm: 7
        case .playpause: 16
        case .vor: 17
        case .zurueck: 18
        }
    }
}

/// Sendet Tasten an das Programm im Vordergrund. Braucht die Freigabe unter „Bedienungshilfen“.
@MainActor
enum Senden {
    static var erlaubt: Bool {
        if CGPreflightPostEventAccess() { return true }
        CGRequestPostEventAccess()
        return false
    }

    static func kuerzel(_ k: Kuerzel) {
        guard !Sperre.aktiv else { return }
        taste(k.code, CGEventFlags(rawValue: UInt64(k.flags)))
    }

    private static func taste(_ code: CGKeyCode, _ flags: CGEventFlags) {
        let quelle = CGEventSource(stateID: .hidSystemState)
        for unten in [true, false] {
            let e = CGEvent(keyboardEventSource: quelle, virtualKey: code, keyDown: unten)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    /// Schreibt Text direkt, ohne die Zwischenablage zu überschreiben.
    static func text(_ text: String) async {
        guard !Sperre.aktiv else { return }
        for (nummer, zeile) in text.components(separatedBy: "\n").enumerated() {
            if nummer > 0 { taste(36, []) }
            var rest = Array(zeile.utf16)[...]
            while !rest.isEmpty {
                var laenge = min(rest.count, 20)
                // Ein Zeichen aus zwei Einheiten (z. B. Emoji) nicht zerteilen.
                if laenge < rest.count, UTF16.isLeadSurrogate(rest[rest.startIndex + laenge - 1]) { laenge -= 1 }
                let stueck = Array(rest.prefix(laenge))
                rest = rest.dropFirst(laenge)
                for unten in [true, false] {
                    let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: unten)
                    e?.flags = []
                    e?.keyboardSetUnicodeString(stringLength: stueck.count, unicodeString: stueck)
                    e?.post(tap: .cghidEventTap)
                }
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
    }

    static func medien(_ aktion: MedienAktion) {
        guard !Sperre.aktiv else { return }
        for zustand in [0xA, 0xB] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                               modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(zustand << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: aktion.nummer << 16 | zustand << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

/// Feld, das die nächste gedrückte Tastenkombination aufnimmt.
final class KuerzelFeld: NSView {
    private(set) var kuerzel: Kuerzel?
    var geaendert: (Kuerzel) -> Void = { _ in }
    private let anzeige = NSTextField(labelWithString: "Jetzt Tastenkombination drücken …")

    init(vorgabe: Kuerzel?) {
        super.init(frame: NSRect(x: 0, y: 0, width: 280, height: 34))
        kuerzel = vorgabe
        if let vorgabe { anzeige.stringValue = vorgabe.name }
        anzeige.alignment = .center
        anzeige.font = .systemFont(ofSize: 15, weight: .medium)
        anzeige.frame = NSRect(x: 0, y: 7, width: 280, height: 20)
        addSubview(anzeige)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    private func aufnehmen(_ e: NSEvent) {
        let k = Kuerzel(code: e.keyCode, flags: e.modifierFlags, zeichen: e.charactersIgnoringModifiers)
        kuerzel = k
        anzeige.stringValue = k.name
        geaendert(k)
    }

    func zeigen(_ neu: Kuerzel?) {
        kuerzel = neu
        anzeige.stringValue = neu?.name ?? "Jetzt Tastenkombination drücken …"
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func keyDown(with event: NSEvent) { aufnehmen(event) }

    /// ⌘-Kombinationen und ↩ sollen aufgenommen statt vom Dialog ausgeführt werden.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Nur solange aufgenommen wird; sonst gingen ⌘V und Co. in anderen Feldern verloren.
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        aufnehmen(event)
        return true
    }
}
