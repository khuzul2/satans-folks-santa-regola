#!/usr/bin/env python3
"""Disk clean-up self-test: a throwaway repository with worktrees, backups, logs and test exports in a temporary
folder; every refusal and every removal of tools/disk_care.py is proved on it. Never touches real folders.
Run: python -I tools/validate/test_disk_care.py"""
import _winapi
import importlib.util
import os
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

TOOL = Path(os.environ.get("DISK_CARE_PATH") or Path(__file__).resolve().parent.parent / "disk_care.py")
OLD = time.time() - 10 * 86400
BAD: list[str] = []


def check(ok: bool, what: str) -> None:
    if not ok:
        BAD.append(what)
        print(f"[DISKCARE] fail {what}")


def write(path: Path, text: str = "x", old: bool = True) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    if old:
        os.utime(path, (OLD, OLD))
    return path


def git(cwd: Path, *args: str) -> str:
    env = dict(os.environ, GIT_AUTHOR_DATE=f"{int(OLD)} +0000", GIT_COMMITTER_DATE=f"{int(OLD)} +0000",
               GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
    return subprocess.run(["git", "-C", str(cwd), "-c", "user.name=test", "-c", "user.email=test@example.invalid",
                           "-c", "core.autocrlf=false", *args], check=True, capture_output=True, text=True, env=env).stdout


def snapshot(root: Path) -> dict[str, tuple[int, int]]:
    """Every file with size and mtime, without entering junctions."""
    out: dict[str, tuple[int, int]] = {}
    todo = [root]
    while todo:
        with os.scandir(todo.pop()) as entries:
            for e in entries:
                st = e.stat(follow_symlinks=False)
                reparse = st.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT
                if stat.S_ISDIR(st.st_mode) and not reparse:
                    todo.append(Path(e.path))
                out[e.path] = (0, 0) if stat.S_ISDIR(st.st_mode) else (st.st_size, st.st_mtime_ns)
    return out


def sleeper(*args: str, cwd: Path | None = None) -> subprocess.Popen:
    return subprocess.Popen([sys.executable, "-I", "-c", "import time; time.sleep(120)", *args], cwd=cwd)


def main() -> int:
    t0 = time.time()
    children: list[subprocess.Popen] = []
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp_name:
        tmp = Path(os.path.realpath(tmp_name))
        repo, scratch, review, kept = tmp / "repo", tmp / "scratch", tmp / "sfsr-review", tmp / "sfsr-kept"
        home = repo / ".claude" / "worktrees"
        base = [sys.executable, "-I", str(TOOL), "--repo", str(repo), "--scratch", str(scratch), "--review", str(review),
                "--kept", str(kept), "--transcripts", str(tmp / "transcripts"), "--log-min-bytes", "100", "--big-bytes", "100"]

        def run(*args: str, cwd: Path = tmp, extra: tuple[str, ...] = ()) -> tuple[int, str]:
            r = subprocess.run(base + list(extra) + list(args), cwd=cwd, capture_output=True, text=True, timeout=50)
            check("Traceback" not in r.stderr, f"traceback: {r.stderr[-600:]}")
            return r.returncode, r.stdout

        try:
            # ---- the repository and its worktrees
            repo.mkdir()
            git(repo, "init", "-q", "-b", "main")
            write(repo / ".gitignore", ".claude/\ncaptures/\n.godot/\n__pycache__/\n*.import\n")
            write(repo / "game.txt", "v1\n")
            git(repo, "add", ".")
            git(repo, "commit", "-qm", "one")
            git(repo, "update-ref", "refs/remotes/origin/main", "HEAD")
            names = ["merged", "unmerged", "dirty", "staged", "locked", "recent", "newfile", "inuse", "held",
                     "current", "rebasing", "hidden", "nested"]
            wt = {n: home / n for n in names}
            wt["outside"] = tmp / "elsewhere" / "outside"
            for n, p in wt.items():
                git(repo, "worktree", "add", "-q", "-b", f"task/{n}", str(p))
            write(wt["unmerged"] / "more.txt")
            git(wt["unmerged"], "add", "more.txt")
            git(wt["unmerged"], "commit", "-qm", "two")
            write(wt["dirty"] / "game.txt", "changed\n")
            write(wt["staged"] / "added.txt")
            git(wt["staged"], "add", "added.txt")
            git(repo, "worktree", "lock", "--reason", "test", str(wt["locked"]))
            merged = wt["merged"]
            write(merged / "captures" / "shot.png", "new capture")
            write(merged / "notes" / "todo.txt", "note")
            write(merged / ".godot" / "cache.bin")
            write(merged / "tool" / "__pycache__" / "a.pyc")
            write(merged / "model.png.import")
            write(tmp / "precious" / "keep.txt", "precious")
            _winapi.CreateJunction(str(tmp / "precious"), str(merged / "captures" / "link"))
            _winapi.CreateJunction(str(tmp / "precious"), str(merged / ".godot" / "link"))
            earlier = write(kept / "worktrees" / "merged" / "captures" / "shot.png", "earlier capture")
            write(wt["nested"] / "captures" / "clone" / ".git" / "HEAD")
            git(wt["hidden"], "update-index", "--assume-unchanged", "game.txt")
            write(wt["hidden"] / "game.txt", "hidden change\n")
            for n, p in wt.items():
                admin = Path(git(p, "rev-parse", "--absolute-git-dir").strip())
                if n == "rebasing":
                    (admin / "rebase-merge").mkdir()
                if n != "recent":
                    for f in (admin / "index", admin / "logs" / "HEAD"):
                        os.utime(f, (OLD, OLD))
            write(wt["newfile"] / "captures" / "fresh.png", old=False)

            # ---- review folder, logs
            for n in (2, 7, 9, 10):
                write(review / f"build{n}_backup" / "SantaRegola.exe")
            write(review / "build1_backup" / "SantaRegola.exe")
            tasks = scratch / "proj" / "session" / "tasks"
            big_old = write(tasks / "old.output", "y" * 500)
            big_new = write(tasks / "new.output", "y" * 500, old=False)
            small_old = write(tasks / "small.output", "y")
            other = write(scratch / "proj" / "session" / "other.output", "y" * 500)

            children.append(sleeper(str(wt["inuse"])))
            children.append(sleeper(cwd=wt["held"]))
            children.append(sleeper(str(review / "build2_backup" / "SantaRegola.exe")))
            time.sleep(0.5)

            # ---- a failing process listing deletes nothing
            before = snapshot(tmp)
            code, out = run("clean", "--apply", cwd=wt["current"], extra=("--powershell", str(tmp / "no-powershell.exe")))
            check(code == 1, "failed listing must exit 1")
            check("processes cannot be listed" in out, "failed listing must say why")
            check(snapshot(tmp) == before, "failed listing changed something")

            # ---- dry run
            code, out = run("clean", cwd=wt["current"])
            check(code == 0, f"dry run exit {code}: {out}")
            check("would remove" in out and str(merged) in out, "dry run does not list the merged worktree")
            check(snapshot(tmp) == before, "dry run changed something")

            # ---- apply
            code, out = run("clean", "--apply", cwd=wt["current"])
            print(out, end="") if os.environ.get("DISK_CARE_VERBOSE") else None
            check(code == 0, f"apply exit {code}: {out}")
            check(not merged.exists(), "merged and idle worktree was not removed")
            reasons = {"unmerged": "not merged", "dirty": "changed or staged", "staged": "changed or staged",
                       "locked": "locked", "recent": "days ago", "newfile": "days ago", "inuse": "in use by process",
                       "held": "cannot be renamed", "current": "current directory", "rebasing": "in progress",
                       "hidden": "assume-unchanged", "nested": "another git checkout", "outside": "not directly inside"}
            for n, why in reasons.items():
                check((wt[n] / "game.txt").is_file(), f"worktree {n} was removed")
                lines = [ln for ln in out.splitlines() if str(wt[n]).replace("\\", "/") in ln.replace("\\", "/")]
                check(any(" keep " in ln and why in ln for ln in lines), f"worktree {n}: reason '{why}' not printed: {lines}")
            check((tmp / "precious" / "keep.txt").read_text() == "precious", "a junction target was emptied")
            moved = kept / "worktrees" / "merged-2"
            check((moved / "captures" / "shot.png").is_file() and (moved / "captures" / "shot.png").read_text() == "new capture",
                  "ignored capture was lost")
            check((moved / "notes" / "todo.txt").is_file(), "untracked file was lost")
            check(earlier.read_text() == "earlier capture", "an earlier kept file was overwritten")
            check(not (moved / ".godot").exists() and not (moved / "model.png.import").exists()
                  and not (moved / "tool").exists() and not (moved / "captures" / "link").exists(), "cache or link was moved")
            branches = git(repo, "branch", "--list", "task/*")
            check(all(f"task/{n}" in branches for n in wt), "a branch was deleted")
            left = sorted(p.name for p in review.iterdir())
            # 10 and 9 are the newest (by number, not text); 2 is in use
            check(left == ["build10_backup", "build2_backup", "build9_backup"], f"backups left: {left}")
            check(not big_old.exists(), "large old log was not removed")
            check(big_new.exists() and small_old.exists() and other.exists(), "a log that must stay was removed")

            # ---- measured
            def export(path: Path, names_: tuple[str, ...] = ("SantaRegola.exe", "SantaRegola.pck")) -> Path:
                for name in names_:
                    write(path / name)
                return path

            good = export(scratch / "proj" / "session" / "spB")
            twin = export(scratch / "proj" / "session" / "spB2")
            _winapi.CreateJunction(str(tmp / "precious"), str(good / "link"))
            checkout = export(scratch / "checkout" / "inner")
            write(scratch / "checkout" / ".git" / "HEAD")
            export(scratch)  # the root itself
            junction = scratch / "proj" / "junction"
            _winapi.CreateJunction(str(export(tmp / "far")), str(junction))
            refusals = {"no pck": export(scratch / "a", ("SantaRegola.exe",)),
                        "no exe": export(scratch / "b", ("SantaRegola.pck",)),
                        "outside the roots": tmp / "far", "the root itself": scratch,
                        "backup": export(review / "build11_backup"), "builds folder": export(review / "builds"),
                        "inside a checkout": checkout, "a junction": junction, "through a junction": junction / ".",
                        "in use": export(scratch / "busy")}
            children.append(sleeper(str(refusals["in use"])))
            time.sleep(0.5)
            before = snapshot(tmp)
            for what, folder in refusals.items():
                code, out = run("measured", str(folder))
                check(code == 1 and " keep " in out, f"measured did not refuse: {what}: {out}")
            code, out = run("measured", str(good), extra=("--powershell", str(tmp / "no-powershell.exe")))
            check(code == 1 and "cannot be listed" in out, "measured must refuse when processes cannot be listed")
            check(snapshot(tmp) == before, "a refused measured changed something")
            code, out = run("measured", str(good))
            check(code == 0 and not good.exists() and "hard-linked" in out, f"measured did not delete a right folder: {out}")
            check(twin.is_dir() and (tmp / "precious" / "keep.txt").is_file(), "measured deleted too much")

            # ---- report is read-only; whole path parts
            before = snapshot(tmp)
            code, out = run("report")
            check(code == 0 and "free disk" in out and "large scratch folder" in out, f"report: {out}")
            check(snapshot(tmp) == before, "report changed something")
            spec = importlib.util.spec_from_file_location("disk_care_under_test", TOOL)
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            procs = mod.Processes("powershell")
            procs.loaded = True
            procs.rows = [{"ProcessId": 4, "ParentProcessId": 0, "Created": 0, "ExecutablePath": None,
                           "CommandLine": 'x "C:/Some\\Where/SPB2/a.exe" /c/some/where/spC'}]
            for path, used in (("C:\\some\\where\\spB", False), ("C:/some/where/spb2", True), ("C:\\Some\\Where\\spc", True)):
                try:
                    procs.check_unused(path)
                    check(not used, f"path match missed: {path}")
                except mod.Keep:
                    check(used, f"path match on part of a name: {path}")
        finally:
            for c in children:
                c.kill()
                c.wait()
    seconds = time.time() - t0
    check(seconds < 60, f"took {seconds:.0f} s, limit 60")
    print(f"[DISKCARE] done failed={len(BAD)} seconds={seconds:.1f}")
    return 1 if BAD else 0


if __name__ == "__main__":
    sys.exit(main())
