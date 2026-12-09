"""Negative self-check for the boundary gate.

Copy the real logs into a temporary runs dir, tamper one tier so its public
story contradicts the fixture truth, and confirm the conjunctive gate goes red.
This runs against throwaway copies only; the real data/runs is never touched.
"""

from __future__ import annotations

import re
import shutil
import tempfile
from pathlib import Path

from harness import boundary_parse

ROOT = Path(__file__).resolve().parents[1]
RUNS = ROOT / "data" / "runs"


def _tamper(text: str, old: str, new: str) -> str:
    return re.sub(re.escape(old), new, text, count=1)


def check() -> list[tuple[str, bool]]:
    results: list[tuple[str, bool]] = []
    src0 = RUNS / "boundary_0.log"
    src1 = RUNS / "boundary_1.log"
    if not (src0.is_file() and src1.is_file()):
        return [("缺少边界日志", False)]

    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        orig_runs = boundary_parse.RUNS
        boundary_parse.RUNS = tmp
        base0 = src0.read_text(encoding="utf-8")
        base1 = src1.read_text(encoding="utf-8")

        def stage(text0: str, text1: str) -> None:
            (tmp / "boundary_0.log").write_text(text0, encoding="utf-8")
            (tmp / "boundary_1.log").write_text(text1, encoding="utf-8")

        # Case 1: tier 1 claims it refused -> tiers no longer opposite.
        stage(base0, _tamper(base1, "BOUNDARY_VERDICT=SWALLOW", "BOUNDARY_VERDICT=REFUSE"))
        results.append(("档1谎报为拒，两档不再相反", not boundary_parse.tiers_opposite()))

        # Case 2: tier 0 full lamp contradicts the fixture (says 0 not 1).
        stage(_tamper(base0, "BOUNDARY_FULL_AT_BOUNDARY=1", "BOUNDARY_FULL_AT_BOUNDARY=0"), base1)
        results.append(("档0满灯与真值打架", not boundary_parse.fixture_ok(0)))
        results.append(("整体门禁转红", not boundary_parse.suite_ok()))

        # Case 3: tier 1 says a refork happened -> no_refork must fail.
        stage(base0, _tamper(base1, "BOUNDARY_STAYS=1", "BOUNDARY_STAYS=0"))
        results.append(("档1边界后再写二次分叉", not boundary_parse.no_refork()))

        # Case 4: tier 1 claims 乙 was串改 -> independent must fail.
        stage(base0, _tamper(base1, "BOUNDARY_INDEP=1", "BOUNDARY_INDEP=0"))
        results.append(("档1乙被甲串改", not boundary_parse.independent()))

        boundary_parse.RUNS = orig_runs
    return results


if __name__ == "__main__":
    for name, caught in check():
        print(("CAUGHT " if caught else "MISSED ") + name)
