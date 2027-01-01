import SwiftUI

/// Ob das Deck gerade den ganzen Bildschirm füllt, und was die Knöpfe auslösen, die dann die Titelleiste ersetzen.
@MainActor @Observable
final class Vollbild {
    var aktiv = false
    @ObservationIgnored var bearbeiten: () -> Void = {}
    @ObservationIgnored var beendenZeigen: () -> Void = {}
    @ObservationIgnored var menueZeigen: () -> Void = {}
}

/// Drei kleine Zeichen oben rechts, in einer eigenen schmalen Zeile, damit sie keine Kachel verdecken.
struct VollbildLeiste: View {
    @Environment(\.u) private var u
    var vollbild: Vollbild

    var body: some View {
        HStack(spacing: 0.8 * u) {
            Spacer(minLength: 0)
            knopf("Bearbeiten", "pencil", vollbild.bearbeiten)
            knopf("Vollbild beenden", "arrow.down.right.and.arrow.up.left", vollbild.beendenZeigen)
            knopf("Menü", "gearshape", vollbild.menueZeigen)
        }
        .padding(.horizontal, 1.2 * u)
        .padding(.top, 0.4 * u)
    }

    private func knopf(_ titel: String, _ zeichen: String, _ tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: zeichen)
                .schrift(u, 1.7, .semibold)
                .frame(width: 4.4 * u, height: 3.2 * u)
                .background(Capsule().fill(.white.opacity(0.08)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(0.75)
        .help(titel)
    }
}
