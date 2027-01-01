import AppKit
import SwiftUI

/// Eine Zeile, die das gewählte Ziel zeigt und beim Antippen die Auswahl öffnet.
public struct ZielZeile: View {
    public var titel: String
    public var wert: String
    public var waehlen: @MainActor () -> Void

    public init(titel: String, wert: String, waehlen: @escaping @MainActor () -> Void) {
        (self.titel, self.wert, self.waehlen) = (titel, wert, waehlen)
    }

    public var body: some View {
        LabeledContent(titel) {
            Button { Dialog.nachher(waehlen) } label: {
                HStack(spacing: 4) {
                    Text(wert).lineLimit(1)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
            }
        }
    }
}


/// Verweis auf ein Ziel, für Favoriten und „Zuletzt“.
public struct Zielverweis: Codable, Hashable, Sendable {
    public var art: String
    public var id: String

    public init(art: String, id: String) { (self.art, self.id) = (art, id) }
}

/// Ein wählbarer Eintrag: Gerät, Kanal, Programm, Messwert …
public struct Ziel: Identifiable, Equatable {
    public var id: String
    public var name: String
    /// Zweite Zeile, etwa der Raum.
    public var unter: String
    /// Überschrift in der Mitte.
    public var gruppe: String
    /// Zugehöriger Eintrag der linken Spalte.
    public var ort: String
    public var symbol: String
    /// Zustand oder Wert.
    public var stand: String
    /// Zusätzlicher Text, der bei der Suche zählt.
    public var suchtext: String
    public var hinweis: String?
    /// Zunächst ausgeblendet (versteckt, Diagnose).
    public var verborgen: Bool
    public var farbe: UInt32?
    /// Pfad, dessen Finder-Symbol gezeigt wird.
    public var datei: String?

    public init(id: String, name: String, unter: String = "", gruppe: String = "", ort: String = "", symbol: String = "circle",
                stand: String = "", suchtext: String = "", hinweis: String? = nil, verborgen: Bool = false, farbe: UInt32? = nil,
                datei: String? = nil) {
        (self.id, self.name, self.unter, self.gruppe, self.ort, self.symbol) = (id, name, unter, gruppe, ort, symbol)
        (self.stand, self.suchtext, self.hinweis, self.verborgen, self.farbe, self.datei) = (stand, suchtext, hinweis, verborgen, farbe, datei)
    }
}

public struct Zielort: Identifiable, Equatable {
    public var id: String
    public var name: String
    public var abschnitt: String

    public init(id: String, name: String, abschnitt: String = "") { (self.id, self.name, self.abschnitt) = (id, name, abschnitt) }
}

/// Alles, was eine Auswahl zeigt.
public struct Zielliste {
    /// Namensraum für Favoriten und „Zuletzt“.
    public var art: String
    public var titel: String
    public var ziele: [Ziel]
    public var orte: [Zielort]
    /// Reihenfolge der Überschriften.
    public var gruppen: [String]
    public var imLayout: Set<String>
    /// Grund, warum nichts da ist, und wie man das ändert.
    public var leer: String?
    public var verbinden: (() -> Void)?
    /// Etwas wählen, das nicht in der Liste steht (Datei im Finder).
    public var andere: (() -> String?)?

    public init(art: String, titel: String, ziele: [Ziel], orte: [Zielort] = [], gruppen: [String] = [], imLayout: Set<String> = []) {
        (self.art, self.titel, self.ziele, self.orte, self.gruppen, self.imLayout) = (art, titel, ziele, orte, gruppen, imLayout)
    }

    public static let favoriten = "*favoriten", zuletzt = "*zuletzt", layout = "*layout", alle = "*alle"

