#!/usr/bin/env python3
"""Stores the forged pictures as lossless WebP: the same pixels in about a quarter less space, so assets/ stays under its limit.

    python tools/import/lossless_webp.py                  dry run: what would change and what it saves
    python tools/import/lossless_webp.py --apply          does it
    ... --jobs N (default 2)   --report FILE (JSON list of {png, webp, bytes_before, bytes_after})

Run it again at any time, after new pictures, a forge run or a merge. It looks at the .png under the folders of FOLDERS (those where
.gitattributes puts *.webp into LFS) that have an .import beside them, converts those that save enough, moves the .import over (same uid and
settings), and renames every reference in the repository's text files. A .png written again beside its .webp replaces it.

The forge scripts go on writing .png, and .tres and .json that name .png: run this afterwards. They read pictures through tools/forge/stored.py.
A script that saves to a full path literal has that literal renamed too, so it has to save with `.with_suffix(".png")`.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
FOLDERS = ("assets/forged/characters/", "assets/forged/creatures/", "assets/forged/textures/")
TEXT_ENDS = (".gd", ".tres", ".tscn", ".json", ".py", ".gdshader", ".gdshaderinc", ".md", ".csv", ".cfg", ".godot", ".yml", ".import")
QUALITY, METHOD = 60, 3            # lossless effort: on ten of our pictures no larger than 80/4 or 100/4, and up to twice as fast
MIN_SHARE, MIN_BYTES = 0.08, 40 * 1024
MANIFESTS = "content_src/assets/manifest/"
PNG_REF = re.compile(rb"assets/forged/(?:characters|creatures|textures)/[\w./-]*?\.png(?!\w)")


def repo_files() -> list[str]:
    """Tracked and untracked-but-not-ignored files that are on disk."""
    out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=ROOT, check=True, capture_output=True).stdout
    return sorted({f for f in out.decode().split("\0") if f and (ROOT / f).is_file()})


NO_PNG = "not a PNG (an LFS pointer?)"


def unfit(png: Path) -> str:
    """Why Godot might read other pixels from a WebP of this .png; empty if it cannot."""
    data = png.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return NO_PNG
    if data[24] != 8 or data[25] not in (0, 2, 6):
        return "not 8-bit grey, RGB or RGBA"
    at = 8
    while at < len(data):
        size, kind = struct.unpack_from(">I4s", data, at)
        if kind == b"tRNS":
            return "has a transparent colour"
        if kind == b"gAMA" and struct.unpack_from(">I", data, at + 8)[0] != 45455:
            return "has a gamma that Godot's PNG loader applies"
        at += 12 + size
    return ""


def encode(job: tuple[str, str]) -> tuple[str, int, int]:
    """Writes the WebP of one picture to `out` and proves it pixel for pixel: (png, bytes before, bytes after)."""
    png, out = job
    with Image.open(ROOT / png) as im:
        im.load()
        pixels = np.asarray(im.convert("RGBA"))
        buffer = io.BytesIO()
        (im.convert("RGB") if im.mode == "L" else im).save(buffer, "WEBP", lossless=True, quality=QUALITY, method=METHOD, exact=True)
    data = buffer.getvalue()
    with Image.open(io.BytesIO(data)) as back:
        if not np.array_equal(pixels, np.asarray(back.convert("RGBA"))):
            raise RuntimeError(f"{png}: the WebP does not hold the same pixels; nothing was changed")
    Path(out).write_bytes(data)
    return png, (ROOT / png).stat().st_size, len(data)


def cache_name(path: str) -> str:
    """How Godot names the imported file of res://<path>, without its ending."""
    return f"{path.rsplit('/', 1)[-1]}-{hashlib.md5(('res://' + path).encode()).hexdigest()}"


def moved_import(data: bytes, png: str, webp: str) -> bytes:
    """The .png's .import as the .webp's: new names above [params], every other byte as it was."""
    head, mark, params = data.partition(b"[params]")
    head = head.replace(f"res://{png}".encode(), f"res://{webp}".encode()).replace(cache_name(png).encode(), cache_name(webp).encode())
    return head + mark + params


