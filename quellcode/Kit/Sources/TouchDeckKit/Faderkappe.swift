import SwiftUI

/// Faderkappe mit Griffrillen und farbiger Mittellinie.
public struct Faderkappe: View {
    @Environment(\.u) private var u
    var farbe: Color

    public init(farbe: Color) { self.farbe = farbe }

    public var body: some View {
        ZStack {
            Erhaben(radius: 0.8, farbe: Color(hex: 0x5B6272), hoehe: 1)
            VStack(spacing: 0.55 * u) {
                rille; rille
                Rectangle().fill(farbe).frame(height: 0.55 * u).shadow(color: farbe, radius: 0.5 * u)
                rille; rille
            }
            .padding(.horizontal, 0.5 * u)
        }
    }

    private var rille: some View {
        VStack(spacing: 0) {
            Color.black.opacity(0.55).frame(height: 1)
            Color.white.opacity(0.28).frame(height: 1)
        }
    }
}
