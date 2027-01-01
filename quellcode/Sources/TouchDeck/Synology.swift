import AppKit
import CryptoKit
import Observation
import os
import Security
import SwiftUI

/// Stand der NAS: Aufgaben von Hyper Backup, Volumes und Platten.
struct SynoStand: Equatable, Sendable {
    struct Aufgabe: Equatable, Sendable {
        enum Lage: Equatable, Sendable { case laeuft, gut, warnung, fehler, offen }

        var name: String
        var lage: Lage
        /// 0…1, solange gesichert wird.
        var fortschritt: Double?
        var letzterErfolg: Date?
        var naechste: Date?

        func ueberfaellig(_ jetzt: Date, nach tage: Int) -> Bool {
            guard tage > 0, lage != .laeuft, let letzterErfolg else { return false }
            return jetzt.timeIntervalSince(letzterErfolg) > Double(tage) * 86400
        }

        /// DSM schreibt Zeiten als „2027/01/01 12:00“ in Ortszeit.
        static func zeit(_ wert: Any?) -> Date? {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            for muster in ["yyyy/MM/dd HH:mm", "yyyy/MM/dd HH:mm:ss"] {
                format.dateFormat = muster
                if let d = (wert as? String).flatMap(format.date) { return d }
            }
            return nil
        }

        /// `aufgabe` aus `SYNO.Backup.Task list`, `status` aus `status`.
        static func lesen(_ aufgabe: [String: Any], _ status: [String: Any]) -> Aufgabe {
            let ergebnis = (status["last_bkp_result"] as? String ?? "").lowercased()
            let jetzt = (status["status"] as? String ?? aufgabe["status"] as? String ?? "").lowercased()
            let anteil = ((status["progress"] as? [String: Any])?["progress"] as? NSNumber
                ?? (status["last_bkp_progress"] as? [String: Any])?["progress"] as? NSNumber)?.doubleValue
            let laeuft = ergebnis == "backingup" || (jetzt.hasPrefix("backup") && jetzt != "backupable")
            let lage: Lage = laeuft ? .laeuft
                : ergebnis == "done" ? .gut
                : ergebnis.contains("partial") || ergebnis.contains("warn") || ergebnis.contains("suspend") ? .warnung
                : ergebnis.contains("fail") || ergebnis.contains("error") || ergebnis.contains("cancel") ? .fehler
                : .offen
            let erfolg = zeit(status["last_bkp_success_time"])
                ?? (lage == .gut || lage == .warnung ? zeit(status["last_bkp_end_time"]) ?? zeit(status["last_bkp_time"]) : nil)
            return Aufgabe(name: aufgabe["name"] as? String ?? "Aufgabe", lage: lage,
                           fortschritt: laeuft ? anteil.map { min(max($0 / 100, 0), 1) } : nil,
                           letzterErfolg: erfolg, naechste: zeit(status["next_bkp_time"]))
        }
    }

    struct Volume: Equatable, Sendable {
        var name: String
        var belegt: Double
        var gesamt: Double
        var gesund: Bool
        var anteil: Double { gesamt > 0 ? belegt / gesamt : 0 }

        static func lesen(_ w: [String: Any]) -> Volume? {
            let groesse = w["size"] as? [String: Any]
            func zahl(_ k: String) -> Double? { (groesse?[k] as? String).flatMap(Double.init) ?? (groesse?[k] as? NSNumber)?.doubleValue }
            guard let gesamt = zahl("total"), gesamt > 0 else { return nil }
            let kennung = w["id"] as? String ?? ""
            return Volume(name: "Volume " + (kennung.split(separator: "_").last.map(String.init) ?? ""),
                          belegt: zahl("used") ?? 0, gesamt: gesamt, gesund: (w["status"] as? String ?? "normal") == "normal")
        }
    }

    var aufgaben: [Aufgabe] = []
    var volumes: [Volume] = []
    /// Namen der Platten, deren Zustand nicht „normal“ ist.
    var platten: [String] = []
    var waerme: Int?
    var laeuft: Bool { aufgaben.contains { $0.lage == .laeuft } }
}

/// Anmeldung an der NAS und regelmäßiges Abfragen, solange eine Kachel zu sehen ist.
@MainActor @Observable
final class Synology {
    static let aktuell = Synology()

    nonisolated static let adressSchluessel = "synologyAdresse"
    static let nutzerSchluessel = "synologyNutzer"
    private static let zertifikatSchluessel = "synologyZertifikat"
    private static let ordner = URL.applicationSupportDirectory.appending(path: "TouchDeck")
    private static let passwortDatei = ordner.appending(path: "synology-passwort")
    private static let geraetDatei = ordner.appending(path: "synology-geraet")

