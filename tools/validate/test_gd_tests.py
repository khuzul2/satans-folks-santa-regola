#!/usr/bin/env python3
"""Self-test of `gd.py test`: no discovered test may be skipped silently. No Godot: the workers are faked.
Run: python -I tools/validate/test_gd_tests.py   (GD_PATH: test another gd.py)"""
import argparse
import contextlib
import importlib.util
import io
import json
import os
import sys
import tempfile
from pathlib import Path

GD = Path(os.environ.get("GD_PATH") or Path(__file__).resolve().parent.parent / "gd.py")
SLOW = "res://tests/unit/a/test_slow.gd"
FAST = "res://tests/unit/a/test_fast.gd"

FILES = {
    "tests/unit/a/helpers/base_case.gd": "class_name BaseCase\nextends TestCase\n\nfunc test_inherited() -> void:\n\tpass\n",
    "tests/unit/a/test_slow.gd": '''extends BaseCase
# func test_in_comment() -> void:
const TEXT: String = """
func test_in_string() -> void:
"""

class Inner:
	func test_in_inner_class() -> void:
		pass

func test_old() -> void:
	pass

@warning_ignore("unused_variable") func test_annotated() -> void:
	pass

static func test_static() -> void:
	pass

func test_added_later() -> void:
	pass
''',
    "tests/unit/a/test_fast.gd": "extends TestCase\n\nfunc test_quick() -> void:\n\tpass\n",
}
REAL = {f"{SLOW}::{n}" for n in ["test_inherited", "test_old", "test_annotated", "test_static", "test_added_later"]} \
    | {f"{FAST}::test_quick"}
# the cache predates test_added_later and still names a method that was since renamed
CACHE = {f"{SLOW}::test_old": 9000, f"{SLOW}::test_inherited": 3000, f"{SLOW}::test_renamed_away": 4000, f"{FAST}::test_quick": 5}

bad = 0


def check(name: str, cond: bool, detail: str = "") -> None:
    global bad
    if not cond:
        bad += 1
        print(f"[GDTESTS] fail {name}: {detail}")


def load_gd():
    spec = importlib.util.spec_from_file_location("gd_under_test", GD)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def run_suite(gd, filt: str = "", skip: str = "", killed: int = -1, extra_have: str = ""):
    """cmd_test with fake workers that run exactly the units given to them, as run_tests.gd would."""
    def fake(tag, argv, timeout, *rest):
        units = next(x for x in argv if x.startswith("--files="))[8:].split(",")
        res = gd.Result(tag)
        res.exit_code = 0
        res.log = gd.LOG_DIR / f"{tag}.log"
        lines = []
        for u in units:
            ran = [u] if "::" in u else sorted(x for x in REAL if x.startswith(u + "::"))
            for t in ran:
                path, method = t.split("::")
                if t in REAL and t != skip and (not filt or filt in path or filt in method):
                    lines.append(f"[TEST] pass {t} 7")
        if "--lint" in argv and extra_have:
            lines.append(f"[TEST] have {extra_have}")
        if tag.endswith(f"-w{killed}"):
            lines = []
            res.fail("TIMEOUT after 1s, process tree killed")
        else:
            lines.append(f"[TEST] done total={len(lines)} failed=0")
        res.text = "\n".join(lines) + "\n"
        return res

    gd.run_process = fake
    gd.TIMES_FILE.write_text(json.dumps(CACHE))
    a = argparse.Namespace(suite="unit", jobs=3, filter=filt, timeout=0)
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        res = gd.cmd_test(a)
    return res, out.getvalue()


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for rel, text in FILES.items():
            (root / rel).parent.mkdir(parents=True, exist_ok=True)
            (root / rel).write_text(text, encoding="utf-8")
        gd = load_gd()
        gd.ROOT = root
        gd.LOG_DIR = root / "logs"
        gd.LOG_DIR.mkdir()
        gd.TIMES_FILE = gd.LOG_DIR / "test-times.json"
        gd.godot_bin = lambda: "godot-not-used"

        gd.TIMES_FILE.write_text(json.dumps(CACHE))
        units = [u for g in gd.balance(gd.discover_test_files("unit"), 3) for u in g]
        sharded = {u for u in units if u.startswith(SLOW)}
        want = {t for t in REAL if t.startswith(SLOW)}
        check("new, inherited, annotated and static methods are sharded", want <= sharded, f"missing {sorted(want - sharded)}")
        check("no stale or phantom unit", sharded <= want, f"extra {sorted(sharded - want)}")
        check("no unit twice", len(units) == len(set(units)), str(units))

        res, out = run_suite(gd)
        check("a complete run passes", res.ok and f"total={len(REAL)} failed=0" in res.text, out)

        lost = f"{SLOW}::test_old"
        res, out = run_suite(gd, skip=lost)
        check("a skipped test fails the run by name", not res.ok and lost in out and "did NOT RUN" in out, out)
        check("a skipped test counts in the done line", "failed=1" in res.text, res.text)

        res, out = run_suite(gd, filt="test_added")
        check("--filter limits what is expected", res.ok and "total=1 failed=0" in res.text, out)
        res, out = run_suite(gd, filt="test_added", skip=f"{SLOW}::test_added_later")
        check("--filter: a skipped match still fails", not res.ok and "test_added_later" in out, out)

        res, out = run_suite(gd, killed=0)
        check("a killed worker is still reported", not res.ok and "test-unit-w0 FAILED: TIMEOUT" in out, out)
        check("a killed worker's tests are named", "did NOT RUN" in out, out)

        ghost = f"{FAST}::test_only_the_engine_sees"
        res, out = run_suite(gd, extra_have=ghost)
        check("a test only the engine lists must run too", not res.ok and ghost in out, out)
    print(f"[GDTESTS] done failed={bad}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
