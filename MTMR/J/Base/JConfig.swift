// MTMR-J: the settings of one "j.*" item in a preset, kept as parsed JSON.
// Contract: getters never throw; a missing or wrong-typed key gives the caller's default, and
// numbers can be clamped to a range, so a hand-edited preset can't crash or mislead a widget.
import Foundation

enum JValue: Decodable, Equatable {
    case null, bool(Bool), number(Double), string(String), array([JValue]), object([String: JValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JValue].self)) }
    }
}

struct JConfig: Decodable, Equatable {
    let values: [String: JValue]

    init(_ values: [String: JValue] = [:]) { self.values = values }
    init(from decoder: Decoder) throws {
        values = (try? decoder.singleValueContainer().decode([String: JValue].self)) ?? [:]
    }

    func string(_ key: String, _ fallback: String) -> String {
        if case let .string(s)? = values[key] { return s }
        return fallback
    }
    func bool(_ key: String, _ fallback: Bool) -> Bool {
        if case let .bool(b)? = values[key] { return b }
        return fallback
    }
    func number(_ key: String, _ fallback: Double, in range: ClosedRange<Double>? = nil) -> Double {
        guard case let .number(n)? = values[key], n.isFinite else { return fallback }
        return range.map { min(max(n, $0.lowerBound), $0.upperBound) } ?? n
    }
}