    private(set) var stand: SynoStand?
    private(set) var meldung = ""
    private(set) var eingerichtet = Zugang.lesen(Synology.passwortDatei) != nil

    @ObservationIgnored private var sid: String?
    @ObservationIgnored private var pfade: [String: Int] = [:]

    /// „nas.local“ oder eine IP-Adresse wird zu HTTPS auf Port 5001, eine QuickConnect-Adresse bleibt auf 443.
    nonisolated static func basis(_ eingabe: String) -> URL? {
        var t = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        guard !t.isEmpty else { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard var teile = URLComponents(string: t), let host = teile.host, !host.isEmpty else { return nil }
        // Die Weiterleitung von Synology hört nur auf dem üblichen Port; ein Pfad aus dem Browser stört.
        if host.lowercased().hasSuffix("quickconnect.to") { (teile.scheme, teile.path, teile.query) = ("https", "", nil) }
        else if teile.port == nil { teile.port = teile.scheme == "http" ? 5000 : 5001 }
        return teile.url
    }

    nonisolated static func fehlertext(_ code: Int) -> String {
        switch code {
        case 400: "Name oder Passwort falsch"
        case 401: "Konto ist gesperrt oder abgeschaltet"
        case 402, 105: "Dem Konto fehlt das Recht (Administrator nötig)"
        case 403: "Bestätigungscode nötig: unter „App → Module → Synology“ mit Passwort und Code verbinden"
        case 404: "Bestätigungscode falsch"
        case 407: "Die NAS hat diesen Mac gesperrt (zu viele Fehlversuche)"
        case 102, 103, 104: "Diese Funktion gibt es auf der NAS nicht"
        default: "Fehler \(code) der NAS"
        }
    }

    // MARK: Anmeldung

    /// Erste Anmeldung aus den Einstellungen; merkt sich dabei das Zertifikat der NAS.
    func verbinden(adresse: String, nutzer: String, passwort: String, code: String) async {
        UserDefaults.standard.set(adresse, forKey: Self.adressSchluessel)
        UserDefaults.standard.set(nutzer, forKey: Self.nutzerSchluessel)
        UserDefaults.standard.removeObject(forKey: Self.zertifikatSchluessel)
        (sid, pfade, stand, meldung) = (nil, [:], nil, "verbinde …")
        _ = Zugang.speichern(passwort, in: Self.passwortDatei)
        _ = Zugang.speichern("", in: Self.geraetDatei)
        eingerichtet = !passwort.isEmpty
        guard await anmelden(code: code, lernen: true) else { return }
        await abfragen()
    }

    func trennen() {
        _ = Zugang.speichern("", in: Self.passwortDatei)
        _ = Zugang.speichern("", in: Self.geraetDatei)
        UserDefaults.standard.removeObject(forKey: Self.zertifikatSchluessel)
        (sid, pfade, stand, meldung, eingerichtet) = (nil, [:], nil, "", false)
    }

    private func anmelden(code: String = "", lernen: Bool = false) async -> Bool {
        guard let passwort = Zugang.lesen(Self.passwortDatei),
              let nutzer = UserDefaults.standard.string(forKey: Self.nutzerSchluessel) else { return false }
        var felder = ["account": nutzer, "passwd": passwort, "format": "sid", "session": "TouchDeck"]
        if !code.isEmpty {
            felder["otp_code"] = code.filter(\.isNumber)
            felder["enable_device_token"] = "yes"
            felder["device_name"] = "TouchDeck"
        } else if let geraet = Zugang.lesen(Self.geraetDatei) {
            felder["device_id"] = geraet
            felder["device_name"] = "TouchDeck"
        }
        guard let w = await senden("SYNO.API.Auth", "login", version: 6, felder, lernen: lernen) else { return false }
        guard let neu = w["sid"] as? String else { meldung = "Anmeldung ohne Sitzung"; return false }
        if let geraet = w["did"] as? String ?? w["device_id"] as? String { _ = Zugang.speichern(geraet, in: Self.geraetDatei) }
        (sid, meldung) = (neu, "verbunden")
        return true
    }

    // MARK: Abfragen

    func abfragen() async {
        guard eingerichtet else { return }
        // Nach einem Fehlschlag nicht weiter versuchen: Die NAS sperrt sonst den Mac.
        if sid == nil && (meldung.contains("Passwort") || meldung.contains("Bestätigungscode") || meldung.contains("gesperrt")) { return }
        if sid == nil, await !anmelden() { return }
        var neu = SynoStand()
        guard let liste = await senden("SYNO.Backup.Task", "list", version: 1, [:]) else { return }
        for aufgabe in liste["task_list"] as? [[String: Any]] ?? [] {
            guard let id = aufgabe["task_id"] as? NSNumber else { continue }
            let status = await senden("SYNO.Backup.Task", "status", version: 1, [
                "task_id": id.stringValue, "blOnline": "false",
                "additional": "[\"last_bkp_time\",\"next_bkp_time\",\"last_bkp_result\",\"last_bkp_progress\"]",
            ]) ?? [:]
            neu.aufgaben.append(.lesen(aufgabe, status))
        }
        if let speicher = await senden("SYNO.Storage.CGI.Storage", "load_info", version: 1, [:], still: true) {
            neu.volumes = (speicher["volumes"] as? [[String: Any]] ?? []).compactMap(SynoStand.Volume.lesen)
            let platten = speicher["disks"] as? [[String: Any]] ?? []
            neu.platten = platten.filter { ($0["status"] as? String ?? "normal") != "normal" }
                .map { $0["longName"] as? String ?? $0["name"] as? String ?? "Platte" }
            neu.waerme = platten.compactMap { ($0["temp"] as? NSNumber)?.intValue }.max()
        }
        (stand, meldung) = (neu, "verbunden")
    }

    /// `data` der Antwort; `nil` bei jedem Fehler, der dann in `meldung` steht (außer `still`).
    private func senden(_ api: String, _ methode: String, version: Int, _ felder: [String: String],
                        lernen: Bool = false, still: Bool = false) async -> [String: Any]? {
        guard let basis = Self.basis(UserDefaults.standard.string(forKey: Self.adressSchluessel) ?? "") else {
            meldung = "Adresse fehlt"
            return nil
        }
        var alle = felder
        (alle["api"], alle["method"], alle["version"]) = (api, methode, String(version))
        if let sid { alle["_sid"] = sid }
        var anfrage = URLRequest(url: basis.appending(path: "webapi/entry.cgi"), timeoutInterval: 20)
        anfrage.httpMethod = "POST"
        anfrage.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var erlaubt = CharacterSet.alphanumerics
        erlaubt.insert(charactersIn: "-._~")
        anfrage.httpBody = Data(alle.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: erlaubt) ?? "")" }
            .joined(separator: "&").utf8)
        let vertrauen = SynoVertrauen(gemerkt: UserDefaults.standard.string(forKey: Self.zertifikatSchluessel), lernen: lernen)
        let sitzung = URLSession(configuration: .ephemeral, delegate: vertrauen, delegateQueue: nil)
        defer { sitzung.finishTasksAndInvalidate() }
        let daten: Data
        let beginn = Date()
        func protokoll(_ ergebnis: String) {
            NSLog("TouchDeck Synology: %@ %@ nach %.1f s: %@", api, methode, Date().timeIntervalSince(beginn), ergebnis)
        }
        do { (daten, _) = try await sitzung.data(for: anfrage) } catch {
            protokoll("Fehler \((error as NSError).code)")
            // Mit Ziel und Grund, sonst lässt sich die Ursache nicht erkennen.
            let ziel = (basis.host ?? "") + ":\(basis.port ?? 443)"
            if !still { meldung = vertrauen.abgelehnt ? "Zertifikat der NAS hat sich geändert: neu verbinden" : "\(ziel) nicht erreichbar: \(error.localizedDescription)" }
            return nil
        }
        if let neu = vertrauen.gelernt { UserDefaults.standard.set(neu, forKey: Self.zertifikatSchluessel) }
        guard let w = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any] else {
            protokoll("Antwort unlesbar, \(daten.count) Bytes")
            if !still { meldung = "Antwort der NAS unlesbar" }
            return nil
        }
        guard w["success"] as? Bool == true else {
            let code = ((w["error"] as? [String: Any])?["code"] as? NSNumber)?.intValue ?? 0
            protokoll("NAS-Fehler \(code)")
            // Abgelaufene Sitzung: beim nächsten Mal neu anmelden.
            if [106, 107, 119].contains(code) { sid = nil }
            if !still { meldung = Self.fehlertext(code) }
            return nil
        }
        protokoll("ok")
        return w["data"] as? [String: Any] ?? [:]
    }
}

