import Testing
@testable import TouchDeck
@testable import MesswertePlugin

/// Oft beschäftigt, aber im niedrigen Takt: wenig echte Last.
@Test func gpuLastNachTakt() throws {
    let w = try #require(GPUTakt.rechnen(aus: 40, stufen: [60, 0], takte: [338, 1620]))
    #expect(abs(w.last - 0.6 * 338 / 1620) < 0.001 && w.mhz == 338)
    #expect(GPUTakt.rechnen(aus: 100, stufen: [0, 0], takte: [338, 1620])?.last == 0)
    #expect(GPUTakt.rechnen(aus: 0, stufen: [], takte: []) == nil)
}
