import AppKit
import SwiftUI

/// Abfahrten einer Haltestelle von Transitous (https://transitous.org), einem Dienst von Freiwilligen
/// für quelloffene, nicht kommerzielle Programme.
struct Abfahrt: Identifiable, Equatable, Sendable {
    var id: String
    var linie: String
    /// Linienfarbe als RRGGBB.
    var farbe: String?
    var ziel: String
    var zeit: Date
    var plan: Date
    var faelltAus: Bool

    struct Halt: Identifiable, Equatable, Sendable {
        var id: String
        var name: String
        var gebiet: String
    }

    static let quellen = URL(string: "https://transitous.org/sources/")!

    static func lesen(_ antwort: Any?) -> [Abfahrt]? {
        guard let liste = (antwort as? [String: Any])?["stopTimes"] as? [[String: Any]] else { return nil }
        let format = ISO8601DateFormatter()
        return liste.enumerated().compactMap { n, e in
            guard let ort = e["place"] as? [String: Any], let text = ort["departure"] as? String,
                  let zeit = format.date(from: text) else { return nil }
            return Abfahrt(id: "\(n)-\(e["tripId"] as? String ?? "")", linie: e["displayName"] as? String ?? e["routeShortName"] as? String ?? "",
                           farbe: e["routeColor"] as? String, ziel: e["headsign"] as? String ?? "", zeit: zeit,
                           plan: (ort["scheduledDeparture"] as? String).flatMap(format.date) ?? zeit,
                           faelltAus: e["cancelled"] as? Bool == true || e["tripCancelled"] as? Bool == true)
        }
    }

    static func haltestellen(_ antwort: Any?) -> [Halt] {
        (antwort as? [[String: Any]] ?? []).compactMap { e in
            guard e["type"] as? String == "STOP", let id = e["id"] as? String, let name = e["name"] as? String else { return nil }
            let gebiete = e["areas"] as? [[String: Any]] ?? []
            let gebiet = gebiete.first { $0["default"] as? Bool == true }?["name"] as? String
            return Halt(id: id, name: name, gebiet: gebiet ?? e["country"] as? String ?? "")
        }
    }

    /// Transitous verlangt Name, Version und eine Kontaktadresse.
    private static func holen(_ pfad: String, _ parameter: [String: String]) async -> Any? {
        var teile = URLComponents(string: "https://api.transitous.org/api/" + pfad)!
        teile.queryItems = parameter.map { URLQueryItem(name: $0.key, value: $0.value) }
        var anfrage = URLRequest(url: teile.url!, timeoutInterval: 15)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        anfrage.setValue("TouchDeck/\(version) (https://dressler-apps.github.io/TouchDeck/)", forHTTPHeaderField: "User-Agent")
        guard let (daten, antwort) = try? await URLSession.shared.data(for: anfrage),
              (antwort as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: daten)
    }

    static func abrufen(_ halt: String) async -> [Abfahrt]? {
        lesen(await holen("v5/stoptimes", ["stopId": halt, "n": "20"]))
    }

    static func suchen(_ text: String) async -> [Halt] {
        haltestellen(await holen("v1/geocode", ["text": text, "type": "STOP", "language": "de"]))
    }
}

struct AbfahrtenKachel: View {
    @Environment(\.u) private var u
    var kachel: Kachel
    @State private var liste: [Abfahrt]?
    @State private var fehlt = false

    var body: some View {
        Glas {
            VStack(alignment: .leading, spacing: 0.6 * u) {
                Ueberschrift(text: kachel.titel ?? "Abfahrten")
                if kachel.haltestelle == nil {
                    Text("Haltestelle beim Bearbeiten wählen").schrift(u, 1.8).foregroundStyle(Theme.gedimmt)
                } else if liste == nil {
                    Text(fehlt ? "Fahrplan nicht erreichbar" : "lädt …").schrift(u, 1.8).foregroundStyle(Theme.gedimmt)
                }
                TimelineView(.periodic(from: .now, by: 10)) { t in
                    GeometryReader { g in
                        let kommende = (liste ?? []).filter { $0.zeit > t.date - 60 }
                        VStack(spacing: 0.4 * u) {
                            ForEach(kommende.prefix(max(Int(g.size.height / (3.6 * u)), 0))) { zeile($0, t.date) }
                        }
                    }
                }
                // Namensnennung, wie Transitous sie verlangt.
                Text("Daten: transitous.org/sources · © OpenStreetMap").schrift(u, 1.1).foregroundStyle(Theme.gedimmt)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .onTapGesture { if !Sperre.aktiv { NSWorkspace.shared.open(Abfahrt.quellen) } }
            }
        }
        .task(id: kachel.haltestelle) {
            (liste, fehlt) = (nil, false)
            guard let halt = kachel.haltestelle else { return }
            while !Task.isCancelled {
                let neu = await Abfahrt.abrufen(halt)
                if let neu { liste = neu }
                fehlt = neu == nil
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func zeile(_ a: Abfahrt, _ jetzt: Date) -> some View {
        let minuten = Int((a.zeit.timeIntervalSince(jetzt) / 60).rounded())
        let spaet = Int((a.zeit.timeIntervalSince(a.plan) / 60).rounded())
        return HStack(spacing: u) {
            Text(a.linie.prefix { $0 != "(" }.trimmingCharacters(in: .whitespaces)).schrift(u, 1.6, .heavy).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(.white)
                .frame(width: 6 * u, height: 2.6 * u)
                .background(RoundedRectangle(cornerRadius: 0.6 * u)
                    .fill(a.farbe.flatMap { UInt32($0, radix: 16) }.map { Color(hex: $0) } ?? Color(hex: 0x39496B)))
            Text(a.ziel).schrift(u, 1.6).lineLimit(1).strikethrough(a.faelltAus)
            Spacer(minLength: 0)
            if a.faelltAus {
                Text("fällt aus").schrift(u, 1.6, .bold).foregroundStyle(Theme.rot)
            } else {
                if spaet > 0 { Text("+\(spaet)").schrift(u, 1.4, .bold).foregroundStyle(Theme.rot) }
                Text(minuten <= 0 ? "jetzt" : minuten < 60 ? "\(minuten) min" : a.zeit.formatted(.dateTime.hour().minute()))
                    .schrift(u, 1.7, .bold).monospacedDigit()
            }
        }
        .frame(height: 3.2 * u)
    }
}

/// Haltestelle suchen und wählen.
struct HaltestellenWahl: View {
    @Binding var kachel: Kachel
    @State private var text = ""
    @State private var treffer: [Abfahrt.Halt] = []
    @State private var meldung = ""

    var body: some View {
        TextField("Suche", text: $text, prompt: Text("Haltestelle und Ort")).onSubmit(suchen)
        Button("Haltestelle suchen", action: suchen)
        if !meldung.isEmpty { Text(meldung).foregroundStyle(.secondary) }
        ForEach(treffer.prefix(8)) { h in
            Button("\(h.name) (\(h.gebiet))") {
                var neu = kachel
                neu.haltestelle = h.id
                neu.titel = h.name
                kachel = neu
                treffer = []
            }
            .buttonStyle(.link)
        }
    }

    private func suchen() {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        meldung = "suche …"
        Task {
            treffer = await Abfahrt.suchen(t)
            meldung = treffer.isEmpty ? "Nichts gefunden" : ""
        }
    }
}
