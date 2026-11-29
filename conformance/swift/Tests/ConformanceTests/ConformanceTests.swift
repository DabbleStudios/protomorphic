import Foundation
import ProtoMorphic
import Testing

typealias Scalars = Protomorphic_Conformance_V1_Scalars
typealias Collections = Protomorphic_Conformance_V1_Collections
typealias Color = Protomorphic_Conformance_V1_Color
typealias WellKnownTypes = Protomorphic_Conformance_V1_WellKnownTypes
typealias Subset = Protomorphic_Conformance_V1_Subset
typealias Superset = Protomorphic_Conformance_V1_Superset
typealias ExplicitPresence = Protomorphic_Conformance_V1_ExplicitPresence
typealias ImplicitPresence = Protomorphic_Conformance_V1_ImplicitPresence
typealias Shape = Protomorphic_Conformance_Ui_V1_Shape
typealias RectangleShape = Protomorphic_Conformance_Ui_V1_RectangleShape
typealias ClipModifier = Protomorphic_Conformance_Ui_V1_ClipModifier
typealias Named = Protomorphic_Conformance_Ui_V1_Named
typealias Greeting = Protomorphic_Conformance_Ui_V1_Greeting
typealias Axes = Protomorphic_Conformance_Ui_V1_Axes
typealias Centered = Protomorphic_Conformance_Ui_V1_Centered
typealias Vertical = Protomorphic_Conformance_Ui_V1_Vertical
typealias Function = Protomorphic_Conformance_Ui_V1_Function
typealias Call = Protomorphic_Conformance_Ui_V1_Call
typealias Tagged = Protomorphic_Conformance_Ui_V1_Tagged
typealias UiExtensions = Protomorphic_Conformance_Ui_V1_UiExtensions
typealias RoundedCornerShape = Protomorphic_Conformance_Foundation_V1_RoundedCornerShape
typealias CircleShape = Protomorphic_Conformance_Foundation_V1_CircleShape
typealias Person = Protomorphic_Conformance_Foundation_V1_Person
typealias Square = Protomorphic_Conformance_Foundation_V1_Square
typealias Label = Protomorphic_Conformance_Foundation_V1_Label
typealias ShapesExtensions = Protomorphic_Conformance_Foundation_V1_ShapesExtensions

func data(_ hex: String) -> Data {
    Data(stride(from: 0, to: hex.count, by: 2).map {
        let start = hex.index(hex.startIndex, offsetBy: $0)
        return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
    })
}

func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

/// [value] encodes to [golden], and [golden] decodes back to [value].
func expectConforms<M: ProtoMessage>(_ golden: String, _ value: M, sourceLocation: SourceLocation = #_sourceLocation) throws {
    #expect(hex(value.serializedData()) == golden, "encoding", sourceLocation: sourceLocation)
    #expect(try M(serializedData: data(golden)) == value, "decoding", sourceLocation: sourceLocation)
}

/// The same goldens as the Kotlin ConformanceTest: `protoc --encode` (protobuf's reference encoder)
/// of the textprotos in src/test-data, so the Swift and Kotlin code are checked against protobuf
/// itself, and so against each other.
struct ConformanceTests {
    @Test func scalars() throws {
        try expectConforms(Goldens.ScalarsFull, Scalars(
            aDouble: 1.5,
            aFloat: -2.25,
            anInt64: -9_000_000_000,
            aUint64: 18_000_000_000_000_000_000,
            anInt32: -7,
            aFixed64: 1_234_567_890_123,
            aFixed32: 0x12345678,
            aBool: true,
            aString: "héllo",
            someBytes: data("0102ff"),
            aUint32: 4_000_000_000,
            anSfixed32: -42,
            anSfixed64: -4_200_000_000,
            anSint32: -300,
            anSint64: -3_000_000_000,
            optionalInt32: 0,
            color: .COLOR_GREEN
        ))
    }

    @Test func implicitPresenceSkipsDefaults() throws { try expectConforms(Goldens.ScalarsEmpty, Scalars()) }

    @Test func negativeZeroIsNotTheDefault() throws {
        try expectConforms(Goldens.NegativeZero, Scalars(aDouble: -0.0, aFloat: -0.0))
    }

    @Test func unknownEnumValuesArePreserved() throws {
        let decoded = try Scalars(serializedData: data(Goldens.UnknownEnum))
        #expect(decoded.anInt32 == 1)
        #expect(decoded.color == .COLOR_UNSPECIFIED)
        #expect(hex(decoded.serializedData()) == Goldens.UnknownEnum)
    }

    @Test func boolsReadEveryBitOfTheVarint() throws {
        #expect(try Scalars(serializedData: data("408080808010")).aBool)
    }

    @Test func mapEntryWithoutAValueHasTheDefaultMessage() throws {
        #expect(try Collections(serializedData: data("4a020807")).nestedById == [7: Collections.Nested()])
    }