def uid_of(data: bytes) -> bytes:
    found = re.search(rb'^uid="(uid://\w+)"', data, re.M)
    return found.group(1) if found else b""


def globs_to_add(text: str, renamed: set[str]) -> str:
    """A manifest glob of .png gets its .webp twin beside it, when that one matches a converted picture."""
    def add(match: re.Match[str]) -> str:
        glob = match.group(1)
        webp = glob[:-4] + ".webp"
        hits = {p.relative_to(ROOT).as_posix() for p in ROOT.glob(webp)}
        if f'"{webp}"' in text or not any(h[:-5] in renamed for h in hits):
            return match.group(0)
        return f'"{glob}", "{webp}"'
    return re.sub(r'"(assets/forged/[^"\n]*\*[^"\n]*\.png)"', add, text)


def rewrite(files: list[str], renamed: set[str], hashes: dict[str, tuple[str, str]], uids: dict[bytes, bytes], apply: bool) -> list[str]:
    """Renames the references to the pictures of `renamed` (paths without ending) in every text file; returns the files that changed."""
    def ref(match: re.Match[bytes]) -> bytes:
        stem = match.group(0)[:-4]
        return stem + b".webp" if stem.decode() in renamed else match.group(0)

    changed = []
    folders: dict[str, list[str]] = {}
    for stem in renamed:
        folder, name = stem.rsplit("/", 1)
        folders.setdefault(folder, []).append(name)
    for f in files:
        path = ROOT / f
        if not f.endswith(TEXT_ENDS) or f.startswith("tests/fixtures/") or path == Path(__file__).resolve() or not path.is_file():
            continue
        old = path.read_bytes()
        new = PNG_REF.sub(ref, old)
        for was, now in uids.items():
            new = new.replace(was, now)
        if f.endswith(".json"):
            for name in folders.get(f.rsplit("/", 1)[0], []):          # a report beside the pictures, listing bare names
                new = new.replace(f'"{name}.png"'.encode(), f'"{name}.webp"'.encode())
            for png, (was, now) in hashes.items():
                if was.encode() in new:
                    name = png.rsplit("/", 1)[-1][:-4]
                    new = re.sub(rf'"{re.escape(name)}\.png"(\s*:\s*)"{was}"'.encode(), rf'"{name}.webp"\1"{now}"'.encode(), new)
                    new = new.replace(was.encode(), now.encode())
        if f.startswith(MANIFESTS):
            new = globs_to_add(new.decode("utf-8"), renamed).encode("utf-8")
        if new != old:
            changed.append(f)
            if apply:
                path.write_bytes(new)
    return changed


