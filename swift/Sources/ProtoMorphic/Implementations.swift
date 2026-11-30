import Foundation

/// A value of a protomorphic interface: a generated implementation, or an interface's `_Unknown` for
/// an implementation the client has no adapter for.
public protocol Implementation: Sendable {
    /// The implementation's full proto name, e.g. "example.foundation.v1.RoundedCornerShape"; empty for an `_Unknown`.
    static var id: String { get }
}

/// The message an `_Unknown` binds each abstract type to, since it knows none of them.
public struct UnknownMessage: ProtoMessage {
    public static let protoMessageName = "protomorphic.UnknownMessage"
    public static let protoFields: [String: ProtoField] = [:]

    public var unknownFields = Data()

    public init() {}

    public init(protoReader reader: inout ProtoReader) throws {
        var unknown: [UInt8] = []
        while try reader.nextField() != nil { try reader.skipField(into: &unknown) }
        unknownFields = Data(unknown)
    }

    public func encode(to writer: inout ProtoWriter) {
        writer.writeRaw(unknownFields)
    }
}

/// The implementations this client can decode, by interface. A library's generated
/// `<File>Extensions.all` lists its implementations; register them before decoding, e.g. at launch:
///
/// ```
/// Implementations.register(Foundation_ShapesExtensions.all)
/// ```
///
/// An implementation that isn't registered decodes as its interface's `_Unknown`.
public enum Implementations {
    private final class Registry: @unchecked Sendable {
        let lock = NSLock()
        var byNumber: [String: [Int: any AnyProtoExtension]] = [:]
        var byID: [String: [String: any AnyProtoExtension]] = [:]
    }

    private static let registry = Registry()

    /// Registers `extensions`; extensions of messages that aren't interfaces are ignored when decoding.
    public static func register(_ extensions: [any AnyProtoExtension]) {
        registry.lock.lock()
        defer { registry.lock.unlock() }
        for ext in extensions {
            registry.byNumber[ext.extendee, default: [:]][ext.number] = ext
            if let id = ext.valueMessageName { registry.byID[ext.extendee, default: [:]][id] = ext }
        }
    }

    static func `extension`(of interfaceName: String, number: Int) -> (any AnyProtoExtension)? {
        registry.lock.lock()
        defer { registry.lock.unlock() }
        return registry.byNumber[interfaceName]?[number]
    }

    static func `extension`(of interfaceName: String, id: String) -> (any AnyProtoExtension)? {
        registry.lock.lock()
        defer { registry.lock.unlock() }
        return registry.byID[interfaceName]?[id]
    }
}

extension ProtoReader {
    /// Reads an interface value: a message holding one field, the implementation under its extension
    /// number. A number that isn't registered reads as `unknown(number, bytes)`.
    public mutating func readImplementation<T>(of interfaceName: String, unknown: (Int, Data) -> T) throws -> T {
        var reader = try nested()
        return try reader.readImplementationBody(of: interfaceName, unknown: unknown)
    }

    /// Protobuf merges a repeated occurrence of a singular message field into the earlier one.
    public mutating func readImplementation<T>(of interfaceName: String, merging previous: T?, unknown: (Int, Data) -> T) throws -> T {
        guard let previous = previous as? any Implementation else { return try readImplementation(of: interfaceName, unknown: unknown) }
        var writer = ProtoWriter()
        writer.writeImplementationBody(of: interfaceName, previous)
        var reader = ProtoReader(writer.data + (try readBytes()))
        return try reader.readImplementationBody(of: interfaceName, unknown: unknown)
    }

    private mutating func readImplementationBody<T>(of interfaceName: String, unknown: (Int, Data) -> T) throws -> T {
        var known: T?
        var first: (Int, Data)?
        while let number = try nextField() {
            if wireType == .lengthDelimited, let ext = Implementations.extension(of: interfaceName, number: number) {
                known = try ext.readValue(&self) as? T
            } else if first == nil, wireType == .lengthDelimited {
                first = (number, try readBytes())
            } else {
                // Other fields, e.g. an abstract field set on the interface itself, are skipped.
                try skipField()
            }
        }
        return known ?? first.map { unknown($0.0, $0.1) } ?? unknown(0, Data())
    }
}

extension ProtoWriter {
    /// Writes an interface value under `field`. An `_Unknown` writes an empty value: a client never
    /// sends back an implementation it couldn't read.
    public mutating func writeImplementation(field: Int, of interfaceName: String, _ value: any Implementation) {
        var body = ProtoWriter()
        body.writeImplementationBody(of: interfaceName, value)
        writeBytes(field: field, body.data)
    }

    fileprivate mutating func writeImplementationBody(of interfaceName: String, _ value: any Implementation) {
        guard let ext = Implementations.extension(of: interfaceName, id: type(of: value).id) else { return }
        ext.writeValue(value, to: &self)
    }
}
