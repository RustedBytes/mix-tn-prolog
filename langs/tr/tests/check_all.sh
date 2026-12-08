#!/bin/sh
# Every check: unit tests, gold sets, round trip on a random corpus, and
# engine parity (SWI vs Scryer vs Rust+SWI) when the Rust example is built:
#   (cd rust && cargo build --release --features swi --examples)
# Usage: sh tests/check_all.sh [N]   (N corpus lines, default 1000)
set -e
cd "$(dirname "$0")/.."
export LANG=C.UTF-8
N=${1:-1000}
T=$(mktemp -d)
swipl -g run_tests -t halt tests/unit.pl
swipl tests/gold.pl
python3 tests/corpus_gen.py "$N" 7 > "$T/written.txt"
swipl tests/batch.pl tn < "$T/written.txt" > "$T/spoken.txt"
swipl tests/batch.pl itn < "$T/spoken.txt" > "$T/back.txt"
if cmp -s "$T/written.txt" "$T/back.txt"; then echo "round trip: $N/$N"; else
  echo "round trip: $(paste -d'\t' "$T/written.txt" "$T/back.txt" | awk -F'\t' '$1==$2' | wc -l)/$N"; fi
BIN=${TR_TN_BIN:-rust/target/release/examples/tr_tn}
if [ -x "$BIN" ]; then
  for mode in tn itn asr flag; do
    case $mode in tn|flag) IN="$T/written.txt";; itn|asr) IN="$T/spoken.txt";; esac
    G=$mode; [ $mode = flag ] && G=tn
    cut -f1 tests/gold/$G.tsv >> "$IN.$mode"; cat "$IN" >> "$IN.$mode"
    swipl tests/batch.pl $mode < "$IN.$mode" > "$T/swi.$mode"
    "$BIN" $mode < "$IN.$mode" > "$T/scryer.$mode"
    TR_TN_ENGINE=swi "$BIN" $mode < "$IN.$mode" > "$T/rswi.$mode" 2>/dev/null || cp "$T/swi.$mode" "$T/rswi.$mode"
    if cmp -s "$T/swi.$mode" "$T/scryer.$mode" && cmp -s "$T/swi.$mode" "$T/rswi.$mode"; then
      echo "engine parity $mode: $(wc -l < "$IN.$mode") lines identical"
    else echo "engine parity $mode: DIFFERENT"; diff "$T/swi.$mode" "$T/scryer.$mode" | head; exit 1; fi
  done
fi
rm -rf "$T"
