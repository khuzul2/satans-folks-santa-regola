#!/usr/bin/env python3
"""disk_care.py - keeps finished worktrees, old test exports and runaway logs from filling the disk.
Python 3.14, stdlib only, Windows. Rule of the tool: on any doubt, error or failed check, KEEP and say why.

Usage:
  python tools/disk_care.py report                  read-only: free disk, worktrees, review folder, scratch root,
                                                    conversation logs over 1 GB, kept folder, scratch folders over 5 GB
  python tools/disk_care.py clean                   dry run: what would be removed, its size, what is kept and why
  python tools/disk_care.py clean --apply           do it
  python tools/disk_care.py measured <folder>       delete ONE measured test export at once (no --apply)

`clean` removes only: (a) registered worktrees directly inside <main checkout>/.claude/worktrees that are unlocked,
unchanged, merged into main, idle and unused (files git does not track are first MOVED to the kept folder; branches
stay); (b) build<N>_backup folders in the review folder beyond the two highest N; (c) huge old command logs
<scratch>/*/*/tasks/*.output. Scratch folders are never deleted by `clean`.
Exit code: 0 success, 1 an apply step failed, `measured` refused, or processes could not be listed; 2 usage.
"""
from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import time
from ctypes import wintypes
from pathlib import Path

GB = 1024 ** 3
LINK_TAGS = (stat.IO_REPARSE_TAG_MOUNT_POINT, stat.IO_REPARSE_TAG_SYMLINK)
BACKUP_NAME = re.compile(r"^build(\d+)_backup$", re.IGNORECASE)
GIT_ENV_DROP = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
                "GIT_NAMESPACE", "GIT_ALTERNATE_OBJECT_DIRECTORIES")
