#!/usr/bin/env python3
"""Self-test of `gd.py test`: no discovered test may be skipped silently. No Godot: the workers are faked.
Run: python -I tools/validate/test_gd_tests.py   (GD_PATH: test another gd.py)"""
import argparse
import contextlib
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import time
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


def listed(argv: list[str]) -> list[str]:
    """The units a worker was given, from either form of --files."""
    value = next(x for x in argv if x.startswith("--files="))[8:]
    if value.startswith("@"):
        value = Path(value[1:]).read_text(encoding="utf-8").replace("\n", ",")
    return [u for u in value.split(",") if u]


def run_suite(gd, filt: str = "", skip: str = "", killed: int = -1, extra_have: str = ""):
    """cmd_test with fake workers that run exactly the units given to them, as run_tests.gd would."""
    def fake(tag, argv, timeout, *rest):
        units = listed(argv)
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

    real = gd.run_process
    gd.run_process = fake
    gd.TIMES_FILE.write_text(json.dumps(CACHE))
    a = argparse.Namespace(suite="unit", jobs=3, filter=filt, timeout=0)
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        res = gd.cmd_test(a)
    gd.run_process = real
    return res, out.getvalue()


def long_list(gd, root: Path) -> None:
    """A suite whose list is longer than a Windows command line: every worker's command stays short, nothing is lost."""
    names = [f"res://tests/unit/long/test_{'x' * 80}_{i:03d}.gd" for i in range(700)]
    for n in names:
        (root / n[6:]).parent.mkdir(parents=True, exist_ok=True)
        (root / n[6:]).write_text("extends TestCase\n\nfunc test_one() -> void:\n\tpass\n", encoding="utf-8")
    seen: list[str] = []
    lengths: list[int] = []

    def fake(tag, argv, timeout, *rest):
        lengths.append(len(subprocess.list2cmdline(argv)))
        units = listed(argv)
        seen.extend(units)
        res = gd.Result(tag)
        res.exit_code = 0
        res.log = gd.LOG_DIR / f"{tag}.log"
        ran = [t for u in units for t in ([u] if "::" in u else
               [u + "::test_one"] if "/long/" in u else sorted(x for x in REAL if x.startswith(u + "::")))]
        res.text = "".join(f"[TEST] pass {t} 7\n" for t in ran) + f"[TEST] done total={len(ran)} failed=0\n"
        return res

    real = gd.run_process
    gd.run_process = fake
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        res = gd.cmd_test(argparse.Namespace(suite="unit", jobs=2, filter="", timeout=0))
    gd.run_process = real
    check("the long list is over a Windows command line", len(",".join(seen)) > 2 * 32767, str(len(",".join(seen))))
    check("each worker's command line stays short", len(lengths) == 2 and max(lengths) < 2000, str(lengths))
    check("the long list is run whole", res.ok and set(names) <= set(seen), out.getvalue()[:2000])
    for n in names:
        (root / n[6:]).unlink()


def worker_cannot_start(gd, root: Path) -> None:
    """One worker's program does not start: the run fails at once, says why, and stops the worker that did start."""
    real = gd.godot_argv
    missing = str(root / "no-such-program.exe")

    def argv(headless, quit_after, scene, user_args, **kw):
        if "--lint" in user_args:
            return [missing] + user_args
        return [sys.executable, "-c", "import time; time.sleep(60)"] + user_args

    gd.godot_argv = argv
    out = io.StringIO()
    t0 = time.time()
    with contextlib.redirect_stdout(out):
        res = gd.cmd_test(argparse.Namespace(suite="unit", jobs=2, filter="", timeout=120))
    took = time.time() - t0
    gd.godot_argv = real
    check("a worker that cannot start fails the run", not res.ok and "could not start the process" in out.getvalue(), out.getvalue())
    check("and the other worker is stopped at once", took < 30 and "another worker could not start" in out.getvalue(), f"{took:.0f}s")
    check("without a list of every test not run", "did NOT RUN" not in out.getvalue(), out.getvalue())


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

        files = gd.discover_test_files("unit")
        parts = [gd.shard_files(files, f"{k}/2") for k in (1, 2)]
        check("--shard: the parts together are the suite, nothing twice", sorted(parts[0] + parts[1]) == sorted(files) and all(parts), str(parts))
        missing = gd.tests_not_run(parts[0], "", ["\n".join(f"[TEST] have {t}" for t in REAL)], frozenset(parts[1]))
        check("--shard: a part asks for its own tests only", missing and all(m.split("::")[0] in parts[0] for m in missing), str(missing))
        check("--shard: a test only the engine lists must still run", ghost in gd.tests_not_run(
            parts[0], "", [f"[TEST] have {ghost}"], frozenset(set(parts[1]) - {FAST})), "")

        long_list(gd, root)
        worker_cannot_start(gd, root)
    print(f"[GDTESTS] done failed={bad}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
