#!/usr/bin/env python3
"""Fetch every asset named in content_src/assets/manifest/*.json (architecture.md 13).

Sources handled:
  library   sparse-checkout the exact files in the asset library clone (pinned commit),
            copy to assets/library/<pack>/<original relative path>, verify SHA-256.
  ofl_font, web_cc0
            download every entry of "downloads" ({url, path, sha256}) and verify SHA-256.
  made, tripo_paid
            nothing to fetch (files are produced by this repository).

Normal mode never changes a manifest; a file whose hash does not match is refused
(error, not copied). --update-hashes fills hashes that are missing (first run) and
expands "paths" globs of library entries into the "files" map; it refuses to change a
hash that is already recorded.

Standard library only. Environment: ASSET_LIBRARY overrides the clone location
(default C:\\dev\\_assets_for_games).
"""
from __future__ import annotations

import argparse
import fnmatch
import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST_DIR = ROOT / "content_src" / "assets" / "manifest"
LIB_OUT = ROOT / "assets" / "library"
DEFAULT_CLONE = r"C:\dev\_assets_for_games"
GLOB_CHARS = "*?[]\\"


class FetchError(Exception):
    pass


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def git(clone: Path, args: list[str], stdin: str | None = None) -> str:
    r = subprocess.run(["git", "-C", str(clone)] + args, input=stdin, capture_output=True,
                       text=True, encoding="utf-8")
    if r.returncode != 0:
        raise FetchError("git %s failed: %s" % (" ".join(args), r.stderr.strip()))
    return r.stdout.strip()


def clone_path() -> Path:
    return Path(os.environ.get("ASSET_LIBRARY") or DEFAULT_CLONE)


def library_index(clone: Path) -> list[str]:
    paths: list[str] = []
    for f in sorted((clone / "index").glob("*.jsonl")):
        with open(f, encoding="utf-8") as fh:
            for line in fh:
                paths.append(json.loads(line)["path"])
    return paths


def sparse_add(clone: Path, rels: list[str]) -> None:
    """Add exact file paths to the sparse set and make sure they are on disk."""
    todo = [r for r in rels if not (clone / r).is_file()]
    for i in range(0, len(todo), 200):
        batch = todo[i:i + 200]
        pats = []
        for r in batch:
            esc = "".join("\\" + c if c in GLOB_CHARS else c for c in r)
            pats.append("/" + esc)
        git(clone, ["sparse-checkout", "add", "--stdin"], "\n".join(pats) + "\n")
    missing = [r for r in todo if not (clone / r).is_file()]
    if missing:
        git(clone, ["checkout"])
        missing = [r for r in todo if not (clone / r).is_file()]
    if missing:
        raise FetchError("not in the clone after checkout: %s" % missing[:3])


def check_commit(clone: Path, commit: str) -> None:
    if not (clone / ".git").exists():
        raise FetchError("no asset library clone at %s (set ASSET_LIBRARY)" % clone)
    head = git(clone, ["rev-parse", "HEAD"])
    if not head.startswith(commit):
        raise FetchError("clone is at %s, manifest pins %s: refusing" % (head[:7], commit))


def load_manifests() -> list[tuple[Path, dict]]:
    out = []
    for p in sorted(MANIFEST_DIR.glob("*.json")):
        with open(p, encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):          # bare-list manifests (audio.json) hold only made entries
            out.append((p, data))
    return out


def save_manifest(path: Path, data: dict) -> None:
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False, sort_keys=False)
        f.write("\n")


class Stats:
    def __init__(self) -> None:
        self.files = 0
        self.bytes = 0
        self.copied = 0
        self.kept = 0
        self.refused: list[str] = []

    def add(self, path: Path, copied: bool) -> None:
        self.files += 1
        self.bytes += path.stat().st_size
        if copied:
            self.copied += 1
        else:
            self.kept += 1


def place(src: Path, dest: Path, expected: str, label: str, st: Stats, update: bool,
          record: dict, key: str) -> None:
    """Verify src against the manifest hash and copy it to dest."""
    actual = sha256_file(src)
    if expected and actual != expected:
        st.refused.append(label)
        print("REFUSED %s: sha256 %s... != manifest %s..." % (label, actual[:12], expected[:12]),
              file=sys.stderr)
        return
    if not expected:
        if not update:
            st.refused.append(label)
            print("REFUSED %s: no hash in manifest (run --update-hashes once)" % label,
                  file=sys.stderr)
            return
        record[key] = actual
    if dest.is_file() and sha256_file(dest) == actual:
        st.add(dest, False)
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dest)
    st.add(dest, True)


