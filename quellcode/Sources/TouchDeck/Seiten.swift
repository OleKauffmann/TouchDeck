import SwiftUI

/// Eine weitere Seite eines Layouts: die ganze Fläche mit eigenen Modulen und eigenen Tasten.
struct Seite: Codable, Equatable {
    var bausteine: [Baustein] = []
    var tasten: Tastenfeld = [:]

    /// Mit neuen Kennungen, damit sich Kopien nicht in die Quere kommen.
    func kopie() -> Seite {
        Seite(bausteine: bausteine.map {
            var b = $0
            b.id = UUID().uuidString
            return b
        }, tasten: tasten)
    }

    var beschreibung: String {
        "\(bausteine.count) Module, \(tasten.values.filter { $0.art != .zurueck }.count) Tasten"
    }
}

extension Layout {
    var seitenzahl: Int { 1 + (weitere?.count ?? 0) }

    /// Alle Seiten, die erste eingeschlossen.
    var alleSeiten: [Seite] { [Seite(bausteine: bausteine, tasten: tasten?.first ?? [:])] + (weitere ?? []) }

    mutating func seitenSetzen(_ seiten: [Seite]) {
        let erste = seiten.first ?? Seite()
        (bausteine, tasten) = (erste.bausteine, [erste.tasten])
        weitere = seiten.count > 1 ? Array(seiten.dropFirst()) : nil
    }

    /// Zeigt ein auf allen Seiten stehendes Tastenfeld: dann gelten überall die Tasten der ersten Seite.
    var festeTasten: Bool { gemeinsam?.contains { $0.kachel.typ == .tasten } == true }

    /// Das Layout, wie es auf Seite `i` aussieht: deren Module und Tasten und alles, was auf jeder Seite steht.
    func blatt(_ i: Int) -> Layout {
        var l = self
        if i > 0, let weitere, !weitere.isEmpty {
            let s = weitere[min(i, weitere.count) - 1]
            (l.bausteine, l.tasten) = (s.bausteine, [s.tasten])
        }
        if let gemeinsam {
            l.bausteine += gemeinsam
            l.gemeinsam = nil
            if festeTasten { l.tasten = [tasten?.first ?? [:]] }
        }
        return l
    }

    /// Schreibt ein geändertes `blatt(i)` zurück.
    mutating func blattSetzen(_ i: Int, _ blatt: Layout) {
        var seite = blatt
        let fest = seite.bausteine.filter { $0.alle == true }
        seite.bausteine.removeAll { $0.alle == true }
        if i > 0, let anzahl = weitere?.count, anzahl > 0 {
            let n = min(i, anzahl) - 1
            var neu = seite
            (neu.bausteine, neu.tasten) = (bausteine, tasten)
            var s = Seite(bausteine: seite.bausteine, tasten: weitere?[n].tasten ?? [:])
            if fest.contains(where: { $0.kachel.typ == .tasten }) {
                neu.tasten = seite.tasten.map { Array($0.prefix(1)) }
            } else {
                s.tasten = seite.tasten?.first ?? [:]
            }
            neu.weitere?[n] = s
            self = neu
        } else {
            self = seite
        }
        gemeinsam = fest.isEmpty ? nil : fest
    }

    /// Jede Seite so, wie sie aussieht, zum Übernehmen in ein anderes Layout.
    var ganzeSeiten: [Seite] {
        (0..<seitenzahl).map { i in
            let b = blatt(i)
            return Seite(bausteine: b.bausteine.map {
                var einzeln = $0
                einzeln.alle = nil
                return einzeln
            }, tasten: b.tasten?.first ?? [:])
        }
    }

    /// Seiten (ab 1), auf denen der Baustein etwas anderes verdecken würde.
    func verdeckt(_ b: Baustein) -> [Int] {
        (0..<seitenzahl).filter { blatt($0).bausteine.contains { $0.id != b.id && $0.ueberlappt(b) } }.map { $0 + 1 }
    }

