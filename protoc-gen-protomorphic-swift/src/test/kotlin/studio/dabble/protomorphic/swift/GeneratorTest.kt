package studio.dabble.protomorphic.swift

import studio.dabble.protomorphic.rules.Protoc
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class GeneratorTest {
    private val foundation = "foundation/shapes.proto" to Protoc.file(
        "test.foundation",
        "${Protoc.library("foundation", 1000, 1999, "ui")}\nmessage Circle {}\nextend test.ui.Shape { Circle circle = 1000; }",
        "ui/ui.proto",
    )

    @Test
    fun validSchemaGenerates() {
        val response = generate(Protoc.request(mapOf(Protoc.ui, foundation)))
        assertEquals("", response.error)
        val shapes = response.fileList.single { it.name == "foundation_shapes.swift" }.content
        assertTrue("public struct Test_Foundation_Circle: ProtoMorphic.ProtoMessage, Test_Ui_Shape.Implementation {" in shapes, shapes)
        assertTrue("public static func circle(_ value: Test_Foundation_Circle) -> Test_Ui_Shape {" in shapes, shapes)
        assertTrue("public var circle: Test_Foundation_Circle? {" in shapes, shapes)
    }

    @Test
    fun onlyRequestedFilesAreGenerated() {
        val response = generate(Protoc.request(mapOf(Protoc.ui, foundation), toGenerate = listOf("foundation/shapes.proto")))
        assertEquals("", response.error)
        assertEquals(listOf("foundation_shapes.swift"), response.fileList.map { it.name })
    }

    @Test
    fun swiftPrefixNamesTheTypes() {
        val file = "x/x.proto" to Protoc.file(
            "test.x",
            "${Protoc.library("x", 1, 999)}\noption swift_prefix = \"X\";\nmessage Thing { message Part {} Part part = 1; }",
        )
        val response = generate(Protoc.request(mapOf(file)))
        assertEquals("", response.error)
        val content = response.fileList.single().content
        assertTrue("public struct XThing: ProtoMorphic.ProtoMessage {" in content, content)
        assertTrue("public var part: XThing.Part? {" in content, content)
    }

    @Test
    fun interfaceFieldsAndAbstractTypesBecomeProtocolRequirements() {
        val ui = "ui/ui.proto" to Protoc.file(
            "test.ui",
            """
            ${Protoc.library("ui", 1, 999)}
            message Fn {
              option (protomorphic.interface) = true;
              message Input {}
              message Output {}
              Input input = 1;
              string name = 2;
              extensions 100 to max;
            }
            """,
        )
        val square = "foundation/square.proto" to Protoc.file(
            "test.foundation",
            "${Protoc.library("foundation", 1000, 1999, "ui")}\nmessage Square { message Input { int32 x = 1; } message Output { int32 y = 1; } Input input = 1; string name = 2; }\nextend test.ui.Fn { Square square = 1000; }",
            "ui/ui.proto",
        )
        val response = generate(Protoc.request(mapOf(ui, square)))
        assertEquals("", response.error)
        val fn = response.fileList.single { it.name == "ui_ui.swift" }.content
        assertTrue("associatedtype Input: ProtoMorphic.ProtoMessage" in fn, fn)
        assertTrue("var input: Input? { get }" in fn, fn)
        assertTrue("var name: Swift.String? { get }" in fn, fn)
        assertTrue("firstNumber(unknownFields, skipping: [1, 2])" in fn, fn)
        assertFalse("public struct Input" in fn, "abstract types are not generated")
        val generated = response.fileList.single { it.name == "foundation_square.swift" }.content
        assertTrue("public struct Input: ProtoMorphic.ProtoMessage {" in generated, generated)
        assertTrue("public func toFn() -> Test_Ui_Fn {" in generated, generated)
    }

    @Test
    fun sameNamedAccessorsOnOneTypeFail() {
        val other = "other/other.proto" to Protoc.file(
            "test.other",
            "${Protoc.library("other", 2000, 2999, "ui")}\nmessage Circle {}\nextend test.ui.Shape { Circle circle = 2000; }",
            "ui/ui.proto",
        )
        val response = generate(Protoc.request(mapOf(Protoc.ui, foundation, other)))
        assertTrue("Swift accessors would clash" in response.error, response.error)
    }
}
