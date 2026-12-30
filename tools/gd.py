#!/usr/bin/env python3
"""gd.py - the only permitted way to start Godot (architecture.md 12.1). Python 3.14, stdlib only, Windows.

It starts the real Godot executable (never the `godot` wrapper on PATH), always adds `--path <repo root>`
and a `--quit-after` frame limit (except `play`), enforces a wall-clock timeout after which the WHOLE
process tree is killed (`taskkill /T /F`) and checked for survivors, writes the log (stdout+stderr) to
`captures/logs/<command>-<timestamp>.log`, and FAILS (exit 1) when the exit code is not 0, the log contains
`SCRIPT ERROR`, `Parse Error`, `Compile Error` or `Failed to load` (leaked-RID shutdown lines are allowed),
a required marker line is missing (`[TEST] done` for tests) or `[TEST] done` reports failed>0.
A test run split over workers also FAILS, naming them, when a `test_*` method found in the test files (and matching
--filter) has no pass/fail line: a sharding slip or a dead worker can never skip a test silently.

Usage:
  python tools/gd.py import                         headless --import (rebuild the .godot cache; run after checkout/new class_name)
  python tools/gd.py test unit|integration|sim|all [--filter X] [--jobs N]
                                                     runs res://tests/framework/run_tests.tscn headless with `--fixed-fps 60` (every frame
                                                     is exactly 1/60 s of game time, not throttled to wall-clock), the test files split over
                                                     N worker Godot processes (default CPU cores/2, max 6; --jobs 1 = one process, as before)
  python tools/gd.py capture <name> [--out DIR] [--visible] [extra args]
                                                     res://tools/capture/<name>.tscn in an off-screen, unfocusable window (--visible shows it) under the `capture` lock;
                                                     user args after `--`: --out=<abs DIR> and the extra args
  python tools/gd.py check                           recipe writer test, import, parse every .gd, content validation (if tools/validate/content.tscn),
                                                     unit+integration tests, tools/validate/assets.py (if present); prints total time
  python tools/gd.py tool <scene> [extra args]      headless builder scene, e.g. res://tools/world/build_terrain.tscn
  python tools/gd.py play [scene] [--build] [--background]  window for a human, no limit; --build imports first; --background = off-screen bot run
  python tools/gd.py forge <script> <recipe> [extra] Blender (--background --factory-startup --python script -- recipe) in a
                                                     blender-0..2 slot; a script without `import bpy` runs with plain Python
  python tools/gd.py lock <name> [--wait SEC] -- <command...>
                                                     manual lock (e.g. blender_mcp) held for the life of <command>, released when
                                                     it exits (or gd.py dies and the stale lock is taken over). Exit code = the command's.
  python tools/gd.py lock <name> [--wait SEC] --pid N
                                                     lock owned by an already running WINDOWS process N (it must have a Windows start
                                                     time; MSYS/Git Bash $$ pids do not); taken over when N dies.
                                                     `lock <name>` with neither is refused: a short-lived shell owner would make it stale.
  python tools/gd.py unlock <name>                  force-release a lock
Global options (before the command): --timeout SEC overrides the wall-clock limit.
Environment: GODOT_BIN, BLENDER_BIN override the executables; SFSR_BREADCRUMBS=0 starts captures without
--accurate-breadcrumbs (runs with --gpu and *bench* scenes never use it, it slows rendering).
Locks: %LOCALAPPDATA%\\satans-folks\\locks\\<name>.lock = JSON {pid, start_time, cmd}; capture 1, blender-0..2, blender_mcp 1.
Lock files are created atomically (full content written to a temp file, then hard-linked into place) and stale ones are
taken over under a `<name>.takeover` guard with a re-read, so two processes can never both hold a lock.
"""
from __future__ import annotations

import argparse
import ctypes
import functools
import json
import os
import re
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from ctypes import wintypes
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOG_DIR = ROOT / "captures" / "logs"
GODOT_DEFAULT = Path(os.environ.get("USERPROFILE", "")) / "bin" / "godot47" / "Godot_v4.7-stable_win64_console.exe"
BLENDER_DEFAULT = Path(r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe")
LOCK_DIR = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "satans-folks" / "locks"
BLENDER_SLOTS = ["blender-0", "blender-1", "blender-2"]

FAIL_PATTERNS = ["SCRIPT ERROR", "Parse Error", "Compile Error", "Failed to load"]
BLENDER_FAIL_PATTERNS = ["Traceback (most recent call last)", "Error: Python:"]
ALLOW_PATTERNS = [  # harmless shutdown noise
    r"ObjectDB instances leaked at exit", r"resources still in use at exit", r"RID allocations? of type",
    r"RIDs? of type .* leaked", r"Leaked instance", r"Orphan StringName",
]  # NEVER a bare "StringName": it would hide real SCRIPT ERRORs about StringName values
# P3-Q: a worker that runs out of frames quits without its done line; the suite grew past 30000 frames a worker (and fewer workers means more each), so the cap is a safety net, the wall-clock timeout is the guard
TEST_QUIT_FRAMES = 150000
TEST_DONE = re.compile(r"\[TEST\] done total=(\d+) failed=(\d+)")
ENGINE_ERROR = re.compile(r"^(?:\x1b\[[0-9;]*m)*ERROR:")


# ----------------------------------------------------------------------------- Windows process helpers
_k32 = ctypes.WinDLL("kernel32", use_last_error=True)
_k32.OpenProcess.restype = wintypes.HANDLE
_k32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
_k32.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
_k32.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
_k32.CloseHandle.argtypes = [wintypes.HANDLE]


def process_start_time(pid: int) -> int | None:
    """Creation time (FILETIME ticks) of a live process, or None when it does not exist."""
    h = _k32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
    if not h:
        return None
    try:
        code = wintypes.DWORD()
        if not _k32.GetExitCodeProcess(h, ctypes.byref(code)) or code.value != 259:  # STILL_ACTIVE
            return None
        c, e, k, u = (wintypes.FILETIME() for _ in range(4))
        if not _k32.GetProcessTimes(h, ctypes.byref(c), ctypes.byref(e), ctypes.byref(k), ctypes.byref(u)):
            return None
        return (c.dwHighDateTime << 32) | c.dwLowDateTime
    finally:
        _k32.CloseHandle(h)


def descendants(pid: int) -> list[int]:
    """PIDs of all descendants of pid (PowerShell CIM; only used on the timeout path)."""
    ps = ("Get-CimInstance Win32_Process | ForEach-Object { \"$($_.ProcessId) $($_.ParentProcessId)\" }")
    try:
        out = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, text=True, timeout=30).stdout
    except Exception:
        return []
    kids: dict[int, list[int]] = {}
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 2 and all(p.isdigit() for p in parts):
            kids.setdefault(int(parts[1]), []).append(int(parts[0]))
    found: list[int] = []
    todo = [pid]
    while todo:
        for child in kids.get(todo.pop(), []):
            if child not in found:
                found.append(child)
                todo.append(child)
    return found


