import AppKit
import SwiftUI

/// Ein Kapitel aus Hilfe.md oder das Release Log aus CHANGELOG.md. Dieselben Dateien speisen die Webseite.
struct Hilfethema: Identifiable, Equatable {
    var id: String
    var titel: String
    var zeilen: [String]

    /// Kapitel beginnen mit „## Titel {#kennung}“.
    static func lesen(_ text: String) -> [Hilfethema] {
        var themen: [Hilfethema] = []
        for zeile in text.components(separatedBy: "\n") {
            if zeile.hasPrefix("## ") {
                let kopf = zeile.dropFirst(3).components(separatedBy: " {#")
                themen.append(Hilfethema(id: kopf.count > 1 ? String(kopf[1].dropLast()) : kopf[0], titel: kopf[0], zeilen: []))
            } else if !themen.isEmpty, !zeile.isEmpty {
                themen[themen.count - 1].zeilen.append(zeile)
            }
        }
        return themen
    }

    /// Die Release Notes stehen für sich (Knopf „Version“); die Hilfe führt sie nicht in ihrer Liste.
    static func sichtbar(_ themen: [Hilfethema], nurNeues: Bool) -> [Hilfethema] {
        themen.filter { ($0.id == "neu") == nurNeues }
    }

    /// Alle Wörter der Suche müssen im Kapitel vorkommen; Treffer in der Überschrift stehen vorn.
    static func suchen(_ themen: [Hilfethema], _ eingabe: String) -> [Hilfethema] {
        let woerter = eingabe.lowercased().split(separator: " ")
        guard !woerter.isEmpty else { return themen }
        func passt(_ text: String) -> Bool { woerter.allSatisfy { text.lowercased().contains($0) } }
        let treffer = themen.filter { passt($0.titel + " " + $0.zeilen.joined(separator: " ")) }
        return treffer.filter { passt($0.titel) } + treffer.filter { !passt($0.titel) }
    }

    static var alle: [Hilfethema] {
        func datei(_ name: String) -> String {
            Bundle.main.url(forResource: name, withExtension: "md").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        }
        let neu = lesen(datei("CHANGELOG")).flatMap { ["#### \($0.titel)"] + $0.zeilen }
        return lesen(datei("Hilfe")) + [Hilfethema(id: "neu", titel: "Release Notes", zeilen: neu)]
    }
}

@MainActor @Observable
final class Hilfe {
    static let aktuell = Hilfe()
    var thema = "start"
    var suche = ""
    @ObservationIgnored private var fenster: NSWindow?

    /// Öffnet die Hilfe beim passenden Kapitel.
    func zeigen(_ thema: String) {
        (self.thema, suche) = (thema, "")
        defer { fenster?.title = thema == "neu" ? "TouchDeck – Release Notes" : "TouchDeck Hilfe" }
        if fenster == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: HilfeAnsicht(hilfe: self)))
            w.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            w.setContentSize(NSSize(width: 820, height: 560))
            w.isReleasedWhenClosed = false
            fenster = w
        }
        // Über dem Deck, das selbst vorn bleibt (auch im Vollbild).
        fenster?.level = NSWindow.Level(rawValue: max(NSWindow.Level.floating.rawValue, Dialog.ueber.rawValue + 1))
        // Neben dem Deck auf demselben Bildschirm.
        if let platz = NSApp.windows.first(where: { $0.identifier?.rawValue == "deck" })?.screen?.visibleFrame, let fenster {
            fenster.setFrameOrigin(NSPoint(x: platz.midX - fenster.frame.width / 2, y: platz.midY - fenster.frame.height / 2))
        }
        NSApp.activate(ignoringOtherApps: true)
        fenster?.makeKeyAndOrderFront(nil)
    }

    /// Vorausgefüllt mit Programm- und Systemstand.
    static func melden(_ vorlage: String) {
        var teile = URLComponents(string: "https://github.com/dressler-apps/TouchDeck/issues/new")!
        let system = ProcessInfo.processInfo.operatingSystemVersion
        teile.queryItems = [
            URLQueryItem(name: "template", value: vorlage),
            URLQueryItem(name: "version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String),
            URLQueryItem(name: "system", value: "macOS \(system.majorVersion).\(system.minorVersion)"),
        ]
        if let url = teile.url { NSWorkspace.shared.open(url) }
    }
}

private struct HilfeAnsicht: View {
    @Bindable var hilfe: Hilfe
    private let themen = Hilfethema.alle

    var body: some View {
        let nurNeues = hilfe.thema == "neu"
        let treffer = Hilfethema.suchen(Hilfethema.sichtbar(themen, nurNeues: nurNeues), hilfe.suche)
        let gezeigt = treffer.first { $0.id == hilfe.thema } ?? treffer.first
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if !nurNeues {
                    VStack(spacing: 8) {
                        TextField("Suchen", text: $hilfe.suche).textFieldStyle(.roundedBorder)
                        List(treffer, selection: Binding { gezeigt?.id } set: { if let neu = $0 { hilfe.thema = neu } }) {
                            Text($0.titel).tag($0.id)
                        }
                    }
                    .padding(8)
                    .frame(width: 240)
                    Divider()
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if let gezeigt {
                            Text(gezeigt.titel).font(.title2.bold())
                            ForEach(Array(gezeigt.zeilen.enumerated()), id: \.offset) { zeile($0.element) }
                        } else {
                            Text("Nichts gefunden.").foregroundStyle(.secondary)
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
                .id(gezeigt?.id)
            }
            Divider()
            HStack {
                Button("Frage stellen") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/dressler-apps/TouchDeck/discussions/new?category=q-a")!)
                }
                Button("Fehler melden") { Hilfe.melden("1-bug.yml") }
                Button("Wunsch äußern") { Hilfe.melden("2-feature.yml") }
                Spacer()
                Button("Lizenzen") {
                    Bundle.main.url(forResource: "THIRD-PARTY-LICENSES", withExtension: "txt").map { _ = NSWorkspace.shared.open($0) }
                }
            }
            .padding(10)
        }
        .frame(minWidth: 620, minHeight: 380)
    }

    @ViewBuilder private func zeile(_ text: String) -> some View {
        if text.hasPrefix("#### ") {
            // Versionsnummer groß, das Datum daneben zurückgenommen.
            let teile = text.dropFirst(5).components(separatedBy: " – ")
            VStack(alignment: .leading, spacing: 6) {
                Divider()
                HStack(alignment: .firstTextBaseline) {
                    Text("Version " + teile[0]).font(.title3.bold())
                    Spacer()
                    Text(teile.dropFirst().joined(separator: " – ")).font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)
        } else if text.hasPrefix("### ") {
            Text(text.dropFirst(4).uppercased()).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 2)
        } else {
            absatz(text)
        }
    }

    @ViewBuilder private func absatz(_ text: String) -> some View {
        let punkt = text.hasPrefix("- ")
        let inhalt = Text((try? AttributedString(markdown: String(text.dropFirst(punkt ? 2 : 0)))) ?? AttributedString(text))
        if punkt {
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•"); inhalt }
        } else {
            inhalt
        }
    }
}