    @Test func collections() throws {
        try expectConforms(Goldens.Collections, Collections(
            packedInt32: [1, -1, 300],
            packedDouble: [0.5, -0.5],
            packedSint64: [-1, 1],
            strings: ["a", ""],
            byteList: [data("00"), Data()],
            nestedList: [Collections.Nested(label: "x", level: .LEVEL_HIGH), Collections.Nested()],
            colors: [.COLOR_RED, .COLOR_GREEN],
            counts: ["k": 3],
            nestedById: [7: Collections.Nested(label: "seven")],
            nested: Collections.Nested(label: "n"),
            level: .LEVEL_HIGH,
            choice: .numberChoice(0)
        ))
    }

    @Test func oneofCases() throws {
        try expectConforms(Goldens.ChoiceText, Collections(choice: .text("hi")))
        try expectConforms(Goldens.ChoiceNested, Collections(choice: .nestedChoice(Collections.Nested(label: "c"))))
        try expectConforms(Goldens.ChoiceColor, Collections(choice: .colorChoice(.COLOR_RED)))
    }

    @Test func wellKnownTypes() throws {
        let value = WellKnownTypes(
            any: AnyMessage.pack(Subset(id: 5)),
            duration: ProtoDuration(seconds: 90, nanos: 5),
            timestamp: ProtoTimestamp(seconds: 1_700_000_000, nanos: 7),
            int32Value: 0,
            stringValue: "s",
            struct: ["a": .number(1)],
            value: .string("v"),
            values: ["b": .bool(true)]
        )
        #expect(hex(value.serializedData()) == Goldens.WellKnown)

        let decoded = try WellKnownTypes(serializedData: data(Goldens.WellKnown))
        #expect(try decoded.any?.unpack(Subset.self) == Subset(id: 5))
        #expect(decoded.duration == ProtoDuration(seconds: 90, nanos: 5))
        #expect(decoded.timestamp == ProtoTimestamp(seconds: 1_700_000_000, nanos: 7))
        #expect(decoded.int32Value == 0)
        #expect(decoded.stringValue == "s")
        #expect(decoded.struct == ["a": .number(1)])
        #expect(decoded.value == .string("v"))
        #expect(decoded.values == ["b": .bool(true)])
    }

    @Test func nullValue() throws { try expectConforms(Goldens.NullValueSet, WellKnownTypes(nullValue: .NULL_VALUE)) }

    @Test func unsetWellKnownTypesAreNotWritten() throws { try expectConforms(Goldens.WellKnownEmpty, WellKnownTypes()) }

    @Test func unknownFieldsSurviveAnOlderReader() throws {
        #expect(try Superset(serializedData: data(Goldens.Superset)) == Superset(id: 1, addedLater: "new", color: .COLOR_RED))

        // A reader built before fields 2 and 3 existed keeps them and writes them back unchanged.
        let subset = try Subset(serializedData: data(Goldens.Superset))
        #expect(subset.id == 1)
        #expect(!subset.unknownFields.isEmpty)
        #expect(hex(subset.serializedData()) == Goldens.Superset)
    }

    @Test func editionsExplicitPresenceWritesZeroValues() throws {
        try expectConforms(Goldens.Explicit, ExplicitPresence(
            count: 0, name: "", flag: false, packed: [1, 2], expanded: [3, 4], mode: .MODE_UNSPECIFIED, strict: .STRICT_TWO
        ))
        #expect(ExplicitPresence().serializedData().isEmpty)
    }

    @Test func editionsImplicitPresence() throws {
        try expectConforms(Goldens.Implicit, ImplicitPresence(count: 2, name: "n", ratio: 0.25, mode: .MODE_ON, explicitCount: 0))
        try expectConforms(Goldens.ImplicitZero, ImplicitPresence(explicitCount: 0))
    }

    @Test func interfaceImplementedByAnotherLibrary() throws {
        let viaFactory = ClipModifier(shape: .roundedCorner(RoundedCornerShape(radiusDp: 8)))
        let viaImplementation = ClipModifier(shape: RoundedCornerShape(radiusDp: 8).toShape())
        #expect(viaFactory == viaImplementation)
        try expectConforms(Goldens.ClipRounded, viaFactory)

        let shape = try #require(try ClipModifier(serializedData: data(Goldens.ClipRounded)).shape)
        #expect(shape.roundedCorner?.radiusDp == 8)
        #expect(shape.circle == nil)
        #expect(shape.rectangle == nil)
        #expect(shape.implementationNumber == ShapesExtensions.roundedCorner.number)
    }

    @Test func interfaceImplementedByItsOwnLibrary() throws {
        try expectConforms(Goldens.ClipRectangle, ClipModifier(shape: .rectangle(RectangleShape())))
    }

    @Test func anInterfaceHoldsOneImplementation() {
        let implementation: any Shape.Implementation = CircleShape()
        let shape = implementation.toShape()
        #expect(shape.circle == CircleShape())
        #expect(shape.roundedCorner == nil)
        #expect(shape.implementationNumber == 1001)
        #expect(Shape().implementationNumber == nil)
    }

