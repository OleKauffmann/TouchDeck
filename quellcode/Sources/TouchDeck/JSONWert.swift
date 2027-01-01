import Foundation

/// Angaben eines Plugins, die die App nur aufbewahrt. In `werte` stehen sie als Text, in der Datei als JSON.
enum JSONWert: Codable, Equatable, Sendable {
    case leer
    case wahr(Bool)
    case ganz(Int)
    case zahl(Double)
    case text(String)
    case liste([JSONWert])
    case objekt([String: JSONWert])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .leer }
        else if let w = try? c.decode(Bool.self) { self = .wahr(w) }
        else if let w = try? c.decode(Int.self) { self = .ganz(w) }
        else if let w = try? c.decode(Double.self) { self = .zahl(w) }
        else if let w = try? c.decode(String.self) { self = .text(w) }
        else if let w = try? c.decode([JSONWert].self) { self = .liste(w) }
        else { self = .objekt(try c.decode([String: JSONWert].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .leer: try c.encodeNil()
        case let .wahr(w): try c.encode(w)
        case let .ganz(w): try c.encode(w)
        case let .zahl(w): try c.encode(w)
        case let .text(w): try c.encode(w)
        case let .liste(w): try c.encode(w)
        case let .objekt(w): try c.encode(w)
        }
    }

    init?(json: String) {
        guard let w = try? JSONDecoder().decode(JSONWert.self, from: Data(json.utf8)) else { return nil }
        self = w
    }

    var json: String {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = .sortedKeys
        return (try? kodierer.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
    }
}