def process_library(entry: dict, st: Stats, update: bool, clone: Path,
                    index: list[str] | None) -> list[str]:
    commit = entry["commit"]
    check_commit(clone, commit)
    files: dict = entry.setdefault("files", {})
    if update and entry.get("paths"):
        assert index is not None
        new: dict = {}
        for pat in entry["paths"]:
            hits = [p for p in index if fnmatch.fnmatchcase(p, pat)]
            if not hits:
                raise FetchError("%s: pattern matches nothing in the index: %s" % (entry["id"], pat))
            for p in hits:
                if any(fnmatch.fnmatchcase(p, x) for x in entry.get("exclude", [])):
                    continue
                new[p] = files.get(p, "")
        files = new
        entry["files"] = files = dict(sorted(files.items()))
    if not files:
        raise FetchError("%s: no files (run --update-hashes to expand paths)" % entry["id"])
    sparse_add(clone, list(files))
    pack = entry["pack"]
    for rel, expected in files.items():
        place(clone / rel, LIB_OUT / pack / rel, expected, "%s:%s" % (entry["id"], rel), st,
              update, files, rel)
    lic = clone / "licenses" / (pack + ".txt")
    if lic.is_file():
        d = LIB_OUT / "licenses" / (pack + ".txt")
        d.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(lic, d)
        st.add(d, True)
    else:
        raise FetchError("no licence file for pack %s" % pack)
    if entry.get("godot_ignore"):
        gi = LIB_OUT / pack / ".gdignore"
        gi.parent.mkdir(parents=True, exist_ok=True)
        gi.write_text("", encoding="utf-8")
    return list(files)


def download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read()


def process_downloads(entry: dict, st: Stats, update: bool) -> None:
    for d in entry["downloads"]:
        dest = ROOT / d["path"]
        expected = d.get("sha256", "")
        label = "%s:%s" % (entry["id"], d["path"])
        if expected and dest.is_file() and sha256_file(dest) == expected:
            st.add(dest, False)
            continue
        data = download(d["url"])
        actual = hashlib.sha256(data).hexdigest()
        if expected and actual != expected:
            st.refused.append(label)
            print("REFUSED %s: sha256 %s... != manifest %s..." % (label, actual[:12], expected[:12]),
                  file=sys.stderr)
            continue
        if not expected:
            if not update:
                st.refused.append(label)
                print("REFUSED %s: no hash in manifest (run --update-hashes once)" % label,
                      file=sys.stderr)
                continue
            d["sha256"] = actual
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        st.add(dest, True)


def check_only(entries: list[dict]) -> int:
    """--check: verify what is on disk against the manifests, change nothing."""
    bad = 0
    n = 0
    for entry in entries:
        src = entry.get("source")
        if src == "library":
            items = [(LIB_OUT / entry["pack"] / rel, h) for rel, h in entry.get("files", {}).items()]
        elif src in ("ofl_font", "web_cc0"):
            items = [(ROOT / d["path"], d.get("sha256", "")) for d in entry["downloads"]]
        else:
            continue
        for p, h in items:
            n += 1
            if not p.is_file():
                print("MISSING %s" % p.relative_to(ROOT).as_posix())
                bad += 1
            elif sha256_file(p) != h:
                print("CORRUPT %s" % p.relative_to(ROOT).as_posix())
                bad += 1
    print("checked %d files, %d bad" % (n, bad))
    return 1 if bad else 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--update-hashes", action="store_true",
                    help="fill missing hashes and expand path globs; never changes a recorded hash")
    ap.add_argument("--check", action="store_true", help="only verify files on disk")
    args = ap.parse_args()

    manifests = load_manifests()
    entries = [e for _, m in manifests for e in m.get("entries", [])]
    if args.check:
        return check_only(entries)

    st = Stats()
    clone = clone_path()
    index: list[str] | None = None
    if args.update_hashes and any(e.get("source") == "library" for e in entries):
        index = library_index(clone)
    try:
        for path, m in manifests:
            before = json.dumps(m, sort_keys=True)
            for entry in m.get("entries", []):
                src = entry.get("source")
                if src == "library":
                    process_library(entry, st, args.update_hashes, clone, index)
                elif src in ("ofl_font", "web_cc0"):
                    process_downloads(entry, st, args.update_hashes)
            if args.update_hashes and json.dumps(m, sort_keys=True) != before:
                save_manifest(path, m)
                print("manifest updated: %s" % path.relative_to(ROOT).as_posix())
    except FetchError as e:
        print("ERROR: %s" % e, file=sys.stderr)
        return 2
    print("files: %d (%d copied, %d already in place), %.1f MB, refused: %d"
          % (st.files, st.copied, st.kept, st.bytes / 1e6, len(st.refused)))
    return 1 if st.refused else 0


if __name__ == "__main__":
    sys.exit(main())
