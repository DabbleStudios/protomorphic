package studio.dabble.protomorphic.kotlin

import studio.dabble.protomorphic.rules.Protoc
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class GeneratorTest {

    @Test
    fun onlyRequestedFilesAreGenerated() {
        val foundation = "foundation/shapes.proto" to Protoc.file(
            "test.foundation",
            "${Protoc.library("foundation", 1000, 1999, "ui")}\nmessage Circle {}\nextend test.ui.Shape { Circle circle = 1000; }",
            "ui/ui.proto",
        )
        val response = generate(Protoc.request(mapOf(Protoc.ui, foundation), toGenerate = listOf("foundation/shapes.proto")))
        assertEquals("", response.error)
        assertEquals(listOf("test/foundation/Shapes.kt"), response.fileList.map { it.name })
        assertFalse(response.fileList.single().content.contains("data class Shape("))
    }
}
