import Foundation

/// Reads and writes fields of encoded messages by field path, e.g. `["input", "url"]`.
///
/// Writing appends the field: protobuf merges it into an earlier occurrence (the last scalar wins).
public enum ProtoFields {
    /// One encoded field value, without its tag.
    public struct Value: Hashable, Sendable {
        public let wireType: WireType
        let number: UInt64
        public let bytes: Data

        init(_ wireType: WireType, number: UInt64 = 0, bytes: Data = Data()) {
            self.wireType = wireType
            self.number = number
            self.bytes = bytes
        }

        public static func lengthDelimited(_ bytes: Data) -> Value { Value(.lengthDelimited, bytes: bytes) }
    }

    public struct PathError: Error, CustomStringConvertible, Sendable {
        public let description: String
    }

    public static func read(_ message: Data, _ type: any ProtoMessage.Type, _ path: [String]) throws -> Value? {
        guard let name = path.first else { throw PathError(description: "empty field path") }
        let field = try lookUp(type, name)
        guard let value = try read(message, field.number) else { return nil }
        if path.count == 1 { return value }
        guard let nested = field.message else { throw PathError(description: "\"\(name)\" of \(type.protoMessageName) is not a message") }
        return try read(value.bytes, nested, Array(path.dropFirst()))
    }

    public static func write(_ message: Data, _ type: any ProtoMessage.Type, _ path: [String], _ value: Value) throws -> Data {
        var writer = ProtoWriter()
        writer.writeRaw(message)
        writer.writeRaw(try encode(type, path, value))
        return writer.data
    }

    /// For messages without generated fields, e.g. a wrapper type's value (field 1).
    public static func read(_ message: Data, _ number: Int) throws -> Value? {
        var reader = ProtoReader(message)
        var result: Value?
        while let field = try reader.nextField() {
            guard field == number else {
                try reader.skipField()
                continue
            }
            switch reader.wireType {
            case .varint: result = Value(.varint, number: try reader.readVarint())
            case .fixed32: result = Value(.fixed32, number: UInt64(try reader.readFixed32()))
            case .fixed64: result = Value(.fixed64, number: try reader.readFixed64())
            case .lengthDelimited: result = Value(.lengthDelimited, bytes: try reader.readBytes())
            case .startGroup, .endGroup: try reader.skipField()
            }
        }
        return result
    }

    private static func lookUp(_ type: any ProtoMessage.Type, _ name: String) throws -> ProtoField {
        guard let field = type.protoFields[name] else { throw PathError(description: "\(type.protoMessageName) has no field \"\(name)\"") }
        guard !field.repeated else { throw PathError(description: "\"\(name)\" of \(type.protoMessageName) is repeated, so it cannot be used in a path") }
        return field
    }

    private static func encode(_ type: any ProtoMessage.Type, _ path: [String], _ value: Value) throws -> Data {
        guard let name = path.first else { throw PathError(description: "empty field path") }
        let field = try lookUp(type, name)
        var writer = ProtoWriter()
        if path.count == 1 {
            guard value.wireType == field.wireType else {
                throw PathError(description: "\"\(name)\" of \(type.protoMessageName) is \(field.wireType), but the value is \(value.wireType)")
            }
            writer.writeTag(field.number, value.wireType)
            switch value.wireType {
            case .varint: writer.writeVarint(value.number)
            case .fixed32: writer.writeFixed32(UInt32(truncatingIfNeeded: value.number))
            case .fixed64: writer.writeFixed64(value.number)
            case .lengthDelimited, .startGroup, .endGroup: writer.writeBytes(value.bytes)
            }
        } else {
            guard let nested = field.message else { throw PathError(description: "\"\(name)\" of \(type.protoMessageName) is not a message") }
            writer.writeTag(field.number, .lengthDelimited)
            writer.writeBytes(try encode(nested, Array(path.dropFirst()), value))
        }
        return writer.data
    }
}
