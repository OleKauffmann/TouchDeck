import Foundation
import Testing
@testable import SQPlugin
@testable import TouchDeck

@MainActor private func b(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ typ: Kachel.Typ = .uhr) -> Baustein {
    Baustein(x: x, y: y, w: w, h: h, kachel: Kachel(typ: typ))
}

@MainActor @Test func nachbarnFuellenFreigegebenenPlatz() {
    pultAnmelden()
    var fader = b(24, 0, 2, 20, .sqFader)
    fader.weicht = true
    let l = Layout(name: "A", bausteine: [b(20, 0, 4, 5), b(19, 5, 5, 10), b(16, 15, 8, 5), fader, b(26, 0, 12, 20, .tasten)])
    let neu = l.ohneMischpult().bausteine
    #expect(neu.map(\.w) == [6, 7, 10, 12])
    #expect(neu.last?.x == 26)
}

@MainActor @Test func ohneNachbarnInDerBreiteWaechstDieHoehe() {
    pultAnmelden()
    var unten = b(0, 10, 10, 10, .sqBank)
    unten.weicht = true
    let neu = Layout(name: "A", bausteine: [b(0, 0, 10, 10), unten]).ohneMischpult().bausteine
    #expect(neu.map(\.h) == [20])
}

@MainActor @Test func ersatzStehtAnDerselbenStelleUndWirdGesichert() throws {
    pultAnmelden()
    var bridge = b(0, 0, 8, 5, .sqBridge)
    bridge.ersatz = Kachel(typ: .uhr)
    var l = Layout(name: "A", bausteine: [bridge])
    l.ohnePult = "x"
    #expect(l.ohneMischpult().bausteine.map(\.kachel.typ) == [.uhr])
    #expect(try JSONDecoder().decode(Layout.self, from: JSONEncoder().encode(l)) == l)
}

@MainActor @Test func ersatzLayoutWirdGezeigt() {
    pultAnmelden()
    var config = Config.standard
    config.layouts = [config.layouts[0], Layout(name: "Ohne", bausteine: [])]
    config.layouts[0].ohnePult = config.layouts[1].id
    #expect(config.ohneMischpult.id == config.layouts[1].id)
    config.layouts[0].ohnePult = "gibt es nicht"
    #expect(config.ohneMischpult.id == config.layouts[0].id)
}

@MainActor @Test func tastenfeldFuelltDenRest() {
    pultAnmelden()
    var fader = b(0, 26, 3, 22, .sqFader)
    fader.weicht = true
    let l = Layout(name: "A", format: Layout.hochkant,
                   bausteine: [fader, b(3, 26, 21, 5, .akku), b(3, 31, 21, 17, .tasten)])
    let neu = l.ohneMischpult().bausteine
    #expect(neu.map(\.x) == [0, 0])
    #expect(neu.map(\.w) == [24, 24])
}
