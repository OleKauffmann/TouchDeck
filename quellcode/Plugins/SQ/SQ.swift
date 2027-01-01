import Foundation
import Network
import Observation
import TouchDeckKit

/// Verbindung zum Mischpult. Mehrere Programme (MixPad, Plugin, X-Touch-App) können gleichzeitig verbunden sein.
@MainActor @Observable
final class SQ {
    /// Von „Kanal wählen“ bestimmt; bleibt über Neustarts erhalten.
    var wahl = UserDefaults.standard.data(forKey: "sqWahl").flatMap { try? JSONDecoder().decode(SQPlatz.self, from: $0) }
        ?? SQPlatz(art: .input, nummer: 1) {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(wahl), forKey: "sqWahl") }
    }
    /// Eigener Titel der Wahltaste; ohne ihn gilt der Name vom Pult.
    var wahlTitel = UserDefaults.standard.string(forKey: "sqWahlTitel") {
        didSet { UserDefaults.standard.set(wahlTitel, forKey: "sqWahlTitel") }
    }
    nonisolated static let port: NWEndpoint.Port = 51326

    private(set) var verbunden = false
    /// Gewählter Mix und Layer der Oberfläche.
    let ansicht = SQAnsicht()
    private(set) var meldung = "nicht eingerichtet"
    /// Wird mit jedem Zustandsblock und jeder Änderung weitergezählt, die eine Anzeige betrifft.
    private(set) var stand = 0
    private(set) var szenen: [Int: String] = [:]
    private(set) var szene: Int?
    /// Letzter Zustand je Art (siehe `SQProtokoll.Ereignis.usbStatus`); 1 Stop, 2 bereit, 3 läuft, 4 Pause.
    private(set) var usbZustand: [UInt8: UInt8] = [:]
    private(set) var usbErlaubt = false

    @ObservationIgnored private var block = Data()
    /// Eigene Befehle und Meldungen, die neuer sind als der Zustandsblock.
    @ObservationIgnored private var mutes: [SQKanal: (wert: Bool, zeit: Date)] = [:]
    @ObservationIgnored private var pegelNeu: [SQKanal: (wert: Int, zeit: Date)] = [:]
    @ObservationIgnored private var tempoNeu: (wert: Int, zeit: Date)?
    @ObservationIgnored private var klangNeu: [Klang: (wert: Int, zeit: Date)] = [:]
    private struct Klang: Hashable { var kanal: SQKanal; var param: SQParam }
    @ObservationIgnored private var taps: [Date] = []
    @ObservationIgnored private var fxNeu: [Int: (wert: Int, zeit: Date)] = [:]
    private(set) var usbTitel = ""
    /// Dateiname aus der Statusmeldung, je Art.
    private(set) var usbDatei: [UInt8: String] = [:]
    @ObservationIgnored private var modusNeu: (wert: Int, zeit: Date)?
    @ObservationIgnored private var usbZuletzt = Date.distantPast
    @ObservationIgnored private var usbEnde: [UInt8: Task<Void, Never>] = [:]

    @ObservationIgnored private var adresse: String?
    @ObservationIgnored private var leitung: NWConnection?
    @ObservationIgnored private var protokoll = SQProtokoll(udpPort: 0)
    @ObservationIgnored private var udp: Int32 = -1
    @ObservationIgnored private var udpLeser: DispatchSourceRead?
    /// Letztes Meterpaket je Typ; wird beim Zeichnen ausgewertet, nicht beobachtet.
    @ObservationIgnored private var meterPakete: [UInt8: (daten: Data, zeit: Date)] = [:]
    @ObservationIgnored private var takt: Timer?
    @ObservationIgnored private var zuletztEmpfangen = Date()
    @ObservationIgnored private var geoeffnet = Date()
    @ObservationIgnored private var naechsterVersuch: Date?
    @ObservationIgnored private var fehlversuche = 0
    @ObservationIgnored private var angemeldet = false
    @ObservationIgnored private let zielPort: NWEndpoint.Port

    init(port: NWEndpoint.Port = SQ.port) { zielPort = port }

    /// Wird jede Sekunde gerufen; verbindet neu, wenn sich die Adresse geändert hat.
    func pruefen(_ neueAdresse: String) {
        guard neueAdresse != adresse else { return }
        verbinden(neueAdresse)
    }

    func verbinden(_ neueAdresse: String) {
        trennen()
        adresse = neueAdresse
        fehlversuche = 0
        guard !neueAdresse.trimmingCharacters(in: .whitespaces).isEmpty else { meldung = "nicht eingerichtet"; return }
        oeffnen()
        // Auch bei offenem Menü oder Dialog weiterlaufen: ohne Lebenszeichen trennt das Pult nach rund 6 s.
        takt = Gleichtakt.sekunde { [weak self] in self?.puls() }
    }

    func trennen() {
        takt?.invalidate()
        takt = nil
        naechsterVersuch = nil
        schliessen()
    }

    /// Nach Ruhezustand oder Netzwechsel sofort neu aufbauen, statt auf den Abstand zu warten.
    func neuVerbinden() {
        guard takt != nil, adresse != nil else { return }
        fehlversuche = 0
        schliessen()
        oeffnen()
    }

    private func schliessen() {
        leitung?.cancel()
        leitung = nil
        udpLeser?.cancel() // schließt auch den Socket
        udpLeser = nil
        udp = -1
        meterPakete = [:]
        angemeldet = false
        verbunden = false
        block = Data()
        mutes = [:]
        pegelNeu = [:]
        klangNeu = [:]
        fxNeu = [:]
        szenen = [:]
        (szene, usbZustand, usbDatei, usbTitel, tempoNeu, modusNeu) = (nil, [:], [:], "", nil, nil)
        stand += 1
    }

    private func oeffnen() {
        guard let adresse else { return }
        // Das Pult verlangt bei der Anmeldung einen UDP-Port für die Pegelanzeigen; sie werden nicht gelesen.
        let (socket, port) = Self.udpOeffnen()
        udp = socket
        _ = fcntl(socket, F_SETFL, O_NONBLOCK)
        let leser = DispatchSource.makeReadSource(fileDescriptor: socket, queue: .main)
        leser.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.meterLesen(socket) }
        }
        leser.setCancelHandler { close(socket) }
        leser.resume()
        udpLeser = leser
        protokoll = SQProtokoll(udpPort: port)
        zuletztEmpfangen = Date()
        geoeffnet = Date()
        naechsterVersuch = nil
        meldung = "verbinde …"
        let neu = NWConnection(host: NWEndpoint.Host(adresse.trimmingCharacters(in: .whitespaces)), port: zielPort, using: .tcp)
        leitung = neu
        neu.stateUpdateHandler = { [weak self, weak neu] zustand in
            MainActor.assumeIsolated {
                guard let self, let neu, neu === self.leitung else { return }
                switch zustand {
                case .ready:
                    self.senden(self.protokoll.anmeldung)
                    self.lesen(neu)
                case .failed, .cancelled: self.abbruch("keine Verbindung")
                default: break
                }
            }
        }
        neu.start(queue: .main)
    }

    private func lesen(_ von: NWConnection) {
        von.receive(minimumIncompleteLength: 1, maximumLength: 1 << 18) { [weak self, weak von] daten, _, ende, fehler in
            MainActor.assumeIsolated {
                guard let self, let von, von === self.leitung else { return }
                if let daten {
                    self.zuletztEmpfangen = Date()
                    for ereignis in self.protokoll.empfangen(daten) where von === self.leitung { self.verarbeiten(ereignis) }
                }
                guard von === self.leitung else { return }
                if ende || fehler != nil { return self.abbruch("vom Pult getrennt") }
                self.lesen(von)
            }
        }
    }

    private func abbruch(_ grund: String) {
        schliessen()
        meldung = grund
        fehlversuche += 1
        if fehlversuche == 1 { NSLog("TouchDeck: SQ %@", grund) }
        // Abstand verlängern, statt das Pult dauernd anzuklopfen.
        naechsterVersuch = Date() + min(15, 3 * pow(2, Double(min(fehlversuche - 1, 3))))
    }

    private func puls() {
        if let n = naechsterVersuch {
            if Date() >= n { oeffnen() }
            return
        }
        guard leitung != nil else { return }
        // Ohne Lebenszeichen trennt das Pult nach rund 6 s.
        if angemeldet { senden(SQProtokoll.rahmen(0x03)) }
        if Date().timeIntervalSince(zuletztEmpfangen) > 8 { return abbruch("keine Antwort") }
        // Auch wenn Daten kommen: ohne Zustandsblock ist die Anmeldung hängen geblieben.
        if !verbunden && Date().timeIntervalSince(geoeffnet) > 10 { abbruch("Anmeldung unvollständig") }
    }

    private func verarbeiten(_ ereignis: SQProtokoll.Ereignis) {
        switch ereignis {
        case let .senden(bytes): senden(bytes)
        case let .firmware(version, geprueft, usb):
            usbErlaubt = usb
            meldung = "Firmware \(version)"
            if !geprueft {
                // Kein neuer Versuch: auf unbekannter Firmware wird nicht gesendet.
                trennen()
                meldung = "Firmware \(version) ist nicht geprüft, TouchDeck steuert sie nicht"
            }
        case .angemeldet:
            angemeldet = true
            fehlversuche = 0
        case let .block(daten):
            let neu = block != daten || !verbunden
            let vorher = [mutes.count, pegelNeu.count, klangNeu.count, fxNeu.count, tempoNeu == nil ? 0 : 1, modusNeu == nil ? 0 : 1]
            block = daten
            let alt = Date() - 1.5
            mutes = mutes.filter { $0.value.zeit > alt }
            pegelNeu = pegelNeu.filter { $0.value.zeit > alt }
            klangNeu = klangNeu.filter { $0.value.zeit > alt }
            fxNeu = fxNeu.filter { $0.value.zeit > alt }
            if let t = tempoNeu, t.zeit <= alt { tempoNeu = nil }
            if let m = modusNeu, m.zeit <= alt { modusNeu = nil }
            if !verbunden {
                verbunden = true
                meldung = "verbunden, " + meldung
            }
            // Das Pult schickt den Block laufend; ohne Änderung muss nichts neu gezeichnet werden.
            if neu || vorher != [mutes.count, pegelNeu.count, klangNeu.count, fxNeu.count, tempoNeu == nil ? 0 : 1, modusNeu == nil ? 0 : 1] {
                stand += 1
            }
        case let .meldung(f): gemeldet(f)
        case let .szenenliste(namen): szenen = namen
        case let .usbTitel(titel):
            usbTitel = titel
            usbZuletzt = Date()
        case let .usbStatus(art, zustand, datei):
            usbZuletzt = Date()
            usbDatei[art] = datei.isEmpty ? nil : datei
            usbZustand[art] = zustand
            usbEnde[art]?.cancel()
            // Das Pult meldet den Status nur, solange etwas läuft.
            usbEnde[art] = Task {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                usbZustand[art] = nil
            }
        }
    }

    /// Änderungen vom Pult selbst oder von anderen Programmen.
    private func gemeldet(_ f: [UInt8]) {
        if f[2] == 0x02 && f[3] == 0x1C { // Szene abgerufen
            szene = Int(f[4]) + Int(f[5] & 0x0F) << 8 + 1
            return
        }
        if f[2] == 0x17 && f[3] == 0x0C { // FX-Regler
            fxNeu[Int(f[4]) * 256 + Int(f[5])] = (Int(f[6]) | Int(f[7]) << 8, Date())
            stand += 1
            return
        }
        if f[1] == 0x08 && f[2] == 0x09 && f[3] == 0x0E && Int(f[4]) < SQLayer.namen.count { // Ebene am Pult gewählt
            pultEbene = Int(f[4])
            return
        }
        guard f[2] == 0x07 else { return }
        let index = Int(f[4]), wert = Int(f[6]) | Int(f[7]) << 8
        func kanal(_ arten: [SQArt]) -> SQKanal? {
            for art in arten {
                for n in 1...art.anzahl where art.index(n) == index { return SQKanal(art: art, nummer: n) }
            }
            return nil
        }
        let kanaele: [SQArt] = [.input, .fxreturn, .group, .aux, .lr, .fxsend, .matrix]
        let jetzt = Date()
        switch f[3] {
        case 0x0C: if let k = kanal(kanaele) { mutes[k] = (f[6] != 0, jetzt) }
        case 0x1C: if let k = kanal([.dca]) { mutes[k] = (f[6] != 0, jetzt) }
        case 0x1A: if let k = kanal([.mutegroup]) { mutes[k] = (f[6] != 0, jetzt) }
        case 0x1E: if let k = kanal([.dca]) { pegelNeu[k] = (wert, jetzt) }
        case 0x0E:
            guard var k = kanal(kanaele) else { return }
            k.aux = SQKanal.aux(ziel: f[5])
            guard k.gueltig else { return }
            pegelNeu[k] = (wert, jetzt)
        default: return
        }
        stand += 1
    }

    private func senden(_ bytes: [UInt8]) {
        leitung?.send(content: Data(bytes), completion: .contentProcessed { _ in })
    }

    private func meterLesen(_ socket: Int32) {
        var puffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = recv(socket, &puffer, puffer.count, 0)
            guard n > 0 else { return }
            meterUebernehmen(Data(puffer[0..<n]))
        }
    }

    func meterUebernehmen(_ paket: Data) {
        guard paket.count >= 8, paket.byte(0) == 0x7F, let typ = paket.byte(1) else { return }
        meterPakete[typ] = (paket, Date())
    }

    /// Signalpegel in dB bezogen auf den Nennpegel (0 = −18 dBFS); `nil`, wenn es keinen gibt.
    func meter(_ k: SQKanal, seite: Int? = nil) -> Double? {
        guard let lage = SQMeter.lage(k, gruppen: Int(block.byte(61) ?? 0), aux: Int(block.byte(65) ?? 0)),
              let paket = meterPakete[lage.typ], Date().timeIntervalSince(paket.zeit) < 1 else { return nil }
        let stellen = seite.map { lage.stellen.indices.contains($0) ? [lage.stellen[$0]] : [] } ?? lage.stellen
        return stellen.compactMap { paket.daten.wort(6 + 2 * $0).map(SQMeter.db) }.max()
    }

    // MARK: Lesen

    func mute(_ k: SQKanal) -> Bool? {
        _ = stand
        return verbunden && k.gueltig ? mutes[k]?.wert ?? k.mute(in: block) : nil
    }

    func pegel(_ k: SQKanal) -> Int? {
        _ = stand
        return verbunden && k.gueltig ? pegelNeu[k]?.wert ?? k.pegel(in: block) : nil
    }

    /// Name vom Pult, sonst Art und Nummer.
    func name(_ art: SQArt, _ nummer: Int) -> String {
        _ = stand
        if verbunden, let n = SQKanal(art: art, nummer: nummer).name(in: block) { return n }
        return art == .lr ? art.name : "\(art.name) \(nummer)"
    }

    func farbe(_ art: SQArt, _ nummer: Int) -> UInt32? {
        _ = stand
        return verbunden ? SQKanal(art: art, nummer: nummer).farbe(in: block) : nil
    }

    func wert(_ p: SQParam, _ k: SQKanal) -> Int? {
        _ = stand
        guard verbunden, k.gueltig else { return nil }
        let kanal = SQKanal(art: k.art, nummer: k.nummer)
        return klangNeu[Klang(kanal: kanal, param: p)]?.wert ?? p.lesen(kanal, in: block)
    }

    /// Die vier PEQ-Bänder; `nil`, wenn der Kanal keinen hat oder nichts bekannt ist.
    func baender(_ k: SQKanal) -> [SQKlang.Band]? {
        let b = (0..<4).compactMap { n -> SQKlang.Band? in
            guard let g = wert(.eqGain(n), k), let f = wert(.eqFreq(n), k), let q = wert(.eqQ(n), k) else { return nil }
            return SQKlang.Band(gain: SQKlang.db(g), hz: SQKlang.hz(f), q: SQKlang.q(q), form: wert(.eqForm(n), k) ?? 0)
        }
        return b.count == 4 ? b : nil
    }

    /// Zuletzt gemeldete Ebene der Pultoberfläche (0 = A).
    private(set) var pultEbene: Int?

    /// Schaltet die Ebene am Pult um (am SQ5 belegt: Befehl und Meldung haben dieselbe Form).
    func pultEbeneSetzen(_ ebene: Int) {
        guard !Sperre.aktiv, verbunden, (0..<SQLayer.namen.count).contains(ebene) else { return }
        senden([0xF7, 0x08, 0x09, 0x0E, UInt8(ebene), 0, 0, 0])
        pultEbene = ebene
    }

    func layer(_ ebene: Int) -> [SQKanal] {
        _ = stand
        return verbunden ? SQLayer.kanaele(ebene, in: block) : []
    }

    func sendAn(_ k: SQKanal) -> Bool? {
        _ = stand
        return verbunden && k.gueltig ? k.sendAn(in: block) : nil
    }

    /// Name eines Wegs: 0 = Hauptfader, 1…12 = Aux, 13…16 = FX-Send.
    func zielName(_ aux: Int) -> String {
        aux == 0 ? "Haupt" : aux <= 12 ? name(.aux, aux) : name(.fxsend, aux - 12)
    }

    var tempo: Int? {
        _ = stand
        guard verbunden, let ms = tempoNeu?.wert ?? block.wort(SQProtokoll.tempoLage), ms > 0 else { return nil }
        return ms
    }

    // MARK: FX-Rack

    /// Typcode des Effekts im Platz (0 = leer); `nil`, solange nichts bekannt ist.
    func fxTyp(_ slot: Int) -> Int? {
        _ = stand
        return verbunden ? block.byte(SQFX.lage(slot) + 1).map(Int.init) : nil
    }

    /// Insert-Effekte haben keinen eigenen Return.
    func fxInsert(_ slot: Int) -> Bool {
        _ = stand
        return block.byte(SQFX.lage(slot)) == 3
    }

    func fxPreset(_ slot: Int) -> String? {
        _ = stand
        return verbunden ? SQProtokoll.text(block, SQFX.lage(slot) + 2, 20) : nil
    }

    func fxWert(_ slot: Int, _ param: Int) -> Int? {
        _ = stand
        return verbunden ? fxNeu[slot * 256 + param]?.wert ?? block.wort(SQFX.lage(slot) + 22 + 2 * param) : nil
    }

    func fxSetzen(_ slot: Int, _ param: Int, _ neu: Int) {
        guard !Sperre.aktiv else { return }
        guard (0..<SQFX.plaetze).contains(slot), let alt = fxWert(slot, param), alt != neu else { return }
        senden([0xF7, 0x17, 0x17, 0x0C, UInt8(slot), UInt8(param), UInt8(neu & 0xFF), UInt8(neu >> 8 & 0xFF)])
        fxNeu[slot * 256 + param] = (neu, Date())
        stand += 1
    }

    // MARK: Spektrum (RTA)

    @ObservationIgnored private var rtaGesetzt = (kanal: -1, zeit: Date.distantPast)

    /// Kanal (ab 0), dessen Spektrum das Pult gerade liefert, und ob es stattdessen dem PAFL folgt.
    var rtaQuelle: (kanal: Int, pafl: Bool)? {
        _ = stand
        guard verbunden, let kanal = block.byte(90683), let art = block.byte(90682) else { return nil }
        let neu = Date().timeIntervalSince(rtaGesetzt.zeit) < 3 ? rtaGesetzt.kanal : Int(kanal)
        return (neu, art == 0)
    }

    /// Stellt die RTA-Quelle des Pults auf einen Eingang, wie MixPad. Sonst ändert sich nichts am Pult.
    func rtaSetzen(_ k: SQKanal) {
        guard !Sperre.aktiv else { return }
        guard k.art == .input, let q = rtaQuelle, !q.pafl, q.kanal != k.nummer - 1,
              Date().timeIntervalSince(rtaGesetzt.zeit) > 1 else { return }
        senden([0xF7, 0x34, 0x34, 0x11, 0x00, UInt8(k.nummer - 1), 0, 0])
        rtaGesetzt = (k.nummer - 1, Date())
        stand += 1
    }

    /// 31 Terzbänder von 20 Hz bis 20 kHz in dB: Mittelwert oder Spitzen; −100 heißt leer.
    func spektrum(spitzen: Bool = false) -> [Double]? {
        guard let p = meterPakete[0x16], Date().timeIntervalSince(p.zeit) < 1 else { return nil }
        let block = spitzen ? 4 : 0
        let werte = (0..<31).compactMap { p.daten.wort(6 + 2 * (320 + 33 * block + $0)) }
        guard werte.count == 31 else { return nil }
        return werte.map { $0 < 1000 ? -100 : Double($0 - 0x8000) / 256 }
    }

    // MARK: Gate und Kompressor

    func ducker(_ k: SQKanal) -> Bool {
        _ = stand
        return verbunden && SQDyn.ducker(336 * (k.art.index(k.nummer) + 2), in: block)
    }

    /// Absenkung durch Gate bzw. Kompressor in dB (0 = keine); nur für Eingänge gemessen.
    func reduktion(_ k: SQKanal, gate: Bool) -> Double? {
        guard k.art == .input, let p = meterPakete[0x06], Date().timeIntervalSince(p.zeit) < 1,
              let roh = p.daten.wort(6 + 2 * (11 * (k.nummer - 1) + (gate ? 8 : 9))), roh >= 5000 else { return nil }
        return min(0, SQPegel.db(roh))
    }

    // MARK: Steuern (nur, wenn der Zustand bekannt ist)

    func muteUmschalten(_ k: SQKanal) -> Bool {
        guard !Sperre.aktiv else { return false }
        guard let alt = mute(k) else { return false }
        senden(k.muteRahmen(!alt))
        mutes[k] = (!alt, Date())
        stand += 1
        return true
    }

    /// Schreibt nur, wenn der alte Wert bekannt ist, und nicht öfter als nötig.
    func setzen(_ p: SQParam, _ k: SQKanal, _ neu: Int) {
        guard !Sperre.aktiv else { return }
        let kanal = SQKanal(art: k.art, nummer: k.nummer)
        guard let alt = wert(p, kanal), alt != neu, let rahmen = p.rahmen(kanal, neu, in: block) else { return }
        senden(rahmen)
        klangNeu[Klang(kanal: kanal, param: p)] = (neu, Date())
        stand += 1
    }

    func umschalten(_ p: SQParam, _ k: SQKanal) {
        if let alt = wert(p, k) { setzen(p, k, alt == 0 ? 1 : 0) }
    }

    func pegelSetzen(_ k: SQKanal, _ wert: Int) -> Bool {
        guard !Sperre.aktiv else { return false }
        guard pegel(k) != nil else { return false }
        senden(k.pegelRahmen(wert))
        pegelNeu[k] = (wert, Date())
        stand += 1
        return true
    }

    func pegelSchritt(_ k: SQKanal, um db: Double) -> Bool {
        guard let alt = pegel(k) else { return false }
        return pegelSetzen(k, SQPegel.schritt(alt, um: db))
    }

    func szeneLaden(_ nummer: Int) -> Bool {
        guard !Sperre.aktiv else { return false }
        guard verbunden else { return false }
        SQProtokoll.szene(nummer).forEach(senden)
        szene = nummer
        return true
    }

    func softKey(_ nummer: Int) -> Bool {
        guard !Sperre.aktiv else { return false }
        guard verbunden else { return false }
        senden(SQProtokoll.softKey(nummer, gedrueckt: true))
        Task {
            try? await Task.sleep(for: .milliseconds(40))
            senden(SQProtokoll.softKey(nummer, gedrueckt: false))
        }
        return true
    }

    /// Mehrmals im Takt antippen; gesendet wird der Mittelwert. Nach 2 s Pause beginnt die Zählung neu.
    func tap(_ zeit: Date = Date()) -> Bool {
        guard !Sperre.aktiv else { return false }
        guard verbunden else { return false }
        if let letzter = taps.last, zeit.timeIntervalSince(letzter) > 2 { taps = [] }
        taps = Array((taps + [zeit]).suffix(6))
        guard taps.count > 1 else { return true }
        let ms = Int((zeit.timeIntervalSince(taps[0]) / Double(taps.count - 1) * 1000).rounded())
        senden(SQProtokoll.tempo(ms))
        tempoNeu = (ms, Date())
        stand += 1
        return true
    }

    var usbLaeuft: Bool { usbZustand[0x12] == 3 || usbZustand[0x17] == 3 }
    var usbAufnahme: Bool { [0x13, 0x18].contains { [2, 3].contains(usbZustand[$0]) } }
    /// Die Mehrspur-Aufnahme ist scharf und wartet auf „Play“.
    var usbScharf: Bool { usbZustand[0x17] == 1 && !usbAufnahme }

    var usbModus: Int? {
        _ = stand
        return verbunden ? modusNeu?.wert ?? block.byte(SQProtokoll.modusLage).map(Int.init) : nil
    }

    func usbModusSetzen(_ modus: Int) {
        guard !Sperre.aktiv else { return }
        guard usbModus != nil, usbErlaubt else { return }
        senden(SQProtokoll.wiedergabeModus(modus))
        modusNeu = (modus & 3, Date())
        stand += 1
    }

    /// `nil`, wenn gesendet; sonst der Grund.
    /// Stop beendet eine laufende Aufnahme, Play startet die scharfe Mehrspur-Aufnahme.
    func usb(_ befehl: Int, multitrack: Bool) -> String? {
        guard !Sperre.aktiv else { return nil }
        guard verbunden else { return "Das Pult ist nicht verbunden." }
        guard usbErlaubt else { return "Auf dieser Firmware sind die Player-Befehle noch nicht geprüft." }
        let nimmtAuf = [2, 3].contains(usbZustand[multitrack ? 0x18 : 0x13])
        let recorder = befehl == 3 || (befehl == 1 && (nimmtAuf || (multitrack && usbScharf))) || (befehl == 2 && multitrack && usbScharf)
        if befehl == 3 && usbLaeuft { return "Es läuft gerade die Wiedergabe." }
        if !recorder && befehl != 1 {
            if usbAufnahme { return "Es läuft gerade eine Aufnahme." }
            if usbTitel.isEmpty || Date().timeIntervalSince(usbZuletzt) > 600 {
                return "Das Pult meldet keinen Titel. Steckt der USB-Stick?"
            }
        }
        senden(SQProtokoll.usb(befehl, multitrack: multitrack, recorder: recorder))
        return nil
    }

    // MARK: SoftKeys

    struct SoftKey: Equatable {
        var nummer: Int
        var typ: Int
        /// Unterfunktion, ab 0 gezählt (z. B. Mute-Gruppe).
        var unter: Int

        static let namen = ["frei", "Kanal-Mute", "Mute-Gruppe", "DCA-Mute", "Tap Tempo", "Szene laden", "Szene speichern",
                            "Szene Go", "Nächste Szene", "Vorige Szene", "Kanal PAFL", "DCA PAFL", "PAFL aus", "USB-Player",
                            "USB-Recorder", "Mehrspur", "MMC", "DAW", "Talk", "Mix-Wahl", "Globales Tempo", "AMM an/aus",
                            "AMM Kanal", "MIDI-Note", "MIDI-Programm", "DCA Spill", "Auswahl", "Kanal in alle Mixe"]

        var mute: SQKanal? {
            switch typ {
            case 2 where unter < SQArt.mutegroup.anzahl: SQKanal(art: .mutegroup, nummer: unter + 1)
            case 3 where unter < SQArt.dca.anzahl: SQKanal(art: .dca, nummer: unter + 1)
            default: nil
            }
        }
        var tempo: Bool { typ == 4 || typ == 20 }
        var titel: String {
            // Bei den USB-Funktionen ist nur „4 = weiter“ belegt; die übrigen bleiben neutral.
            if typ == 13 { return unter == 4 ? "USB weiter" : "USB-Player" }
            guard let m = mute else { return Self.namen.indices.contains(typ) ? Self.namen[typ] : "SoftKey \(nummer)" }
            return "\(m.art.name) \(m.nummer)"
        }
    }

    /// Belegung am Pult; `nil`, solange nichts bekannt ist.
    func softKeyBelegung(_ nummer: Int) -> SoftKey? {
        _ = stand
        let lage = 83100 + 8 * (nummer - 1)
        guard verbunden, (1...16).contains(nummer), let unter = block.byte(lage), let typ = block.byte(lage + 2) else { return nil }
        return SoftKey(nummer: nummer, typ: Int(typ), unter: Int(unter))
    }

    // MARK: Netz

    private static func udpOeffnen() -> (Int32, UInt16) {
        let s = socket(AF_INET, SOCK_DGRAM, 0)
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        var laenge = socklen_t(MemoryLayout<sockaddr_in>.size)
        _ = withUnsafeMutablePointer(to: &a) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { p in
                bind(s, p, laenge) == 0 ? getsockname(s, p, &laenge) : -1
            }
        }
        return (s, UInt16(bigEndian: a.sin_port))
    }

    /// Sucht im eigenen Netz (/24) nach Geräten, die den Port des Pults anbieten.
    nonisolated static func suchen() async -> [String] {
        var netze: [String] = []
        var liste: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&liste) == 0 {
            var p = liste
            while let i = p {
                if let a = i.pointee.ifa_addr, a.pointee.sa_family == sa_family_t(AF_INET),
                   String(cString: i.pointee.ifa_name).hasPrefix("en") {
                    var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(a, socklen_t(a.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST)
                    let teile = String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self).split(separator: ".")
                    if teile.count == 4 { netze.append(teile.prefix(3).joined(separator: ".")) }
                }
                p = i.pointee.ifa_next
            }
            freeifaddrs(liste)
        }
        let rechner = Set(netze).prefix(3).flatMap { netz in (1...254).map { "\(netz).\($0)" } }
        return await withTaskGroup(of: String?.self) { gruppe in
            var naechster = 0, gefunden: [String] = []
            func dazu() {
                guard naechster < rechner.count else { return }
                let h = rechner[naechster]
                naechster += 1
                gruppe.addTask { await offen(h) ? h : nil }
            }
            for _ in 0..<64 { dazu() }
            for await treffer in gruppe {
                if let treffer { gefunden.append(treffer) }
                dazu()
            }
            return gefunden.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
    }

    private nonisolated static func offen(_ rechner: String) async -> Bool {
        let c = NWConnection(host: NWEndpoint.Host(rechner), port: port, using: .tcp)
        let schlange = DispatchQueue(label: "sq.suche")
        return await withCheckedContinuation { weiter in
            final class Einmal: @unchecked Sendable { var erledigt = false }
            let einmal = Einmal()
            @Sendable func fertig(_ ergebnis: Bool) {
                guard !einmal.erledigt else { return }
                einmal.erledigt = true
                c.cancel()
                weiter.resume(returning: ergebnis)
            }
            c.stateUpdateHandler = { z in
                switch z {
                case .ready: fertig(true)
                case .failed, .waiting: fertig(false)
                default: break
                }
            }
            c.start(queue: schlange)
            schlange.asyncAfter(deadline: .now() + 0.5) { fertig(false) }
        }
    }
}
