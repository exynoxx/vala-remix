/* logfmt: key=value pairs separated by spaces, values optionally "quoted".
 *   ts=1732430000123 level=info method=GET path=/api/users status=200
 *   dur_ms=12.4 bytes=512 upstream=200 ua="curl/8.5.0" req_id=9f2c...
 * Unknown keys are ignored; "-" means missing. */
public class LogfmtParser : LogParser {
    public override void feed (string line) {
        lines_seen++;
        var rec = new Record ();
        int? n = null;
        int64? big = null;
        double? d = null;
        bool have_status = false;
        bool have_dur = false;

        int i = 0;
        while (i < line.length) {
            if (line[i] == ' ') {
                i++;
                continue;
            }

            int key_start = i;
            while (i < line.length) {
                if (line[i] == '=') {
                    break;
                }
                i++;
            }
            if (i >= line.length) {
                line_rejected (line, "key without value");
                return;
            }
            string key = line.substring (key_start, i - key_start);
            i++;

            string val;
            if (i < line.length && line[i] == '"') {
                i++;
                int value_start = i;
                while (i < line.length) {
                    if (line[i] == '"') {
                        break;
                    }
                    i++;
                }
                if (i >= line.length) {
                    line_rejected (line, "unterminated quote");
                    return;
                }
                val = line.substring (value_start, i - value_start);
                i++;
            } else {
                int value_start = i;
                while (i < line.length) {
                    if (line[i] == ' ') {
                        break;
                    }
                    i++;
                }
                val = line.substring (value_start, i - value_start);
            }

            switch (key) {
            case "ts":
                big = parse_int64 (val);
                if (big == null) {
                    line_rejected (line, "bad ts");
                    return;
                }
                rec.ts = big;
                break;
            case "method":
                rec.method = val;
                break;
            case "path":
                rec.path = val;
                break;
            case "status":
                n = parse_int (val);
                if (n == null) {
                    line_rejected (line, "bad status");
                    return;
                }
                rec.status = n;
                have_status = true;
                break;
            case "dur_ms":
                d = parse_ms (val);
                if (d == null) {
                    line_rejected (line, "bad dur_ms");
                    return;
                }
                rec.dur_ms = d;
                have_dur = true;
                break;
            case "bytes":
                big = parse_int64 (val);
                rec.bytes = big ?? 0;
                break;
            case "upstream":
                n = parse_int (val);
                rec.has_upstream = n != null;
                if (n != null) {
                    rec.upstream_status = n;
                }
                break;
            case "level":
            case "ua":
            case "req_id":
                break;
            default:
                break;
            }
        }

        if (!have_status || !have_dur) {
            line_rejected (line, "missing status or dur_ms");
            return;
        }
        record_parsed (rec);
    }

    private int? parse_int (string s) {
        if (s.length == 0 || s.length > 9) {
            return null;
        }
        int v = 0;
        for (int i = 0; i < s.length; i++) {
            char c = s[i];
            if (c < '0' || c > '9') {
                return null;
            }
            v = v * 10 + (c - '0');
        }
        return v;
    }

    private int64? parse_int64 (string s) {
        int64 v;
        if (!int64.try_parse (s, out v)) {
            return null;
        }
        return v;
    }

    private double? parse_ms (string s) {
        double v;
        if (!double.try_parse (s, out v) || v < 0) {
            return null;
        }
        return v;
    }
}
