import Foundation
import Testing
@testable import TouchDeck

@Test func versionsvergleich() {
    #expect(Updater.neuer("v0.51.0", als: "0.50.4"))
    #expect(Updater.neuer("v0.100.0", als: "0.99.9"))
    #expect(!Updater.neuer("v0.50.4", als: "0.50.4"))
    #expect(!Updater.neuer("v0.9.0", als: "0.50.4"))
}

/// Der Helfer tauscht die App; `open` wird dabei nur mitgeschrieben.
@Test func updateTauschtDieApp() throws {
    let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("tausch \(UUID().uuidString)")
    let alt = ordner.appendingPathComponent("Programme/TouchDeck.app")
    let neu = ordner.appendingPathComponent("Laden/TouchDeck.app")
    for (app, inhalt) in [(alt, "alt"), (neu, "neu")] {
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try inhalt.write(to: app.appendingPathComponent("stand"), atomically: true, encoding: .utf8)
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/bash")
    p.arguments = ["-c", "open() { :; }\n" + Updater.tausch, "tausch", "999999", alt.path, neu.path]
    try p.run()
    p.waitUntilExit()
    #expect(try String(contentsOf: alt.appendingPathComponent("stand"), encoding: .utf8) == "neu")
    #expect(!FileManager.default.fileExists(atPath: neu.path + ".alt"))
    try FileManager.default.removeItem(at: ordner)
}

/// Nur auf Wunsch (TOUCHDECK_NETZTEST=1): lädt das echte Release.
@Test(.enabled(if: ProcessInfo.processInfo.environment["TOUCHDECK_NETZTEST"] != nil))
@MainActor func echtesReleaseLaden() async throws {
    let release = try await Updater.neuestes()
    let app = try await Updater.vorbereiten(release, kennung: "com.haukedressler.touchdeck")
    print("geladen: \(release.tag_name) \(app.path)")
}