def look_at(files: list[str], renamed: set[str], changed: list[str]) -> list[str]:
    """Code that may still put the name of a converted picture together, and scripts whose full paths were renamed."""
    names = {s.rsplit("/", 1)[1] for s in renamed}
    tails = {n for n in names} | {"_" + n.rsplit("_", 1)[1] for n in names if n.startswith("en_")}
    tail = re.compile(r"""["'}/](?:%s)\.png\b""" % "|".join(map(re.escape, sorted(tails))) if tails else r"(?!)")
    built = re.compile(r"forged/(?:characters|creatures|textures)[^\n]*(?:%[sd]|\{[^}]*\})[^\n]*\.png")
    lines = []
    for f in files:
        if not f.endswith((".py", ".gd", ".gdshader")) or f.startswith(("tools/capture/", "tools/playtest/", "tests/fixtures/")) or ROOT / f == Path(__file__).resolve():
            continue
        for n, line in enumerate((ROOT / f).read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if (tail.search(line) or built.search(line)) and not re.search(r"stored|\.save|save_png|_save\(", line):
                lines.append(f"look at {f}:{n}: {line.strip()[:150]}")
            elif f in changed and f.endswith(".py") and not f.startswith("tests/") and re.search(r"forged/(?:characters|creatures|textures)/[^\"']*\.webp", line):
                lines.append(f"look at {f}:{n} (renamed in a script, it must not save to this name): {line.strip()[:120]}")
    return lines


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--report")
    args = ap.parse_args()
    files = repo_files()
    have = set(files)
    candidates: list[str] = []
    absent = 0
    for f in files:
        if not (f.startswith(FOLDERS) and f.endswith(".png")):
            continue
        stem = f[:-4]
        if not ((ROOT / (f + ".import")).is_file() or (ROOT / (stem + ".webp.import")).is_file()):
            continue
        why = unfit(ROOT / f)
        if why:
            print(f"skipped {f}: {why}")
            absent += why == NO_PNG
        else:
            candidates.append(f)
    if absent:
        print(f"{absent} pictures are not here: run `git lfs pull` first. Nothing was changed.")
        return 1

    with tempfile.TemporaryDirectory() as tmp:
        jobs = [(png, str(Path(tmp) / f"{i}.webp")) for i, png in enumerate(candidates)]
        with ProcessPoolExecutor(max(args.jobs, 1)) as pool:
            done = list(pool.map(encode, jobs))
        take: list[tuple[str, str, int, int]] = []
        for (png, before, after), (_, out) in zip(done, jobs):
            twin = (ROOT / (png[:-4] + ".webp")).is_file()          # the newer .png replaces it, whatever it saves
            if twin or (before - after >= MIN_BYTES and before - after >= MIN_SHARE * before):
                take.append((png, out, before, after))
                print(f"{png}  {before} -> {after}{'  (replaces the .webp)' if twin else ''}")
        # Also pictures converted earlier: a merge or a forge script may name their .png again.
        renamed = {f[:-5] for f in have if f.startswith(FOLDERS) and f.endswith(".webp") and f[:-5] + ".png" not in have}
        renamed |= {png[:-4] for png, *_ in take}
        hashes: dict[str, tuple[str, str]] = {}
        uids: dict[bytes, bytes] = {}
        for png, out, _, _ in take:
            stem = png[:-4]
            hashes[png] = (hashlib.sha256((ROOT / png).read_bytes()).hexdigest(), hashlib.sha256(Path(out).read_bytes()).hexdigest())
            if args.apply:
                old, new = ROOT / (png + ".import"), ROOT / (stem + ".webp.import")
                if new.is_file():          # the .webp's uid is the one the scenes know
                    if old.is_file() and uid_of(old.read_bytes()) and uid_of(new.read_bytes()):
                        uids[uid_of(old.read_bytes())] = uid_of(new.read_bytes())
                else:
                    new.write_bytes(moved_import(old.read_bytes(), png, stem + ".webp"))
                (ROOT / (stem + ".webp")).write_bytes(Path(out).read_bytes())
                (ROOT / png).unlink()
                old.unlink(missing_ok=True)
        uids = {was: now for was, now in uids.items() if was != now}
        if args.apply:
            for stem in renamed:                                    # an .import left behind without its picture
                if not (ROOT / (stem + ".png")).exists() and (ROOT / (stem + ".webp.import")).is_file():
                    (ROOT / (stem + ".png.import")).unlink(missing_ok=True)
        now_there = repo_files() if args.apply else files
        changed = rewrite(now_there, renamed, hashes, uids, args.apply)

    before = sum(t[2] for t in take)
    after = sum(t[3] for t in take)
    total = sum(p.stat().st_size for p in (ROOT / "assets").rglob("*") if p.is_file() and not p.name.endswith((".import", ".uid")))
    will = total if args.apply else total - (before - after)
    did = "converted" if args.apply else "would convert"
    print(f"{did} {len(take)} of {len(candidates)} pictures: {before / 1e6:.1f} MB -> {after / 1e6:.1f} MB")
    print(f"assets/ {'is' if args.apply else 'would be'} {will / 1e6:.1f} MB")
    print(f"{'renamed references in' if args.apply else 'would rename references in'} {len(changed)} files")
    if args.apply:
        print("\n".join(look_at(repo_files(), renamed, changed)))
    if args.report:
        rows = [{"png": p, "webp": p[:-4] + ".webp", "bytes_before": b, "bytes_after": a} for p, _, b, a in take]
        Path(args.report).write_text(json.dumps(rows, indent=1) + "\n", encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
