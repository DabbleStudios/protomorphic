package studio.dabble.protomorphic

/**
 * A value of a protomorphic interface: a generated implementation, or an interface's `Unknown` for an
 * implementation the client has no adapter for.
 */
public interface Implementation {
    /** The implementation's full proto name, e.g. "example.foundation.v1.RoundedCornerShape"; empty for an `Unknown`. */
    public val id: String
}