    /// Was bei Suche und gewählter Spalte zu sehen ist, und wie viele Verborgene fehlen.
    public func gefiltert(_ suche: String, ort: String, favoriten: [String], zuletzt: [String], verborgene: Bool) -> (ziele: [Ziel], fehlen: Int) {
        let woerter = suche.lowercased().split(separator: " ")
        var treffer = ziele.filter { z in
            let text = "\(z.name) \(z.unter) \(z.gruppe) \(z.suchtext) \(z.id)".lowercased()
            return woerter.allSatisfy { text.contains($0) }
        }
        // Gesucht wird immer überall.
        if woerter.isEmpty {
            switch ort {
            case Self.favoriten: treffer = treffer.filter { favoriten.contains($0.id) }
            case Self.zuletzt: treffer = zuletzt.compactMap { id in treffer.first { $0.id == id } }
            case Self.layout: treffer = treffer.filter { imLayout.contains($0.id) }
            case Self.alle: break
            default: treffer = treffer.filter { $0.ort == ort }
            }
        }
        let zeigen = verborgene || ort == Self.favoriten || ort == Self.zuletzt || ort == Self.layout
        let fehlen = zeigen ? 0 : treffer.filter(\.verborgen).count
        return (zeigen ? treffer : treffer.filter { !$0.verborgen }, fehlen)
    }
}

/// Eigenes Fenster über der ganzen Fläche; kehrt erst nach der Wahl zurück.
@MainActor
public enum Vollfenster {
    public static func zeigen(_ titel: String, _ inhalt: (_ schliessen: @escaping () -> Void) -> some View) {
        let haupt = NSApp.windows.first { $0.identifier?.rawValue == "deck" }
        let groesse = haupt?.contentLayoutRect.size ?? NSSize(width: 1200, height: 520)
        let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: max(groesse.width, 900), height: max(groesse.height, 460)),
                               styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        fenster.title = titel
        fenster.isReleasedWhenClosed = false
        fenster.appearance = NSAppearance(named: .darkAqua)
        let waechter = Schliesswaechter()
        fenster.delegate = waechter
        let ansicht = NSHostingView(rootView: inhalt { fenster.close() })
        ansicht.sizingOptions = []
        fenster.contentView = ansicht
        if let haupt { fenster.setFrameOrigin(haupt.frame.origin) } else { fenster.center() }
        Dialog.vorn(fenster)
        NSApp.runModal(for: fenster)
        fenster.delegate = nil
        fenster.orderOut(nil)
    }

    private final class Schliesswaechter: NSObject, NSWindowDelegate {
        func windowWillClose(_ notification: Notification) { NSApp.stopModal() }
    }
}

@MainActor
public enum ZielWahl {
    /// `nil`: abgebrochen. `mehrere`: Liste, die bei „Mehrere wählen“ gilt.
    public static func waehlen(vorher: [String] = [], mehrfach: Bool = false,
                        mehrere: (() -> Zielliste)? = nil, _ liste: @escaping () -> Zielliste) -> [String]? {
        var ergebnis: [String]?
        Vollfenster.zeigen(liste().titel) { schliessen in
            Zielauswahl(liste: liste, mehrere: mehrere, mehrfach: mehrfach, gewaehlt: vorher) { wahl in
                ergebnis = wahl
                schliessen()
            }
        }
        if let ergebnis {
            let art = liste().art
            Wirt.zuletztMerken(ergebnis.map { Zielverweis(art: art, id: $0) })
        }
        return ergebnis
    }
}

/// Links die Orte, in der Mitte große Kacheln, rechts die Einzelheiten.
struct Zielauswahl: View {
    var liste: () -> Zielliste
    var mehrere: (() -> Zielliste)?
    @State var mehrfach: Bool
    @State var gewaehlt: [String]
    var fertig: ([String]?) -> Void
    @State private var suche = ""
    @State private var ort = Zielliste.alle
    @State private var verborgene = false

