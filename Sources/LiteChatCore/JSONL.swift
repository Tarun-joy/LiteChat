import Foundation

/// RPC records are separated by LF bytes, not Unicode line separators.
struct JSONLFramer {
    private var buffer = Data()

    mutating func append(_ bytes: Data) -> [Data] {
        buffer.append(bytes)
        var records: [Data] = []
        while let lf = buffer.firstIndex(of: 0x0A) {
            var record = Data(buffer[..<lf])
            buffer.removeSubrange(...lf)
            if record.last == 0x0D { record.removeLast() }
            if !record.isEmpty { records.append(record) }
        }
        return records
    }
}

public enum JSONValue: Codable, Sendable, Equatable {
    case object([String: JSONValue]), array([JSONValue]), string(String)
    case number(Double), bool(Bool), null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let v) = self { return v[key] }
        return nil
    }
    public var string: String? { if case .string(let v) = self { v } else { nil } }
    public var array: [JSONValue]? { if case .array(let v) = self { v } else { nil } }
}

/// Only response records can remove a pending command, even if an event has an ID.
struct ResponseMatcher<Value> {
    private var pending: [String: Value] = [:]

    mutating func insert(_ value: Value, id: String) { pending[id] = value }
    mutating func remove(id: String) -> Value? { pending.removeValue(forKey: id) }
    mutating func match(_ record: JSONValue) -> Value? {
        guard record["type"]?.string == "response", let id = record["id"]?.string else { return nil }
        return remove(id: id)
    }
    mutating func drain() -> [Value] {
        let values = Array(pending.values)
        pending.removeAll()
        return values
    }
}
