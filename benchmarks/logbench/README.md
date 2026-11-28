# logstat: vala-remix end-to-end benchmark

A small logfmt access-log analyzer: per-endpoint request counts, 4xx/5xx,
p50/p95/p99 latency, slow-request count and average response size. It is
meant to be a useful tool first; it is written the way ordinary Vala code
is written, and the vala-remix optimizations get exercised as a side effect.

```
./bench.sh                                   # build, verify, time
LINES=5000000 RUNS=5 ./bench.sh
MAIN_VALAC=/path/to/vala-main/compiler/valac ./bench.sh   # also time upstream main + unboxing
build/remix data/access-2000000.log --by-path --slow-ms 100
```

Needs: upstream `valac`, a built vala-remix, GLib, python3, hyperfine,
GNU time.

## Where each optimization is hit

| Optimization | Code |
|---|---|
| String `switch` without quarks | `switch (key)` per field in `LogfmtParser.feed`, ~10 per line |
| `s.length` hoisting | tokenizer loops `while (i < line.length)`, `parse_int` loop |
| Stack-slot `T?` locals | `int? n`, `int64? big`, `double? d` reassigned per field |
| Unboxed `T?` returns | private `parse_int`, `parse_int64`, `parse_ms` |
| Unboxed 64-bit generics | `GenericArray<double>` latencies, `GenericArray<int64>` sizes |
| Closures without `self` | `report ()`: `foreach` lambdas capturing `slow`, `total_bytes`, `rows` |
| Cached signal ids | `record_parsed` / `line_rejected` declared in `parser.vala`, emitted per line from `logfmt_parser.vala` |
| Unchecked upcasts | GObject construct/finalize of one `Record` per line, `EndpointStats` |
| Default `-O2` | everything; compare `upstream-O2`, not `upstream` |

`feed ()` contains no lambdas on purpose: the length hoist is disabled for a
whole method once it contains one. The parser is synchronous and the helpers
are private non-virtual, which the nullable optimizations require. These are
also just the natural way to write it.

## Variants

- `upstream`: upstream valac, its default C flags (no `-O`)
- `upstream-O2`: upstream valac with `-X -O2`; the fair baseline
- `remix`: vala-remix with `-D REMIX`, the only source difference being
  `GenericArray<double>`/`<int64>` (upstream needs `<double?>`/`<int64?>`)
- `main` (when `MAIN_VALAC` is set): upstream main plus only the unboxing
  changes (stack-slot `T?` locals, unboxed `T?` returns, unboxed 64-bit
  generics), `-D REMIX -X -O2`

Outputs of all variants are compared byte-for-byte against `upstream-O2`
before anything is timed.

## Things that dilute the result (deliberately kept)

`FileStream.read_line`, `substring` per key/value, `Record` properties with
notify, and the `HashTable` lookup with a concatenated key cost the same on
both compilers. That is the point: the number this produces is the share of
a realistic program's time your codegen changes can actually remove.
