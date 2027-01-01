import Contacts
import Foundation
import SQLite3

/// Die neuesten Chats aus „Nachrichten“ und WhatsApp. Gelesen wird direkt aus den Datenbanken der beiden Apps,
/// nur lesend; nichts wird gespeichert oder verschickt. Dafür braucht TouchDeck den Festplattenvollzugriff.
struct Chat: Equatable, Codable, Sendable, Identifiable {
    enum Quelle: String, Codable, Sendable { case nachrichten, whatsapp }

    var quelle: Quelle
    var id: String
    /// Name laut App; bei „Nachrichten“ oft nur Nummer oder Adresse.
    var name: String
    /// Nummern bzw. Adressen, für die Suche in den Kontakten.
    var teilnehmer: [String] = []
    var text: String
    var zeit: Date
    var ungelesen: Int
    var vonMir: Bool

    /// Öffnet möglichst gleich diesen Chat.
    var adresse: URL? {
        guard teilnehmer.count == 1, let wer = teilnehmer.first else { return nil }
        switch quelle {
        case .nachrichten:
            return wer.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "sms:" + $0) }
        case .whatsapp:
            return URL(string: "whatsapp://send?phone=" + wer.filter(\.isNumber))
        }
    }
}

enum Chatquellen {
    static let nachrichten = NSHomeDirectory() + "/Library/Messages/chat.db"
    static let whatsapp = NSHomeDirectory() + "/Library/Group Containers/group.net.whatsapp.WhatsApp.shared/ChatStorage.sqlite"

    enum Fehler: Error { case gesperrt, fehlt, aufbau }

