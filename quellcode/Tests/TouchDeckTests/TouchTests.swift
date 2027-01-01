import CoreGraphics
import Testing
@testable import TouchDeck

struct TouchTests {
    /// Gemessen am hochkant gedrehten Display: die Ecken oben links, oben rechts, unten rechts.
    @Test func eckenBeiNeunzigGrad() throws {
        let r = CGRect(x: -1200, y: 393, width: 1200, height: 1920)
        for (x, y, soll) in [(146, 9488, CGPoint(x: -1187, y: 410)),
                             (332, 408, CGPoint(x: -51, y: 432)),
                             (16093, 328, CGPoint(x: -41, y: 2279))] {
            let b = try #require(TouchEingabe.bericht([5, 1, UInt8(x & 255), UInt8(x >> 8), UInt8(y & 255), UInt8(y >> 8)])?.first)
            let p = TouchEingabe.lage(u: b.u, v: b.v, drehung: 90, in: r)
            #expect(b.gedrueckt)
            #expect(abs(p.x - soll.x) < 2 && abs(p.y - soll.y) < 2)
        }
    }

    @Test func randBleibtAufDemBildschirm() {
        let r = CGRect(x: -1200, y: 0, width: 1200, height: 1920)
        #expect(TouchEingabe.lage(u: 1, v: 0, drehung: 90, in: r) == CGPoint(x: -1, y: 1919))
        #expect(TouchEingabe.bericht([6, 0, 0, 0, 0, 0]) == nil)
    }

    /// Gemessener Mehrfinger-Bericht: Finger 2 liegt neu auf, 1 und 0 sind abgehoben bzw. liegen.
    @Test func mehrereFinger() throws {
        var b: [UInt8] = [13, 0x21, 0xe5, 0x23, 0x62, 0x0b, 0x10, 0xf4, 0x0d, 0x93, 0x13, 0x01, 0x71, 0x12, 0x3f, 0x0d]
        b += [UInt8](repeating: 0, count: 51 - b.count) + [3]
        let k = try #require(TouchEingabe.bericht(b))
        #expect(k.map(\.nummer) == [2, 1, 0])
        #expect(k.map(\.gedrueckt) == [true, false, true])
        #expect(abs(k[0].u - Double(0x23e5) / 16383) < 0.0001)
    }
}
