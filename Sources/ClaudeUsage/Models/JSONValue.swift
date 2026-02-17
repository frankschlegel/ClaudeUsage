import Foundation

/// Type-erased JSON value used to preserve unknown payload fields.
public enum JSONValue: Decodable, Sendable, Equatable {
    /// JSON object.
    case object([String: JSONValue])
    /// JSON array.
    case array([JSONValue])
    /// JSON string.
    case string(String)
    /// JSON number represented as `Double`.
    case number(Double)
    /// JSON boolean.
    case bool(Bool)
    /// JSON null.
    case null

    /// Decodes an arbitrary JSON value into a strongly-typed enum case.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
            return
        }
        if let object = try? container.decode([String: JSONValue].self) {
            self = .object(object)
            return
        }
        if let array = try? container.decode([JSONValue].self) {
            self = .array(array)
            return
        }
        if let string = try? container.decode(String.self) {
            self = .string(string)
            return
        }
        if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
            return
        }
        if let number = try? container.decode(Double.self) {
            self = .number(number)
            return
        }

        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value.")
    }
}
