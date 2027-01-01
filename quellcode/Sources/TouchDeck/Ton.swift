import AudioToolbox
import CoreAudio
import Observation
import SwiftUI

/// Ein Tongerät in einer Richtung. `lautstaerke == nil`: macOS kann sie nicht regeln (z. B. Monitore).
struct Tongeraet: Equatable, Identifiable {
    var geraet: AudioDeviceID
    var ausgabe: Bool
    var name: String
    var lautstaerke: Double?
    var stumm: Bool?
    var standard: Bool
    var id: String { "\(geraet)-\(ausgabe)" }
}

@MainActor @Observable
final class Ton {
    private(set) var geraete: [Tongeraet] = []

    private static func adresse(_ s: AudioObjectPropertySelector, _ ausgabe: Bool? = nil) -> AudioObjectPropertyAddress {
        let bereich = ausgabe.map { $0 ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput } ?? kAudioObjectPropertyScopeGlobal
        return AudioObjectPropertyAddress(mSelector: s, mScope: bereich, mElement: kAudioObjectPropertyElementMain)
    }

    private static func lesen<T>(_ objekt: AudioObjectID, _ adresse: AudioObjectPropertyAddress, _ leer: T) -> T? {
        var a = adresse, wert = leer, groesse = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(objekt, &a),
              withUnsafeMutablePointer(to: &wert, { AudioObjectGetPropertyData(objekt, &a, 0, nil, &groesse, $0) }) == noErr else { return nil }
        return wert
    }

    private static func regelbar(_ objekt: AudioObjectID, _ adresse: AudioObjectPropertyAddress) -> Bool {
        var a = adresse
        var ja: DarwinBoolean = false
        return AudioObjectHasProperty(objekt, &a) && AudioObjectIsPropertySettable(objekt, &a, &ja) == noErr && ja.boolValue
    }

    private static func schreiben<T>(_ objekt: AudioObjectID, _ adresse: AudioObjectPropertyAddress, _ wert: T) {
        var a = adresse, w = wert
        _ = withUnsafePointer(to: &w) { AudioObjectSetPropertyData(objekt, &a, 0, nil, UInt32(MemoryLayout<T>.size), $0) }
    }

    func auffrischen() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = Self.adresse(kAudioHardwarePropertyDevices), groesse: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &groesse) == noErr else { return }
        var ids = [AudioDeviceID](repeating: 0, count: Int(groesse) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &groesse, &ids) == noErr else { return }
        let ausgabe = Self.lesen(system, Self.adresse(kAudioHardwarePropertyDefaultOutputDevice), AudioDeviceID(0))
        let eingabe = Self.lesen(system, Self.adresse(kAudioHardwarePropertyDefaultInputDevice), AudioDeviceID(0))
        var neu: [Tongeraet] = []
        for id in ids {
            var n = Self.adresse(kAudioObjectPropertyName), name: Unmanaged<CFString>?, g = UInt32(MemoryLayout<CFString?>.size)
            guard AudioObjectGetPropertyData(id, &n, 0, nil, &g, &name) == noErr, let text = name?.takeRetainedValue() as String? else { continue }
            for richtung in [true, false] {
                var s = Self.adresse(kAudioDevicePropertyStreams, richtung), z: UInt32 = 0
                guard AudioObjectGetPropertyDataSize(id, &s, 0, nil, &z) == noErr, z > 0 else { continue }
                let laut = Self.adresse(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, richtung)
                let stumm = Self.adresse(kAudioDevicePropertyMute, richtung)
                neu.append(Tongeraet(geraet: id, ausgabe: richtung, name: text,
                                     lautstaerke: Self.regelbar(id, laut) ? Self.lesen(id, laut, Float32(0)).map(Double.init) : nil,
                                     stumm: Self.regelbar(id, stumm) ? Self.lesen(id, stumm, UInt32(0)).map { $0 != 0 } : nil,
                                     standard: id == (richtung ? ausgabe : eingabe)))
            }
        }
        neu.sort { ($0.ausgabe ? 0 : 1, $0.name) < ($1.ausgabe ? 0 : 1, $1.name) }
        if neu != geraete { geraete = neu }
    }

    func lautstaerke(_ g: Tongeraet, _ wert: Double) {
        guard !Sperre.aktiv else { return }
        Self.schreiben(g.geraet, Self.adresse(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, g.ausgabe), Float32(min(max(wert, 0), 1)))
        auffrischen()
    }

    func stummschalten(_ g: Tongeraet) {
        guard !Sperre.aktiv else { return }
        guard let stumm = g.stumm else { return }
        Self.schreiben(g.geraet, Self.adresse(kAudioDevicePropertyMute, g.ausgabe), UInt32(stumm ? 0 : 1))
        auffrischen()
    }

    func alsStandard(_ g: Tongeraet) {
        guard !Sperre.aktiv else { return }
        let s = g.ausgabe ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
        Self.schreiben(AudioObjectID(kAudioObjectSystemObject), Self.adresse(s), g.geraet)
        auffrischen()
    }
}

