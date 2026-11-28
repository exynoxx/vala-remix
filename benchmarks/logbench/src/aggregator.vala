/* Per-endpoint statistics. The only source difference between compilers:
 * upstream valac rejects GenericArray<double>, so there you write double?
 * (boxed), which is what real upstream code does. */
public class EndpointStats : Object {
    public string key { get; construct; }
#if REMIX
    public GenericArray<double> latencies = new GenericArray<double> ();
    public GenericArray<int64> sizes = new GenericArray<int64> ();
#else
    public GenericArray<double?> latencies = new GenericArray<double?> ();
    public GenericArray<int64?> sizes = new GenericArray<int64?> ();
#endif
    public int64 requests;
    public int64 upstream_missing;
    public int64[] status_classes = new int64[6];

    public EndpointStats (string key) {
        Object (key: key);
    }
}

public class Aggregator : Object {
    private HashTable<string, EndpointStats> by_key = new HashTable<string, EndpointStats> (str_hash, str_equal);

    public bool group_by_path { get; construct; }
    public int64 accepted { get; private set; }
    public int64 rejected { get; private set; }

    public Aggregator (bool group_by_path) {
        Object (group_by_path: group_by_path);
    }

    public void attach (LogParser parser) {
        parser.record_parsed.connect (on_record);
        parser.line_rejected.connect ((line, reason) => {
            rejected++;
        });
    }

    private void on_record (Record rec) {
        accepted++;
        string key = group_by_path ? rec.path : rec.method + " " + rec.path;
        var st = by_key[key];
        if (st == null) {
            st = new EndpointStats (key);
            by_key[key] = st;
        }
        st.requests++;
        st.latencies.add (rec.dur_ms);
        st.sizes.add (rec.bytes);
        int cls = rec.status / 100;
        if (cls >= 1 && cls <= 5) {
            st.status_classes[cls]++;
        }
        if (!rec.has_upstream) {
            st.upstream_missing++;
        }
    }

    /* nearest-rank percentile index */
    private static uint pidx (uint len, double p) {
        if (len == 0) {
            return 0;
        }
        uint rank = (uint) Math.ceil (p * len);
        return rank == 0 ? 0 : rank - 1;
    }

    public void report (FileStream os, double slow_ms) {
        var rows = new GenericArray<EndpointStats> ();
        by_key.foreach ((k, v) => rows.add (v));
        rows.sort ((a, b) => {
            if (a.requests != b.requests) {
                return a.requests > b.requests ? -1 : 1;
            }
            return strcmp (a.key, b.key);
        });

        os.printf ("%-36s %9s %9s %9s %9s %7s %7s %8s %10s\n",
                   "endpoint", "requests", "p50_ms", "p95_ms", "p99_ms",
                   "4xx", "5xx", "slow", "avg_bytes");

        foreach (var st in rows) {
            st.latencies.sort ((a, b) => {
                double x = (double) a;
                double y = (double) b;
                return x < y ? -1 : (x > y ? 1 : 0);
            });

            int slow = 0;
            st.latencies.foreach ((v) => {
                if ((double) v > slow_ms) {
                    slow++;
                }
            });

            int64 total_bytes = 0;
            st.sizes.foreach ((b) => {
                total_bytes += (int64) b;
            });

            uint len = st.latencies.length;
            double p50 = (double) st.latencies[pidx (len, 0.50)];
            double p95 = (double) st.latencies[pidx (len, 0.95)];
            double p99 = (double) st.latencies[pidx (len, 0.99)];

            os.printf ("%-36s %9" + int64.FORMAT + " %9.2f %9.2f %9.2f %7" + int64.FORMAT
                       + " %7" + int64.FORMAT + " %8d %10" + int64.FORMAT + "\n",
                       st.key, st.requests, p50, p95, p99,
                       st.status_classes[4], st.status_classes[5], slow,
                       total_bytes / st.requests);
        }
    }
}
