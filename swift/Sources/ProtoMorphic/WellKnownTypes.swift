import Foundation

// The well-known types, mapped to Swift types as the Kotlin generator maps them to Wire's. Generated
// code never generates google/protobuf/*.proto; fields of these types use the types here.

/// google.protobuf.Any: a message of any type, as its type URL and encoding.
public struct AnyMessage: ProtoCodable {
    public var typeURL: String
    public var value: Data

    public init(typeURL: String, value: Data) {
        self.typeURL = typeURL
        self.value = value
    }

    public static func pack<M: ProtoMessage>(_ message: M) -> AnyMessage {
        AnyMessage(typeURL: M.typeURL, value: message.serializedData())
    }

    /// The packed message, or nil when it is another type.
    public func unpack<M: ProtoMessage>(_ type: M.Type) throws -> M? {
        typeURL == M.typeURL ? try M(serializedData: value) : nil
    }

    public init(protoReader reader: inout ProtoReader) throws {
        typeURL = ""
        value = Data()
        while let number = try reader.nextField() {
            switch number {
            case 1 where reader.wireType == .lengthDelimited: typeURL = try reader.readString()
            case 2 where reader.wireType == .lengthDelimited: value = try reader.readBytes()
            default: try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        if !typeURL.isEmpty { writer.writeString(field: 1, typeURL) }
        if !value.isEmpty { writer.writeBytes(field: 2, value) }
    }
}

/// google.protobuf.Duration, exactly as encoded.
public struct ProtoDuration: ProtoCodable {
    public var seconds: Int64
    public var nanos: Int32

    public init(seconds: Int64 = 0, nanos: Int32 = 0) {
        self.seconds = seconds
        self.nanos = nanos
    }

    @available(iOS 16, macOS 13, tvOS 16, watchOS 9, *)
    public init(_ duration: Swift.Duration) {
        let (seconds, attoseconds) = duration.components
        let nanos = attoseconds / 1_000_000_000
        // Protobuf wants seconds and nanos with the same sign.
        if seconds < 0 && nanos > 0 {
            self.init(seconds: seconds + 1, nanos: Int32(nanos - 1_000_000_000))
        } else {
            self.init(seconds: seconds, nanos: Int32(nanos))
        }
    }

    @available(iOS 16, macOS 13, tvOS 16, watchOS 9, *)
    public var duration: Swift.Duration { .seconds(seconds) + .nanoseconds(nanos) }

    public init(protoReader reader: inout ProtoReader) throws {
        self.init()
        while let number = try reader.nextField() {
            switch number {
            case 1 where reader.wireType == .varint: seconds = try reader.readInt64()
            case 2 where reader.wireType == .varint: nanos = try reader.readInt32()
            default: try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        if seconds != 0 { writer.writeInt64(field: 1, seconds) }
        if nanos != 0 { writer.writeInt32(field: 2, nanos) }
    }
}

/// google.protobuf.Timestamp, exactly as encoded: seconds and nanoseconds since the Unix epoch.
public struct ProtoTimestamp: ProtoCodable {
    public var seconds: Int64
    public var nanos: Int32

    public init(seconds: Int64 = 0, nanos: Int32 = 0) {
        self.seconds = seconds
        self.nanos = nanos
    }

    public init(_ date: Date) {
        let interval = date.timeIntervalSince1970
        let seconds = interval.rounded(.down)
        self.init(seconds: Int64(seconds), nanos: Int32(((interval - seconds) * 1e9).rounded()))
    }

    public var date: Date { Date(timeIntervalSince1970: Double(seconds) + Double(nanos) / 1e9) }

    public init(protoReader reader: inout ProtoReader) throws {
        self.init()
        while let number = try reader.nextField() {
            switch number {
            case 1 where reader.wireType == .varint: seconds = try reader.readInt64()
            case 2 where reader.wireType == .varint: nanos = try reader.readInt32()
            default: try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        if seconds != 0 { writer.writeInt64(field: 1, seconds) }
        if nanos != 0 { writer.writeInt32(field: 2, nanos) }
    }
}

/// google.protobuf.Empty.
public struct ProtoEmpty: ProtoCodable {
    public init() {}

    public init(protoReader reader: inout ProtoReader) throws {
        while try reader.nextField() != nil { try reader.skipField() }
    }

    public func encode(to writer: inout ProtoWriter) {}
}

/// google.protobuf.NullValue.
public enum NullValue: Int32, ProtoEnum {
    case NULL_VALUE = 0
}

/// google.protobuf.Value. A google.protobuf.Struct is a `[String: ProtoValue]`, and a
/// google.protobuf.ListValue a `[ProtoValue]`.
public enum ProtoValue: ProtoCodable {
    case null
    case number(Double)
    case string(String)
    case bool(Bool)
    case structValue([String: ProtoValue])
    case list([ProtoValue])

    /// A Value with no kind set decodes as null.
    public init(protoReader reader: inout ProtoReader) throws {
        self = .null
        while let number = try reader.nextField() {
            switch number {
            case 1 where reader.wireType == .varint: _ = try reader.readVarint(); self = .null
            case 2 where reader.wireType == .fixed64: self = .number(try reader.readDouble())
            case 3 where reader.wireType == .lengthDelimited: self = .string(try reader.readString())
            case 4 where reader.wireType == .varint: self = .bool(try reader.readBool())
            case 5 where reader.wireType == .lengthDelimited: self = .structValue(try reader.readMessage([String: ProtoValue].self))
            case 6 where reader.wireType == .lengthDelimited: self = .list(try reader.readMessage([ProtoValue].self))
            default: try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        switch self {
        case .null: writer.writeInt32(field: 1, 0)
        case .number(let value): writer.writeDouble(field: 2, value)
        case .string(let value): writer.writeString(field: 3, value)
        case .bool(let value): writer.writeBool(field: 4, value)
        case .structValue(let value): writer.writeMessage(field: 5, value)
        case .list(let value): writer.writeMessage(field: 6, value)
        }
    }
}

extension Dictionary: ProtoCodable where Key == String, Value == ProtoValue {
    public init(protoReader reader: inout ProtoReader) throws {
        self.init()
        var unknown: [UInt8] = []
        while let number = try reader.nextField() {
            if number == 1 && reader.wireType == .lengthDelimited,
               let (key, value) = try reader.readMapEntry(
                   key: .lengthDelimited, { try $0.readString() }, default: "",
                   value: .lengthDelimited, { try $0.readMessage(ProtoValue.self) }, default: .null,
                   unknown: &unknown
               ) {
                self[key] = value
            } else {
                try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        writer.writeMap(field: 1, self, by: <, key: { $0.writeString(field: 1, $1) }, value: { $0.writeMessage(field: 2, $1) })
    }
}

extension Array: ProtoCodable where Element == ProtoValue {
    public init(protoReader reader: inout ProtoReader) throws {
        self.init()
        while let number = try reader.nextField() {
            if number == 1 && reader.wireType == .lengthDelimited {
                append(try reader.readMessage(ProtoValue.self))
            } else {
                try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        for value in self { writer.writeMessage(field: 1, value) }
    }
}

// ----- Wrappers ---------------------------------------------------------------------------------

/// A wrapper type (google.protobuf.Int32Value, ...): a message whose field 1 holds the value.
public protocol ProtoWrapped: ProtoCodable {
    static var wrapperWireType: WireType { get }
    static var zero: Self { get }
    static func readWrapped(_ reader: inout ProtoReader) throws -> Self
    func writeWrapped(_ writer: inout ProtoWriter)
    var isZero: Bool { get }
}

extension ProtoWrapped {
    public init(protoReader reader: inout ProtoReader) throws {
        self = Self.zero
        while let number = try reader.nextField() {
            if number == 1 && reader.wireType == Self.wrapperWireType {
                self = try Self.readWrapped(&reader)
            } else {
                try reader.skipField()
            }
        }
    }

    public func encode(to writer: inout ProtoWriter) {
        guard !isZero else { return }
        writer.writeTag(1, Self.wrapperWireType)
        writeWrapped(&writer)
    }
}

extension Double: ProtoWrapped {
    public static var wrapperWireType: WireType { .fixed64 }
    public static var zero: Double { 0 }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> Double { try reader.readDouble() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeDouble(self) }
    public var isZero: Bool { bitPattern == 0 }
}

extension Float: ProtoWrapped {
    public static var wrapperWireType: WireType { .fixed32 }
    public static var zero: Float { 0 }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> Float { try reader.readFloat() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeFloat(self) }
    public var isZero: Bool { bitPattern == 0 }
}

extension Int64: ProtoWrapped {
    public static var wrapperWireType: WireType { .varint }
    public static var zero: Int64 { 0 }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> Int64 { try reader.readInt64() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeInt64(self) }
    public var isZero: Bool { self == 0 }
}

extension UInt64: ProtoWrapped {
    public static var wrapperWireType: WireType { .varint }
    public static var zero: UInt64 { 0 }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> UInt64 { try reader.readUInt64() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeUInt64(self) }
    public var isZero: Bool { self == 0 }
}

extension Int32: ProtoWrapped {
    public static var wrapperWireType: WireType { .varint }
    public static var zero: Int32 { 0 }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> Int32 { try reader.readInt32() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeInt32(self) }
    public var isZero: Bool { self == 0 }
}

extension UInt32: ProtoWrapped {
    public static var wrapperWireType: WireType { .varint }
    public static var zero: UInt32 { 0 }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> UInt32 { try reader.readUInt32() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeUInt32(self) }
    public var isZero: Bool { self == 0 }
}

extension Bool: ProtoWrapped {
    public static var wrapperWireType: WireType { .varint }
    public static var zero: Bool { false }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> Bool { try reader.readBool() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeBool(self) }
    public var isZero: Bool { !self }
}

extension String: ProtoWrapped {
    public static var wrapperWireType: WireType { .lengthDelimited }
    public static var zero: String { "" }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> String { try reader.readString() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeString(self) }
    public var isZero: Bool { isEmpty }
}

extension Data: ProtoWrapped {
    public static var wrapperWireType: WireType { .lengthDelimited }
    public static var zero: Data { Data() }
    public static func readWrapped(_ reader: inout ProtoReader) throws -> Data { try reader.readBytes() }
    public func writeWrapped(_ writer: inout ProtoWriter) { writer.writeBytes(self) }
    public var isZero: Bool { isEmpty }
}
