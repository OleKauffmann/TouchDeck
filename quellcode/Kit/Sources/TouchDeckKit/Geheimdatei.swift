import Foundation

/// Zugangsdaten als Datei, die nur der Benutzer lesen kann.
public enum Geheimdatei {
    public static func lesen(_ datei: URL) -> String? {
        guard let text = try? String(contentsOf: datei, encoding: .utf8), !text.isEmpty else { return nil }
        return text
    }

    public static func speichern(_ text: String, in datei: URL) -> Bool {
        try? FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: datei)
        return FileManager.default.createFile(atPath: datei.path, contents: Data(text.utf8),
                                              attributes: [.posixPermissions: 0o600])
    }
}
