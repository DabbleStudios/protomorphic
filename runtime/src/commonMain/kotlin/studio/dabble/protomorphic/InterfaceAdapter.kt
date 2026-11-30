package studio.dabble.protomorphic

import com.squareup.wire.FieldEncoding
import com.squareup.wire.ProtoReader
import com.squareup.wire.ProtoWriter
import com.squareup.wire.Syntax
import okio.Buffer
import okio.ByteString

/**
 * The adapter of a protomorphic interface. On the wire an interface value is a message holding one
 * field: the implementation, under its extension number.
 *
 * Decoding looks the number up in [Implementations]. A number that isn't registered decodes as the
 * interface's `Unknown`, built by [unknown] from the number and the implementation's bytes, so a
 * renderer can fall back to a default. An `Unknown` is never encoded: it encodes as an empty value.
 */
public class InterfaceAdapter<T : Any>(
    private val interfaceName: String,
    private val unknown: (number: Int, bytes: ByteString) -> T,
) : MessageAdapter<T>(FieldEncoding.LENGTH_DELIMITED, null, "type.googleapis.com/$interfaceName", Syntax.PROTO_3, null, null) {

    override val fields: Map<String, ProtoField> = emptyMap()

    override fun encodedSize(value: T): Int = body(value).size

    override fun encode(writer: ProtoWriter, value: T) {
        writer.writeBytes(body(value))
    }

    override fun decode(reader: ProtoReader): T {
        var known: T? = null
        var first: Pair<Int, ByteString>? = null
        reader.forEachTag { tag ->
            val extension = Implementations.extension(interfaceName, tag)
            when {
                extension != null -> {
                    @Suppress("UNCHECKED_CAST")
                    known = extension.adapter.decode(reader) as T
                }
                // Other fields, e.g. an abstract field set on the interface itself, are skipped.
                first == null && reader.peekFieldEncoding() == FieldEncoding.LENGTH_DELIMITED -> first = tag to reader.readBytes()
                else -> reader.skip()
            }
        }
        return known ?: first?.let { (number, bytes) -> unknown(number, bytes) } ?: unknown(0, ByteString.EMPTY)
    }

    override fun redact(value: T): T = value

    private fun body(value: T): ByteString {
        val id = (value as? Implementation)?.id ?: return ByteString.EMPTY
        @Suppress("UNCHECKED_CAST")
        val extension = Implementations.extension(interfaceName, id) as ProtoExtension<Any>? ?: return ByteString.EMPTY
        return Buffer().also { extension.adapter.encodeWithTag(ProtoWriter(it), extension.number, value) }.readByteString()
    }
}
