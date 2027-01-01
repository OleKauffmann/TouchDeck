import Foundation

/// Jede Änderung eines Werts lässt das ganze Fenster neu anordnen. Deshalb melden sich alle, die regelmäßig
/// nachsehen, zur selben Zeit: zur vollen Sekunde. Dann kostet es nur einen Durchgang statt einen je Quelle.
@MainActor
public enum Gleichtakt {
    public static func sekunde(_ tun: @escaping @MainActor () -> Void) -> Timer {
        let voll = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.up))
        let uhr = Timer(fire: voll, interval: 1, repeats: true) { _ in MainActor.assumeIsolated { tun() } }
        // Auch bei offenem Menü, Dialog oder während des Ziehens.
        RunLoop.main.add(uhr, forMode: .common)
        return uhr
    }
}