    /// Zeiten zählen seit 2001; „Nachrichten“ schreibt Nanosekunden.
    static func zeit(_ wert: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: wert > 1e12 ? wert / 1e9 : wert)
    }

    /// Text aus `attributedBody`: dort steht er, wenn die Spalte `text` leer ist.
    static func text(_ daten: Data) -> String? {
        let b = [UInt8](daten), marke = [UInt8]("NSString".utf8)
        guard b.count > marke.count,
              let fund = (0...(b.count - marke.count)).first(where: { b[$0..<$0 + marke.count].elementsEqual(marke) }) else { return nil }
        // Nach dem Klassennamen folgt „+“ und dann die Länge.
        guard var i = b[(fund + marke.count)...].firstIndex(of: 0x2B) else { return nil }
        i += 1
        guard i < b.count else { return nil }
        var laenge = Int(b[i])
        i += 1
        if laenge == 0x81 || laenge == 0x82 {
            let stellen = laenge == 0x81 ? 2 : 4
            guard i + stellen <= b.count else { return nil }
            laenge = (0..<stellen).reduce(0) { $0 + Int(b[i + $1]) << (8 * $1) }
            i += stellen
        }
        guard laenge >= 0, i + laenge <= b.count else { return nil }
        return String(decoding: b[i..<i + laenge], as: UTF8.self)
    }

    /// Zeilen als Spalte → Wert (String, Double oder Data).
    private static func abfragen(_ db: OpaquePointer, _ sql: String) throws -> [[String: Any]] {
        var befehl: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &befehl, nil) == SQLITE_OK else { throw Fehler.aufbau }
        defer { sqlite3_finalize(befehl) }
        var zeilen: [[String: Any]] = []
        while sqlite3_step(befehl) == SQLITE_ROW {
            var z: [String: Any] = [:]
            for i in 0..<sqlite3_column_count(befehl) {
                let name = String(cString: sqlite3_column_name(befehl, i))
                switch sqlite3_column_type(befehl, i) {
                case SQLITE_INTEGER, SQLITE_FLOAT: z[name] = sqlite3_column_double(befehl, i)
                case SQLITE_TEXT: z[name] = String(cString: sqlite3_column_text(befehl, i))
                case SQLITE_BLOB:
                    if let p = sqlite3_column_blob(befehl, i) { z[name] = Data(bytes: p, count: Int(sqlite3_column_bytes(befehl, i))) }
                default: break
                }
            }
            zeilen.append(z)
        }
        return zeilen
    }

    private static func oeffnen<T>(_ pfad: String, _ tun: (OpaquePointer) throws -> T) throws -> T {
        var db: OpaquePointer?
        let status = sqlite3_open_v2(pfad, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard status == SQLITE_OK, let db else {
            throw FileManager.default.fileExists(atPath: pfad) ? Fehler.gesperrt : Fehler.fehlt
        }
        sqlite3_busy_timeout(db, 500)
        return try tun(db)
    }

    static func lesenNachrichten(_ pfad: String = nachrichten, anzahl: Int = 25) throws -> [Chat] {
        try oeffnen(pfad) { db in
            let chats = try abfragen(db, """
                SELECT c.ROWID AS nr, c.chat_identifier AS kennung, c.display_name AS name, MAX(j.message_date) AS zuletzt
                FROM chat c JOIN chat_message_join j ON j.chat_id = c.ROWID
                GROUP BY c.ROWID ORDER BY zuletzt DESC LIMIT \(anzahl)
                """)
            return try chats.compactMap { c in
                let nr = Int(c["nr"] as? Double ?? 0)
                // Ohne Reaktionen und Gruppenereignisse.
                let echte = "j.chat_id = \(nr) AND m.item_type = 0 AND m.associated_message_type = 0"
                let verbund = "FROM message m JOIN chat_message_join j ON j.message_id = m.ROWID WHERE \(echte)"
                guard let m = try abfragen(db, "SELECT m.text AS text, m.attributedBody AS body, m.date AS datum, m.is_from_me AS mir \(verbund) ORDER BY m.date DESC LIMIT 1").first
                else { return nil }
                let neu = try abfragen(db, "SELECT COUNT(*) AS n \(verbund) AND m.is_read = 0 AND m.is_from_me = 0").first?["n"] as? Double
                let teilnehmer = try abfragen(db, "SELECT h.id AS wer FROM handle h JOIN chat_handle_join g ON g.handle_id = h.ROWID WHERE g.chat_id = \(nr)")
                    .compactMap { $0["wer"] as? String }
                let geschrieben = (m["text"] as? String) ?? (m["body"] as? Data).flatMap(text) ?? ""
                let sauber = geschrieben.replacingOccurrences(of: "\u{FFFC}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                let titel = c["name"] as? String ?? ""
                return Chat(quelle: .nachrichten, id: "n\(nr)", name: titel, teilnehmer: teilnehmer.isEmpty ? [c["kennung"] as? String ?? ""] : teilnehmer,
                            text: sauber.isEmpty ? "Anhang" : sauber, zeit: zeit(m["datum"] as? Double ?? 0),
                            ungelesen: Int(neu ?? 0), vonMir: m["mir"] as? Double == 1)
            }
        }
    }

    static func lesenWhatsApp(_ pfad: String = whatsapp, anzahl: Int = 25) throws -> [Chat] {
        try oeffnen(pfad) { db in
            try abfragen(db, """
                SELECT s.Z_PK AS nr, s.ZPARTNERNAME AS name, s.ZCONTACTJID AS jid, s.ZUNREADCOUNT AS neu,
                       m.ZTEXT AS text, m.ZMESSAGEDATE AS datum, m.ZISFROMME AS mir
                FROM ZWACHATSESSION s JOIN ZWAMESSAGE m ON m.Z_PK =
                     (SELECT Z_PK FROM ZWAMESSAGE WHERE ZCHATSESSION = s.Z_PK ORDER BY ZMESSAGEDATE DESC LIMIT 1)
                WHERE s.ZCONTACTJID NOT LIKE '%status%' ORDER BY m.ZMESSAGEDATE DESC LIMIT \(anzahl)
                """).map { z in
                let jid = z["jid"] as? String ?? ""
                let neu = Int(z["neu"] as? Double ?? 0)
                return Chat(quelle: .whatsapp, id: "w\(Int(z["nr"] as? Double ?? 0))", name: z["name"] as? String ?? jid,
                            // Nur Einzelchats lassen sich über die Nummer öffnen.
                            teilnehmer: jid.hasSuffix("@s.whatsapp.net") ? [String(jid.prefix { $0 != "@" })] : [],
                            text: (z["text"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Foto, Sprachnachricht o. Ä.",
                            zeit: zeit(z["datum"] as? Double ?? 0),
                            // „Als ungelesen markiert“ steht als −1.
                            ungelesen: neu < 0 ? 1 : neu, vonMir: z["mir"] as? Double == 1)
            }
        }
    }

    /// Beide Quellen, neueste zuerst. `hinweis` nennt, was fehlt.
    static func alle() -> (chats: [Chat], hinweis: String, gesperrt: Bool) {
        var chats: [Chat] = [], hinweise: [String] = [], gesperrt = false
        for (name, lesen) in [("Nachrichten", { try lesenNachrichten() }), ("WhatsApp", { try lesenWhatsApp() })] {
            do { chats += try lesen() }
            catch Fehler.gesperrt { gesperrt = true }
            catch Fehler.fehlt {}
            catch { hinweise.append("\(name): Aufbau der Datenbank unbekannt") }
        }
        return (chats.sorted { $0.zeit > $1.zeit }, hinweise.joined(separator: " · "), gesperrt)
    }

    /// Nummern vergleichen sich über die letzten neun Ziffern, Adressen ohne Groß und Klein.
    static func schluessel(_ wer: String) -> String {
        wer.contains("@") ? wer.lowercased() : String(wer.filter(\.isNumber).suffix(9))
    }

    /// Namen zu Nummern und Adressen; leer ohne Erlaubnis für die Kontakte.
    static func kontakte() -> [String: String] {
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return [:] }
        var namen: [String: String] = [:]
        let felder = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey,
                      CNContactPhoneNumbersKey, CNContactEmailAddressesKey] as [CNKeyDescriptor]
        try? CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: felder)) { k, _ in
            let voll = [k.givenName, k.familyName].filter { !$0.isEmpty }.joined(separator: " ")
            let name = voll.isEmpty ? k.organizationName : voll
            guard !name.isEmpty else { return }
            for n in k.phoneNumbers { namen[schluessel(n.value.stringValue)] = name }
            for m in k.emailAddresses { namen[schluessel(m.value as String)] = name }
        }
        return namen
    }
}

/// Alles, was das Frontend vom Backend erfährt. Namen sind schon aufgelöst.
struct NachrichtenZustand: Codable, Equatable, Sendable {
    var chats: [Chat] = []
    var hinweis = ""
    var gesperrt = false
    var geladen = false
}
