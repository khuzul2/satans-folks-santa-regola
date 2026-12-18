#!/usr/bin/env python3
"""Prints measured length against the AD 8 table for every held item (from assets/forged/held/*.json) and fails when one is
off by more than 3 %. Plain Python. Usage: python tools/forge/verify_held.py"""
import json
import sys
from pathlib import Path

HELD = Path(__file__).resolve().parents[2] / "assets" / "forged" / "held"


def main() -> int:
    bad = 0
    print("%-16s %-24s %9s %9s %8s" % ("item", "AD 8 row", "AD m", "made m", "error"))
    for p in sorted(HELD.glob("*.json")):
        r = json.loads(p.read_text(encoding="utf-8"))
        if "target_length_m" not in r:
            print("%-16s %-24s %9s %9.3f %8s" % (p.stem, r.get("ad_row", ""), "-", r["length_m"], "(no AD length)"))
            continue
        ok = abs(r["length_error_pct"]) <= 3.0
        bad += 0 if ok else 1
        print("%-16s %-24s %9.3f %9.3f %+7.2f%% %s" % (p.stem, r["ad_row"], r["target_length_m"], r["length_m"],
                                                       r["length_error_pct"], "" if ok else "FAIL"))
    print("[HELD] done off_by_more_than_3pct=%d" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
