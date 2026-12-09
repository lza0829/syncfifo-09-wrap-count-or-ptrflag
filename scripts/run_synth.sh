#!/bin/sh
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"

# Both boundary authorities must synthesize without latch traces. Tier 0 uses
# the header default; tier 1 flips the same macro (-DFIFO_FULL_POLICY=1).
: > "$OUT/synth.log"
for P in 0 1; do
  if [ "$P" = "1" ]; then
    POL_DEF="-DFIFO_FULL_POLICY=1"
  else
    POL_DEF=""
  fi
  yosys -Q -p "
    read_verilog -I rtl $POL_DEF rtl/fifo_mem.v rtl/fifo_ptr.v rtl/fifo_flags.v rtl/sync_fifo.v
    hierarchy -check -top sync_fifo
    proc; opt; fsm; opt; memory; opt
    check -assert
    stat
  " > "$OUT/synth_$P.log" 2>&1

  if grep -E "\\\$_DLATCH|\\\$dlatch" "$OUT/synth_$P.log" >/dev/null 2>&1; then
    echo "SYNTH_FAIL policy=$P latch_markers_present" | tee -a "$OUT/synth.log"
    exit 1
  fi
  if grep -Ei "inferred latch|latches were inferred" "$OUT/synth_$P.log" >/dev/null 2>&1; then
    echo "SYNTH_FAIL policy=$P inferred_latch_wording" | tee -a "$OUT/synth.log"
    exit 1
  fi
  echo "SYNTH_PASS policy=$P no_latch_markers" | tee -a "$OUT/synth.log"
done

cat "$OUT/synth_1.log" >> "$OUT/synth.log"
echo "SYNTH_PASS no_latch_markers" | tee -a "$OUT/synth.log"
