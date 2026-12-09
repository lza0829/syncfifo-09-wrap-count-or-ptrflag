"""Parse boundary fixture logs and enforce the cross-tier agreement rules.

Two authorities (`harness/policies/*/policy.json`) share one
fill-then-one-extra-write fixture:
  wrap_count_full = count-top   (水位到顶就拒)  -> extra refused
  wrap_ptr_full   = wrap-pointer (绕回满判据)   -> extra admitted

The public story (scoreboard / full lamp / suite verdict) must be identical to
what the log carries for each tier, and the two tiers must be opposite on the
same fixture. Any disagreement is a hard failure, not a warning.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RUNS = ROOT / "data" / "runs"
POLICY_DIR = ROOT / "harness" / "policies"

VERDICT_ZH = {"REFUSE": "拒", "SWALLOW": "吞"}


def policies() -> list[dict]:
    out: list[dict] = []
    for p in sorted(POLICY_DIR.glob("*/policy.json")):
        out.append(json.loads(p.read_text(encoding="utf-8")))
    return out


def policy_for(policy: int) -> dict | None:
    for p in policies():
        if int(p["policy"]) == policy:
            return p
    return None


def _fields(text: str, key: str) -> list[int]:
    return [int(m.group(1)) for m in re.finditer(rf"{re.escape(key)}=(-?\d+)", text)]


def _hex_fields(text: str, key: str) -> list[str]:
    return [m.group(1).lower() for m in re.finditer(rf"{re.escape(key)}=([0-9a-fA-F]+)", text)]


def tier(policy: int) -> dict:
    path = RUNS / f"boundary_{policy}.log"
    text = path.read_text(encoding="utf-8", errors="replace") if path.is_file() else ""
    verdicts = re.findall(r"BOUNDARY_VERDICT=(\w+)", text)
    admit = _fields(text, "BOUNDARY_B_ADMIT")
    level = _fields(text, "BOUNDARY_LEVEL_AT_BOUNDARY")
    full = _fields(text, "BOUNDARY_FULL_AT_BOUNDARY")
    pop = _hex_fields(text, "BOUNDARY_B_POP_DATA")
    pin = re.findall(r"PIN_BOUNDARY .*", text)
    return {
        "policy": policy,
        "present": bool(text),
        "pass": "BOUNDARY_PASS" in text,
        "verdict": verdicts[-1] if verdicts else "",
        "admit": admit[-1] if admit else None,
        "level": level[-1] if level else None,
        "full": full[-1] if full else None,
        "pop": pop[-1] if pop else "",
        "stays": "BOUNDARY_STAYS=1" in text,
        "indep": "BOUNDARY_INDEP=1" in text,
        "within": "BOUNDARY_WITHIN_OK=1" in text,
        "pins": pin,
    }


def tiers() -> list[dict]:
    return [tier(0), tier(1)]


def expected_for(policy: int) -> dict | None:
    """Fixture truth for one tier, read from its policy directory."""
    return policy_for(policy)


def fixture_ok(policy: int) -> bool:
    """Log agrees with policy truth for one tier (all public conclusions)."""
    t = tier(policy)
    exp = expected_for(policy)
    if not t["present"] or exp is None:
        return False
    return (
        t["pass"]
        and t["verdict"] == exp["verdict"]
        and t["admit"] == int(exp["admit"])
        and t["level"] == int(exp["level_at_boundary"])
        and t["full"] == int(exp["full_at_boundary"])
        and t["pop"] == str(exp["pop_data"]).lower()
    )


def tiers_opposite() -> bool:
    """The identical fixture must yield opposite admit/verdict per tier."""
    a, b = tier(0), tier(1)
    if not (a["pass"] and b["pass"]):
        return False
    if a["verdict"] != "REFUSE" or b["verdict"] != "SWALLOW":
        return False
    if a["admit"] == b["admit"]:
        return False
    return True


def no_refork() -> bool:
    a, b = tier(0), tier(1)
    return a["stays"] and b["stays"]


def independent() -> bool:
    a, b = tier(0), tier(1)
    return a["indep"] and b["indep"]


def within_green() -> bool:
    a, b = tier(0), tier(1)
    return a["within"] and b["within"]


def public_agreement() -> bool:
    """Log, lamps and overall verdict must not contradict each other."""
    return fixture_ok(0) and fixture_ok(1) and tiers_opposite()


def suite_ok() -> bool:
    return public_agreement() and no_refork() and independent() and within_green()


def pins_ok() -> bool:
    """Pinned waveform: pre/post level and full lamp present for both tiers."""
    a, b = tier(0), tier(1)
    pat = {
        0: "PIN_BOUNDARY policy=0 side=B pre_level=16 pre_full=1 post_level=16 post_full=1",
        1: "PIN_BOUNDARY policy=1 side=B pre_level=16 pre_full=0 post_level=17 post_full=0",
    }
    return any(pat[0] in p for p in a["pins"]) and any(pat[1] in p for p in b["pins"])
