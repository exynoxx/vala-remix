#!/usr/bin/env bash
# Builds logstat with upstream valac and vala-remix, checks the outputs match,
# then times them with hyperfine and records peak RSS.
#
#   UPSTREAM_VALAC  upstream compiler          (default: valac)
#   REMIX_VALAC     vala-remix compiler        (default: ../../compiler/valac)
#   MAIN_VALAC      optional upstream-main + unboxing build, timed as "main"
#   LINES           generated log lines        (default: 2000000)
#   RUNS            hyperfine runs per variant (default: 10)
#   EXTRA_VALACS    more remix builds, e.g. per feature branch:
#                   "closures=/path/valac unbox=/path/valac"
#                   (built with -D REMIX; drop it for branches without
#                   unboxed 64-bit generics by suffixing the name with :boxed)
set -euo pipefail
cd "$(dirname "$0")"

UPSTREAM_VALAC=${UPSTREAM_VALAC:-valac}
REMIX_VALAC=${REMIX_VALAC:-../../compiler/valac}
LINES=${LINES:-2000000}
RUNS=${RUNS:-10}
EXTRA_VALACS=${EXTRA_VALACS:-}

# remix uses $CFLAGS instead of its -O2 default when set; keep it unset so
# every variant gets exactly the flags listed below.
unset CFLAGS

SRC=(src/*.vala)
PKGS=(--pkg gobject-2.0 -X -lm -X -w)
VAPI=(--vapidir ../../vapi)  # in-tree remix valac is not installed
mkdir -p build/c data results

build() {  # name valac [extra valac args...]; runs in the background
    local name=$1 valac=$2; shift 2
    echo "build  $name  ($valac $*)"
    # -d keeps parallel builds' temp .c files apart; --save-temps keeps the C
    "$valac" "${PKGS[@]}" "$@" "${SRC[@]}" -d "build/c/$name" --save-temps -o "$PWD/build/$name" &
}

build upstream        "$UPSTREAM_VALAC"
build upstream-O2     "$UPSTREAM_VALAC" -X -O2
build remix           "$REMIX_VALAC" "${VAPI[@]}" -D REMIX        # GenericArray<double>/<int64>
VARIANTS=(upstream upstream-O2 remix)
if [[ -n ${MAIN_VALAC:-} ]]; then
    build main "$MAIN_VALAC" --vapidir "$(dirname "$MAIN_VALAC")/../vapi" -D REMIX -X -O2
    VARIANTS+=(main)
fi

for spec in $EXTRA_VALACS; do
    name=${spec%%=*}; valac=${spec#*=}
    if [[ $name == *:boxed ]]; then
        name=${name%:boxed}; build "$name" "$valac" "${VAPI[@]}"
    else
        build "$name" "$valac" "${VAPI[@]}" -D REMIX
    fi
    VARIANTS+=("$name")
done
for job in $(jobs -p); do wait "$job" || { echo "build failed" >&2; exit 1; }; done

LOG=data/access-$LINES.log
if [[ ! -f $LOG ]]; then
    echo "generate $LOG"
    python3 gen_logs.py "$LINES" 42 > "$LOG"
fi

echo "check outputs"
build/upstream-O2 "$LOG" > results/expected.txt
for v in "${VARIANTS[@]}"; do
    build/"$v" "$LOG" > "results/$v.txt"
    if ! cmp -s results/expected.txt "results/$v.txt"; then
        echo "MISMATCH: $v differs from upstream-O2 (diff results/expected.txt results/$v.txt)" >&2
        exit 1
    fi
done

echo "peak RSS"
for v in "${VARIANTS[@]}"; do
    rss=$(/usr/bin/time -f '%M' build/"$v" "$LOG" 2>&1 >/dev/null | tail -1)
    printf '%-14s %8d KB\n' "$v" "$rss"
done | tee results/rss.txt

cmds=()
for v in "${VARIANTS[@]}"; do cmds+=(-n "$v" "build/$v $LOG"); done
hyperfine --warmup 1 --runs "$RUNS" --export-markdown results/time.md "${cmds[@]}"

echo
echo "results in results/ (time.md, rss.txt); generated C in build/c/<variant>/"