/// Eine NAS hat oft ein selbst ausgestelltes Zertifikat. Beim Verbinden wird es gemerkt, danach gilt nur dieses.
private final class SynoVertrauen: NSObject, URLSessionDelegate, Sendable {
    private let gemerkt: String?
    private let lernen: Bool
    private let stand = OSAllocatedUnfairLock(initialState: (gelernt: String?.none, abgelehnt: false))

    var gelernt: String? { stand.withLock { $0.gelernt } }
    var abgelehnt: Bool { stand.withLock { $0.abgelehnt } }

    init(gemerkt: String?, lernen: Bool) {
        (self.gemerkt, self.lernen) = (gemerkt, lernen)
    }

    func urlSession(_ session: URLSession, didReceive frage: URLAuthenticationChallenge) async
        -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard frage.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let vertrauen = frage.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
        if SecTrustEvaluateWithError(vertrauen, nil) { return (.performDefaultHandling, nil) }
        guard let kette = SecTrustCopyCertificateChain(vertrauen) as? [SecCertificate], let erstes = kette.first else {
            return (.cancelAuthenticationChallenge, nil)
        }
        let abdruck = SHA256.hash(data: SecCertificateCopyData(erstes) as Data).map { String(format: "%02x", $0) }.joined()
        guard lernen || abdruck == gemerkt else {
            stand.withLock { $0.abgelehnt = true }
            return (.cancelAuthenticationChallenge, nil)
        }
        if lernen { stand.withLock { $0.gelernt = abdruck } }
        return (.useCredential, URLCredential(trust: vertrauen))
    }
}