def kill_tree(proc: subprocess.Popen) -> str:
    """Kill proc and all descendants; return '' or a description of survivors."""
    kids = descendants(proc.pid)
    victims = {proc.pid: process_start_time(proc.pid)}
    for k in kids:
        victims[k] = process_start_time(k)
    subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
    try:
        proc.wait(timeout=10)
    except subprocess.TimeoutExpired:
        pass
    time.sleep(0.5)
    alive = [p for p, st in victims.items() if st is not None and process_start_time(p) == st]
    for p in alive:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(p)], capture_output=True)
    time.sleep(0.5)
    alive = [p for p, st in victims.items() if st is not None and process_start_time(p) == st]
    return f"SURVIVING PIDs {alive}" if alive else ""


# ----------------------------------------------------------------------------- locks
LOCK_LIMITS = {"capture": 1, "blender_mcp": 1}


def _lock_path(name: str) -> Path:
    return LOCK_DIR / f"{name}.lock"


def _read_lock(path: Path) -> tuple[str, dict | None]:
    """(raw text, parsed dict or None when missing/unreadable/invalid)."""
    try:
        raw = path.read_text()
    except OSError:
        return "", None
    try:
        data = json.loads(raw)
        int(data["pid"])
        int(data["start_time"])
        return raw, data
    except (ValueError, KeyError, TypeError):
        return raw, None


def _holder_alive(data: dict | None) -> bool:
    if data is None:
        return False  # unreadable/invalid lock counts as stale
    return process_start_time(int(data["pid"])) == int(data["start_time"])


def lock_holder_alive(path: Path) -> bool:
    return _holder_alive(_read_lock(path)[1])


