import Foundation

/// How one value of a type is read and written.
public struct ProtoCodec<Value: Sendable>: Sendable {
    public let wireType: WireType
    private let read: @Sendable (inout ProtoReader) throws -> Value
    private let write: @Sendable (inout ProtoWriter, Value) -> Void

    public init(
        _ wireType: WireType,
        read: @escaping @Sendable (inout ProtoReader) throws -> Value,
        write: @escaping @Sendable (inout ProtoWriter, Value) -> Void
    ) {
        self.wireType = wireType
        self.read = read
        self.write = write
    }

    public func read(_ reader: inout ProtoReader) throws -> Value { try read(&reader) }

    public func write(_ value: Value, to writer: inout ProtoWriter) { write(&writer, value) }
}

/// The codecs of every field type.
public enum ProtoCodecs {
    public static let double = ProtoCodec<Double>(.fixed64, read: { try $0.readDouble() }, write: { $0.writeDouble($1) })
    public static let float = ProtoCodec<Float>(.fixed32, read: { try $0.readFloat() }, write: { $0.writeFloat($1) })
    public static let int64 = ProtoCodec<Int64>(.varint, read: { try $0.readInt64() }, write: { $0.writeInt64($1) })
    public static let uint64 = ProtoCodec<UInt64>(.varint, read: { try $0.readUInt64() }, write: { $0.writeUInt64($1) })
    public static let int32 = ProtoCodec<Int32>(.varint, read: { try $0.readInt32() }, write: { $0.writeInt32($1) })
    public static let uint32 = ProtoCodec<UInt32>(.varint, read: { try $0.readUInt32() }, write: { $0.writeUInt32($1) })
    public static let sint32 = ProtoCodec<Int32>(.varint, read: { try $0.readSInt32() }, write: { $0.writeSInt32($1) })
    public static let sint64 = ProtoCodec<Int64>(.varint, read: { try $0.readSInt64() }, write: { $0.writeSInt64($1) })
    public static let fixed32 = ProtoCodec<UInt32>(.fixed32, read: { try $0.readFixed32() }, write: { $0.writeFixed32($1) })
    public static let fixed64 = ProtoCodec<UInt64>(.fixed64, read: { try $0.readFixed64() }, write: { $0.writeFixed64($1) })
    public static let sfixed32 = ProtoCodec<Int32>(.fixed32, read: { try $0.readSFixed32() }, write: { $0.writeSFixed32($1) })
    public static let sfixed64 = ProtoCodec<Int64>(.fixed64, read: { try $0.readSFixed64() }, write: { $0.writeSFixed64($1) })
    public static let bool = ProtoCodec<Bool>(.varint, read: { try $0.readBool() }, write: { $0.writeBool($1) })
    public static let string = ProtoCodec<String>(.lengthDelimited, read: { try $0.readString() }, write: { $0.writeString($1) })
    public static let bytes = ProtoCodec<Data>(.lengthDelimited, read: { try $0.readBytes() }, write: { $0.writeBytes($1) })

    public static func message<M: ProtoCodable>(_ type: M.Type) -> ProtoCodec<M> {
        ProtoCodec(.lengthDelimited, read: { try $0.readMessage(M.self) }, write: { $0.writeMessage($1) })
    }

    /// A value this client does not know fails to read.
    public static func enumeration<E: ProtoEnum>(_ type: E.Type) -> ProtoCodec<E> {
        ProtoCodec(.varint, read: { reader in
            let raw = try reader.readInt32()
            guard let value = E(rawValue: raw) else { throw ProtoDecodingError("\(E.self) has no value \(raw)") }
            return value
        }, write: { $0.writeEnum($1) })
    }
}

