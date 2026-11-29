import Foundation
import Testing
@testable import ProtoMorphic

struct WireFormatTests {
    private func encoded(_ write: (inout ProtoWriter) -> Void) -> [UInt8] {
        var writer = ProtoWriter()
        write(&writer)
        return writer.bytes
    }

    @Test func varintsAndZigZag() throws {
        #expect(encoded { $0.writeUInt64(300) } == [0xAC, 0x02])
        #expect(encoded { $0.writeInt32(-1) } == [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01])
        #expect(encoded { $0.writeSInt32(-1) } == [0x01])
        #expect(encoded { $0.writeSInt64(Int64.min) } == [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01])

        var reader = ProtoReader(Data(encoded { $0.writeSInt64(-5); $0.writeInt32(-7); $0.writeFixed32(9) }))
        #expect(try reader.readSInt64() == -5)
        #expect(try reader.readInt32() == -7)
        #expect(try reader.readFixed32() == 9)
    }

    @Test func groupsAreSkippedAndKeptAsUnknownFields() throws {
        // Field 1 is a group holding field 2 = 1, then field 3 = 4.
        let bytes: [UInt8] = [0x0B, 0x10, 0x01, 0x0C, 0x18, 0x04]
        var reader = ProtoReader(Data(bytes))
        var unknown: [UInt8] = []
        #expect(try reader.nextField() == 1)
        try reader.skipField(into: &unknown)
        #expect(unknown == [0x0B, 0x10, 0x01, 0x0C])
        #expect(try reader.nextField() == 3)
        #expect(try reader.readInt32() == 4)
        #expect(try reader.nextField() == nil)
    }

    @Test func deepNestingFailsInsteadOfOverflowing() throws {
        func nested(_ depth: Int) -> ProtoValue { depth == 0 ? .null : .list([nested(depth - 1)]) }
        // Each level is a Value holding a ListValue: two messages.
        let shallow = nested(ProtoReader.recursionLimit / 2 - 1)
        #expect(try ProtoValue(serializedData: shallow.serializedData()) == shallow)
        #expect(throws: ProtoDecodingError.self) { try ProtoValue(serializedData: nested(ProtoReader.recursionLimit).serializedData()) }
    }

    @Test func extensionsTravelInUnknownFields() {
        let label = ProtoExtension(extendee: "test.Tagged", number: 100, name: "test.label", codec: ProtoCodecs.string)
        let other = ProtoExtension(extendee: "test.Tagged", number: 101, name: "test.other", codec: ProtoCodecs.int32)
        var fields = ProtoExtensions.set(Data(), other, 5)
        fields = ProtoExtensions.set(fields, label, "a")
        fields = ProtoExtensions.set(fields, label, "b")
        #expect(ProtoExtensions.get(fields, label) == "b")
        #expect(ProtoExtensions.get(fields, other) == 5)
        #expect(ProtoExtensions.firstNumber(fields) == 101)
        #expect(ProtoExtensions.firstNumber(fields, skipping: [101]) == 100)
        #expect(ProtoExtensions.get(ProtoExtensions.only(label, "c"), other) == nil)
    }

    @Test func durationsKeepSecondsAndNanosOfTheSameSign() {
        #expect(ProtoDuration(.milliseconds(-1500)) == ProtoDuration(seconds: -1, nanos: -500_000_000))
        #expect(ProtoDuration(seconds: -1, nanos: -500_000_000).duration == .milliseconds(-1500))
    }
}
