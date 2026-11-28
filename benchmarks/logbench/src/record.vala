/* One parsed log line. Plain GObject with auto-properties, the way most
 * Vala/GNOME code models data. */
public class Record : Object {
    public int64 ts { get; set; }
    public string method { get; set; default = ""; }
    public string path { get; set; default = ""; }
    public int status { get; set; }
    public double dur_ms { get; set; }
    public int64 bytes { get; set; }
    public bool has_upstream { get; set; }
    public int upstream_status { get; set; }
}
