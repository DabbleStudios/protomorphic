import Foundation

/// The wire type in the low three bits of a field's tag.
public enum WireType: UInt8, Sendable {
    case varint = 0
    case fixed64 = 1
    case lengthDelimited = 2
    case startGroup = 3
    case endGroup = 4
    case fixed32 = 5
}

/// The bytes are not a valid encoding.
public struct ProtoDecodingError: Error, CustomStringConvertible, Sendable {
    public let description: String

    public init(_ description: String) {
        self.description = description
    }
}

/// Reads an encoded message field by field. Generated `init(protoReader:)` initializers call
/// [nextField] until it returns nil and read each field with the method for its type.
public struct ProtoReader {
    /// Nested messages deeper than this fail to decode instead of overflowing the stack, as in protobuf.
    public static let recursionLimit = 100

    private let bytes: [UInt8]
    private var index: Int
    private let end: Int
    private let depth: Int
    private var tagStart = 0

    /// The field number of the field [nextField] returned.
    public private(set) var fieldNumber = 0
    /// The wire type of the field [nextField] returned.
    public private(set) var wireType = WireType.varint

    public init(_ data: Data) {
        self.init(bytes: Array(data), start: 0, end: data.count, depth: 0)
    }

    private init(bytes: [UInt8], start: Int, end: Int, depth: Int) {
        self.bytes = bytes
        self.index = start
        self.end = end
        self.depth = depth
    }

    /// The next field's number, or nil at the end of the message.
    public mutating func nextField() throws -> Int? {
        guard index < end else { return nil }
        try readTag()
        if wireType == .endGroup { throw ProtoDecodingError("unexpected end of group \(fieldNumber)") }
        return fieldNumber
    }

    private mutating func readTag() throws {
        tagStart = index
        let key = try readVarint()
        guard key <= UInt64(UInt32.max), index - tagStart <= 5 else { throw ProtoDecodingError("tag is not a 32-bit varint") }
        let number = Int(key >> 3)
        guard number > 0, number <= 536_870_911 else { throw ProtoDecodingError("field number \(number) is out of range") }
        guard let type = WireType(rawValue: UInt8(key & 7)) else { throw ProtoDecodingError("wire type \(key & 7) is invalid") }
        fieldNumber = number
        wireType = type
    }

    // ----- Scalars ------------------------------------------------------------------------------

