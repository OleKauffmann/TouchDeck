import SwiftUI

/// Bibliothek, Suche und Warteschlange. Antippen öffnet bzw. spielt; gedrückt halten spielt eine Liste sofort
/// oder reiht einen Titel ein.
struct SpotifyKachel: View {
    @Environment(\.u) private var u
    @Environment(ConfigStore.self) private var store
    @Environment(Tastatur.self) private var tastatur
    var kachel: Kachel

    private enum Reiter: String, CaseIterable {
        case playlists = "Playlists", alben = "Alben", kuenstler = "Künstler", schlange = "Als Nächstes", suche = "Suche"
    }

    @State private var reiter = Reiter.playlists
    /// Geöffnete Listen, die letzte wird gezeigt.
    @State private var weg: [SpotifyWeb.Eintrag] = []
    @State private var liste: [SpotifyWeb.Eintrag] = []
    @State private var suchwort = ""
    @State private var laedt = false

    private var web: SpotifyWeb { SpotifyWeb.aktuell }
    private var id: String { store.config.spotifyClientID }

    private struct Stand: Equatable {
        var reiter: Reiter
        var weg: [SpotifyWeb.Eintrag]
        var suchwort: String
        var angemeldet: Bool
    }

    var body: some View {
        Glas {
            VStack(alignment: .leading, spacing: 0.6 * u) {
                if !web.angemeldet {
                    Ueberschrift(text: kachel.titel ?? "Spotify")
                    Text(web.meldung.isEmpty ? "Anmelden unter „App → Module → Spotify“" : web.meldung)
                        .schrift(u, 1.8).foregroundStyle(Theme.gedimmt)
                    Spacer(minLength: 0)
                } else {
                    kopf
                    if !web.meldung.isEmpty { Text(web.meldung).schrift(u, 1.4).foregroundStyle(Theme.orange).lineLimit(1) }
                    ScrollView {
                        LazyVStack(spacing: 0.4 * u) {
                            ForEach(Array(liste.enumerated()), id: \.offset) { _, e in zeile(e) }
                            if liste.isEmpty {
                                Text(laedt ? "lädt …" : reiter == .suche && suchwort.isEmpty ? "Oben auf die Lupe tippen" : "nichts gefunden")
                                    .schrift(u, 1.7).foregroundStyle(Theme.gedimmt)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
        .task(id: Stand(reiter: reiter, weg: weg, suchwort: suchwort, angemeldet: web.angemeldet)) { await laden() }
    }

    private var kopf: some View {
        HStack(spacing: 0.6 * u) {
            if let offen = weg.last {
                knopf("chevron.left") { weg.removeLast() }
                Text(offen.name).schrift(u, 1.8, .bold).lineLimit(1)
                Spacer(minLength: 0)
                if offen.art != "artist" { knopf("play.fill") { spielen(offen) } }
            } else {
                ForEach(Reiter.allCases, id: \.self) { r in
                    Text(r.rawValue).schrift(u, 1.5, .bold).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(reiter == r ? Theme.cyan : Theme.gedimmt)
                        .frame(maxWidth: .infinity).frame(height: 3.4 * u).contentShape(Rectangle())
                        .onTapGesture {
                            if r == .suche { Dialog.nachher { sucheFragen() } }
                            reiter = r
                        }
                }
                knopf(reiter == .suche ? "magnifyingglass" : "arrow.clockwise") {
                    if reiter == .suche { Dialog.nachher { sucheFragen() } } else { Task { await laden() } }
                }
            }
        }
    }

    private func knopf(_ zeichen: String, _ aktion: @escaping () -> Void) -> some View {
        Image(systemName: zeichen).schrift(u, 1.8, .bold).frame(width: 4.4 * u, height: 3.4 * u)
            .background(Capsule().fill(.white.opacity(0.1))).contentShape(Capsule())
            .onTapGesture(perform: aktion)
    }

    private func zeile(_ e: SpotifyWeb.Eintrag) -> some View {
        HStack(spacing: u) {
            Image(systemName: e.art == "artist" ? "person.fill" : e.art == "album" ? "square.stack" : e.art == "playlist" ? "music.note.list" : "music.note")
                .schrift(u, 1.6).foregroundStyle(Theme.gedimmt).frame(width: 2.4 * u)
            VStack(alignment: .leading, spacing: 0) {
                Text(e.name).schrift(u, 1.6, .bold)
                if !e.unter.isEmpty { Text(e.unter).schrift(u, 1.3).foregroundStyle(Theme.gedimmt) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 0.8 * u).frame(height: 4.4 * u)
        .background(RoundedRectangle(cornerRadius: u).fill(.white.opacity(0.06)))
        .contentShape(Rectangle())
        .onTapGesture { e.art == "track" || e.art == "episode" ? spielen(e) : weg.append(e) }
        .onLongPressGesture {
            if e.art == "track" || e.art == "episode" { Task { await web.einreihen(e, id) } } else { spielen(e) }
        }
    }

    /// Titel aus einer geöffneten Playlist oder einem Album laufen dort weiter.
    private func spielen(_ e: SpotifyWeb.Eintrag) {
        let kontext = weg.last.flatMap { $0.art != "artist" && e.art == "track" ? $0.uri : nil }
        tastatur.spotify.abspielen(e.uri, in: kontext)
    }

    private func sucheFragen() {
        guard !Sperre.aktiv, let text = Dialog.text("Bei Spotify suchen", "Titel, Künstler, Album oder Playlist", suchwort) else { return }
        weg = []
        suchwort = text
    }

    private func laden() async {
        guard web.angemeldet else { return }
        laedt = true
        defer { laedt = false }
        liste = []
        let neu: [SpotifyWeb.Eintrag]? = if let offen = weg.last {
            await web.inhalt(offen, id)
        } else {
            switch reiter {
            case .playlists: await web.playlists(id)
            case .alben: await web.alben(id)
            case .kuenstler: await web.kuenstler(id)
            case .schlange: await web.warteschlange(id)
            case .suche: suchwort.isEmpty ? [] : await web.suchen(suchwort, id)
            }
        }
        if !Task.isCancelled { liste = neu ?? [] }
    }
}