/// A [ProtoExtension] of any value type, e.g. for registries keyed by extension.
public protocol AnyProtoExtension: Sendable {
    /// Fully-qualified proto name of the extended message, e.g. "example.ui.v1.Shape".
    var extendee: String { get }
    /// The extension's field number.
    var number: Int { get }
    /// Fully-qualified proto name of the extension field, e.g. "example.foundation.v1.rounded_corner".
    var name: String { get }
    /// Fully-qualified proto name of the value's message type, when the value is a generated message.
    var valueMessageName: String? { get }
    /// Reads one value, for readers that only know the extension's number.
    func readValue(_ reader: inout ProtoReader) throws -> Any
    /// Writes `value` with this extension's tag, when it is of the extension's value type.
    func writeValue(_ value: Any, to writer: inout ProtoWriter)
}

/// One protobuf extension: field [number] of the message [extendee], holding a `Value`.
///
/// protoc-gen-protomorphic-swift generates one of these per `extend` field, next to typed
/// accessors that use it.
public struct ProtoExtension<Value: Sendable>: AnyProtoExtension, CustomStringConvertible {
    public let extendee: String
    public let number: Int
    public let name: String
    public let codec: ProtoCodec<Value>

    public init(extendee: String, number: Int, name: String, codec: ProtoCodec<Value>) {
        self.extendee = extendee
        self.number = number
        self.name = name
        self.codec = codec
    }

    public var description: String { "ProtoExtension(\(name) = \(number) on \(extendee))" }

    public var valueMessageName: String? { (Value.self as? any ProtoMessage.Type)?.protoMessageName }

    public func readValue(_ reader: inout ProtoReader) throws -> Any { try codec.read(&reader) }

    public func writeValue(_ value: Any, to writer: inout ProtoWriter) {
        guard let value = value as? Value else { return }
        writer.writeTag(number, codec.wireType)
        codec.write(value, to: &writer)
    }
}

/// Reads and writes extension fields, which travel in a message's `unknownFields`.
///
/// A generated type never knows the extensions other libraries declare on it; the extending
/// library's generated accessors call these functions with their own [ProtoExtension].
public enum ProtoExtensions {
    /// The value of [ext] in [unknownFields] (the last occurrence wins), or nil.
    public static func get<V>(_ unknownFields: Data, _ ext: ProtoExtension<V>) -> V? {
        guard !unknownFields.isEmpty else { return nil }
        var reader = ProtoReader(unknownFields)
        var result: V?
        do {
            while let number = try reader.nextField() {
                if number == ext.number && reader.wireType == ext.codec.wireType {
                    result = try ext.codec.read(&reader)
                } else {
                    try reader.skipField()
                }
            }
        } catch {
            return nil
        }
        return result
    }

    /// [unknownFields] with [ext] set to [value], replacing any previous occurrence.
    public static func set<V>(_ unknownFields: Data, _ ext: ProtoExtension<V>, _ value: V) -> Data {
        var kept: [UInt8] = []
        var reader = ProtoReader(unknownFields)
        while let number = try? reader.nextField() {
            if number == ext.number { try? reader.skipField() } else { try? reader.skipField(into: &kept) }
        }
        var writer = ProtoWriter()
        writer.writeRaw(Data(kept))
        encode(&writer, ext, value)
        return writer.data
    }

    /// The `unknownFields` of an interface message (whose own fields are abstract) holding only
    /// [ext] set to [value]. Setting one implementation replaces any other.
    public static func only<V>(_ ext: ProtoExtension<V>, _ value: V) -> Data {
        var writer = ProtoWriter()
        encode(&writer, ext, value)
        return writer.data
    }

    /// The first field number not in [skipped]: an interface skips its abstract fields' numbers.
    public static func firstNumber(_ unknownFields: Data, skipping skipped: Set<Int> = []) -> Int? {
        var reader = ProtoReader(unknownFields)
        while let number = try? reader.nextField() {
            if !skipped.contains(number) { return number }
            guard (try? reader.skipField()) != nil else { return nil }
        }
        return nil
    }

    private static func encode<V>(_ writer: inout ProtoWriter, _ ext: ProtoExtension<V>, _ value: V) {
        writer.writeTag(ext.number, ext.codec.wireType)
        ext.codec.write(value, to: &writer)
    }
}