struct SynologyKachel: View {
    @Environment(\.u) private var u
    var kachel: Kachel
    private let nas = Synology.aktuell

    private enum Zeile {
        case aufgabe(SynoStand.Aufgabe)
        case volume(SynoStand.Volume)
    }

    var body: some View {
        TimelineView(.everyMinute) { t in
            let tage = kachel.warnTage ?? Sicherungsstatus.warnTage
            let stand = nas.stand
            let schlecht = stand.map { s in
                s.aufgaben.contains { $0.lage == .fehler || $0.ueberfaellig(t.date, nach: tage) }
                    || s.volumes.contains { !$0.gesund } || !s.platten.isEmpty
            } ?? false
            Glas {
                VStack(spacing: 0.7 * u) {
                    Ueberschrift(text: kachel.titel ?? "Synology")
                    if let stand {
                        kopf(stand, t.date, tage)
                        let zeilen = stand.aufgaben.map(Zeile.aufgabe) + stand.volumes.map(Zeile.volume)
                        Schiebeliste(elemente: zeilen, abstand: 0.5 * u) { z in
                            if case .volume = z { 3.6 * u } else { 5 * u }
                        } zeile: { z in
                            Group {
                                switch z {
                                case let .aufgabe(a): aufgabe(a, t.date, tage)
                                case let .volume(v): volume(v)
                                }
                            }
                            // Rechts bleibt Platz für den Rollbalken.
                            .padding(.trailing, u)
                        }
                    } else {
                        Text(nas.eingerichtet ? nas.meldung : "Verbinden unter „App → Module → Synology“")
                            .schrift(u, 1.7).foregroundStyle(Theme.gedimmt).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .lineLimit(2).minimumScaleFactor(0.6)
            }
            .overlay { if schlecht { Blinken() } }
        }
        .task(id: nas.eingerichtet) {
            while !Task.isCancelled {
                await nas.abfragen()
                try? await Task.sleep(for: .seconds(nas.stand?.laeuft == true ? 5 : 60))
            }
        }
    }

    private func kopf(_ s: SynoStand, _ jetzt: Date, _ tage: Int) -> some View {
        let gut = s.aufgaben.count { $0.lage == .gut && !$0.ueberfaellig(jetzt, nach: tage) }
        var teile = s.aufgaben.isEmpty ? ["keine Backup-Aufgabe"] : ["\(gut) von \(s.aufgaben.count) Backups in Ordnung"]
        if !s.platten.isEmpty { teile.append("Platte prüfen: " + s.platten.joined(separator: ", ")) }
        else if let w = s.waerme { teile.append("Platten \(w)°") }
        if nas.meldung != "verbunden" { teile.append(nas.meldung) }
        return Text(teile.joined(separator: " · ")).schrift(u, 1.6, .bold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func aufgabe(_ a: SynoStand.Aufgabe, _ jetzt: Date, _ tage: Int) -> some View {
        let alt = a.ueberfaellig(jetzt, nach: tage)
        let (zeichen, farbe, text): (String, Color, String) = switch a.lage {
        case .laeuft: ("arrow.triangle.2.circlepath", Theme.cyan, a.fortschritt.map { "\(Int(($0 * 100).rounded())) %" } ?? "läuft")
        case .gut: alt ? ("clock.badge.exclamationmark.fill", Theme.rot, "überfällig") : ("checkmark.circle.fill", Theme.gruen, "in Ordnung")
        case .warnung: ("exclamationmark.triangle.fill", Theme.orange, "mit Warnungen")
        case .fehler: ("xmark.octagon.fill", Theme.rot, "fehlgeschlagen")
        case .offen: ("questionmark.circle", Theme.gedimmt, "noch nie gesichert")
        }
        let wann = [a.letzterErfolg.map { "zuletzt " + $0.formatted(.relative(presentation: .named)) },
                    a.naechste.map { "nächstes " + $0.formatted(.dateTime.weekday(.abbreviated).hour().minute()) }]
            .compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0.2 * u) {
            HStack(spacing: 0.8 * u) {
                Image(systemName: zeichen).foregroundStyle(farbe)
                Text(a.name).lineLimit(1)
                Spacer(minLength: 0.5 * u)
                Text(text).foregroundStyle(farbe).lineLimit(1).fixedSize()
            }
            .schrift(u, 1.7, .bold)
            if let anteil = a.fortschritt {
                leiste(anteil, Theme.cyan)
            } else if !wann.isEmpty {
                Text(wann).schrift(u, 1.3).foregroundStyle(Theme.gedimmt).lineLimit(1)
            }
        }
        .padding(.horizontal, 0.6 * u).frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: u).fill(a.lage == .fehler || alt ? Theme.rot.opacity(0.3) : .clear))
        .overlay { if a.lage == .fehler || alt { RoundedRectangle(cornerRadius: u).strokeBorder(Theme.rot, lineWidth: 0.3 * u) } }
    }

    private func volume(_ v: SynoStand.Volume) -> some View {
        func tb(_ b: Double) -> String { (b / 1e12).formatted(.number.precision(.fractionLength(1))) }
        return VStack(spacing: 0.3 * u) {
            HStack {
                Text(v.name)
                Spacer()
                Text("\(tb(v.belegt)) von \(tb(v.gesamt)) TB").monospacedDigit()
            }
            .schrift(u, 1.4, .bold).lineLimit(1)
            leiste(v.anteil, !v.gesund || v.anteil > 0.9 ? Theme.rot : v.anteil > 0.8 ? Theme.orange : Theme.gruen)
        }
        .frame(maxHeight: .infinity)
    }

    private func leiste(_ anteil: Double, _ farbe: Color) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(farbe).frame(width: g.size.width * min(max(anteil, 0), 1))
            }
        }
        .frame(height: 0.9 * u)
    }
}