    @Test func interfaceFieldsAreImplementedByEachImplementation() throws {
        let ada: any Named.Implementation = Person(age: 36, name: "Ada")
        #expect(ada.name == "Ada")
        try expectConforms(Goldens.NamedPerson, Greeting(who: ada.toNamed()))
        #expect(try Greeting(serializedData: data(Goldens.NamedPerson)).who?.person?.name == "Ada")
    }

    @Test func anInterfaceFieldSetOnTheInterfaceIsNotTheImplementation() throws {
        // Named { name: "x" } followed by its person extension: field 1 is the abstract `name`.
        let named = try Named(serializedData: data("0a0178") + Named.person(Person(name: "Ada")).serializedData())
        #expect(named.implementationNumber == ShapesExtensions.person.number)
        #expect(named.person?.name == "Ada")
    }

    @Test func scopedExtensionsImplementTwoInterfacesUnderOneName() throws {
        let axes = Axes(horizontal: Centered().toHorizontal(), vertical: Vertical.center(Centered()))
        try expectConforms(Goldens.Axes, axes)
        #expect(axes.horizontal?.implementationNumber == UiExtensions.Horizontal.center.number)
        #expect(UiExtensions.Vertical.center.name == "protomorphic.conformance.ui.v1.Vertical.center")
        #expect(try Axes(serializedData: data(Goldens.Axes)).vertical?.center == Centered())
    }

    @Test func abstractTypesAreBoundByEachImplementation() throws {
        func input<F: Function.Implementation>(_ function: F) -> F.Input? { function.input }
        let square = Square(input: Square.Input(x: 3))
        #expect(input(square)?.x == 3)
        try expectConforms(Goldens.SquareCall, Call(function: square.toFunction()))
        // A handler is typed by the implementation's own Input and Output.
        let run: (Square) -> Square.Output = { Square.Output(y: $0.input!.x * $0.input!.x) }
        let decoded = try #require(try Call(serializedData: data(Goldens.SquareCall)).function?.square)
        #expect(run(decoded).y == 9)
    }

    @Test func fieldsAreReadAndWrittenByPath() throws {
        let square = Square(input: Square.Input(x: 3)).serializedData()
        let x = try #require(try ProtoFields.read(square, Square.self, ["input", "x"]))
        let output = try ProtoFields.write(Square.Output().serializedData(), Square.Output.self, ["y"], x)
        #expect(try Square.Output(serializedData: output) == Square.Output(y: 3))
        // Writing merges into an existing message: the other fields stay.
        let y = try #require(try ProtoFields.read(output, Square.Output.self, ["y"]))
        let rewritten = try ProtoFields.write(square, Square.self, ["input", "x"], y)
        #expect(try Square(serializedData: rewritten) == Square(input: Square.Input(x: 3)))
        #expect(try ProtoFields.read(Square().serializedData(), Square.self, ["input", "x"]) == nil)
    }

    @Test func repeatedMessageFieldsMerge() throws {
        let first = Collections(nested: Collections.Nested(label: "a"), choice: .nestedChoice(Collections.Nested(label: "b")))
        let second = Collections(nested: Collections.Nested(level: .LEVEL_HIGH), choice: .nestedChoice(Collections.Nested(level: .LEVEL_HIGH)))
        let decoded = try Collections(serializedData: first.serializedData() + second.serializedData())
        #expect(decoded.nested == Collections.Nested(label: "a", level: .LEVEL_HIGH))
        #expect(decoded.choice == .nestedChoice(Collections.Nested(label: "b", level: .LEVEL_HIGH)))
    }

    @Test func writingAFieldChecksItsType() {
        let text = ProtoFields.Value.lengthDelimited(Data("x".utf8))
        #expect(throws: ProtoFields.PathError.self) { try ProtoFields.write(Square().serializedData(), Square.self, ["input", "x"], text) }
        #expect(throws: ProtoFields.PathError.self) { try ProtoFields.write(Collections().serializedData(), Collections.self, ["strings"], text) }
    }

    @Test func extensionOfARegularMessage() throws {
        try expectConforms(Goldens.Tagged, Tagged(id: 3).withLabel(Label(text: "t")))
        #expect(Tagged(id: 3).withLabel(Label(text: "a")).withLabel(Label(text: "b")).label == Label(text: "b"))
        #expect(Tagged(id: 3).label == nil)
    }

    @Test func messageFieldsKeepValueSemantics() {
        var outer = Greeting(who: Person(name: "a").toNamed())
        let copy = outer
        outer.who = Person(name: "b").toNamed()
        #expect(copy.who?.person?.name == "a")
        #expect(outer.who?.person?.name == "b")
    }

    @Test func malformedInputFailsToDecode() {
        #expect(throws: ProtoDecodingError.self) { try Scalars(serializedData: data("0a05")) }
        #expect(throws: ProtoDecodingError.self) { try Scalars(serializedData: data("00")) }
        #expect(throws: ProtoDecodingError.self) { try Scalars(serializedData: data("08ffffffffffffffffffff01")) }
    }
}
