package studio.dabble.protomorphic.gradle

import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.Property

/** The `protomorphic { }` block. */
abstract class ProtomorphicExtension {
    /** This module's proto root; every .proto file under it is generated. Default: `src/commonMain/proto`. */
    abstract val sourceDir: DirectoryProperty

    /** Proto roots of dependencies, read for imports but not generated. */
    abstract val includes: ConfigurableFileCollection

    /**
     * Where `generateProtomorphicSwift` writes Swift for this module's protos, for a Swift package
     * target that depends on the ProtoMorphic Swift package. The task replaces the directory's
     * contents, so give it one of its own. Default: `build/generated/protomorphic-swift`.
     */
    abstract val swiftOutputDir: DirectoryProperty

    /**
     * Uses the `:protoc-gen-protomorphic-kotlin`, `:protoc-gen-protomorphic-swift` and `:runtime` projects of this build instead of the
     * published artifacts. Only for developing protomorphic itself. Default: false.
     */
    abstract val useLocalProjects: Property<Boolean>
}