IN_PROGRESS = ("MERGE_HEAD", "rebase-merge", "rebase-apply", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG", "sequencer")
PROBE_SUFFIX = ".diskcare-probe"


class Keep(Exception):
    """A check failed: the thing stays. The message is the reason."""


class Failed(Exception):
    """An apply step failed after it had started."""


# ----------------------------------------------------------------------------- paths
def long(p: str | Path) -> str:
    """Extended-length form, so deep trees do not fail at 260 characters."""
    s = os.path.abspath(p)
    if s.startswith("\\\\?\\"):
        return s
    return "\\\\?\\UNC\\" + s[2:] if s.startswith("\\\\") else "\\\\?\\" + s


def norm(p: str | Path) -> str:
    """Comparable form: long names, links resolved, forward slashes, no case."""
    s = os.path.realpath(p)
    if s.startswith("\\\\?\\"):
        s = s[4:]
    return s.replace("\\", "/").rstrip("/").casefold()


def inside(child: str | Path, parent: str | Path) -> bool:
    """child lies strictly inside parent, on whole path parts."""
    return norm(child).startswith(norm(parent) + "/")


def overlaps(a: str | Path, b: str | Path) -> bool:
    return norm(a) == norm(b) or inside(a, b) or inside(b, a)


def is_reparse(p: str | Path) -> bool:
    return bool(os.lstat(long(p)).st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT)


def short_name(p: str) -> str:
    buf = ctypes.create_unicode_buffer(1024)
    fn = ctypes.WinDLL("kernel32").GetShortPathNameW
    fn.argtypes = [wintypes.LPCWSTR, wintypes.LPWSTR, wintypes.DWORD]
    n = fn(p, buf, 1024)
    return buf.value if 0 < n < 1024 else p


class Tree:
    """Everything below a folder, listed without ever entering a junction or symlink."""

    def __init__(self, root: str | Path) -> None:
        self.files: list[tuple[str, int, float]] = []  # relative path with /, size, mtime
        self.links: list[str] = []                      # relative paths of junctions and symlinks
        self.git_entries: list[str] = []                # relative paths of anything named .git
        todo = [""]
        while todo:
            rel_dir = todo.pop()
            with os.scandir(long(Path(root) / rel_dir)) as entries:  # an unreadable folder raises: the caller keeps
                for e in entries:
                    rel = f"{rel_dir}/{e.name}" if rel_dir else e.name
                    st = e.stat(follow_symlinks=False)
                    if e.name.casefold() == ".git":
                        self.git_entries.append(rel)
                    if st.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                        if st.st_reparse_tag not in LINK_TAGS:
                            raise Keep(f"unknown kind of reparse point: {rel}")
                        self.links.append(rel)
                    elif stat.S_ISDIR(st.st_mode):
                        todo.append(rel)
                    else:
                        self.files.append((rel, st.st_size, st.st_mtime))

    def size(self) -> int:
        return sum(f[1] for f in self.files)


def unlink_link(path: str) -> None:
    """Remove a junction or symlink itself; its target is not touched."""
    if os.lstat(path).st_file_attributes & stat.FILE_ATTRIBUTE_DIRECTORY:
        os.rmdir(path)
    else:
        os.unlink(path)


def remove_tree(path: str) -> None:
    with os.scandir(path) as it:
        entries = list(it)
    for e in entries:
        st = e.stat(follow_symlinks=False)
        if st.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            if st.st_reparse_tag not in LINK_TAGS:
                raise Failed(f"unknown kind of reparse point: {e.path}")
            unlink_link(e.path)
        elif stat.S_ISDIR(st.st_mode):
            remove_tree(e.path)
        else:
            if st.st_file_attributes & stat.FILE_ATTRIBUTE_READONLY:
                os.chmod(e.path, stat.S_IWRITE)
            os.unlink(e.path)
    os.rmdir(path)


def probe_free(path: str | Path) -> None:
    """Windows refuses to rename what is open or is a process's current directory: that catches users of a
    folder that never name it on their command line, before anything inside is touched."""
    src, tmp = long(path), long(str(path) + PROBE_SUFFIX)
    try:
        os.rename(src, tmp)
    except OSError as e:
        raise Keep(f"in use (cannot be renamed: {e.strerror})") from e
    for attempt in range(20):
        try:
            os.rename(tmp, src)
            return
        except OSError:
            time.sleep(0.25)
    raise Failed(f"could not rename back after the in-use probe; it is now at {path}{PROBE_SUFFIX}")


# ----------------------------------------------------------------------------- processes
class Processes:
    """One Win32_Process listing per run. When it fails nothing may be deleted."""

    def __init__(self, powershell: str) -> None:
        self.powershell = powershell
        self.rows: list[dict] | None = None
        self.error = ""
        self.loaded = False

    def load(self) -> None:
        if not self.loaded:
            self.loaded = True
            script = ("$ErrorActionPreference='Stop'; [Console]::OutputEncoding=[Text.Encoding]::UTF8; "
                      "Get-CimInstance Win32_Process | Select-Object ProcessId,ParentProcessId,ExecutablePath,CommandLine,"
                      "@{n='Created';e={if($_.CreationDate){$_.CreationDate.ToFileTimeUtc()}else{0}}} | ConvertTo-Json -Compress")
            try:
                run = subprocess.run([self.powershell, "-NoProfile", "-NonInteractive", "-Command", script],
                                     capture_output=True, timeout=60)
                if run.returncode != 0:
                    raise ValueError(f"PowerShell exit code {run.returncode}")
                rows = json.loads(run.stdout.decode("utf-8-sig", errors="replace"))
                if not isinstance(rows, list) or not any(r["ProcessId"] == os.getpid() for r in rows):
                    raise ValueError("the listing is incomplete (this process is not in it)")
                self.rows = rows
            except Exception as e:
                self.error = f"{type(e).__name__}: {e}"
        if self.rows is None:
            raise Keep(f"processes cannot be listed, so nothing is deleted ({self.error})")

    def ancestors(self) -> set[int]:
        by_pid = {r["ProcessId"]: r for r in self.rows or []}
        found: set[int] = set()
        row = by_pid.get(os.getpid())
        while row:
            parent = by_pid.get(row["ParentProcessId"])
            if not parent or parent["ProcessId"] in found or parent["Created"] > row["Created"]:
                break  # a younger "parent" is a reused pid
            found.add(parent["ProcessId"])
            row = parent
        return found

    def check_unused(self, path: str | Path, ignore_ancestor_cmd: bool = False) -> None:
        """Keep when a process has the path (whole path parts) in its executable path or command line."""
        self.load()
        forms: set[str] = set()
        for p in (os.path.abspath(path), os.path.realpath(path), short_name(os.path.abspath(path))):
            s = p.replace("\\", "/").rstrip("/").casefold()
            forms.add(s)
            if len(s) > 2 and s[1] == ":":
                forms.add(f"/{s[0]}{s[2:]}")  # Git Bash spelling
        rx = re.compile("(?:" + "|".join(re.escape(f) for f in sorted(forms)) + r")(?=$|[/\"'\s;,()\[\]=:|<>&*?])")
        skip_cmd = {os.getpid()} | (self.ancestors() if ignore_ancestor_cmd else set())
        for row in self.rows or []:
            pid = row["ProcessId"]
            texts = [row["ExecutablePath"] if pid != os.getpid() else None, row["CommandLine"] if pid not in skip_cmd else None]
            for t in texts:
                if t and rx.search(re.sub(r"/+", "/", t.replace("\\", "/")).casefold()):
                    raise Keep(f"in use by process {pid}")


# ----------------------------------------------------------------------------- git
def git(cwd: str | Path, *args: str, ok: tuple[int, ...] = (0,)) -> tuple[int, str]:
    env = {k: v for k, v in os.environ.items() if k.upper() not in GIT_ENV_DROP}
    env["GIT_OPTIONAL_LOCKS"] = "0"  # `status` must not rewrite the index: its age is evidence
    run = subprocess.run(["git", "-C", str(cwd), "-c", "core.longpaths=true", "-c", "core.fsmonitor=false", *args],
                         capture_output=True, env=env, timeout=600)
    if run.returncode not in ok:
        raise Keep(f"git {args[0]} failed: {run.stderr.decode('utf-8', 'replace').strip()[:200]}")
    return run.returncode, run.stdout.decode("utf-8", "surrogateescape")


def main_checkout(start: Path) -> tuple[Path, Path]:
    """(main checkout, common git dir) of the repository holding `start`."""
    common = Path(git(start, "rev-parse", "--path-format=absolute", "--git-common-dir")[1].strip())
    if common.name.casefold() != ".git":
        raise Keep(f"the common git dir is not a .git folder: {common}")
    return Path(os.path.realpath(common.parent)), Path(os.path.realpath(common))


def list_worktrees(main: Path) -> list[dict[str, str]]:
    out: list[dict[str, str]] = []
    cur: dict[str, str] = {}
    for item in git(main, "worktree", "list", "--porcelain", "-z")[1].split("\0"):
        if not item:
            if cur:
                out.append(cur)
            cur = {}
            continue
        key, _, value = item.partition(" ")
        cur[key] = value
    return out


# ----------------------------------------------------------------------------- the three rules
class Care:
    def __init__(self, a: argparse.Namespace) -> None:
        self.a = a
        self.main, self.common = main_checkout(Path(a.repo))
        self.scratch = Path(a.scratch)
        self.review = Path(a.review) if a.review else self.main.parent / "sfsr-review"
        self.kept = Path(a.kept) if a.kept else self.main.parent / "sfsr-kept"
        self.worktree_home = self.main / ".claude" / "worktrees"
        self.procs = Processes(a.powershell)
        self.apply = bool(getattr(a, "apply", False))
        self.failed = False
        self.freed = 0

    def say(self, what: str, path: str | Path, note: str) -> None:
        print(f"[disk] {what:<12} {path}  ({note})", flush=True)

    def item(self, path: str | Path, action) -> None:
        """Run one removal rule on one thing; any doubt keeps it."""
        try:
            size, note = action()
            self.freed += size
            self.say("removed" if self.apply else "would remove", path, f"{gb(size)}{note}")
        except Keep as e:
            self.say("keep", path, str(e))
        except Failed as e:
            self.failed = True
            self.say("FAILED", path, str(e))
        except Exception as e:  # anything unforeseen keeps the thing
            self.say("keep", path, f"check failed: {type(e).__name__}: {e}")
            self.failed = self.failed or self.apply

    # ---- a. worktrees
    def worktrees(self) -> None:
        try:
            entries = list_worktrees(self.main)
        except Keep as e:
            self.say("keep", self.worktree_home, str(e))
            self.failed = True
            return
        for entry in entries:
            path = Path(entry["worktree"])
            if norm(path) == norm(self.main):
                continue
            self.item(path, lambda: self.worktree(path, entry))
        registered = {norm(e["worktree"]) for e in entries}
        for child in sorted(self.worktree_home.iterdir()) if self.worktree_home.is_dir() else []:
            if norm(child) not in registered:
                self.say("keep", child, "not a registered worktree; look at it by hand")

    def worktree(self, path: Path, entry: dict[str, str]) -> tuple[int, str]:
        home = self.worktree_home
        if os.path.abspath(path.parent).casefold() != os.path.abspath(home).casefold() and norm(path.parent) != norm(home):
            raise Keep("not directly inside .claude/worktrees")
        if "locked" in entry:
            raise Keep("locked " + entry["locked"])
        if "prunable" in entry or not path.is_dir():
            raise Keep("folder missing or broken")
        if is_reparse(path) or norm(path) != norm(home) + "/" + path.name.casefold():
            raise Keep("the worktree path goes through a junction or symlink")
        for used, why in ((Path.cwd(), "current directory"), (Path(__file__), "this tool runs from it")):
            if norm(used) == norm(path) or inside(used, path):
                raise Keep(why)
        if overlaps(self.kept, home):
            raise Keep("the kept folder overlaps the worktrees folder")
        if norm(git(path, "rev-parse", "--show-toplevel")[1].strip()) != norm(path):
            raise Keep("git does not see this folder as its own worktree")
        admin = Path(git(path, "rev-parse", "--absolute-git-dir")[1].strip())
        if norm(admin.parent) != norm(self.common / "worktrees"):
            raise Keep("unexpected git admin folder")
        for name in IN_PROGRESS:
            if (admin / name).exists():
                raise Keep(f"merge, rebase or similar in progress ({name})")
        self.check_merged(path)
        commit_time = float(git(path, "log", "-1", "--format=%ct", "HEAD")[1].strip())
        self.check_idle(max(commit_time, (admin / "index").stat().st_mtime, (admin / "logs" / "HEAD").stat().st_mtime))
        if git(path, "status", "--porcelain", "-z", "--untracked-files=no", "--ignore-submodules=none")[1]:
            raise Keep("changed or staged tracked files")
        tree, extra = self.survey(path)
        if extra:
            self.check_idle(max(f[2] for f in extra))
        self.procs.check_unused(path)
        saved = [f for f in extra if not disposable(f[0])]
        note = f", {len(saved)} untracked file(s) {'moved' if self.apply else 'to move'} to the kept folder" if saved else ""
        if tree.links:
            note += f", {len(tree.links)} link(s) removed without following"
        size = tree.size() - sum(f[1] for f in saved)
        if self.apply:
            probe_free(path)
            if saved:
                dest = self.move_out(path, saved)
                note += f": {dest}"
            self.remove_worktree(path)
        return size, note

    def check_merged(self, path: Path) -> None:
        head = git(path, "rev-parse", "--verify", "HEAD")[1].strip()
        for ref in ("refs/remotes/origin/main", "refs/heads/main"):
            if git(self.main, "rev-parse", "--verify", "-q", ref, ok=(0, 1))[0] == 0:
                if git(self.main, "merge-base", "--is-ancestor", head, ref, ok=(0, 1))[0] == 0:
                    return
        raise Keep("HEAD is not merged into origin/main or main")

    def check_idle(self, newest: float) -> None:
        days = (time.time() - newest) / 86400
        if days < self.a.idle_days:
            raise Keep(f"used {days:.1f} days ago, needs {self.a.idle_days:g} idle")

    def survey(self, path: Path) -> tuple[Tree, list[tuple[str, int, float]]]:
        """(all files, the files git does not track). Walks the disk itself, so ignored files and files inside
        folders git would summarise are all seen, and links are never entered."""
        tracked: set[str] = set()
        for line in git(path, "ls-files", "-v", "-z")[1].split("\0"):
            if not line:
                continue
            tag, rel = line[0], line[2:]
            if tag.islower():
                raise Keep(f"assume-unchanged file may hide a change: {rel}")
            if tag == "S" and os.path.lexists(long(path / rel)):
                raise Keep(f"skip-worktree file may hide a change: {rel}")
            tracked.add(rel.casefold())
        tree = Tree(path)
        nested = [g for g in tree.git_entries if g.casefold() != ".git"]
        if nested:
            raise Keep(f"holds another git checkout: {nested[0]}")
        return tree, [f for f in tree.files if f[0].casefold() not in tracked and f[0].casefold() != ".git"]

    def move_out(self, path: Path, saved: list[tuple[str, int, float]]) -> Path:
        base = self.kept / "worktrees" / path.name
        dest, n = base, 1
        try:
            os.makedirs(long(base.parent), exist_ok=True)
            while True:
                try:
                    os.mkdir(long(dest))  # always a new folder: nothing kept earlier can be overwritten
                    break
                except FileExistsError:
                    n += 1
                    dest = base.with_name(f"{base.name}-{n}")
            for rel, _, _ in saved:
                target = dest / rel
                os.makedirs(long(target.parent), exist_ok=True)
                os.rename(long(path / rel), long(target))  # never overwrites; fails across drives
        except OSError as e:
            raise Failed(f"could not move files to {dest}, worktree kept (files already moved stay there): {e}") from e
        return dest

    def remove_worktree(self, path: Path) -> None:
        try:
            tree, extra = self.survey(path)
            if git(path, "status", "--porcelain", "-z", "--untracked-files=no", "--ignore-submodules=none")[1]:
                raise Keep("it changed while being cleaned")
            if any(not disposable(f[0]) for f in extra):
                raise Keep("new files appeared while it was being cleaned")
            for rel in tree.links:
                unlink_link(long(path / rel))
            if Tree(path).links:
                raise Keep("a junction or symlink is still inside")
            git(self.main, "worktree", "remove", "--force", str(path))
        except (Keep, OSError) as e:
            raise Failed(f"not removed: {e}") from e

    # ---- b. build backups
    def backups(self) -> None:
        if not self.review.is_dir():
            return
        found: list[tuple[int, Path]] = []
        for child in self.review.iterdir():
            m = BACKUP_NAME.match(child.name)
            if m and child.is_dir():
                found.append((int(m.group(1)), child))
        newest = sorted({n for n, _ in found}, reverse=True)[:2]
        for n, path in sorted(found):
            if n in newest:
                self.say("keep", path, "one of the two newest backups")
            else:
                self.item(path, lambda: (self.delete_folder(path), ""))

    def delete_folder(self, path: Path, ignore_ancestor_cmd: bool = False) -> int:
        if is_reparse(path):
            raise Keep("it is a junction or symlink")
        tree = Tree(path)
        if tree.git_entries:
            raise Keep("holds a git checkout")
        self.procs.check_unused(path, ignore_ancestor_cmd)
        if self.apply:
            probe_free(path)
            try:
                remove_tree(long(path))
            except OSError as e:
                raise Failed(f"partly deleted: {e}") from e
        return tree.size()

    # ---- c. command logs
    def logs(self) -> None:
        for path in sorted(self.scratch.glob("*/*/tasks/*.output")):
            try:
                st = os.stat(long(path))
            except OSError as e:
                self.say("keep", path, f"cannot be read: {e}")
                continue
            if st.st_size <= self.a.log_min_bytes:
                continue  # small logs are not worth a line
            self.item(path, lambda: self.log_file(path, st))

    def log_file(self, path: Path, st: os.stat_result) -> tuple[int, str]:
        days = (time.time() - st.st_mtime) / 86400
        if days < self.a.log_days:
            raise Keep(f"{gb(st.st_size)}, written {days:.1f} days ago")
        if not stat.S_ISREG(st.st_mode) or is_reparse(path) or not inside(path, self.scratch):
            raise Keep("not a plain file inside the scratch root")
        self.procs.check_unused(path)
        if self.apply:
            probe_free(path)
            try:
                os.unlink(long(path))
            except OSError as e:
                raise Failed(f"not deleted: {e}") from e
        return st.st_size, ""

    # ---- measured export
    def measured(self, folder: Path) -> tuple[int, str]:
        if not folder.is_dir():
            raise Keep("not a folder")
        if is_reparse(folder):
            raise Keep("it is a junction or symlink")
        real = Path(os.path.realpath(folder))
        roots = [r for r in (self.scratch, self.review) if inside(real, r)]
        if not roots:
            raise Keep("not strictly inside the scratch root or the review folder")
        if real.name.casefold() == "builds" or any(BACKUP_NAME.match(p) for p in real.parts):
            raise Keep("the builds folder and build backups are not measured exports")
        for up in (real, *real.parents):
            if os.path.lexists(up / ".git"):
                raise Keep(f"a git checkout, or inside one: {up}")
        for name in ("SantaRegola.exe", "SantaRegola.pck"):
            if not (real / name).is_file():
                raise Keep(f"{name} is not directly in it")
        return self.delete_folder(real, ignore_ancestor_cmd=True), ", hard-linked files free less than shown"

    # ---- report
    def report(self) -> None:
        print(f"[disk] free disk: {gb(shutil.disk_usage(self.main).free)}")
        trees = [p for p in self.worktree_home.iterdir() if p.is_dir()] if self.worktree_home.is_dir() else []
        print(f"[disk] worktrees: {len(trees)} in .claude/worktrees, {gb(sum(size_of(p) for p in trees))}")
        print(f"[disk] review folder: {gb(size_of(self.review))}  {self.review}")
        total, big = 0, []
        for child in sorted(self.scratch.glob("*/*")):
            size = size_of(child)
            total += size
            if size > self.a.big_bytes:
                big.append((size, child))
        total += sum(p.stat().st_size for p in self.scratch.glob("*") if p.is_file())
        total += sum(p.stat().st_size for p in self.scratch.glob("*/*") if p.is_file())
        print(f"[disk] scratch root: {gb(total)}  {self.scratch}")
        for path in Path(self.a.transcripts).glob("**/*.jsonl"):
            if path.stat().st_size > self.a.log_min_bytes:
                print(f"[disk] large conversation log: {gb(path.stat().st_size)}  {path}")
        print(f"[disk] kept folder: {gb(size_of(self.kept))}  {self.kept}")
        for size, path in sorted(big, reverse=True):
            print(f"[disk] large scratch folder (information only, never deleted by clean): {gb(size)}  {path}")


def disposable(rel: str) -> bool:
    """Untracked files that Godot or Python make again; they go with the worktree."""
    parts = rel.casefold().split("/")
    return ".godot" in parts[:-1] or "__pycache__" in parts[:-1] or parts[-1].endswith(".import")


def size_of(path: Path) -> int:
    if not path.is_dir():
        return 0
    try:
        return Tree(path).size()
    except (OSError, Keep) as e:
        print(f"[disk] size unknown for {path}: {e}")
        return 0


def gb(size: int) -> str:
    return f"{size / GB:.2f} GB" if size >= GB / 100 else f"{size / 1024 ** 2:.1f} MB"


def main(argv: list[str] | None = None) -> int:
    local = os.environ.get("LOCALAPPDATA") or str(Path.home() / "AppData" / "Local")
    p = argparse.ArgumentParser(prog="disk_care.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--repo", default=str(Path(__file__).resolve().parent.parent), help="any checkout of the repository")
    p.add_argument("--scratch", default=str(Path(local) / "Temp" / "claude"))
    p.add_argument("--review", help="default: sfsr-review beside the main checkout")
    p.add_argument("--kept", help="default: sfsr-kept beside the main checkout")
    p.add_argument("--transcripts", default=str(Path.home() / ".claude" / "projects"))
    p.add_argument("--idle-days", type=float, default=2.0)
    p.add_argument("--log-min-bytes", type=int, default=GB)
    p.add_argument("--log-days", type=float, default=2.0)
    p.add_argument("--big-bytes", type=int, default=5 * GB)
    p.add_argument("--powershell", default="powershell", help="used to list processes")
    sub = p.add_subparsers(dest="command", required=True)
    sub.add_parser("report")
    sub.add_parser("clean").add_argument("--apply", action="store_true")
    sub.add_parser("measured").add_argument("folder")
    a = p.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors="backslashreplace")
    try:
        care = Care(a)
    except (Keep, OSError, subprocess.SubprocessError) as e:
        print(f"[disk] nothing done: {e}")
        return 1
    if a.command == "report":
        care.report()
        return 0
    if a.command == "measured":
        care.apply = True
        refused: list[bool] = []

        def action() -> tuple[int, str]:
            try:
                return care.measured(Path(a.folder))
            except Keep:
                refused.append(True)
                raise

        care.item(a.folder, action)
        print(f"[disk] freed {gb(care.freed)}")
        return 1 if refused or care.failed else 0
    care.worktrees()
    care.backups()
    care.logs()
    if care.procs.loaded and care.procs.rows is None:
        care.failed = True
    if care.apply:
        print(f"[disk] done: freed {gb(care.freed)}" + (", with FAILURES" if care.failed else ""))
    else:
        print(f"[disk] dry run: {gb(care.freed)} would be freed; nothing changed (add --apply to do it)")
    return 1 if care.failed else 0


if __name__ == "__main__":
    sys.exit(main())
