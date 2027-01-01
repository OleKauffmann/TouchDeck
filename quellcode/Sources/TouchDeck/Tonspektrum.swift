import Accelerate
import CoreAudio
import Observation
import os
import SwiftUI

/// Spektrum dessen, was Spotify gerade ausgibt. Der Ton wird nur dieser App abgegriffen (Core Audio, macOS
/// fragt beim ersten Mal nach „Systemaudio“), im Speicher ausgewertet und nirgends gespeichert.
@MainActor
final class Tonspektrum {
    static let aktuell = Tonspektrum()
    nonisolated static let baender = 28

    private var zuschauer = 0
    private var abgriff: Abgriff?
    private var naechsterVersuch = Date.distantPast

    /// Letzter Stand je Band, 0…1.
    var werte: [Float] { abgriff?.werte.withLock { $0.werte } ?? Array(repeating: 0, count: Self.baender) }

    /// Seit dem Start kam noch nie etwas anderes als Stille: fehlt vermutlich die Erlaubnis.
    var nurStille: Bool {
        guard let abgriff else { return false }
        return Date().timeIntervalSince(abgriff.seit) > 4 && !abgriff.werte.withLock { $0.gehoert }
    }

    func beginnen() {
        zuschauer += 1
        pruefen()
    }

    func beenden() {
        zuschauer = max(zuschauer - 1, 0)
        if zuschauer == 0 { abgriff = nil }
    }

    /// Baut den Abgriff auf; nach Stille neu, weil ein neu gestartetes Spotify ein anderer Prozess ist.
    func pruefen() {
        guard zuschauer > 0, Date() >= naechsterVersuch, abgriff == nil || nurStille else { return }
        naechsterVersuch = Date() + 10
        abgriff = nil
        abgriff = Abgriff()
    }

    // MARK: Auswertung

    /// Bänder gleichen Tonabstands von 40 Hz bis 16 kHz, 0…1 zwischen −60 und 0 dB.
    nonisolated static func auswerten(_ proben: [Float], rate: Double) -> [Float] {
        let n = proben.count
        guard n >= 256, n & (n - 1) == 0, rate > 0,
              let fft = vDSP.FFT(log2n: vDSP_Length(log2(Double(n))), radix: .radix2, ofType: DSPSplitComplex.self) else {
            return Array(repeating: 0, count: baender)
        }
        let fenster = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: n, isHalfWindow: false)
        let gefenstert = vDSP.multiply(proben, fenster)
        var reell = [Float](repeating: 0, count: n / 2), imaginaer = reell, betrag = reell
        reell.withUnsafeMutableBufferPointer { r in
            imaginaer.withUnsafeMutableBufferPointer { i in
                var teile = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                gefenstert.withUnsafeBytes { roh in
                    vDSP_ctoz(roh.bindMemory(to: DSPComplex.self).baseAddress!, 2, &teile, 1, vDSP_Length(n / 2))
                }
                fft.forward(input: teile, output: &teile)
                vDSP.absolute(teile, result: &betrag)
            }
        }
        let breite = rate / Double(n)
        return (0..<baender).map { b in
            func frequenz(_ i: Int) -> Double { 40 * pow(16_000 / 40, Double(i) / Double(baender)) }
            let von = min(max(Int(frequenz(b) / breite), 1), n / 2 - 1)
            let bis = min(max(Int(frequenz(b + 1) / breite), von + 1), n / 2)
            // Ein voller Sinus ergibt mit diesem Fenster n/2.
            let pegel = (betrag[von..<bis].max() ?? 0) / Float(n / 2)
            return min(max((20 * log10(max(pegel, 1e-6)) + 60) / 60, 0), 1)
        }
    }
}

/// Ein laufender Abgriff; beim Freigeben wird alles wieder abgebaut.
private final class Abgriff: @unchecked Sendable {
    struct Stand {
        var werte = [Float](repeating: 0, count: Tonspektrum.baender)
        var proben: [Float] = []
        var gehoert = false
    }

    let seit = Date()
    let werte = OSAllocatedUnfairLock(initialState: Stand())
    private var abgriff = AudioObjectID(kAudioObjectUnknown)
    private var geraet = AudioObjectID(kAudioObjectUnknown)
    private var ablauf: AudioDeviceIOProcID?

    private static func adresse(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func spotifyProzesse() -> [AudioObjectID] {
        var a = adresse(kAudioHardwarePropertyProcessObjectList), groesse: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &groesse) == noErr else { return [] }
        var alle = [AudioObjectID](repeating: 0, count: Int(groesse) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &groesse, &alle) == noErr else { return [] }
        return alle.filter { objekt in
            var b = adresse(kAudioProcessPropertyBundleID)
            var name: Unmanaged<CFString>?
            var g = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(objekt, &b, 0, nil, &g, &name) == noErr, let name else { return false }
            return (name.takeRetainedValue() as String).hasPrefix(Spotify.kennung)
        }
    }