def _create_exclusive(path: Path, content: str) -> bool:
    """Atomically create path with its FULL content, or return False when it already exists.
    Writes a private temp file and hard-links it into place: the link either fails (exists) or the file
    appears complete, so no reader ever sees a half-written lock."""
    tmp = path.with_name(f"{path.name}.{os.getpid()}.{time.monotonic_ns()}.tmp")
    fd = os.open(tmp, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
    try:
        with os.fdopen(fd, "w") as f:
            f.write(content)
        try:
            os.link(tmp, path)
            return True
        except FileExistsError:
            return False
    finally:
        try:
            os.unlink(tmp)
        except OSError:
            pass


def _takeover_stale(path: Path) -> None:
    """Remove path only if it is stale, re-checked while holding the `<name>.takeover` guard, so that at most one
    process at a time can remove a lock and nobody removes a lock that was legitimately taken after the first look."""
    guard = path.with_name(path.name + ".takeover")
    if not _create_exclusive(guard, str(os.getpid())):
        try:  # guard left behind by a crashed process (it is held for microseconds)
            if time.time() - guard.stat().st_mtime > 10:
                guard.unlink()
        except OSError:
            pass
        return
    try:
        raw, data = _read_lock(path)
        if raw and not _holder_alive(data):
            print(f"[gd] taking over stale lock '{path.stem}': {raw[:200]}")
            try:
                path.unlink()
            except OSError:
                pass
    finally:
        try:
            guard.unlink()
        except OSError:
            pass


def try_lock(name: str, pid: int, cmd: str) -> bool:
    start = process_start_time(pid)
    if start is None:
        raise ValueError(f"pid {pid} is not a running Windows process with a start time (MSYS/Git Bash $$ pids do not count)")
    LOCK_DIR.mkdir(parents=True, exist_ok=True)
    path = _lock_path(name)
    content = json.dumps({"pid": pid, "start_time": start, "cmd": cmd})
    for _ in range(3):
        if _create_exclusive(path, content):
            return True
        raw, data = _read_lock(path)
        if raw and _holder_alive(data):
            return False
        _takeover_stale(path)
    return False


def acquire(names: list[str], pid: int, cmd: str, wait: float) -> str | None:
    deadline = time.time() + wait
    announced = False
    while True:
        for n in names:
            if try_lock(n, pid, cmd):
                return n
        if time.time() >= deadline:
            return None
        if not announced:
            print(f"[gd] waiting for lock {names} ...")
            announced = True
        time.sleep(1.0)


HELD_ENV = "SR_GD_HELD_LOCKS"


def held_by_parent(name: str) -> bool:
    """True when a `gd.py lock <name> -- ...` parent already holds this lock for us (re-entrant)."""
    return name in os.environ.get(HELD_ENV, "").split(",")


def release(name: str) -> None:
    try:
        _lock_path(name).unlink()
    except OSError:
        pass


# ----------------------------------------------------------------------------- running and scanning
def godot_bin() -> str:
    exe = os.environ.get("GODOT_BIN") or str(GODOT_DEFAULT)
    if not Path(exe).exists():
        sys.exit(f"[gd] Godot executable not found: {exe} (set GODOT_BIN)")
    return exe


def blender_bin() -> str:
    exe = os.environ.get("BLENDER_BIN") or str(BLENDER_DEFAULT)
    if not Path(exe).exists():
        sys.exit(f"[gd] Blender executable not found: {exe} (set BLENDER_BIN)")
    return exe


def log_path(tag: str) -> Path:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    now = datetime.now()
    return LOG_DIR / f"{tag}-{now.strftime('%Y%m%d-%H%M%S')}-{now.microsecond // 1000:03d}.log"


class Result:
    def __init__(self, tag: str) -> None:
        self.tag = tag
        self.ok = True
        self.reasons: list[str] = []
        self.log: Path | None = None
        self.seconds = 0.0
        self.exit_code: int | None = None
        self.text = ""

    def fail(self, why: str) -> None:
        self.ok = False
        self.reasons.append(why)


def scan_hits(path: Path, patterns: list[str]) -> list[str]:
    allow = [re.compile(p) for p in ALLOW_PATTERNS]
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return []
    return [ln for ln in text.splitlines() if any(p in ln for p in patterns) and not any(a.search(ln) for a in allow)]


def scan_log(text: str, patterns: list[str], require_test_done: bool, required: list[str], res: Result,
             silent: bool = False) -> None:
    allow = [re.compile(p) for p in ALLOW_PATTERNS]
    hits = [ln for ln in text.splitlines()
            if any(p in ln for p in patterns) and not any(a.search(ln) for a in allow)]
    if hits:
        res.fail(f"{len(hits)} error line(s) in log, first: {hits[0].strip()[:200]}")
    n_err = sum(1 for ln in text.splitlines() if ENGINE_ERROR.match(ln))
    if not silent:
        print(f"[gd] engine ERROR lines: {n_err}" + ("  (allowed unless they also match a failure pattern; review them in the log)" if n_err else ""))
    for marker in required:
        if marker not in text:
            res.fail(f"required line '{marker}' missing from log" + (" (the capture did not finish: cut short by --quit-after or crashed; its PNGs are incomplete)" if marker == "[CAPTURE] done" else ""))
    if require_test_done:
        found = list(TEST_DONE.finditer(text))
        m = found[-1] if found else None
        if m is None:
            res.fail("no '[TEST] done' line in log")
        elif int(m.group(2)) > 0:
            res.fail(f"[TEST] done reports failed={m.group(2)}")


def run_process(tag: str, argv: list[str], timeout: float, patterns: list[str] | None = None,
                require_test_done: bool = False, required: list[str] | None = None,
                quiet: bool = False, silent: bool = False, abort: threading.Event | None = None) -> Result:
    res = Result(tag)
    res.log = log_path(tag)
    t0 = time.time()
    with open(res.log, "wb") as lf:
        lf.write(f"[gd] cmd: {subprocess.list2cmdline(argv)}\n".encode("utf-8", "replace"))      # first line of every log: how it was started
        lf.flush()
        try:
            proc = subprocess.Popen(argv, stdout=lf, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                                    cwd=str(ROOT), creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
        except OSError as e:   # e.g. a command line over Windows' 32,767 characters: say so now, and stop the other workers
            res.fail(f"could not start the process (command line of {len(subprocess.list2cmdline(argv))} characters): {e}")
            lf.write(f"[gd] {res.reasons[-1]}\n".encode("utf-8", "replace"))
            print(f"[gd] {tag}: {res.reasons[-1]}", flush=True)
            if abort is not None:
                abort.set()
            return res
        pats = patterns if patterns is not None else FAIL_PATTERNS
        aborted_at: float | None = None
        try:
            while proc.poll() is None:
                time.sleep(0.5)
                elapsed = time.time() - t0
                if abort is not None and abort.is_set():
                    res.fail("stopped: another worker could not start")
                    break
                if elapsed > timeout:
                    res.fail(f"TIMEOUT after {timeout:.0f}s, process tree killed")
                    break
                # A failed script can leave Godot running (or idling until --quit-after); give it 5s, then kill.
                if aborted_at is None and scan_hits(res.log, pats):
                    aborted_at = time.time()
                elif aborted_at is not None and time.time() - aborted_at > 5:
                    res.fail("error in log and process still running after 5s, process tree killed")
                    break
            if proc.poll() is None:
                surv = kill_tree(proc)
                if surv:
                    res.fail(surv)
                else:
                    lf.write(b"\n[gd] killed by gd.py; no surviving processes\n")
        except BaseException:
            kill_tree(proc)
            raise
    res.seconds = time.time() - t0
    res.exit_code = proc.returncode
    res.text = res.log.read_text(encoding="utf-8", errors="replace").split("\n", 1)[-1]      # without the cmd line: it is not output to scan
    if res.exit_code != 0 and not res.reasons:
        res.fail(f"exit code {res.exit_code}")
    scan_log(res.text, patterns if patterns is not None else FAIL_PATTERNS, require_test_done, required or [], res, silent)
    if not silent:
        report(res, quiet)
    return res


def report(res: Result, quiet: bool = False) -> None:
    lines = res.text.splitlines()
    interesting = []
    failing = False                               # the indented lines after a failed test are its messages
    for ln in lines:
        failing = "[TEST] fail" in ln or (failing and ln.startswith("    "))
        if failing or "[TEST] done" in ln or "[PARSE]" in ln or "[CONTENT]" in ln or "[ASSETS]" in ln:
            interesting.append(ln)
    if not interesting:
        interesting = lines[-4:]
    verdict = "PASS" if res.ok else "FAIL"
    print(f"[gd] {res.tag}: {verdict} in {res.seconds:.1f}s (exit {res.exit_code}) log={res.log}")
    if not quiet or not res.ok:
        for ln in interesting[:40]:
            print("     " + re.sub(r"\x1b\[[0-9;]*m", "", ln).rstrip()[:240])
    for r in res.reasons:
        print(f"[gd]   reason: {r}")


BACKGROUND_ARG = "--sr-background"  # read by src/autoload/background_mode.gd
BACKGROUND_POS = "-20000,-20000"     # off every monitor: the window renders but is never seen


SOUND_ON = os.environ.get("SFSR_SOUND", "") == "1"


def wants_breadcrumbs(name: str, user: list[str]) -> bool:
    """Captures run with --accurate-breadcrumbs, so a lost graphics device names the exact pass in the log. It adds
    barriers and slows rendering, so runs that measure frame time (--gpu, or a scene named *bench*) go without it."""
    if os.environ.get("SFSR_BREADCRUMBS", "") == "0":
        return False
    return "bench" not in name and not any(u == "--gpu" or u.startswith("--gpu=") for u in user)


def godot_argv(headless: bool, quit_after: int | None, scene: str | None, user_args: list[str],
               import_only: bool = False, fixed_fps: bool = False, background: bool = False,
               breadcrumbs: bool = False) -> list[str]:
    argv = [godot_bin(), "--path", str(ROOT)]
    if breadcrumbs:
        argv.append("--accurate-breadcrumbs")
    if not SOUND_ON:  # the human's rule: tools run silent unless a sound test asks for it (--sound or SFSR_SOUND=1)
        argv += ["--audio-driver", "Dummy"]
    if headless:
        argv.append("--headless")
    elif background:  # rendering needs a real window (headless has no GPU renderer); keep it off-screen
        argv += ["--position", BACKGROUND_POS]
        user_args = [BACKGROUND_ARG] + list(user_args)
    if fixed_fps:  # deterministic 1/60 s frames (or 1/N s, P3-A: a render rate that is not the physics rate), no wall-clock sync (NOT Engine.time_scale, architecture.md 5.2)
        argv += ["--fixed-fps", str(fixed_fps) if isinstance(fixed_fps, int) and fixed_fps > 1 else "60", "--disable-vsync"]
    if import_only:
        argv.append("--import")
    if quit_after is not None:
        argv += ["--quit-after", str(quit_after)]
    if scene:
        argv.append(scene)
    if user_args:
        argv += ["--"] + user_args
    return argv


# ----------------------------------------------------------------------------- commands
def cmd_import(a: argparse.Namespace, quiet: bool = False) -> Result:
    return run_process("import", godot_argv(True, 1200, None, [], import_only=True), a.timeout or 300, quiet=quiet)


TEST_SUITE_DIRS = {"unit": ["unit"], "integration": ["integration"], "sim": ["sim"], "all": ["unit", "integration"]}
TIMES_FILE = LOG_DIR / "test-times.json"   # per-file milliseconds of the last run, used to balance workers
TEST_LINE = re.compile(r"^\[TEST\] (pass|fail) (res://\S+?::\S+) (\d+)")


def default_jobs() -> int:
    return max(1, min(6, (os.cpu_count() or 2) // 2))


def discover_test_files(suite: str) -> list[str]:
    """res:// paths of every test_*.gd under the suite's trees (same rules as run_tests.gd: helpers/ fixtures/ skipped)."""
    out: list[str] = []
    for d in TEST_SUITE_DIRS[suite]:
        base = ROOT / "tests" / d
        for p in sorted(base.rglob("test_*.gd")):
            rel = p.relative_to(ROOT).as_posix()
            if any(part in ("helpers", "fixtures") for part in p.relative_to(base).parts[:-1]):
                continue
            out.append("res://" + rel)
    return out


SPLIT_FILE_MS = 5000   # a file known to take longer than this is sharded per test method
GD_STRING_OR_COMMENT = re.compile(r'''("""(?:\\.|[^\\])*?"""|'{3}(?:\\.|[^\\])*?'{3})|("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|#[^\n]*''')
GD_TEST_FUNC = re.compile(r"^(?:@\w+(?:\([^)\n]*\))?[ \t]+)*(?:static[ \t]+)?func[ \t]+(test_\w+)", re.M)   # indented = inner class: not a test
GD_EXTENDS = re.compile(r"""^(?:class_name[ \t]+\w+[ \t]+)?extends[ \t]+("[^"\n]+"|'[^'\n]+'|\w+)""", re.M)
GD_CLASS_NAME = re.compile(r"^class_name[ \t]+(\w+)", re.M)


def _gd_code(path: Path) -> str:
    """GDScript source without comments and triple-quoted strings ('' when unreadable)."""
    try:
        text = path.read_text(encoding="utf-8-sig", errors="replace")
    except OSError:
        return ""
    return GD_STRING_OR_COMMENT.sub(lambda m: m.group(2) or '''""''' if m.group(1) or m.group(2) else "", text)


@functools.lru_cache(maxsize=None)
def _class_paths(root: Path) -> dict[str, Path]:
    found: dict[str, Path] = {}
    for d in ("tests", "src", "tools", "addons"):
        for p in (root / d).rglob("*.gd"):
            m = GD_CLASS_NAME.search(_gd_code(p))
            if m:
                found[m.group(1)] = p
    return found


def discover_test_methods(res_path: str) -> list[str]:
    """The `test_*` methods run_tests.gd will find in this file: its own and those of its base scripts."""
    path: Path | None = ROOT / res_path[6:]
    names: set[str] = set()
    seen: set[Path] = set()
    while path is not None and path not in seen:
        seen.add(path)
        code = _gd_code(path)
        names.update(GD_TEST_FUNC.findall(code))
        m = GD_EXTENDS.search(code)
        if m is None:
            break
        base = m.group(1)
        if base[0] in "\"'":
            base = base[1:-1]
            path = ROOT / base[6:] if base.startswith("res://") else path.parent / base
        else:
            path = _class_paths(ROOT).get(base)   # None for an engine class
    return sorted(names)


def balance(files: list[str], jobs: int) -> list[list[str]]:
    """Longest-processing-time-first split over `jobs` workers. Work units are files, or `file::method` for a file
    that took > SPLIT_FILE_MS last time. The method names always come from the file itself; the last run's timings
    (TIMES_FILE) only weigh them (a new method gets the file's mean), else the file size."""
    try:
        known: dict[str, float] = json.loads(TIMES_FILE.read_text())
    except (OSError, ValueError):
        known = {}
    units: list[tuple[str, float]] = []
    for f in files:
        names = [f"{f}::{n}" for n in discover_test_methods(f)]
        timed = {k: float(known[k]) for k in names if k in known}
        mean = sum(timed.values()) / len(timed) if timed else 0.0
        methods = {k: timed.get(k, mean) for k in names} if timed else {}
        if methods and sum(methods.values()) > SPLIT_FILE_MS:
            units += [(k, v + 50.0) for k, v in methods.items()]
            continue
        try:
            size_w = (ROOT / f[6:]).stat().st_size / 2.0
        except OSError:
            size_w = 0.0
        units.append((f, (sum(methods.values()) if methods else size_w) + 1500.0))   # + process start-up share
    bins: list[list[str]] = [[] for _ in range(max(1, min(jobs, len(units))))]
    load = [0.0] * len(bins)
    for u, w in sorted(units, key=lambda x: x[1], reverse=True):
        i = load.index(min(load))
        bins[i].append(u)
        load[i] += w
    return [b for b in bins if b]


def shard_files(files: list[str], shard: str) -> list[str]:
    """The files of part `k/n` (1-based): the same split on every machine, weighed by file size only, so that the parts together are the whole suite."""
    m = re.fullmatch(r"(\d+)/(\d+)", shard)
    if m is None or not 1 <= int(m.group(1)) <= int(m.group(2)):
        sys.exit(f"[gd] --shard wants k/n with 1 <= k <= n, not {shard!r}")
    parts: list[list[str]] = [[] for _ in range(int(m.group(2)))]
    load = [0] * len(parts)
    size = {f: len((ROOT / f[6:]).read_bytes().replace(b"\r\n", b"\n")) for f in files}      # the same with either line ending
    for f in sorted(files, key=lambda x: (-size[x], x)):
        i = load.index(min(load))
        parts[i].append(f)
        load[i] += size[f] + 2000
    return sorted(parts[int(m.group(1)) - 1])


RAN_LINE = re.compile(r"^\[TEST\] (?:pass|fail) (res://\S+?)::(\w+)")
HAVE_LINE = re.compile(r"^\[TEST\] have (res://\S+?)::(\w+)")   # worker 0's own listing of the suite (run_tests.gd --lint)


def tests_not_run(files: list[str], filt: str, outputs: list[str], elsewhere: frozenset[str] = frozenset()) -> list[str]:
    """`file::method` entries that exist (parsed here, plus what the engine listed) and match the filter, but have
    no pass/fail line in any worker's output. `elsewhere`: files that another part of the suite (--shard) runs."""
    expected = {(f, n) for f in files for n in discover_test_methods(f)}
    ran: set[tuple[str, str]] = set()
    for text in outputs:
        for ln in text.splitlines():
            ln = re.sub(r"\x1b\[[0-9;]*m", "", ln)
            have, done = HAVE_LINE.match(ln), RAN_LINE.match(ln)
            if have and have.group(1) not in elsewhere:
                expected.add((have.group(1), have.group(2)))
            if done:
                ran.add((done.group(1), done.group(2)))
    return sorted(f"{f}::{n}" for f, n in expected - ran if not filt or filt in f or filt in n)


def cmd_test(a: argparse.Namespace, quiet: bool = False, suite: str | None = None) -> Result:
    suite = suite or a.suite
    jobs = getattr(a, "jobs", 0) or default_jobs()
    shard = getattr(a, "shard", "") or ""
    base_user = [f"--suite={suite}"]
    if getattr(a, "filter", None):
        base_user.append(f"--filter={a.filter}")
    scene = "res://tests/framework/run_tests.tscn"
    timeout = a.timeout or 1800      # per worker: the whole suite takes 10 to 30 minutes; 180 s cut off 5 of 6 workers
    if jobs <= 1 and not shard:
        return run_process(f"test-{suite}", godot_argv(True, TEST_QUIT_FRAMES, scene, base_user, fixed_fps=True), timeout,
                           require_test_done=True, quiet=quiet)
    files = discover_test_files(suite)
    elsewhere: frozenset[str] = frozenset()
    if shard:
        whole, files = files, shard_files(files, shard)
        elsewhere = frozenset(whole) - frozenset(files)
    groups = balance(files, jobs)
    if len(groups) <= 1 and not shard:
        return run_process(f"test-{suite}", godot_argv(True, TEST_QUIT_FRAMES, scene, base_user, fixed_fps=True), timeout,
                           require_test_done=True, quiet=quiet)
    t0 = time.time()
    results: list[Result] = []
    abort = threading.Event()   # set by a worker that cannot start: the others stop instead of running on for nothing
    with ThreadPoolExecutor(max_workers=len(groups)) as pool:
        futs = []
        for i, g in enumerate(groups):
            # the list goes in a file: the whole suite does not fit on a Windows command line
            listing = log_path(f"test-{suite}-w{i}-files").with_suffix(".txt")
            listing.write_text("\n".join(g) + "\n", encoding="utf-8")
            user = base_user + ["--files=@" + listing.as_posix()] + (["--lint"] if i == 0 and shard.split("/")[0] in ("", "1") else [])
            futs.append(pool.submit(run_process, f"test-{suite}-w{i}", godot_argv(True, TEST_QUIT_FRAMES, scene, user, fixed_fps=True),
                                    timeout, None, True, None, True, True, abort))
        results = [f.result() for f in futs]
    merged = Result(f"test-{suite}")
    merged.seconds = time.time() - t0
    merged.log = log_path(f"test-{suite}-merged")
    merged.exit_code = 0 if all(r.exit_code == 0 for r in results) else 1
    total = failed = 0
    lines: list[str] = []
    per_file: dict[str, int] = {}
    for r in results:
        if not r.ok:
            merged.fail(f"{r.tag} FAILED: " + "; ".join(r.reasons) + f" (log {r.log})")
        m = list(TEST_DONE.finditer(r.text))
        if m:
            total += int(m[-1].group(1))
            failed += int(m[-1].group(2))
        for ln in r.text.splitlines():
            ln = re.sub(r"\x1b\[[0-9;]*m", "", ln).rstrip()
            if ln.startswith("[TEST] pass") or ln.startswith("[TEST] fail") or (ln.startswith("    ") and lines and not lines[-1].startswith("[TEST] pass")):
                lines.append(ln)
            tm = TEST_LINE.match(ln)
            if tm:
                per_file[tm.group(2)] = int(tm.group(3))
    # after a worker that never started, a list of every test not run would only bury the reason
    missing = [] if abort.is_set() else tests_not_run(files, getattr(a, "filter", "") or "", [r.text for r in results], elsewhere)
    if missing:
        merged.exit_code = 1
        merged.fail(f"{len(missing)} test(s) did NOT RUN: " + ", ".join(missing))
        lines += [f"[TEST] fail {m} did not run" for m in missing]
        total += len(missing)
        failed += len(missing)
    merged.text = "\n".join(lines) + f"\n[TEST] done total={total} failed={failed}\n"
    if not a.filter and not shard and not merged.reasons:
        try:
            TIMES_FILE.write_text(json.dumps(per_file))
        except OSError:
            pass
    merged.log.write_text(merged.text + "\n".join(f"[gd] worker {r.tag}: {'PASS' if r.ok else 'FAIL'} {r.seconds:.1f}s log={r.log}" for r in results) + "\n", encoding="utf-8")
    report(merged, quiet)
    for r in results:
        if not r.ok:
            print(f"[gd]   FAILED worker {r.tag}: " + "; ".join(r.reasons) + f"  log={r.log}")
    print(f"[gd]   workers: {', '.join(f'w{i}={r.seconds:.0f}s' for i, r in enumerate(results))}")
    if per_file:
        by_dir: dict[str, int] = {}
        for f, ms in per_file.items():
            k = f.split("/")[3]
            by_dir[k] = by_dir.get(k, 0) + ms
        print("[gd]   test time (summed over workers): " + ", ".join(f"{k}={v / 1000:.1f}s" for k, v in sorted(by_dir.items())))
    return merged


def cmd_capture(a: argparse.Namespace, extra: list[str]) -> Result:
    user = list(extra)
    fixed = 0
    for item in list(user):  # P3-A: --fixed-fps=N renders N deterministic frames per second (physics stays at its own rate)
        if item.startswith("--fixed-fps="):
            fixed = int(item.split("=", 1)[1])
    if a.out:
        user.insert(0, f"--out={Path(a.out).resolve()}")
    inherited = held_by_parent("capture")
    held = "capture" if inherited else acquire(["capture"], os.getpid(), f"capture {a.name}", 900)
    if held is None:
        print("[gd] could not get the capture lock")
        sys.exit(1)
    try:
        res = run_process(f"capture-{a.name}", godot_argv(False, 20000, f"res://tools/capture/{a.name}.tscn", user,
                                                             fixed_fps=fixed, background=not a.visible,
                                                             breadcrumbs=wants_breadcrumbs(a.name, user)),
                          a.timeout or 300, required=["[CAPTURE] done"])   # P3-Q: a run cut short by --quit-after never prints it: that is a FAIL
    finally:
        if not inherited:
            release(held)
    return res


def cmd_tool(a: argparse.Namespace, extra: list[str]) -> Result:
    scene = a.scene if a.scene.startswith("res://") else "res://" + a.scene.replace("\\", "/")
    return run_process("tool-" + Path(scene).stem, godot_argv(True, 20000, scene, extra), a.timeout or 300)


def cmd_play(a: argparse.Namespace, extra: list[str]) -> int:
    if a.build and not cmd_import(a).ok:
        return 1
    argv = godot_argv(False, None, a.scene, extra, background=a.background)
    proc = subprocess.Popen(argv, cwd=str(ROOT))
    try:
        return proc.wait()
    except KeyboardInterrupt:
        kill_tree(proc)
        return 130


def cmd_forge(a: argparse.Namespace, extra: list[str]) -> Result:
    script = Path(a.script)
    if not script.is_absolute():
        script = (Path.cwd() / script) if (Path.cwd() / script).exists() else ROOT / script
    is_blender = "import bpy" in script.read_text(encoding="utf-8", errors="replace")
    if not is_blender:
        return run_process("forge-" + script.stem, [sys.executable, "-I", str(script), a.recipe] + extra,
                           a.timeout or 600, patterns=["Traceback (most recent call last)"])
    held = acquire(BLENDER_SLOTS, os.getpid(), f"forge {script.name}", 1800)
    if held is None:
        print("[gd] no Blender slot became free")
        sys.exit(1)
    try:
        argv = [blender_bin(), "--background", "--factory-startup", "--python", str(script), "--", a.recipe] + extra
        return run_process("forge-" + script.stem, argv, a.timeout or 900, patterns=BLENDER_FAIL_PATTERNS)
    finally:
        release(held)


def cmd_check(a: argparse.Namespace) -> int:
    t0 = time.time()
    steps: list[tuple[str, bool]] = []

    def step(name: str, res: Result) -> bool:
        steps.append((name, res.ok))
        return res.ok

    selftest = ROOT / "tools/validate/test_gd_tests.py"   # no Godot, about a second: the runner must not skip tests
    if selftest.exists() and not step("gd self-test", run_process("check-gd-tests", [sys.executable, "-I", str(selftest)], a.timeout or 180,
                                                                patterns=["Traceback (most recent call last)", "[GDTESTS] fail"],
                                                                required=["[GDTESTS] done failed=0"], quiet=True)):
        print("[gd] check FAILED: gd self-test")
        return 1
    recipes = ROOT / "tools/validate/test_recipes.py"    # no Godot, about a second: the recipe writer must yield what is in the repository
    if recipes.exists() and not step("recipes", run_process("check-recipes", [sys.executable, "-I", str(recipes)], a.timeout or 180,
                                                           patterns=["Traceback (most recent call last)", "[RECIPES] fail"],
                                                           required=["[RECIPES] done failed=0"], quiet=True)):
        print("[gd] check FAILED: recipes")
        return 1
    ok = step("import", cmd_import(a, quiet=True))
    if ok:
        ok = step("parse", run_process("check-parse", godot_argv(True, 20000, "res://tools/validate/parse_all.tscn", []),
                                       a.timeout or 180, required=["[PARSE] done"], quiet=True))
    if ok and (ROOT / "tools/validate/content.tscn").exists():
        ok = step("content", run_process("check-content", godot_argv(True, 20000, "res://tools/validate/content.tscn", []),
                                         a.timeout or 180, patterns=FAIL_PATTERNS + ["[CONTENT] fail"],
                                         required=["[CONTENT] done errors=0 "], quiet=True))
        if ok:   # each rule must still catch its deliberately broken sample (tests/fixtures/validate/content)
            ok = step("content fixtures", run_process("check-content-fx", godot_argv(True, 20000, "res://tools/validate/content.tscn", ["--fixtures"]),
                                                      a.timeout or 180, required=["[CONTENT] fixtures done"], quiet=True))
    if ok and not a.no_tests:   # unit + integration in ONE worker pool (suite "all"), so the fast unit files fill gaps between slow ones
        a.filter = ""
        ok = step("test unit+integration", cmd_test(a, quiet=True, suite="all"))
    lock_test = ROOT / "tools/validate/test_locks.py"
    if ok and lock_test.exists() and os.environ.get("GD_CHECK_LOCKS") == "1":
        ok = step("locks", run_process("check-locks", [sys.executable, "-I", str(lock_test)], a.timeout or 180,
                                       patterns=["Traceback (most recent call last)", "NOT refused", "round "], quiet=True))
    disk_test = ROOT / "tools/validate/test_disk_care.py"
    if ok and disk_test.exists() and os.environ.get("GD_CHECK_LOCKS") == "1":
        ok = step("disk care", run_process("check-disk-care", [sys.executable, "-I", str(disk_test)], a.timeout or 180,
                                           patterns=["Traceback (most recent call last)", "[DISKCARE] fail"],
                                           required=["[DISKCARE] done failed=0"], quiet=True))
    assets = ROOT / "tools/validate/assets.py"
    if ok and assets.exists():
        ok = step("assets", run_process("check-assets", [sys.executable, "-I", str(assets)], a.timeout or 180,
                                        patterns=["Traceback (most recent call last)", "[ASSETS] fail"],
                                        required=["[ASSETS] done errors=0 "], quiet=True))
        if ok:   # each rule must still catch its deliberately broken sample (tests/fixtures/validate/assets)
            ok = step("assets fixtures", run_process("check-assets-fx", [sys.executable, "-I", str(assets), "--fixtures"],
                                                     a.timeout or 180, patterns=["Traceback (most recent call last)"],
                                                     required=["[ASSETS] fixtures done"], quiet=True))
    total = time.time() - t0
    print("[gd] check summary: " + ", ".join(f"{n}={'ok' if s else 'FAIL'}" for n, s in steps))
    print(f"[gd] check {'PASSED' if ok else 'FAILED'} in {total:.1f}s" + ("" if total < 180 else "  (over the 3 minute target)"))
    return 0 if ok else 1


def cmd_lock(a: argparse.Namespace) -> int:
    command = [c for c in a.command]
    if command and command[0] == "--":
        command = command[1:]
    if not command and not a.pid:
        print("[gd] refusing: `lock <name>` needs `-- <command...>` (held while it runs) or `--pid <running Windows pid>`;\n"
              "     a lock owned by a short-lived shell would be stale at once.")
        return 2
    if command:
        owner, label = os.getpid(), "manual lock: " + " ".join(command)[:100]
    else:
        owner, label = a.pid, "manual lock (pid)"
    try:
        held = acquire([a.name], owner, label, a.wait)
    except ValueError as e:
        print(f"[gd] refusing: {e}")
        return 2
    if held is None:
        path = _lock_path(a.name)
        print(f"[gd] lock '{a.name}' is held: {path.read_text(errors='replace') if path.exists() else '?'}")
        return 1
    print(f"[gd] lock '{a.name}' taken for pid {owner}")
    if not command:
        return 0
    try:
        env = dict(os.environ)
        env[HELD_ENV] = ",".join(x for x in [env.get(HELD_ENV, ""), a.name] if x)
        proc = subprocess.Popen(command, cwd=os.getcwd(), env=env)
        try:
            return proc.wait()
        except KeyboardInterrupt:
            kill_tree(proc)
            return 130
    except OSError as e:
        print(f"[gd] cannot run command: {e}")
        return 127
    finally:
        release(held)


def cmd_unlock(a: argparse.Namespace) -> int:
    release(a.name)
    print(f"[gd] lock '{a.name}' released")
    return 0


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(errors="replace")
    ap = argparse.ArgumentParser(prog="gd.py", description="Godot runner (see module docstring)")
    ap.add_argument("--timeout", type=float, default=0, help="wall-clock timeout in seconds")
    ap.add_argument("--sound", action="store_true", help="real audio output (default: silent Dummy audio driver)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("import")
    t = sub.add_parser("test")
    t.add_argument("suite", choices=["unit", "integration", "sim", "all"])
    t.add_argument("--filter", default="")
    t.add_argument("--jobs", type=int, default=0, help="worker Godot processes (default CPU cores/2, max 6; 1 = single process)")
    t.add_argument("--shard", default="", help="k/n: only part k of n of the suite's files (the parts run on different machines)")
    c = sub.add_parser("capture")
    c.add_argument("name")
    c.add_argument("--out", default="")
    c.add_argument("--visible", action="store_true", help="show the capture window (default: off-screen, unfocusable)")
    ck = sub.add_parser("check")
    ck.add_argument("--jobs", type=int, default=0)
    ck.add_argument("--no-tests", action="store_true", help="every step but the tests (they run apart, in parts)")
    tl = sub.add_parser("tool")
    tl.add_argument("scene")
    p = sub.add_parser("play")
    p.add_argument("scene", nargs="?", default="")
    p.add_argument("--build", action="store_true")
    p.add_argument("--background", action="store_true", help="off-screen, unfocusable window that never grabs the mouse (bots, playtest harness)")
    f = sub.add_parser("forge")
    f.add_argument("script")
    f.add_argument("recipe")
    lk = sub.add_parser("lock")
    lk.add_argument("name")
    lk.add_argument("--wait", type=float, default=0)
    lk.add_argument("--pid", type=int, default=0)
    ul = sub.add_parser("unlock")
    ul.add_argument("name")

    argv = sys.argv[1:]
    lock_command: list[str] = []
    if "lock" in argv and "--" in argv:  # everything after the first `--` is the command a manual lock is held for
        i = argv.index("--")
        argv, lock_command = argv[:i], argv[i + 1:]
    a, extra = ap.parse_known_args(argv)
    global SOUND_ON
    SOUND_ON = SOUND_ON or a.sound
    a.command = lock_command
    if a.cmd == "import":
        return 0 if cmd_import(a).ok else 1
    if a.cmd == "test":
        return 0 if cmd_test(a).ok else 1
    if a.cmd == "capture":
        return 0 if cmd_capture(a, extra).ok else 1
    if a.cmd == "check":
        return cmd_check(a)
    if a.cmd == "tool":
        return 0 if cmd_tool(a, extra).ok else 1
    if a.cmd == "play":
        return cmd_play(a, extra)
    if a.cmd == "forge":
        return 0 if cmd_forge(a, extra).ok else 1
    if a.cmd == "lock":
        return cmd_lock(a)
    return cmd_unlock(a)


if __name__ == "__main__":
    sys.exit(main())
