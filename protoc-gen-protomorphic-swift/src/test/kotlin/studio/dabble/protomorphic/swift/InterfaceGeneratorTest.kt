package studio.dabble.protomorphic.swift

import com.google.protobuf.compiler.PluginProtos.CodeGeneratorResponse
import studio.dabble.protomorphic.rules.Protoc
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * Interfaces as Swift types: an interface message is a protocol, an implementation is a struct
 * conforming to it with its full proto name as `static id`, and a field of an interface type holds
 * the implementation itself as an existential (`any Protocol`). Abstract types are associated
 * types, since a Swift protocol can't take generic parameters.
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
    fun interfaceIsAProtocol() {
        val ui = generate(Protoc.request(mapOf(ui))).file("ui_ui.swift")
        assertTrue("public protocol Test_Ui_Component: ProtoMorphic.Implementation {" in ui, ui)
        assertTrue("var testTag: Swift.String? { get }" in ui, ui)
        assertFalse("public struct Test_Ui_Component" in ui, "an interface has no wrapper struct")
        assertFalse("implementationNumber" in ui, ui)
    }

    @Test
    fun abstractTypesAreAssociatedTypes() {
        val ui = generate(Protoc.request(mapOf(ui))).file("ui_ui.swift")
        assertTrue("public protocol Test_Ui_Action: ProtoMorphic.Implementation {" in ui, ui)
        assertTrue("associatedtype Input: ProtoMorphic.ProtoMessage" in ui, ui)
        assertTrue("associatedtype Output: ProtoMorphic.ProtoMessage" in ui, ui)
        assertTrue("var input: Input? { get }" in ui, ui)
        assertFalse("public struct Input" in ui, "abstract types are not generated")
    }

    @Test
    fun implementationConformsWithItsFullNameAsId() {
        val layout = generate(Protoc.request(mapOf(ui, layout))).file("foundation_layout.swift")
        assertTrue("public struct Test_Foundation_Row: ProtoMorphic.ProtoMessage, Test_Ui_Component {" in layout, layout)
        assertTrue("public static let id = \"test.foundation.Row\"" in layout, layout)
        assertFalse("func toComponent()" in layout, "an implementation is already a Component")
    }

    @Test
    fun implementationBindsTheAbstractTypesToItsOwn() {
        val navigation = generate(Protoc.request(mapOf(ui, navigation))).file("navigation_navigation.swift")
        assertTrue("public struct Test_Navigation_Push: ProtoMorphic.ProtoMessage, Test_Ui_Action {" in navigation, navigation)
        assertTrue("public struct Input: ProtoMorphic.ProtoMessage {" in navigation, navigation)
        assertTrue("public var input: Input?" in navigation, navigation)
        assertTrue("public static let id = \"test.navigation.Push\"" in navigation, navigation)
    }

    @Test
    fun interfaceFieldsHoldImplementations() {
        val response = generate(Protoc.request(mapOf(ui, layout, navigation)))
        val layout = response.file("foundation_layout.swift")
        assertTrue("public var children: [any Test_Ui_Component]" in layout, layout)
        assertTrue("public var onClick: (any Test_Ui_Action)?" in layout, layout)
        val navigation = response.file("navigation_navigation.swift")
        assertTrue("public var onError: (any Test_Ui_Action)?" in navigation, navigation)
        assertTrue("public var destinations: [any Test_Ui_Component]" in navigation, navigation)
    }

    @Test
    fun eachFileListsTheImplementationsItAdds() {
        val navigation = generate(Protoc.request(mapOf(ui, navigation))).file("navigation_navigation.swift")
        assertTrue("public enum Test_Navigation_NavigationImplementations {" in navigation, navigation)
        assertTrue(
            "ProtoMorphic.ImplementationAdapter(interfaceName: \"test.ui.Action\", id: Test_Navigation_Push.id, number: 3000, type: Test_Navigation_Push.self)" in navigation,
            navigation,
        )
        assertTrue(
            "ProtoMorphic.ImplementationAdapter(interfaceName: \"test.ui.Component\", id: Test_Navigation_NavigationStack.id, number: 3001, type: Test_Navigation_NavigationStack.self)" in navigation,
            navigation,
        )
    }
}
