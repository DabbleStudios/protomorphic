package studio.dabble.protomorphic.swift

/** A minimal indenting writer for generated Swift. */
class SwiftWriter {
    private val out = StringBuilder()
    private var indent = 0

    fun line(text: String = "") {
        if (text.isEmpty()) out.append('\n') else out.append("    ".repeat(indent)).append(text).append('\n')
    }

    /** Writes `header {`, the [body] indented, then `}`. */
    fun block(header: String, body: SwiftWriter.() -> Unit) {
        line("$header {")
        indent++
        body()
        indent--
        line("}")
    }

    /** Writes `switch subject {`, the [cases] at the switch's own indent, as Swift style has them, then `}`. */
    fun switch(subject: String, cases: SwiftWriter.() -> Unit) {
        line("switch $subject {")
        cases()
        line("}")
    }

    /** Writes [comment] as `///` documentation, if it is not blank. */
    fun doc(comment: String?) {
        val lines = comment?.trimEnd()?.lines()?.map { it.removePrefix(" ").trimEnd() } ?: return
        if (lines.all { it.isBlank() }) return
        lines.forEach { line(if (it.isEmpty()) "///" else "/// $it") }
    }

    override fun toString(): String = out.toString()
}
