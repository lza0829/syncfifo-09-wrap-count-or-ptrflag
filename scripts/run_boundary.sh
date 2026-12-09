#!/bin/sh
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"

RTL="rtl/fifo_mem.v rtl/fifo_ptr.v rtl/fifo_flags.v rtl/sync_fifo.v"

: > "$OUT/boundary.log"

# Tier 0 runs with the macro default (count-top). Tier 1 flips the shared
# macro itself (-DFIFO_FULL_POLICY=1) with NO parameter override, so this is a
# genuine "权威翻面后重打": the header flip alone must invert swallow/refuse.
iverilog -g2012 -I rtl -o "$OUT/tb_boundary_0.vvp" \
  $RTL tb/tb_boundary.v
vvp "$OUT/tb_boundary_0.vvp" | tee "$OUT/boundary_0.log"
grep -q "BOUNDARY_PASS policy=0" "$OUT/boundary_0.log"

iverilog -g2012 -I rtl "-DFIFO_FULL_POLICY=1" -o "$OUT/tb_boundary_1.vvp" \
  $RTL tb/tb_boundary.v
vvp "$OUT/tb_boundary_1.vvp" | tee "$OUT/boundary_1.log"
grep -q "BOUNDARY_PASS policy=1" "$OUT/boundary_1.log"

# The two tiers must flip the swallow verdict on the identical fixture.
grep -q "BOUNDARY_VERDICT=REFUSE"  "$OUT/boundary_0.log"
grep -q "BOUNDARY_VERDICT=SWALLOW" "$OUT/boundary_1.log"
grep -q "BOUNDARY_SWALLOW=0" "$OUT/boundary_0.log"
grep -q "BOUNDARY_SWALLOW=1" "$OUT/boundary_1.log"

# Boundary beat is pinned: pre/post level and full lamp must be verifiable.
grep -q "PIN_BOUNDARY policy=0 side=B pre_level=16 pre_full=1 post_level=16 post_full=1" "$OUT/boundary_0.log"
grep -q "PIN_BOUNDARY policy=1 side=B pre_level=16 pre_full=0 post_level=17 post_full=0" "$OUT/boundary_1.log"

# No second fork after pop-then-write; 乙 not串改 by 甲; within-depth stays green.
grep -q "BOUNDARY_STAYS=1"  "$OUT/boundary_0.log"
grep -q "BOUNDARY_STAYS=1"  "$OUT/boundary_1.log"
grep -q "BOUNDARY_INDEP=1"  "$OUT/boundary_0.log"
grep -q "BOUNDARY_INDEP=1"  "$OUT/boundary_1.log"

# Tamper self-check: if the gate would pass a crossed boundary, fail loudly.
python3 -m harness.boundary_negative | tee "$OUT/boundary_negative.log"
if grep -q "MISSED" "$OUT/boundary_negative.log"; then
  echo "BOUNDARY_NEGATIVE_FAIL" | tee -a "$OUT/boundary.log"
  exit 1
fi

echo "BOUNDARY_SUITE_PASS" | tee -a "$OUT/boundary.log"
