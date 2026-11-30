package studio.dabble.protomorphic

/**
 * The implementations this client can decode, by interface. A library's generated `<File>Extensions.all`
 * lists its implementations; register them before decoding, e.g. at startup:
 *
 * ```
 * Implementations.register(ShapesExtensions.all)
 * ```
 *
 * An [InterfaceAdapter] decodes an implementation that isn't registered as its interface's `Unknown`.
 * Not synchronized: register before decoding on other threads.
 */
public object Implementations {
    private val byNumber = mutableMapOf<String, MutableMap<Int, ProtoExtension<*>>>()
    private val byId = mutableMapOf<String, MutableMap<String, ProtoExtension<*>>>()

    /** Registers [extensions]; extensions of messages that aren't interfaces are ignored when decoding. */
    public fun register(extensions: Iterable<ProtoExtension<*>>) {
        extensions.forEach { extension ->
            byNumber.getOrPut(extension.extendee) { mutableMapOf() }[extension.number] = extension
            extension.adapter.typeUrl?.substringAfterLast('/')?.let { id ->
                byId.getOrPut(extension.extendee) { mutableMapOf() }[id] = extension
            }
        }
    }

    internal fun extension(interfaceName: String, number: Int): ProtoExtension<*>? = byNumber[interfaceName]?.get(number)

    internal fun extension(interfaceName: String, id: String): ProtoExtension<*>? = byId[interfaceName]?.get(id)
}
