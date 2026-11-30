package studio.dabble.protomorphic.swift

import studio.dabble.protomorphic.rules.Protoc
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GeneratorTest {
    private val foundation = "foundation/shapes.proto" to Protoc.file(
        "test.foundation",
        "${Protoc.library("foundation", 1000, 1999, "ui")}\nmessage Circle {}\nextend test.ui.Shape { Circle circle = 1000; }",
        "ui/ui.proto",
    )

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
