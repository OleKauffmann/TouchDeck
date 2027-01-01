import Foundation
import Testing
import TouchDeckKit

@MainActor private final class Zaehlwerk: Dienst {
    let kanal = Kanal()
    var laeuft = false, starts = 0
    init() { kanal.dienst = self }
    func laufen() async {
        (laeuft, starts) = (true, starts + 1)
        while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        laeuft = false
    }
    func ausfuehren(_ befehl: String, _ werte: [String: String]) async { kanal.veroeffentlichen([befehl: werte["wert"] ?? ""]) }
}

@MainActor @Test func dienstArbeitetNurMitZuschauern() async throws {
    let d = Zaehlwerk()
    // Im vollen Testlauf ist der Haupt-Thread belegt, deshalb auf die Bedingung warten.
    func bis(_ erfuellt: () -> Bool) async throws {
        for _ in 0..<1000 where !erfuellt() { try await Task.sleep(for: .milliseconds(10)) }
    }
    let a = Task { await d.kanal.zuschauen() }, b = Task { await d.kanal.zuschauen() }
    try await bis { d.laeuft }
    // Auch der zweite Zuschauer muss angekommen sein.
    try await Task.sleep(for: .milliseconds(100))
    #expect(d.laeuft && d.starts == 1)
    a.cancel()
    try await Task.sleep(for: .milliseconds(100))
    #expect(d.laeuft)
    b.cancel()
    try await bis { !d.laeuft }
    #expect(!d.laeuft)
    d.kanal.senden("setzen", ["wert": "7"])
    try await bis { !d.kanal.zustand.isEmpty }
    #expect(d.kanal.lesen([String: String].self) == ["setzen": "7"])
}

/// Das Backend eines Plugins darf keine Oberfläche zeichnen, sonst lässt es sich später nicht abtrennen.
/// AppKit ist erlaubt: Programme öffnet das Backend auf seinem Mac.
@Test func diensteSindOhneOberflaeche() throws {
    let plugins = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Plugins").standardizedFileURL
    let dateien = FileManager.default.enumerator(at: plugins, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
    let dienste = dateien.filter { $0.lastPathComponent.hasSuffix("Dienst.swift") }
    #expect(!dienste.isEmpty)
    for datei in dienste {
        let text = try String(contentsOf: datei, encoding: .utf8)
        #expect(!text.contains("import SwiftUI"), "\(datei.lastPathComponent)")
    }
}
