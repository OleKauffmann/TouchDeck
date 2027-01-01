import CryptoKit
import Foundation
import os
import Security
import TouchDeckKit

/// Anmeldung an der NAS und regelmäßiges Abfragen, solange eine Kachel zu sehen ist.
@MainActor
final class Synology: Dienst {
    static let aktuell = Synology()

    let kanal = Kanal()

    nonisolated static let adressSchluessel = "synologyAdresse"
    static let nutzerSchluessel = "synologyNutzer"
    private static let zertifikatSchluessel = "synologyZertifikat"
    private static let ordner = URL.applicationSupportDirectory.appending(path: "TouchDeck")
    private static let passwortDatei = ordner.appending(path: "synology-passwort")
    private static let geraetDatei = ordner.appending(path: "synology-geraet")

    private var stand: SynoStand? { didSet { melden() } }
    private var meldung = "" { didSet { melden() } }
    private var eingerichtet = Geheimdatei.lesen(Synology.passwortDatei) != nil { didSet { melden() } }
    private var sid: String?
    private var pfade: [String: Int] = [:]

    init() {
        kanal.dienst = self
        melden()
    }

    var zustand: SynoZustand {
        SynoZustand(stand: stand, meldung: meldung, eingerichtet: eingerichtet,
                    adresse: UserDefaults.standard.string(forKey: Self.adressSchluessel) ?? "",
                    nutzer: UserDefaults.standard.string(forKey: Self.nutzerSchluessel) ?? "")
    }

    private func melden() { kanal.veroeffentlichen(zustand) }

    func laufen() async {
        while !Task.isCancelled {
            await abfragen()
            try? await Task.sleep(for: .seconds(stand?.laeuft == true ? 5 : 60))
        }
    }

    func ausfuehren(_ befehl: String, _ werte: [String: String]) async {
        switch befehl {
        case "verbinden":
            await verbinden(adresse: werte["adresse"] ?? "", nutzer: werte["nutzer"] ?? "",
                            passwort: werte["passwort"] ?? "", code: werte["code"] ?? "")
        case "trennen": trennen()
        default: break
        }
    }


    nonisolated static func fehlertext(_ code: Int) -> String {
        switch code {
        case 400: "Name oder Passwort falsch"
        case 401: "Konto ist gesperrt oder abgeschaltet"
        case 402, 105: "Dem Konto fehlt das Recht (Administrator nötig)"
        case 403: "Bestätigungscode nötig: unter „App → Plugins → Synology“ mit Passwort und Code verbinden"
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
        _ = Geheimdatei.speichern(passwort, in: Self.passwortDatei)
        _ = Geheimdatei.speichern("", in: Self.geraetDatei)
        eingerichtet = !passwort.isEmpty
        guard await anmelden(code: code, lernen: true) else { return }
        await abfragen()
    }

    func trennen() {
        _ = Geheimdatei.speichern("", in: Self.passwortDatei)
        _ = Geheimdatei.speichern("", in: Self.geraetDatei)
        UserDefaults.standard.removeObject(forKey: Self.zertifikatSchluessel)
        (sid, pfade, stand, meldung, eingerichtet) = (nil, [:], nil, "", false)
    }

    private func anmelden(code: String = "", lernen: Bool = false) async -> Bool {
        guard let passwort = Geheimdatei.lesen(Self.passwortDatei),
              let nutzer = UserDefaults.standard.string(forKey: Self.nutzerSchluessel) else { return false }
        var felder = ["account": nutzer, "passwd": passwort, "format": "sid", "session": "TouchDeck"]
        if !code.isEmpty {
            felder["otp_code"] = code.filter(\.isNumber)
            felder["enable_device_token"] = "yes"
            felder["device_name"] = "TouchDeck"
        } else if let geraet = Geheimdatei.lesen(Self.geraetDatei) {
            felder["device_id"] = geraet
            felder["device_name"] = "TouchDeck"
        }
        guard let w = await senden("SYNO.API.Auth", "login", version: 6, felder, lernen: lernen) else { return false }
        guard let neu = w["sid"] as? String else { meldung = "Anmeldung ohne Sitzung"; return false }
        if let geraet = w["did"] as? String ?? w["device_id"] as? String { _ = Geheimdatei.speichern(geraet, in: Self.geraetDatei) }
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
        guard let basis = SynoAdresse.basis(UserDefaults.standard.string(forKey: Self.adressSchluessel) ?? "") else {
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

