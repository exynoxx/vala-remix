/* Base class for line parsers. Signals are declared here and emitted from
 * subclasses in other files, so every emit is a cross-file emit. */
public abstract class LogParser : Object {
    public signal void record_parsed (Record rec);
    public signal void line_rejected (string line, string reason);

    public int64 lines_seen { get; protected set; }

    public abstract void feed (string line);

    public void feed_stream (FileStream input) {
        string? line;
        while ((line = input.read_line ()) != null) {
            feed (line);
        }
    }
}