/// Unterseite „Synology“ in den Einstellungen.
struct SynologyVerbindung: View {
    @AppStorage(Synology.adressSchluessel) private var gespeichert = ""
    @AppStorage(Synology.nutzerSchluessel) private var konto = ""
    @State private var adresse = ""
    @State private var nutzer = ""
    @State private var passwort = ""
    @State private var code = ""

    var body: some View {
        let nas = Synology.aktuell
        Section("Anmeldung") {
            TextField("Adresse", text: $adresse, prompt: Text("nas.local oder IP-Adresse"))
            TextField("Benutzer", text: $nutzer)
            SecureField("Passwort", text: $passwort)
            TextField("Bestätigungscode", text: $code, prompt: Text("nur mit Zwei-Faktor"))
            LabeledContent("Status", value: nas.meldung.isEmpty ? (nas.eingerichtet ? "eingerichtet" : "nicht verbunden") : nas.meldung)
            HStack {
                if nas.eingerichtet { Button("Trennen") { nas.trennen() } }
                Spacer()
                Button("Verbinden") {
                    let (a, n, p, c) = (adresse, nutzer, passwort, code)
                    (passwort, code) = ("", "")
                    Task { await nas.verbinden(adresse: a, nutzer: n, passwort: p, code: c) }
                }
                .disabled(Synology.basis(adresse) == nil || nutzer.isEmpty || passwort.isEmpty)
            }
        }
        .onAppear { (adresse, nutzer) = (gespeichert, konto) }
        Section {
            Text("Für Hyper Backup braucht das Konto Administratorrechte. Das Passwort liegt nur auf diesem Mac, lesbar allein für dich, und geht nur an deine NAS. Ohne „http://“ wird verschlüsselt über Port 5001 verbunden. Im Heimnetz ist die IP-Adresse der NAS der schnellste Weg; eine QuickConnect-Adresse geht auch.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}
