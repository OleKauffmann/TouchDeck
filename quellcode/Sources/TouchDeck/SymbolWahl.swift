import SwiftUI

/// Auswahlfenster: Suche, Quelle und Gliederung über alle Zeichen, dazu die Farbe.
struct SymbolWahl: View {
    var vorher: Tastenzeichen
    /// Zeichen aus Home Assistant, falls dort eines hinterlegt ist.
    var vorschlag: String?
    var fertig: (Tastenzeichen?) -> Void

    @State private var wahl: Tastenzeichen
    @State private var suche = ""
    @State private var quelle = Symbole.Quelle.alle
    @State private var gruppe: String
    private static let zuletztSchluessel = "symbolZuletzt"
    static let farben: [Int] = [0xFFFFFF, 0xFF5A66, 0xFF9F43, 0xFFC857, 0x3DDC97, 0x35D0E8, 0x4C8DFF, 0xA779FF, 0xFF6FB5]

    init(vorher: Tastenzeichen, vorschlag: String? = nil, fertig: @escaping (Tastenzeichen?) -> Void) {
        self.vorher = vorher
        self.vorschlag = vorschlag
        self.fertig = fertig
        _wahl = State(initialValue: vorher)
        _gruppe = State(initialValue: UserDefaults.standard.stringArray(forKey: Self.zuletztSchluessel)?.isEmpty == false ? "zuletzt" : Symbole.Gruppe.smartHome.rawValue)
    }

    private var treffer: [Symbole.Eintrag] {
        var liste = Symbole.katalog
        // Eine Suche gilt immer für alles, nicht nur für die gewählte Gruppe.
        if suche.isEmpty {
            if gruppe == "zuletzt" {
                let ids = UserDefaults.standard.stringArray(forKey: Self.zuletztSchluessel) ?? []
                let je = Dictionary(liste.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                liste = ids.compactMap { je[$0] }
            } else if let g = Symbole.Gruppe(rawValue: gruppe) {
                liste = liste.filter { $0.gruppen.contains(g) }
            }
        }
        return Symbole.filtern(liste.filter { quelle.passt($0.id) }, suche)
    }

    var body: some View {
        let liste = treffer
        VStack(spacing: 10) {
            HStack {
                TextField("Suchen (deutsch oder englisch)", text: $suche).textFieldStyle(.roundedBorder).frame(maxWidth: 320)
                Picker("Quelle", selection: $quelle) {
                    ForEach(Symbole.Quelle.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Text("\(liste.count) Zeichen").foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 10) {
                ScrollView {
                    VStack(spacing: 2) {
                        eintrag("Zuletzt benutzt", "zuletzt")
                        ForEach(Symbole.Gruppe.allCases) { eintrag($0.rawValue, $0.rawValue) }
                        eintrag("Alle", "alle")
                    }
                }
                .frame(width: 160)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 6)], spacing: 6) {
                        ForEach(liste) { kachel($0) }
                    }
                }
                // Neue Auswahl beginnt wieder oben.
                .id("\(gruppe)|\(quelle.rawValue)|\(suche)")
            }
            HStack {
                Text("Farbe")
                Button("wie üblich") { wahl.farbe = nil }.fontWeight(wahl.farbe == nil ? .bold : .regular)
                ForEach(Self.farben, id: \.self) { f in
                    Button { wahl.farbe = f } label: {
                        Circle().fill(Color(hex: UInt32(f))).frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(.primary, lineWidth: wahl.farbe == f ? 3 : 0))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if let z = wahl.zeichen, let bild = Symbole.bild(z) {
                    Image(nsImage: bild).renderingMode(.template).resizable().scaledToFit().frame(width: 30, height: 30)
                        .foregroundStyle(wahl.farbe.map { Color(hex: UInt32($0)) } ?? .primary)
                    Text(z).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 220, alignment: .leading)
                }
            }
            HStack {
                Button("Übliches Zeichen") { fertig(Tastenzeichen()) }
                if let vorschlag, Symbole.bild(vorschlag) != nil {
                    Button("Aus Home Assistant übernehmen") { wahl.zeichen = vorschlag }
                }
                Spacer()
                Button("Abbrechen") { fertig(nil) }.keyboardShortcut(.cancelAction)
                Button("Übernehmen") {
                    merken(wahl.zeichen)
                    fertig(wahl)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
    }

    private func eintrag(_ titel: String, _ kennung: String) -> some View {
        Button { gruppe = kennung; suche = "" } label: {
            Text(titel).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(suche.isEmpty && gruppe == kennung ? Color.accentColor : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func kachel(_ e: Symbole.Eintrag) -> some View {
        Button { wahl.zeichen = e.id } label: {
            Group {
                if let bild = Symbole.bild(e.id) {
                    Image(nsImage: bild).renderingMode(.template).resizable().scaledToFit().padding(12)
                } else {
                    Color.clear
                }
            }
            .frame(height: 54).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(wahl.zeichen == e.id ? Color.accentColor : .gray.opacity(0.18)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(e.id)
    }

    private func merken(_ zeichen: String?) {
        guard let zeichen else { return }
        let alt = UserDefaults.standard.stringArray(forKey: Self.zuletztSchluessel) ?? []
        UserDefaults.standard.set(Array(([zeichen] + alt.filter { $0 != zeichen }).prefix(48)), forKey: Self.zuletztSchluessel)
    }

    /// Öffnet das Fenster; `nil` bei Abbruch.
    @MainActor static func zeigen(_ vorher: Tastenzeichen, vorschlag: String?) -> Tastenzeichen? {
        var ergebnis: Tastenzeichen?
        Vollfenster.zeigen("Symbol wählen") { schliessen in
            SymbolWahl(vorher: vorher, vorschlag: vorschlag) {
                ergebnis = $0
                schliessen()
            }
        }
        return ergebnis
    }
}
