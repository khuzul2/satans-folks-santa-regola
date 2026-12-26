"""Makes one or more persons from their recipes: cloth, bend, geo, atlas, then head and paint side by side, then export.

`python3 make.py <id> [id ...] [--from=cloth|bend|geo|atlas|head|paint|export] [--jobs=N]`
Each step is a process of its own, its output in <work>/<id>/<step>.log. A person stops at the first step that fails; the last lines of
that log are printed. --from skips the steps before the named one (head and paint count as one place: naming either runs both).
--jobs persons are made at once (default 1; cloth simulation and baking already use every core).
"""
import contextlib
import fcntl
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

from base import HERE, WORK, recipe

STAGES = (("cloth",), ("bend",), ("geo",), ("atlas",), ("head", "paint"), ("export",))
HUNGRY = ("atlas",)                          # several gigabytes at 4096: one at a time, also across several runs of this script
TAIL = 25


@contextlib.contextmanager
def alone(pid: str, name: str):
    if name not in HUNGRY or recipe(pid).get("atlas", 4096) < 4096:
        yield
        return
    with open(WORK / "hungry.lock", "w", encoding="utf-8") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


def step(pid: str, name: str) -> bool:
    log = WORK / pid / f"{name}.log"
    start = time.monotonic()
    with alone(pid, name), open(log, "w", encoding="utf-8") as f:
        code = subprocess.call([sys.executable, str(HERE / f"{name}.py"), pid], stdout=f, stderr=subprocess.STDOUT, cwd=HERE)
    print(f"{pid} {name}: {time.monotonic() - start:.0f} s{'' if code == 0 else f' FAILED (exit {code}), {log}'}", flush=True)
    if code:
        print("\n".join(log.read_text(encoding="utf-8", errors="replace").splitlines()[-TAIL:]), flush=True)
    return code == 0


def person(pid: str, first: int) -> bool:
    (WORK / pid).mkdir(parents=True, exist_ok=True)
    stages = STAGES[first:] if "face_of" not in recipe(pid) else [("head",), ("export",)][max(0, first - 4):]     # another face: the rest is made
    for stage in stages:
        with ThreadPoolExecutor(len(stage)) as pool:
            if not all(list(pool.map(lambda name: step(pid, name), stage))):
                return False
    return True


def main(argv: list) -> int:
    ids, first, jobs = [], 0, 1
    for a in argv:
        if a.startswith("--from="):
            first = next((i for i, s in enumerate(STAGES) if a[7:] in s), None)
            if first is None:
                raise SystemExit(f"no step {a[7:]}: one of {', '.join(n for s in STAGES for n in s)}")
        elif a.startswith("--jobs="):
            jobs = max(1, int(a[7:]))
        elif a.startswith("--"):
            raise SystemExit(f"unknown option {a}\n{__doc__}")
        else:
            ids.append(a)
    if not ids:
        raise SystemExit(__doc__)
    for pid in ids:
        recipe(pid)                                        # a missing or broken recipe stops everything before the first step
    with ThreadPoolExecutor(jobs) as pool:
        done = list(pool.map(lambda pid: person(pid, first), ids))
    failed = [pid for pid, ok in zip(ids, done) if not ok]
    if failed:
        print("failed:", " ".join(failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