    public mutating func readVarint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard index < end else { throw ProtoDecodingError("truncated varint") }
            let byte = bytes[index]
            index += 1
            if shift < 64 { result |= UInt64(byte & 0x7F) << shift }
            if byte & 0x80 == 0 { return result }
            shift += 7
            if shift >= 70 { throw ProtoDecodingError("varint is longer than 10 bytes") }
        }
    }

    public mutating func readFixed32() throws -> UInt32 {
        guard end - index >= 4 else { throw ProtoDecodingError("truncated fixed32") }
        var value: UInt32 = 0
        for i in 0..<4 { value |= UInt32(bytes[index + i]) << (8 * UInt32(i)) }
        index += 4
        return value
    }

    public mutating func readFixed64() throws -> UInt64 {
        guard end - index >= 8 else { throw ProtoDecodingError("truncated fixed64") }
        var value: UInt64 = 0
        for i in 0..<8 { value |= UInt64(bytes[index + i]) << (8 * UInt64(i)) }
        index += 8
        return value
    }

    public mutating func readInt32() throws -> Int32 { Int32(truncatingIfNeeded: try readVarint()) }
    public mutating func readInt64() throws -> Int64 { Int64(bitPattern: try readVarint()) }
    public mutating func readUInt32() throws -> UInt32 { UInt32(truncatingIfNeeded: try readVarint()) }
    public mutating func readUInt64() throws -> UInt64 { try readVarint() }

    public mutating func readSInt32() throws -> Int32 {
        let raw = UInt32(truncatingIfNeeded: try readVarint())
        return Int32(bitPattern: (raw >> 1) ^ (0 &- (raw & 1)))
    }

    public mutating func readSInt64() throws -> Int64 {
        let raw = try readVarint()
        return Int64(bitPattern: (raw >> 1) ^ (0 &- (raw & 1)))
    }

    public mutating func readSFixed32() throws -> Int32 { Int32(bitPattern: try readFixed32()) }
    public mutating func readSFixed64() throws -> Int64 { Int64(bitPattern: try readFixed64()) }
    public mutating func readFloat() throws -> Float { Float(bitPattern: try readFixed32()) }
    public mutating func readDouble() throws -> Double { Double(bitPattern: try readFixed64()) }

    /// Any non-zero varint is true, including values wider than 32 bits.
    public mutating func readBool() throws -> Bool { try readVarint() != 0 }

    /// Invalid UTF-8 is replaced with U+FFFD.
    public mutating func readString() throws -> String {
        let range = try readLengthDelimitedRange()
        return String(decoding: bytes[range], as: UTF8.self)
    }

    public mutating func readBytes() throws -> Data {
        Data(bytes[try readLengthDelimitedRange()])
    }

    private mutating func readLengthDelimitedRange() throws -> Range<Int> {
        let length = try readVarint()
        guard length <= UInt64(end - index) else { throw ProtoDecodingError("truncated length-delimited field") }
        let start = index
        index += Int(length)
        return start..<index
    }

    // ----- Messages -----------------------------------------------------------------------------

    /// A reader over the current length-delimited field, which this reader skips.
    public mutating func nested() throws -> ProtoReader {
        guard depth < Self.recursionLimit else { throw ProtoDecodingError("messages nest deeper than \(Self.recursionLimit)") }
        let range = try readLengthDelimitedRange()
        return ProtoReader(bytes: bytes, start: range.lowerBound, end: range.upperBound, depth: depth + 1)
    }

    public mutating func readMessage<M: ProtoCodable>(_ type: M.Type = M.self) throws -> M {
        var reader = try nested()
        return try M(protoReader: &reader)
    }

    /// Protobuf merges a repeated occurrence of a singular message field into the earlier one.
    public mutating func readMessage<M: ProtoCodable>(merging previous: M?) throws -> M {
        guard let previous else { return try readMessage(M.self) }
        var writer = ProtoWriter()
        previous.encode(to: &writer)
        let range = try readLengthDelimitedRange()
        var reader = ProtoReader(bytes: writer.bytes + bytes[range], start: 0, end: writer.bytes.count + range.count, depth: depth + 1)
        guard depth < Self.recursionLimit else { throw ProtoDecodingError("messages nest deeper than \(Self.recursionLimit)") }
        return try M(protoReader: &reader)
    }

    /// The value of an enum field, or nil when this client does not know it; the field is then
    /// kept in [unknown], as protobuf keeps unknown enum values.
    public mutating func readEnum<E: ProtoEnum>(_ type: E.Type, unknown: inout [UInt8]) throws -> E? {
        let raw = try readInt32()
        if let value = E(rawValue: raw) { return value }
        unknown += bytes[tagStart..<index]
        return nil
    }

    /// Appends one value, or every value of a packed run, to [values].
    public mutating func readRepeated<T>(_ values: inout [T], _ read: (inout ProtoReader) throws -> T) throws {
        guard wireType == .lengthDelimited else { return values.append(try read(&self)) }
        let range = try readLengthDelimitedRange()
        var packed = ProtoReader(bytes: bytes, start: range.lowerBound, end: range.upperBound, depth: depth)
        while packed.index < packed.end { values.append(try read(&packed)) }
    }

    /// Like [readRepeated], keeping unknown enum values in [unknown] as separate fields.
    public mutating func readRepeatedEnum<E: ProtoEnum>(_ values: inout [E], unknown: inout [UInt8]) throws {
        let number = fieldNumber
        var raws: [Int32] = []
        try readRepeated(&raws) { try $0.readInt32() }
        for raw in raws {
            if let value = E(rawValue: raw) {
                values.append(value)
            } else {
                var writer = ProtoWriter()
                writer.writeInt32(field: number, raw)
                unknown += writer.bytes
            }
        }
    }

    /// One map entry. A missing key or value is its type's default. Returns nil when the value is
    /// an enum value this client does not know; the whole entry is then kept in [unknown].
    public mutating func readMapEntry<K, V>(
        key keyType: WireType,
        _ readKey: (inout ProtoReader) throws -> K,
        default defaultKey: K,
        value valueType: WireType,
        _ readValue: (inout ProtoReader) throws -> V?,
        default defaultValue: @autoclosure () -> V,
        unknown: inout [UInt8]
    ) throws -> (K, V)? {
        let entryStart = tagStart
        var entry = try nested()
        var key = defaultKey
        var value: V?
        var known = true
        while let number = try entry.nextField() {
            if number == 1 && entry.wireType == keyType {
                key = try readKey(&entry)
            } else if number == 2 && entry.wireType == valueType {
                value = try readValue(&entry)
                known = value != nil
            } else {
                try entry.skipField()
            }
        }
        guard known else {
            unknown += bytes[entryStart..<index]
            return nil
        }
        return (key, value ?? defaultValue())
    }

    // ----- Unknown fields -----------------------------------------------------------------------

    /// Skips the current field.
    public mutating func skipField() throws {
        switch wireType {
        case .varint: _ = try readVarint()
        case .fixed64: _ = try readFixed64()
        case .fixed32: _ = try readFixed32()
        case .lengthDelimited: _ = try readLengthDelimitedRange()
        case .startGroup:
            let number = fieldNumber
            guard depth < Self.recursionLimit else { throw ProtoDecodingError("groups nest deeper than \(Self.recursionLimit)") }
            var group = ProtoReader(bytes: bytes, start: index, end: end, depth: depth + 1)
            while true {
                guard group.index < group.end else { throw ProtoDecodingError("unterminated group \(number)") }
                try group.readTag()
                if group.wireType == .endGroup {
                    guard group.fieldNumber == number else { throw ProtoDecodingError("group \(number) ends as \(group.fieldNumber)") }
                    break
                }
                try group.skipField()
            }
            index = group.index
        case .endGroup: throw ProtoDecodingError("unexpected end of group \(fieldNumber)")
        }
    }

    /// Skips the current field and appends its bytes, tag included, to [unknown].
    public mutating func skipField(into unknown: inout [UInt8]) throws {
        let start = tagStart
        try skipField()
        unknown += bytes[start..<index]
    }
}
