import Foundation
import Testing
@testable import TouchDeck

private func datei(_ name: String) throws -> String {
    try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../\(name)"), encoding: .utf8)
}

@Test func hilfeUndReleaseLog() throws {
    let themen = Hilfethema.lesen(try datei("Hilfe.md"))
    #expect(Set(themen.map(\.id)).count == themen.count)
    // Jedes Kapitel, das die App gezielt öffnet, gibt es.
    #expect(Set(["start", "einrichtung", "touch", "bearbeiten"]).isSubset(of: themen.map(\.id)))
    #expect(Hilfethema.suchen(themen, "zwei-faktor").map(\.id) == ["homeassistant"])
    #expect(Hilfethema.suchen(themen, "touch").first?.id == "touch")
    #expect(Hilfethema.suchen(themen, "gibtesnicht").isEmpty)
    // Die gebaute Version steht oben im Release Log.
    let version = try datei("build.sh").components(separatedBy: "CFBundleShortVersionString</key><string>")[1].prefix { $0 != "<" }
    #expect(Hilfethema.lesen(try datei("CHANGELOG.md")).first?.titel.hasPrefix(version + " ") == true)
}