    init?() {
        let prozesse = Self.spotifyProzesse()
        guard !prozesse.isEmpty else { return nil }
        let beschreibung = CATapDescription(stereoMixdownOfProcesses: prozesse)
        beschreibung.uuid = UUID()
        beschreibung.isPrivate = true
        beschreibung.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(beschreibung, &abgriff) == noErr else { return nil }

        var format = AudioStreamBasicDescription()
        var a = Self.adresse(kAudioTapPropertyFormat)
        var groesse = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        AudioObjectGetPropertyData(abgriff, &a, 0, nil, &groesse, &format)
        let rate = format.mSampleRate > 0 ? format.mSampleRate : 48_000

        let sammel: [String: Any] = [
            kAudioAggregateDeviceNameKey: "TouchDeck Spektrum",
            kAudioAggregateDeviceUIDKey: "TouchDeck-Spektrum-" + beschreibung.uuid.uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: beschreibung.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true] as [String: Any]],
        ]
        guard AudioHardwareCreateAggregateDevice(sammel as CFDictionary, &geraet) == noErr else { return nil }

        let stand = werte
        let status = AudioDeviceCreateIOProcIDWithBlock(&ablauf, geraet, DispatchQueue(label: "TouchDeck.Spektrum")) { _, eingang, _, _, _ in
            let puffer = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: eingang))
            guard let erster = puffer.first, let daten = erster.mData else { return }
            let kanaele = max(Int(erster.mNumberChannels), 1)
            let anzahl = Int(erster.mDataByteSize) / MemoryLayout<Float>.size
            let zahlen = UnsafeBufferPointer(start: daten.assumingMemoryBound(to: Float.self), count: anzahl)
            // Ein Kanal genügt für die Anzeige.
            let neu = stride(from: 0, to: anzahl - kanaele + 1, by: kanaele).map { zahlen[$0] }
            let block: [Float]? = stand.withLock { s in
                s.proben += neu
                if !s.gehoert { s.gehoert = neu.contains { $0 != 0 } }
                guard s.proben.count >= 2048 else { return nil }
                let b = Array(s.proben.suffix(2048))
                s.proben.removeAll(keepingCapacity: true)
                return b
            }
            guard let block else { return }
            let frisch = Tonspektrum.auswerten(block, rate: rate)
            // Sofort hoch, langsam herunter.
            stand.withLock { s in s.werte = zip(s.werte, frisch).map { max($1, $0 - 0.06) } }
        }
        guard status == noErr, let ablauf, AudioDeviceStart(geraet, ablauf) == noErr else { return nil }
    }

    deinit {
        if let ablauf {
            AudioDeviceStop(geraet, ablauf)
            AudioDeviceDestroyIOProcID(geraet, ablauf)
        }
        if geraet != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(geraet) }
        if abgriff != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(abgriff) }
    }
}

/// Balken über die Tonhöhen, tief links.
struct TonspektrumAnsicht: View {
    @Environment(\.u) private var u

    var body: some View {
        VStack(spacing: 0.6 * u) {
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
                let werte = Tonspektrum.aktuell.werte
                Canvas { ctx, g in
                    let schritt = g.width / CGFloat(werte.count)
                    let farben = Gradient(colors: [Color(hex: 0x0E7A38), Color(hex: 0x1ED760), Color(hex: 0x9CF7BC)])
                    for (i, w) in werte.enumerated() {
                        let hoehe = max(g.height * CGFloat(w), 0.5 * u)
                        let feld = CGRect(x: CGFloat(i) * schritt + schritt * 0.14, y: g.height - hoehe, width: schritt * 0.72, height: hoehe)
                        ctx.fill(Path(roundedRect: feld, cornerRadius: min(schritt * 0.25, 0.8 * u)),
                                 with: .linearGradient(farben, startPoint: CGPoint(x: 0, y: g.height), endPoint: .zero))
                    }
                }
            }
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                // Auch hier, damit ein neu gestartetes Spotify wieder gefunden wird.
                let _ = Tonspektrum.aktuell.pruefen()
                if Tonspektrum.aktuell.nurStille {
                    Text("Nichts zu hören? Erlaubnis: Systemeinstellungen → Datenschutz & Sicherheit → Bildschirm- & Systemaudioaufnahme")
                        .schrift(u, 1.3).foregroundStyle(Theme.gedimmt).multilineTextAlignment(.center).lineLimit(2)
                }
            }
        }
        .onAppear { Tonspektrum.aktuell.beginnen() }
        .onDisappear { Tonspektrum.aktuell.beenden() }
    }
}