/// Lautstärke aller Tongeräte; Antippen des Namens macht das Gerät zum Standard.
/// Mit `darstellung == "regelbar"` fehlen Geräte, deren Lautstärke macOS nicht regeln kann.
struct TonKachel: View {
    @Environment(\.u) private var u
    var kachel: Kachel
    @State private var ton = Ton()

    var body: some View {
        let geraete = ton.geraete.filter { kachel.darstellung != "regelbar" || $0.lautstaerke != nil }
        Glas(senkrecht: 1) {
            VStack(alignment: .leading, spacing: 0.3 * u) {
                Ueberschrift(text: kachel.titel ?? "Ton")
                ScrollView {
                    VStack(alignment: .leading, spacing: 0.2 * u) {
                        ForEach([true, false], id: \.self) { ausgabe in
                            let gruppe = geraete.filter { $0.ausgabe == ausgabe }
                            if !gruppe.isEmpty {
                                Text(ausgabe ? "Ausgabe" : "Mikrofon").schrift(u, 1.3, .bold).foregroundStyle(Theme.gedimmt)
                                ForEach(gruppe) { zeile($0) }
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .task {
            while !Task.isCancelled {
                ton.auffrischen()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Eine Zeile je Gerät: Name, Regler, Wert, Stumm.
    private func zeile(_ g: Tongeraet) -> some View {
        HStack(spacing: 0.8 * u) {
            wahl(g)
            if let wert = g.lautstaerke {
                Schieber(wert: wert, aktiv: g.stumm != true) { ton.lautstaerke(g, $0) }
                Text("\(Int((wert * 100).rounded()))").schrift(u, 1.5, .bold).frame(width: 3 * u, alignment: .trailing)
            } else {
                Text("nicht regelbar").schrift(u, 1.3).foregroundStyle(Theme.gedimmt).lineLimit(1)
            }
            // Der Platz bleibt auch ohne Stumm-Taste, damit die Regler untereinander stehen.
            Group {
                if let stumm = g.stumm {
                    Image(systemName: g.ausgabe ? (stumm ? "speaker.slash.fill" : "speaker.wave.2.fill") : (stumm ? "mic.slash.fill" : "mic.fill"))
                        .schrift(u, 1.8).foregroundStyle(stumm ? Theme.rot : Theme.text)
                        .frame(width: 3.6 * u, height: 3.2 * u).contentShape(Rectangle())
                        .onTapGesture { ton.stummschalten(g) }
                } else {
                    Color.clear
                }
            }
            .frame(width: 3.6 * u, height: 3.2 * u)
        }
        .frame(height: 3.2 * u)
    }

    /// Antippen macht das Gerät zum Standard.
    private func wahl(_ g: Tongeraet) -> some View {
        HStack(spacing: 0.6 * u) {
            Image(systemName: g.standard ? "largecircle.fill.circle" : "circle").schrift(u, 1.6)
                .foregroundStyle(g.standard ? Theme.cyan : Theme.gedimmt)
            Text(g.name).schrift(u, 1.5, g.standard ? .bold : .regular).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { ton.alsStandard(g) }
    }
}

/// Waagerechter Regler zum Ziehen.
private struct Schieber: View {
    @Environment(\.u) private var u
    var wert: Double
    var aktiv: Bool
    var setzen: (Double) -> Void

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12)).frame(height: 1.2 * u)
                Capsule().fill(aktiv ? Theme.cyan : Theme.gedimmt).frame(width: g.size.width * wert, height: 1.2 * u)
                Circle().fill(.white).frame(width: 2.6 * u, height: 2.6 * u)
                    .offset(x: (g.size.width - 2.6 * u) * wert)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { setzen(Double($0.location.x / max(g.size.width, 1))) })
        }
        .frame(minWidth: 6 * u, maxWidth: 14 * u)
    }
}
