#!/usr/bin/env python3
"""Lock self-test: two processes race for the same stale/corrupt lock, 50 rounds; exactly one may ever win.
Also checks refusal of pids without a Windows start time. Run: python -I tools/validate/test_locks.py
Child mode: test_locks.py --child <start_at_epoch>  (prints WON or LOST)."""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

GD = Path(os.environ.get("GD_PATH") or Path(__file__).resolve().parent.parent / "gd.py")  # GD_PATH: test another gd.py


def load_gd():
    spec = importlib.util.spec_from_file_location("gd_under_test", GD)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def child(start_at: float) -> int:
    gd = load_gd()
    while time.time() < start_at:
        pass
    won = gd.try_lock("race", os.getpid(), "child")
    print("WON" if won else "LOST", flush=True)
    time.sleep(0.4)  # the winner stays alive and keeps the lock until the loser has finished
    return 0


def main() -> int:
    if len(sys.argv) == 3 and sys.argv[1] == "--child":
        return child(float(sys.argv[2]))
    with tempfile.TemporaryDirectory() as tmp:
        env = dict(os.environ, LOCALAPPDATA=tmp)
        lockfile = Path(tmp) / "satans-folks" / "locks" / "race.lock"
        lockfile.parent.mkdir(parents=True)
        bad = 0
        for rnd in range(50):
            if lockfile.exists():
                lockfile.unlink()
            if rnd % 2 == 0:  # stale: owner pid exists but with another start time
                lockfile.write_text(json.dumps({"pid": os.getpid(), "start_time": 1, "cmd": "stale"}))
            else:  # half-written / corrupt
                lockfile.write_text('{"pid": 12')
            start_at = time.time() + 0.5
            procs = [subprocess.Popen([sys.executable, "-I", __file__, "--child", str(start_at)], env=env,
                                      stdout=subprocess.PIPE, text=True) for _ in range(2)]
            outs = [p.communicate()[0].split() for p in procs]
            results = sorted(o[-1] if o else "NONE" for o in outs)
            if results != ["LOST", "WON"]:
                bad += 1
                print(f"round {rnd}: {results}")
        gd = load_gd()
        try:
            gd.try_lock("x", 99999999, "no such pid")
            print("pid without start time was NOT refused")
            bad += 1
        except ValueError:
            pass
    print(f"[LOCKS] done rounds=50 bad={bad}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
