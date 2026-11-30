package studio.dabble.protomorphic.kotlin

import com.google.protobuf.compiler.PluginProtos.CodeGeneratorResponse
import studio.dabble.protomorphic.rules.Protoc
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * Interfaces as Kotlin types: an interface message is a Kotlin interface, an implementation is a
 * class implementing it with its full proto name as `id`, and a field of an interface type holds
 * the implementation itself. No wrapper class, `toX()` or `implementationNumber`.
 */
class InterfaceGeneratorTest {

    private val ui = "ui/ui.proto" to Protoc.file(
        "test.ui",
        """
        ${Protoc.library("ui", 1, 999)}
        message Component {
          option (protomorphic.interface) = true;
          string test_tag = 1;
          extensions 100 to max;
        }
        message Action {
          option (protomorphic.interface) = true;
          message Input {}
          message Output {}
          Input input = 1;
          extensions 100 to max;
        }
        """,
    )

    private val layout = "foundation/layout.proto" to Protoc.file(
        "test.foundation",
        """
        ${Protoc.library("foundation", 1000, 1999, "ui")}
        message Row {
          string test_tag = 1;
          repeated test.ui.Component children = 2;
          test.ui.Action on_click = 3;
        }
        extend test.ui.Component { Row row = 1000; }
        """,
        "ui/ui.proto",
    )

    private val navigation = "navigation/navigation.proto" to Protoc.file(
        "test.navigation",
        """
        ${Protoc.library("navigation", 3000, 3999, "ui")}
        message Push {
          message Input {
            string destination = 1;
            test.ui.Action on_error = 2;
          }
          message Output {}
          Input input = 1;
        }
        extend test.ui.Action { Push push = 3000; }
        message NavigationStack {
          string test_tag = 1;
          repeated test.ui.Component destinations = 2;
        }
        extend test.ui.Component { NavigationStack navigation_stack = 3001; }
        """,
        "ui/ui.proto",
    )

    private fun CodeGeneratorResponse.file(name: String): String {
        assertEquals("", error)
        return fileList.single { it.name == name }.content
    }

    @Test
    fun interfaceIsAKotlinInterface() {
        val ui = generate(Protoc.request(mapOf(ui))).file("test/ui/Ui.kt")
        assertTrue("public interface Component : studio.dabble.protomorphic.Implementation {" in ui, ui)
        assertTrue("public val testTag: kotlin.String?" in ui, ui)
        assertFalse("data class Component(" in ui, "an interface has no wrapper class")
        assertFalse("implementationNumber" in ui, ui)
        assertFalse("interface Implementation" in ui, "the interface itself is the type implementations implement")
    }

    @Test
    fun abstractTypesAreTypeParametersOfTheInterface() {
        val ui = generate(Protoc.request(mapOf(ui))).file("test/ui/Ui.kt")
        assertTrue("public interface Action<Input : kotlin.Any, Output : kotlin.Any> : studio.dabble.protomorphic.Implementation {" in ui, ui)
        assertTrue("public val input: Input?" in ui, ui)
        assertFalse("data class Input(" in ui, "abstract types are not generated")
    }

    @Test
    fun implementationImplementsTheInterfaceWithItsFullNameAsId() {
        val layout = generate(Protoc.request(mapOf(ui, layout))).file("test/foundation/Layout.kt")
        assertTrue("public data class Row(" in layout, layout)
        assertTrue(") : test.ui.Component {" in layout, layout)
        assertTrue("override val testTag: kotlin.String? = null," in layout, layout)
        assertTrue("public const val ID: kotlin.String = \"test.foundation.Row\"" in layout, layout)
        assertTrue("override val id: kotlin.String get() = ID" in layout, layout)
        assertFalse("fun toComponent()" in layout, "an implementation is already a Component")
    }

    @Test
    fun implementationBindsTheAbstractTypesToItsOwn() {
        val navigation = generate(Protoc.request(mapOf(ui, navigation))).file("test/navigation/Navigation.kt")
        assertTrue(") : test.ui.Action<test.navigation.Push.Input, test.navigation.Push.Output> {" in navigation, navigation)
        assertTrue("override val input: test.navigation.Push.Input? = null," in navigation, navigation)
        assertTrue("public const val ID: kotlin.String = \"test.navigation.Push\"" in navigation, navigation)
    }

    @Test
    fun interfaceFieldsHoldImplementations() {
        val response = generate(Protoc.request(mapOf(ui, layout, navigation)))
        val layout = response.file("test/foundation/Layout.kt")
        assertTrue("public val children: kotlin.collections.List<test.ui.Component> = kotlin.collections.emptyList()," in layout, layout)
        assertTrue("public val onClick: test.ui.Action<*, *>? = null," in layout, layout)
        val navigation = response.file("test/navigation/Navigation.kt")
        assertTrue("public val onError: test.ui.Action<*, *>? = null," in navigation, navigation)
        assertTrue("public val destinations: kotlin.collections.List<test.ui.Component> = kotlin.collections.emptyList()," in navigation, navigation)
    }

    @Test
    fun eachFileListsTheImplementationsItAdds() {
        val navigation = generate(Protoc.request(mapOf(ui, navigation))).file("test/navigation/Navigation.kt")
        assertTrue("public object NavigationImplementations {" in navigation, navigation)
        assertTrue(
            "interfaceName = \"test.ui.Action\", id = test.navigation.Push.ID, number = 3000, adapter = test.navigation.Push.ADAPTER," in navigation,
            navigation,
        )
        assertTrue(
            "interfaceName = \"test.ui.Component\", id = test.navigation.NavigationStack.ID, number = 3001, adapter = test.navigation.NavigationStack.ADAPTER," in navigation,
            navigation,
        )
    }
}