    /// Seiten löschen oder tauschen; feste Tasten bleiben dabei auf der ersten.
    mutating func seitenOrdnen(_ ordnen: (inout [Seite]) -> Void) {
        let fest = festeTasten ? tasten?.first : nil
        var seiten = alleSeiten
        ordnen(&seiten)
        if let fest, !seiten.isEmpty { seiten[0].tasten = fest }
        seitenSetzen(seiten)
    }

    /// Früher blätterten nur die Tasten. Jede weitere Tastenseite wird eine ganze Seite mit denselben Modulen.
    func mitGanzenSeiten() -> Layout {
        guard let felder = tasten, felder.count > 1 else { return self }
        var l = self
        l.tasten = [felder[0]]
        l.weitere = (weitere ?? []) + felder.dropFirst().enumerated().map { n, feld in
            Seite(bausteine: bausteine.map {
                var b = $0
                b.id += "-s\(n + 2)"
                return b
            }, tasten: feld)
        }
        return l
    }
}

/// Waagrecht wischen (Maus oder Finger) blättert zur nächsten bzw. vorigen Seite.
struct Seitenwischen: ViewModifier {
    @Environment(\.u) private var u
    @Environment(Tastatur.self) private var tastatur
    @Environment(LayoutEditor.self) private var editor
    var an = true

    func body(content: Content) -> some View {
        content.simultaneousGesture(DragGesture(minimumDistance: 4 * u, coordinateSpace: .global).onEnded { d in
            let weg = d.translation
            guard !editor.aktiv, abs(weg.width) > 10 * u, abs(weg.width) > 2 * abs(weg.height) else { return }
            tastatur.blaettern(weg.width < 0 ? 1 : -1)
        }, including: an ? .all : .subviews)
    }
}

extension Kachel.Typ {
    /// Module ohne eigenes Ziehen oder Schalten: darauf darf man die Seite wechseln.
    var wischbar: Bool {
        switch self {
        case .sensor, .laufwerke, .wetter, .uhr, .kalender, .termin, .akku, .claude, .timer, .countdown, .zwischenablage,
             .programme, .timemachine, .downloads, .regenradar, .luft,
             .sicherungsstatus, .abfahrten, .synology, .nachrichten: true
        default: false
        }
    }
}

/// Schmale Leiste unten: Pfeile und ein Punkt je Seite. Auch hier lässt sich wischen.
struct Seitennavigation: View {
    @Environment(\.u) private var u
    @Environment(Tastatur.self) private var tastatur

    var body: some View {
        let jetzt = tastatur.seite
        HStack(spacing: 0) {
            knopf("Vorige Seite", breite: 8) { tastatur.blaettern(-1) } inhalt: { pfeil("chevron.left") }
            ForEach(0..<tastatur.seitenzahl, id: \.self) { i in
                knopf("Seite \(i + 1)", breite: 4) { tastatur.blaettern(i - jetzt) } inhalt: {
                    Circle().fill(i == jetzt ? Theme.cyan : Theme.gedimmt.opacity(0.5)).frame(width: 1.3 * u, height: 1.3 * u)
                }
            }
            knopf("Nächste Seite", breite: 8) { tastatur.blaettern(1) } inhalt: { pfeil("chevron.right") }
        }
        .frame(height: 4 * u)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .modifier(Seitenwischen())
    }

    private func pfeil(_ name: String) -> some View {
        Image(systemName: name).schrift(u, 2.2, .bold).foregroundStyle(Theme.gedimmt)
    }

    /// Die Trefferfläche ist größer als das Zeichen, für den Finger.
    private func knopf(_ name: String, breite: CGFloat, _ aktion: @escaping () -> Void,
                       @ViewBuilder inhalt: () -> some View) -> some View {
        Button(action: aktion) {
            inhalt().frame(width: breite * u, height: 4 * u).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}
