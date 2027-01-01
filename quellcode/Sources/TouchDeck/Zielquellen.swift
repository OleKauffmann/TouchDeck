import Foundation

@MainActor
enum Zielquellen {
    /// Installierte Programme; Unterordner eine Ebene tief.
    static func installiert() -> [String] {
        let fm = FileManager.default
        var pfade: Set<String> = []
        func lesen(_ ordner: String, tiefer: Bool) {
            for name in (try? fm.contentsOfDirectory(atPath: ordner)) ?? [] where !name.hasPrefix(".") {
                let pfad = ordner + "/" + name
                if name.hasSuffix(".app") { pfade.insert(pfad) } else if tiefer { lesen(pfad, tiefer: false) }
            }
        }
        for ordner in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] { lesen(ordner, tiefer: true) }
        return Array(pfade)
    }

    static func programme(_ pfade: [String], laufend: Set<String>, andere: @escaping () -> String?) -> Zielliste {
        let ziele = pfade.map { pfad in
            let laeuft = laufend.contains(pfad)
            return Ziel(id: pfad, name: ((pfad as NSString).lastPathComponent as NSString).deletingPathExtension,
                        gruppe: "Programme", ort: laeuft ? "laufend" : "", stand: laeuft ? "läuft" : "", datei: pfad)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var l = Zielliste(art: "programm", titel: "Programm wählen", ziele: ziele,
                          orte: [Zielort(id: "laufend", name: "Laufende")], gruppen: ["Programme"])
        l.andere = andere
        return l
    }
}
