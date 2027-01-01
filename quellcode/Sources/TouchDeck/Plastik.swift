import SwiftUI

/// Plastische Oberflächen: Das Licht kommt von oben. Erhabenes ist oben hell und wirft unten Schatten,
/// Vertieftes liegt dunkel darunter und hat unten eine Lichtkante.
struct Erhaben: View {
    @Environment(\.u) private var u
    var radius: CGFloat = 1.4
    var farbe = Color(hex: 0x2B2F3B)
    var hoehe: CGFloat = 0.7

    var body: some View {
        let form = RoundedRectangle(cornerRadius: radius * u)
        form.fill(farbe)
            .overlay(form.fill(LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.28)],
                                              startPoint: .top, endPoint: .bottom)))
            .overlay(form.strokeBorder(LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.05), .black.opacity(0.6)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.65), radius: hoehe * u, y: hoehe * 0.8 * u)
    }
}

struct Vertieft: View {
    @Environment(\.u) private var u
    var radius: CGFloat = 0.8
    var farbe = Color(hex: 0x06070B)

    var body: some View {
        let form = RoundedRectangle(cornerRadius: radius * u)
        form.fill(farbe.shadow(.inner(color: .black.opacity(0.9), radius: 0.6 * u, y: 0.4 * u)))
            .overlay(form.strokeBorder(LinearGradient(colors: [.black.opacity(0.8), .white.opacity(0.16)],
                                                      startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

/// Glasreflex über einer Anzeige.
struct Glanz: View {
    @Environment(\.u) private var u
    var radius: CGFloat = 0.8

    var body: some View {
        RoundedRectangle(cornerRadius: radius * u)
            .fill(LinearGradient(colors: [.white.opacity(0.13), .white.opacity(0.03), .clear],
                                 startPoint: .top, endPoint: .center))
            .allowsHitTesting(false)
    }
}
