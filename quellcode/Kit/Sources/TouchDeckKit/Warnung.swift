import SwiftUI

/// „Rot blinken nach … Tagen“, wie in den übrigen Backup-Kacheln.
public struct WarnungAbschnitt: View {
    @Binding public var warnTage: Int?
    public var hinweis: String

    public init(warnTage: Binding<Int?>, hinweis: String) {
        (_warnTage, self.hinweis) = (warnTage, hinweis)
    }

    public var body: some View {
        Section("Warnung") {
            let tage = Binding { warnTage ?? KachelDaten.warnTageVorgabe } set: { warnTage = $0 }
            Stepper(tage.wrappedValue == 0 ? "Nicht blinken" : "Rot blinken nach \(tage.wrappedValue) Tagen",
                    value: tage, in: 0...90)
            Text(hinweis).font(.caption).foregroundStyle(.secondary)
        }
    }
}