    var body: some View {
        let l = mehrfach ? (mehrere ?? liste)() : liste()
        let favoriten = Wirt.favoriten().filter { $0.art == l.art }.map(\.id)
        let zuletzt = Wirt.zuletzt().filter { $0.art == l.art }.map(\.id)
        let treffer = l.gefiltert(suche, ort: ort, favoriten: favoriten, zuletzt: zuletzt, verborgene: verborgene)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button("Abbrechen", systemImage: "chevron.left") { fertig(nil) }.keyboardShortcut(.cancelAction)
                Text(l.titel).font(.headline)
                TextField("Suchen, z. B. küche licht", text: $suche).textFieldStyle(.roundedBorder).frame(maxWidth: 360)
                Spacer()
                if mehrere != nil { Toggle("Mehrere wählen", isOn: $mehrfach).toggleStyle(.button) }
                if let andere = l.andere { Button("Datei wählen …") { if let id = andere() { fertig([id]) } } }
                Button("Übernehmen") { fertig(gewaehlt) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(gewaehlt.isEmpty)
            }
            .controlSize(.large)
            .padding(12)
            Divider()
            if let grund = l.leer {
                VStack(spacing: 12) {
                    Text(grund).font(.title3)
                    if let v = l.verbinden { Button("Verbinden", action: v).controlSize(.large) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    spalte(l, favoriten, zuletzt).frame(width: 210)
                    Divider()
                    mitte(l, treffer, favoriten, zuletzt)
                    Divider()
                    rechts(l, favoriten).frame(width: 230)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x1C202B))
        .environment(\.colorScheme, .dark)
    }

    private func spalte(_ l: Zielliste, _ favoriten: [String], _ zuletzt: [String]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                if !favoriten.isEmpty { zeile(Zielliste.favoriten, "★ Favoriten") }
                if !zuletzt.isEmpty { zeile(Zielliste.zuletzt, "◷ Zuletzt") }
                if !l.imLayout.isEmpty { zeile(Zielliste.layout, "▣ Im Layout") }
                zeile(Zielliste.alle, "Alle")
                ForEach(Array(l.orte.enumerated()), id: \.element.id) { i, o in
                    if !o.abschnitt.isEmpty && (i == 0 || l.orte[i - 1].abschnitt != o.abschnitt) {
                        Text(o.abschnitt).font(.caption).foregroundStyle(.secondary).padding(.top, 10).padding(.leading, 10)
                    }
                    zeile(o.id, o.name, l.ziele.filter { $0.ort == o.id && !$0.verborgen }.count)
                }
            }
            .padding(6)
        }
    }

    private func zeile(_ id: String, _ name: String, _ anzahl: Int? = nil) -> some View {
        Button { ort = id; suche = "" } label: {
            HStack {
                Text(name).lineLimit(1)
                Spacer()
                if let anzahl { Text("\(anzahl)").foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 7).fill(ort == id && suche.isEmpty ? Color.accentColor.opacity(0.35) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func mitte(_ l: Zielliste, _ treffer: (ziele: [Ziel], fehlen: Int), _ favoriten: [String], _ zuletzt: [String]) -> some View {
        // Unter „Alle“ stehen Favoriten und zuletzt Benutztes vorn.
        var abschnitte: [(String, [Ziel])] = []
        if ort == Zielliste.alle && suche.isEmpty {
            let f = treffer.ziele.filter { favoriten.contains($0.id) }
            let z = zuletzt.filter { !favoriten.contains($0) }.prefix(6).compactMap { id in treffer.ziele.first { $0.id == id } }
            if !f.isEmpty { abschnitte.append(("Favoriten", f)) }
            if !z.isEmpty { abschnitte.append(("Zuletzt", Array(z))) }
        }
        let namen = l.gruppen + Set(treffer.ziele.map(\.gruppe)).subtracting(l.gruppen).sorted()
        for g in namen {
            let darin = treffer.ziele.filter { $0.gruppe == g }
            if !darin.isEmpty { abschnitte.append((g, darin)) }
        }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(abschnitte, id: \.0) { titel, ziele in
                    if !titel.isEmpty { Text(titel.uppercased()).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 6) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                        ForEach(ziele) { kachel($0, favoriten) }
                    }
                }
                if treffer.ziele.isEmpty { Text("Nichts gefunden.").foregroundStyle(.secondary) }
                if treffer.fehlen > 0 {
                    Button("\(treffer.fehlen) weitere ausgeblendet · anzeigen") { verborgene = true }.buttonStyle(.link)
                }
            }
            .padding(12)
        }
    }

    private func kachel(_ z: Ziel, _ favoriten: [String]) -> some View {
        let stelle = gewaehlt.firstIndex(of: z.id)
        return Button {
            if mehrfach {
                if let stelle { gewaehlt.remove(at: stelle) } else { gewaehlt.append(z.id) }
            } else if gewaehlt == [z.id] {
                fertig(gewaehlt)
            } else {
                gewaehlt = [z.id]
            }
        } label: {
            HStack(spacing: 10) {
                if let datei = z.datei {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: datei)).resizable().frame(width: 32, height: 32)
                } else {
                    Image(systemName: z.symbol).font(.title2).frame(width: 32)
                        .foregroundStyle(z.farbe.map { $0 == 0 ? Theme.cyan : Color(hex: $0) } ?? Theme.cyan)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(z.name).lineLimit(1)
                    let unten = [z.unter, z.stand].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !unten.isEmpty { Text(unten).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                if mehrfach, let stelle { Text("\(stelle + 1)").font(.caption.bold()) }
                if favoriten.contains(z.id) { Text("★").foregroundStyle(Theme.gold) }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 10).fill(stelle != nil ? Color.accentColor.opacity(0.4) : .white.opacity(0.07)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func rechts(_ l: Zielliste, _ favoriten: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let id = gewaehlt.last, let z = l.ziele.first(where: { $0.id == id }) {
                Text(z.name).font(.title3.bold())
                ForEach([z.unter, z.gruppe, z.stand, z.hinweis ?? ""].filter { !$0.isEmpty }, id: \.self) {
                    Text($0).foregroundStyle(.secondary)
                }
                Button(favoriten.contains(id) ? "★ Favorit entfernen" : "☆ Als Favorit") {
                    Wirt.favoritWechseln(Zielverweis(art: l.art, id: id))
                }
                .controlSize(.large)
                Text(id).font(.caption).foregroundStyle(.tertiary).textSelection(.enabled)
                if mehrfach { Text("\(gewaehlt.count) gewählt").font(.headline) }
            } else {
                Text(mehrfach ? "Antippen wählt aus." : "Antippen wählt aus, ein zweiter Tipp übernimmt.").foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
}
