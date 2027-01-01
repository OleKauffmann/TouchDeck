import Foundation
import Testing
@testable import ClaudePlugin
@testable import TouchDeck

@Test func liestSessionUndWoche() throws {
    let json = #"{"five_hour":{"utilization":10.0,"resets_at":"2026-12-24T01:00:00.123456+00:00"},"seven_day":{"utilization":49,"resets_at":null}}"#
    let stand = try #require(ClaudeStand.lesen(Data(json.utf8)))
    #expect(stand.session?.prozent == 10)
    #expect(stand.session?.zuruecksetzen == ISO8601DateFormatter().date(from: "2026-12-24T01:00:00Z"))
    #expect(stand.woche?.prozent == 49)
    #expect(stand.woche?.zuruecksetzen == nil)
    #expect(ClaudeStand.lesen(Data("{}".utf8)) == nil)
}

@Test func restzeitWieImPlugin() {
    let jetzt = Date(timeIntervalSince1970: 0)
    #expect(ClaudeStand.restzeit(bis: jetzt + 9240, ab: jetzt) == "2h 34m")
    #expect(ClaudeStand.restzeit(bis: jetzt + 212_400, ab: jetzt) == "2d 11h")
    #expect(ClaudeStand.restzeit(bis: jetzt - 60, ab: jetzt) == "0m")
}
