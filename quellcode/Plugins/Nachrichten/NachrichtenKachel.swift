import SwiftUI
import TouchDeckKit

struct NachrichtenKachel: View {
    @Environment(\.u) private var u
    var daten: KachelDaten
    let kanal: Kanal
    @State private var offen: String?

    private var immerText: Bool { daten.darstellung == "text" }

    var body: some View {
        let z = kanal.lesen(NachrichtenZustand.self) ?? NachrichtenZustand()
        let (chats, hinweis, gesperrt, geladen) = (z.chats, z.hinweis, z.gesperrt, z.geladen)
        return Glas {
            VStack(spacing: 0.7 * u) {
                let neu = chats.reduce(0) { $0 + $1.ungelesen }
                Ueberschrift(text: (daten.titel ?? "Nachrichten") + (neu > 0 ? " · \(neu) neu" : ""))
                if gesperrt {
                    Text("Festplattenvollzugriff fehlt. Berechtigungen öffnen ›").schrift(u, 1.7, .bold).foregroundStyle(Theme.orange)
                        .multilineTextAlignment(.center).contentShape(Rectangle())
                        .onTapGesture { if !Sperre.aktiv { Wirt.freigabenZeigen() } }
                }
                if !hinweis.isEmpty { Text(hinweis).schrift(u, 1.4).foregroundStyle(Theme.orange) }
                if chats.isEmpty {
                    Text(geladen ? "keine Chats" : "lädt …").schrift(u, 1.6).foregroundStyle(Theme.gedimmt)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Schiebeliste(elemente: chats, abstand: 0.4 * u) { c in
                        immerText || offen == c.id ? 7.4 * u : 4.6 * u
                    } zeile: { c in
                        zeile(c).padding(.trailing, u)
                    }
                }
            }
        }
        .task { await kanal.zuschauen() }
        // Aufgedeckter Text verschwindet wieder, weil das Display offen daliegt.
        .task(id: offen) {
            guard offen != nil else { return }
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled { offen = nil }
        }
    }

    private func zeile(_ c: Chat) -> some View {
        let farbe = c.quelle == .whatsapp ? Color(hex: 0x25D366) : Color(hex: 0x3B9BFF)
        let mitText = immerText || offen == c.id
        return HStack(spacing: u) {
            Image(systemName: c.quelle == .whatsapp ? "phone.bubble.fill" : "message.fill").schrift(u, 2).foregroundStyle(farbe)
                .frame(width: 3 * u)
            VStack(alignment: .leading, spacing: 0.2 * u) {
                HStack(spacing: 0.6 * u) {
                    Text(c.name).schrift(u, 1.7, c.ungelesen > 0 ? .heavy : .bold).lineLimit(1)
                    Spacer(minLength: 0.4 * u)
                    if c.ungelesen > 0 {
                        Text("\(c.ungelesen)").schrift(u, 1.4, .heavy).foregroundStyle(.black)
                            .padding(.horizontal, 0.8 * u).background(Capsule().fill(farbe))
                    }
                    Text(Calendar.current.isDateInToday(c.zeit) ? c.zeit.formatted(.dateTime.hour().minute())
                         : c.zeit.formatted(.dateTime.day().month(.twoDigits)))
                        .schrift(u, 1.4).monospacedDigit().foregroundStyle(Theme.gedimmt).fixedSize()
                }
                if mitText {
                    Text((c.vonMir ? "Du: " : "") + c.text).schrift(u, 1.5).foregroundStyle(Theme.gedimmt)
                        .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 0.8 * u).frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: u).fill(.white.opacity(c.ungelesen > 0 ? 0.12 : 0.05)))
        .contentShape(Rectangle())
        // Erst Antippen zeigt den Text, nochmal öffnet den Chat.
        .onTapGesture {
            guard !Sperre.aktiv else { return }
            if mitText { kanal.senden("oeffnen", ["chat": c.id]) } else { offen = c.id }
        }
    }
}

struct NachrichtenEinstellungen: View {
    @Binding var daten: KachelDaten

    var body: some View {
        Section("Inhalt") {
            Toggle("Text immer zeigen", isOn: Binding { daten.darstellung == "text" } set: { daten.darstellung = $0 ? "text" : nil })
            Text("Sonst zeigt erst ein Antippen den Text, ein zweites öffnet den Chat.").foregroundStyle(.secondary)
        }
    }
}
