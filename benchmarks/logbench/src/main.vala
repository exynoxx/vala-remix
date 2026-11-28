static void usage () {
    stderr.printf ("usage: logstat [--by-path] [--slow-ms N] [FILE|-]\n");
}

int main (string[] args) {
    string? path = null;
    bool by_path = false;
    double slow_ms = 250.0;

    for (int i = 1; i < args.length; i++) {
        switch (args[i]) {
        case "--by-path":
            by_path = true;
            break;
        case "--slow-ms":
            if (i + 1 >= args.length) {
                usage ();
                return 2;
            }
            slow_ms = double.parse (args[++i]);
            break;
        case "-h":
        case "--help":
            usage ();
            return 0;
        case "-":
            path = null;
            break;
        default:
            path = args[i];
            break;
        }
    }

    unowned FileStream input = stdin;
    FileStream? file = null;
    if (path != null) {
        file = FileStream.open (path, "r");
        if (file == null) {
            stderr.printf ("logstat: cannot open %s\n", path);
            return 1;
        }
        input = file;
    }

    LogParser parser = new LogfmtParser ();
    var agg = new Aggregator (by_path);
    agg.attach (parser);
    parser.feed_stream (input);
    agg.report (stdout, slow_ms);

    stdout.printf ("\nlines=%" + int64.FORMAT + " accepted=%" + int64.FORMAT + " rejected=%" + int64.FORMAT + "\n",
                   parser.lines_seen, agg.accepted, agg.rejected);
    return 0;
}
