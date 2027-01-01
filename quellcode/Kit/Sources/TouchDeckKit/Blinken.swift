import SwiftUI

/// Rot, das im Sekundentakt an- und ausgeht.
public struct Blinken: View {
    @Environment(\.u) private var u

    public init() {}

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.8)) { t in
            let an = Int(t.date.timeIntervalSinceReferenceDate / 0.8) % 2 == 0
            RoundedRectangle(cornerRadius: 2.4 * u)
                .fill(Theme.rot.opacity(an ? 0.35 : 0))
                .strokeBorder(Theme.rot.opacity(an ? 1 : 0.25), lineWidth: 0.6 * u)
        }
        .allowsHitTesting(false)
    }
}
