import Foundation
import Testing
@testable import NachrichtenPlugin
@testable import TouchDeck

private func datenbank(_ sql: String) throws -> String {
    let pfad = FileManager.default.temporaryDirectory.appending(path: "td-\(UUID().uuidString).db").path
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    p.arguments = [pfad, sql]
    try p.run()
    p.waitUntilExit()
    return pfad
}

@MainActor @Test func textAusArchiviertemText() {
    // Dasselbe Format, in dem „Nachrichten“ seinen Text ablegt.
    for wort in ["Hallo Welt", String(repeating: "ä lang ", count: 60)] {
        let daten = NSArchiver.archivedData(withRootObject: NSAttributedString(string: wort))
        #expect(Chatquellen.text(daten) == wort)
    }
    #expect(Chatquellen.text(Data([1, 2, 3])) == nil)
}

@Test func chatsAusNachrichten() throws {
    let pfad = try datenbank("""
        CREATE TABLE chat (chat_identifier TEXT, display_name TEXT);
        CREATE TABLE handle (id TEXT);
        CREATE TABLE message (text TEXT, attributedBody BLOB, date INTEGER, is_from_me INTEGER, is_read INTEGER, item_type INTEGER, associated_message_type INTEGER);
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER, message_date INTEGER);
        CREATE TABLE chat_handle_join (chat_id INTEGER, handle_id INTEGER);
        INSERT INTO chat VALUES ('+491700000001', ''), ('chat9', 'Familie');
        INSERT INTO handle VALUES ('+491700000001');
        INSERT INTO chat_handle_join VALUES (1, 1);
        INSERT INTO message VALUES ('alt', NULL, 700000000000000000, 0, 1, 0, 0), ('neu', NULL, 800000000000000000, 0, 0, 0, 0),
                                   ('Herz', NULL, 800000000000000001, 0, 0, 0, 2000), ('ich', NULL, 750000000000000000, 1, 0, 0, 0);
        INSERT INTO chat_message_join VALUES (1, 1, 700000000000000000), (1, 2, 800000000000000000), (1, 3, 800000000000000001), (2, 4, 750000000000000000);
        """)
    defer { try? FileManager.default.removeItem(atPath: pfad) }
    let chats = try Chatquellen.lesenNachrichten(pfad)
    #expect(chats.map(\.text) == ["neu", "ich"])
    #expect(chats[0].ungelesen == 1 && chats[0].teilnehmer == ["+491700000001"] && !chats[0].vonMir)
    #expect(chats[1].name == "Familie" && chats[1].vonMir && chats[1].ungelesen == 0)
    #expect(chats[0].adresse?.scheme == "sms")
}

@Test func chatsAusWhatsApp() throws {
    let pfad = try datenbank("""
        CREATE TABLE ZWACHATSESSION (Z_PK INTEGER PRIMARY KEY, ZPARTNERNAME TEXT, ZCONTACTJID TEXT, ZUNREADCOUNT INTEGER);
        CREATE TABLE ZWAMESSAGE (Z_PK INTEGER PRIMARY KEY, ZCHATSESSION INTEGER, ZTEXT TEXT, ZMESSAGEDATE REAL, ZISFROMME INTEGER);
        INSERT INTO ZWACHATSESSION VALUES (1, 'Anna', '491700000002@s.whatsapp.net', -1), (2, 'Verein', '123-456@g.us', 3), (3, 'x', 'status@broadcast', 9);
        INSERT INTO ZWAMESSAGE VALUES (1, 1, 'früher', 700000000, 0), (2, 1, NULL, 800000000, 0), (3, 2, 'Treffen', 750000000, 1), (4, 3, 's', 900000000, 0);
        """)
    defer { try? FileManager.default.removeItem(atPath: pfad) }
    let chats = try Chatquellen.lesenWhatsApp(pfad)
    #expect(chats.map(\.name) == ["Anna", "Verein"])
    #expect(chats[0].text == "Foto, Sprachnachricht o. Ä." && chats[0].ungelesen == 1)
    #expect(chats[0].adresse?.absoluteString == "whatsapp://send?phone=491700000002")
    #expect(chats[1].adresse == nil && chats[1].ungelesen == 3)
}

@Test func kontaktSchluessel() {
    #expect(Chatquellen.schluessel("+49 170 000 00 01") == Chatquellen.schluessel("0170 0000001"))
    #expect(Chatquellen.schluessel("A@B.de") == "a@b.de")
}
