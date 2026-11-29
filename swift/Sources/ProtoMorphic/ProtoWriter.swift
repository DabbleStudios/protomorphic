import Foundation

/// Encodes a message field by field. Each `write…(field:_:)` method writes a tag and a value; the
/// methods without `field:` write a bare value, as inside a packed run or a map entry.
public struct ProtoWriter {
    public private(set) var bytes: [UInt8] = []

    public init() {}

    public var data: Data { Data(bytes) }

    public mutating func writeTag(_ number: Int, _ wireType: WireType) {
        writeVarint(UInt64(number) << 3 | UInt64(wireType.rawValue))
    }

    public mutating func writeRaw(_ data: Data) {
        bytes += data
    }

    // ----- Bare values --------------------------------------------------------------------------

    public mutating func writeVarint(_ value: UInt64) {
        var value = value
        while value >= 0x80 {
            bytes.append(UInt8(truncatingIfNeeded: value) | 0x80)
            value >>= 7
        }
        bytes.append(UInt8(value))
    }

    public mutating func writeFixed32(_ value: UInt32) {
        for i in 0..<4 { bytes.append(UInt8(truncatingIfNeeded: value >> (8 * UInt32(i)))) }
    }

    public mutating func writeFixed64(_ value: UInt64) {
        for i in 0..<8 { bytes.append(UInt8(truncatingIfNeeded: value >> (8 * UInt64(i)))) }
    }

    /// Negative values are sign-extended to ten bytes, as protobuf requires.
    public mutating func writeInt32(_ value: Int32) { writeVarint(UInt64(bitPattern: Int64(value))) }
    public mutating func writeInt64(_ value: Int64) { writeVarint(UInt64(bitPattern: value)) }
    public mutating func writeUInt32(_ value: UInt32) { writeVarint(UInt64(value)) }
    public mutating func writeUInt64(_ value: UInt64) { writeVarint(value) }
    public mutating func writeSInt32(_ value: Int32) { writeVarint(UInt64(UInt32(bitPattern: (value << 1) ^ (value >> 31)))) }
    public mutating func writeSInt64(_ value: Int64) { writeVarint(UInt64(bitPattern: (value << 1) ^ (value >> 63))) }
    public mutating func writeSFixed32(_ value: Int32) { writeFixed32(UInt32(bitPattern: value)) }
    public mutating func writeSFixed64(_ value: Int64) { writeFixed64(UInt64(bitPattern: value)) }
    public mutating func writeFloat(_ value: Float) { writeFixed32(value.bitPattern) }
    public mutating func writeDouble(_ value: Double) { writeFixed64(value.bitPattern) }
    public mutating func writeBool(_ value: Bool) { writeVarint(value ? 1 : 0) }
    public mutating func writeEnum<E: ProtoEnum>(_ value: E) { writeInt32(value.rawValue) }

    public mutating func writeString(_ value: String) {
        let utf8 = Array(value.utf8)
        writeVarint(UInt64(utf8.count))
        bytes += utf8
    }

    public mutating func writeBytes(_ value: Data) {
        writeVarint(UInt64(value.count))
        bytes += value
    }

    public mutating func writeMessage<M: ProtoCodable>(_ value: M) {
        var nested = ProtoWriter()
        value.encode(to: &nested)
        writeVarint(UInt64(nested.bytes.count))
        bytes += nested.bytes
    }

    // ----- Fields -------------------------------------------------------------------------------

    public mutating func writeInt32(field: Int, _ value: Int32) { writeTag(field, .varint); writeInt32(value) }
    public mutating func writeInt64(field: Int, _ value: Int64) { writeTag(field, .varint); writeInt64(value) }
    public mutating func writeUInt32(field: Int, _ value: UInt32) { writeTag(field, .varint); writeUInt32(value) }
    public mutating func writeUInt64(field: Int, _ value: UInt64) { writeTag(field, .varint); writeUInt64(value) }
    public mutating func writeSInt32(field: Int, _ value: Int32) { writeTag(field, .varint); writeSInt32(value) }
    public mutating func writeSInt64(field: Int, _ value: Int64) { writeTag(field, .varint); writeSInt64(value) }
    public mutating func writeFixed32(field: Int, _ value: UInt32) { writeTag(field, .fixed32); writeFixed32(value) }
    public mutating func writeFixed64(field: Int, _ value: UInt64) { writeTag(field, .fixed64); writeFixed64(value) }
    public mutating func writeSFixed32(field: Int, _ value: Int32) { writeTag(field, .fixed32); writeSFixed32(value) }
    public mutating func writeSFixed64(field: Int, _ value: Int64) { writeTag(field, .fixed64); writeSFixed64(value) }
    public mutating func writeFloat(field: Int, _ value: Float) { writeTag(field, .fixed32); writeFloat(value) }
    public mutating func writeDouble(field: Int, _ value: Double) { writeTag(field, .fixed64); writeDouble(value) }
    public mutating func writeBool(field: Int, _ value: Bool) { writeTag(field, .varint); writeBool(value) }
    public mutating func writeEnum<E: ProtoEnum>(field: Int, _ value: E) { writeTag(field, .varint); writeEnum(value) }
    public mutating func writeString(field: Int, _ value: String) { writeTag(field, .lengthDelimited); writeString(value) }
    public mutating func writeBytes(field: Int, _ value: Data) { writeTag(field, .lengthDelimited); writeBytes(value) }
    public mutating func writeMessage<M: ProtoCodable>(field: Int, _ value: M) { writeTag(field, .lengthDelimited); writeMessage(value) }

    /// Writes [values] as one packed run; writes nothing when there are none.
    public mutating func writePacked<T>(field: Int, _ values: [T], _ write: (inout ProtoWriter, T) -> Void) {
        guard !values.isEmpty else { return }
        var packed = ProtoWriter()
        for value in values { write(&packed, value) }
        writeTag(field, .lengthDelimited)
        writeVarint(UInt64(packed.bytes.count))
        bytes += packed.bytes
    }

    /// Writes one entry per key, in key order so the encoding is deterministic. Key and value are
    /// always written, even when they are their defaults.
    public mutating func writeMap<K: Hashable, V>(
        field: Int,
        _ map: [K: V],
        by areInIncreasingOrder: (K, K) -> Bool,
        key writeKey: (inout ProtoWriter, K) -> Void,
        value writeValue: (inout ProtoWriter, V) -> Void
    ) {
        for key in map.keys.sorted(by: areInIncreasingOrder) {
            var entry = ProtoWriter()
            writeKey(&entry, key)
            writeValue(&entry, map[key]!)
            writeTag(field, .lengthDelimited)
            writeVarint(UInt64(entry.bytes.count))
            bytes += entry.bytes
        }
    }
}
