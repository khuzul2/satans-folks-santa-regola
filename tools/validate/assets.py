#!/usr/bin/env python3
"""Asset validator (architecture.md 13.1, art-direction.md 4.5 and 9). Python 3, stdlib only.

Every file under assets/ (except .import, .uid, .gdignore) must be covered by an entry in
content_src/assets/manifest/*.json, and every entry must carry the fields of its `source`.

Manifest files are either a list of entries or {"role": ..., "entries": [...]}.
Coverage by source:
  library      assets/library/<pack>/<key> for every key of "files" {relative path: sha256}; the hash is verified.
               Needs pack, commit, paths, files, purpose; assets/library/licenses/<pack>.txt must exist and say CC0.
               "godot_ignore": true needs a .gdignore in assets/library/<pack>.
  made         "files" (list of paths) if given, else any file under assets/ whose stem equals the entry id.
               Needs script (an existing file) or blend, and recipe or blend, and purpose.
  web_cc0      every "downloads" item {url, path, sha256}; sha256 verified. Needs page, author, license
               (CC0 or public domain wording, nothing restrictive), date_read, purpose.
  ofl_font     every "downloads" item as above. Needs page, author, license (SIL Open Font License),
               ofl_path (existing file), date_read, purpose.
  web_cc_by    "files" (list: the files made from the work, which is often a private library asset that is not committed). Needs script (an
               existing file), page, author, license (Creative Commons Attribution 4.0 or 3.0; NC, ND and SA are rejected), credit_line (names the
               author and the page), date_read, purpose. The repository's CREDITS.md must exist and name the author and the page.
               Optional: pack and library_commit (the private asset library pack it came from), modified (what was changed).
  mocap        clips baked from recorded motion. "files" (list), script (existing file), recipe, and "recordings": every one
               {page, author, license, credit_line} of either Creative Commons Attribution 4.0 or 3.0 (as web_cc_by), or the CMU
               Motion Capture Database, which is neither CC0 nor CC BY and is allowed by the owner's exception for this
               source alone: page mocap.cs.cmu.edu, license "CMU", credit_line its acknowledgement word for word.
               CREDITS.md must give the page and author (CC BY) or the page and acknowledgement (CMU).
  tripo_paid   "files" (list). Needs source_image, source_origin, settings, route (studio_mcp|api), task_id,
               date, cost_credits, blend (the reworked .blend, existing file), purpose.
Other checks: size per file and in total, forged reports (assets/forged/**/*.json: triangles against
budget_triangles and the global per-asset cap; humanoid skeletons have 65 bones).

Output: `[ASSETS] fail <rule> <detail>` per problem, then `[ASSETS] done errors=N files=M`. Exit 1 on errors.
Fixtures: tests/fixtures/validate/assets/<rule>[__variant]/ are tiny trees, each broken in exactly one way; `ok` must be clean.
Usage: assets.py [--root DIR]      validate a tree (default: the repository)
       assets.py --fixtures         run every case of tests/fixtures/validate/assets/ and require its rule to fire
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SOURCES = ("library", "made", "web_cc0", "web_cc_by", "ofl_font", "tripo_paid", "mocap")
MAX_FILE_BYTES = 10 * 1024 * 1024
MAX_TOTAL_BYTES = 1500 * 1024 * 1024
MAX_ASSET_TRIANGLES = 100_000          # sanity cap for one forged asset; the scene budget is 2.0 M (AD 9)
HUMANOID_BONES = 65                    # AD 5.2
IGNORED_SUFFIXES = (".import", ".uid")
IGNORED_NAMES = (".gdignore",)

REQUIRED = {
    "library": ("pack", "commit", "paths", "files", "purpose"),
    "made": ("purpose",),
    "web_cc0": ("page", "author", "license", "date_read", "downloads", "purpose"),
    "web_cc_by": ("page", "author", "license", "credit_line", "date_read", "script", "files", "purpose"),
    "ofl_font": ("page", "author", "license", "ofl_path", "date_read", "downloads", "purpose"),
    "tripo_paid": ("source_image", "source_origin", "settings", "route", "task_id", "date", "cost_credits",
                   "blend", "files", "purpose"),
    "mocap": ("script", "recipe", "files", "recordings", "purpose"),
}
CC0_OK = re.compile(r"\bCC0\b|public\s+domain|creative\s+commons\s+zero|publicdomain/zero", re.I)
CC_RESTRICTED = re.compile(r"\bCC[\s-]*BY\b|attribution|non[\s-]?commercial|no[\s-]?derivatives|share[\s-]?alike", re.I)
CC_BY_OK = re.compile(r"\bCC[\s-]*BY[\s-]*[34]\.0\b|creative\s+commons\s+attribution(?:\s+4\.0)?\s+international|creative\s+commons\s+attribution\s+[34]\.0", re.I)      # art-direction.md 4.5
CC_BY_BAD = re.compile(r"non[\s-]?commercial|no[\s-]?derivativ|share[\s-]?alike|\bBY[\s-]*(NC|ND|SA)\b", re.I)
CMU_PAGE = re.compile(r"^https?://mocap\.cs\.cmu\.edu/?$")
CMU_CREDIT = ("The data used in this project was obtained from mocap.cs.cmu.edu. "
              "The database was created with funding from NSF EIA-0196217.")
OFL_OK = re.compile(r"open\s+font\s+licen[sc]e", re.I)


class Report:
    def __init__(self) -> None:
        self.errors = 0
        self.lines: list[str] = []

    def fail(self, rule: str, detail: str) -> None:
        self.errors += 1
        self.lines.append(f"[ASSETS] fail {rule} {detail}")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load_manifests(root: Path, rep: Report) -> list[tuple[str, dict]]:
    out: list[tuple[str, dict]] = []
    mdir = root / "content_src" / "assets" / "manifest"
    for f in sorted(mdir.glob("*.json")) if mdir.is_dir() else []:
        try:
            data = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:
            rep.fail("manifest_json", f"{f.name}: {e}")
            continue
        entries = data.get("entries") if isinstance(data, dict) else data
        if not isinstance(entries, list):
            rep.fail("manifest_json", f"{f.name}: expected a list of entries or {{\"entries\": [...]}}")
            continue
        if isinstance(data, dict) and isinstance(data.get("made"), list):
            # Shorthand: {"made": [{id, script, recipe, paths: [globs]}]} = made entries.
            for m in data["made"]:
                if not isinstance(m, dict):
                    continue
                e = dict(m)
                e.setdefault("source", "made")
                e.setdefault("purpose", str(m.get("shader_uses") or m.get("id")))
                if "paths" in e and "files" not in e:
                    e["files"] = sorted({p.relative_to(root).as_posix() for g in e["paths"] for p in root.glob(g)})
                entries = entries + [e]
        for i, e in enumerate(entries):
            if not isinstance(e, dict):
                rep.fail("manifest_json", f"{f.name}[{i}]: entry is not an object")
                continue
            if e.get("source") == "made" and "outputs" in e and "files" not in e:
                # "outputs": [globs] lists the forged files of a made entry.
                e["files"] = sorted({p.relative_to(root).as_posix() for g in e["outputs"] for p in root.glob(g)
                                     if not p.name.endswith(".import")})
            out.append((f.name, e))
    return out


def rel(root: Path, p: Path) -> str:
    return p.relative_to(root).as_posix()


def check_entry(root: Path, fname: str, e: dict, covered: dict[str, str], rep: Report, hashes: bool = True) -> None:
    eid = str(e.get("id", ""))
    where = f"{fname}:{eid or '<no id>'}"
    if not eid:
        rep.fail("missing_field", f"{where} field=id")
    src = e.get("source")
    if src not in SOURCES:
        rep.fail("bad_source", f"{where} source={src!r} (allowed: {', '.join(SOURCES)})")
        return
    for field in REQUIRED[src]:
        v = e.get(field)
        if v is None or v == "" or v == [] or v == {}:
            rep.fail("missing_field", f"{where} source={src} field={field}")

    def cover(path: str, expect_sha: str | None = None) -> None:
        full = root / path
        if path in covered and covered[path] != where:
            rep.fail("duplicate_coverage", f"{path} claimed by {covered[path]} and {where}")
        covered[path] = where
        if not full.is_file():
            rep.fail("manifest_file_missing", f"{where} lists {path} which does not exist")
        elif expect_sha and hashes and sha256(full) != expect_sha:
            rep.fail("hash_mismatch", f"{where} {path} differs from the manifest hash")

    if src == "library":
        pack = str(e.get("pack", ""))
        files = e.get("files")
        if isinstance(files, dict):
            for key, h in files.items():
                cover(f"assets/library/{pack}/{key}", h if isinstance(h, str) else None)
        lic = root / "assets" / "library" / "licenses" / f"{pack}.txt"
        if pack:
            if not lic.is_file():
                rep.fail("licence_missing", f"{where} no assets/library/licenses/{pack}.txt")
            else:
                covered[rel(root, lic)] = where
                if not CC0_OK.search(lic.read_text(encoding="utf-8", errors="replace")):
                    rep.fail("licence_not_cc0", f"{where} {pack}.txt does not state CC0 or public domain")
        if e.get("godot_ignore") and not (root / "assets" / "library" / pack / ".gdignore").is_file():
            rep.fail("gdignore_missing", f"{where} godot_ignore is set but assets/library/{pack}/.gdignore is missing")
    elif src == "made":
        script = e.get("script")
        blend = e.get("blend")
        if not script and not blend:
            rep.fail("missing_field", f"{where} source=made field=script (or blend)")
        if not e.get("recipe") and not blend:
            rep.fail("missing_field", f"{where} source=made field=recipe (or blend)")
        for ref in (script, blend):
            if ref and not (root / str(ref)).is_file():
                rep.fail("manifest_file_missing", f"{where} refers to {ref} which does not exist")
        files = e.get("files")
        if isinstance(files, list):
            for p in files:
                cover(str(p))
        else:
            e["__stem_cover__"] = True      # resolved against the file list by the caller
    elif src == "web_cc_by":
        lic = str(e.get("license", ""))
        if lic and (not CC_BY_OK.search(lic) or CC_BY_BAD.search(lic)):
            rep.fail("licence_not_cc_by", f"{where} license={lic!r} is not Creative Commons Attribution 4.0 or 3.0 (NC, ND and SA are not allowed)")
        script = e.get("script")
        if script and not (root / str(script)).is_file():
            rep.fail("manifest_file_missing", f"{where} refers to {script} which does not exist")
        author = str(e.get("author", ""))
        page = str(e.get("page", ""))
        credit = str(e.get("credit_line", ""))
        if credit and (not author or author not in credit or not page or page not in credit):
            rep.fail("credit_line", f"{where} credit_line must name the author and give the page")
        credits = root / "CREDITS.md"
        if not credits.is_file():
            rep.fail("credits_missing", f"{where} CREDITS.md does not exist")
        elif author and page and (author not in credits.read_text(encoding="utf-8", errors="replace")
                                  or page not in credits.read_text(encoding="utf-8", errors="replace")):
            rep.fail("credits_missing", f"{where} CREDITS.md does not name {author!r} with {page}")
        for p in e.get("files") or []:
            cover(str(p))
    elif src in ("web_cc0", "ofl_font"):
        lic = str(e.get("license", ""))
        if src == "web_cc0":
            if lic and (not CC0_OK.search(lic) or CC_RESTRICTED.search(lic)):
                rep.fail("licence_not_cc0", f"{where} license={lic!r} is not CC0 or public domain")
        else:
            if lic and not OFL_OK.search(lic):
                rep.fail("licence_not_ofl", f"{where} license={lic!r} is not the SIL Open Font License")
            ofl = e.get("ofl_path")
            if ofl:
                cover(str(ofl))
        for d in e.get("downloads") or []:
            if not isinstance(d, dict) or not d.get("path") or not d.get("sha256") or not d.get("url"):
                rep.fail("missing_field", f"{where} downloads item needs url, path, sha256")
                continue
            cover(str(d["path"]), str(d["sha256"]))
    elif src == "mocap":
        script = e.get("script")
        if script and not (root / str(script)).is_file():
            rep.fail("manifest_file_missing", f"{where} refers to {script} which does not exist")
        for r in e.get("recordings") or []:
            check_recording(root, where, r, rep)
        for p in e.get("files") or []:
            cover(str(p))
    elif src == "tripo_paid":
        if e.get("route") not in (None, "studio_mcp", "api"):
            rep.fail("bad_route", f"{where} route={e.get('route')!r} (studio_mcp or api)")
        blend = e.get("blend")
        if blend and not (root / str(blend)).is_file():
            rep.fail("manifest_file_missing", f"{where} blend {blend} does not exist")
        for p in e.get("files") or []:
            cover(str(p))


def check_recording(root: Path, where: str, r: object, rep: Report) -> None:
    """One source of recorded motion behind a `mocap` entry: CC BY 4.0 or 3.0, or the CMU database (the one exception)."""
    fields = ("page", "author", "license", "credit_line")
    if not isinstance(r, dict) or not all(r.get(f) for f in fields):
        rep.fail("missing_field", f"{where} recordings item needs {', '.join(fields)}")
        return
    page, author, lic, credit = (str(r[f]) for f in fields)
    credits = root / "CREDITS.md"
    text = credits.read_text(encoding="utf-8", errors="replace") if credits.is_file() else ""
    if lic == "CMU":
        if not CMU_PAGE.match(page) or credit != CMU_CREDIT:
            rep.fail("licence_not_mocap", f"{where} license 'CMU' is only for mocap.cs.cmu.edu with its acknowledgement")
        needed = (page, CMU_CREDIT)
    else:
        if not CC_BY_OK.search(lic) or CC_BY_BAD.search(lic):
            rep.fail("licence_not_mocap", f"{where} license={lic!r} is neither CC BY 4.0 or 3.0 nor the CMU database")
        if author not in credit or page not in credit:
            rep.fail("credit_line", f"{where} credit_line must name the author and give the page")
        needed = (author, page)
    if any(n not in text for n in needed):
        rep.fail("credits_missing", f"{where} CREDITS.md does not credit {page}")


def check_reports(root: Path, rep: Report) -> None:
    fdir = root / "assets" / "forged"
    for f in sorted(fdir.rglob("*.json")) if fdir.is_dir() else []:
        name = rel(root, f)
        try:
            r = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:
            rep.fail("report_json", f"{name}: {e}")
            continue
        if not isinstance(r, dict):
            rep.fail("report_json", f"{name}: not an object")
            continue
        tris = r.get("triangles")
        if tris is not None:
            budget = r.get("budget_triangles")
            if not isinstance(tris, int) or tris < 0:
                rep.fail("report_triangles", f"{name} triangles={tris!r} is not a count")
            else:
                if tris > MAX_ASSET_TRIANGLES:
                    rep.fail("report_triangles", f"{name} triangles={tris} over the cap {MAX_ASSET_TRIANGLES}")
                if isinstance(budget, int) and tris > budget:
                    rep.fail("report_triangles", f"{name} triangles={tris} over its budget {budget}")
        if r.get("humanoid") and r.get("bones") != HUMANOID_BONES:
            rep.fail("report_bones", f"{name} humanoid has {r.get('bones')} bones, must be {HUMANOID_BONES}")


PRIVATE_DIRS = ("assets/audio/music/",)     # git-ignored, the composer's own files: only on the build machine


def validate(root: Path) -> Report:
    rep = Report()
    limits = {"max_file_bytes": MAX_FILE_BYTES, "max_total_bytes": MAX_TOTAL_BYTES}
    lf = root / "limits.json"                       # test fixtures shrink the limits instead of shipping 10 MB
    if lf.is_file():
        limits.update(json.loads(lf.read_text(encoding="utf-8")))
    files: dict[str, Path] = {}
    adir = root / "assets"
    for p in sorted(adir.rglob("*")) if adir.is_dir() else []:
        if p.is_file() and not p.name.endswith(IGNORED_SUFFIXES) and p.name not in IGNORED_NAMES \
                and not rel(root, p).startswith(PRIVATE_DIRS):
            files[rel(root, p)] = p
    covered: dict[str, str] = {}
    entries = load_manifests(root, rep)
    ids: dict[str, str] = {}
    for fname, e in entries:
        eid = str(e.get("id", ""))
        if eid and eid in ids:
            rep.fail("duplicate_id", f"{fname}:{eid} already defined in {ids[eid]}")
        ids[eid] = fname
        check_entry(root, fname, e, covered, rep)
    for fname, e in entries:                         # `made` entries without a file list: cover by stem
        if e.pop("__stem_cover__", False):
            stem_hits = [k for k in files if Path(k).stem == str(e.get("id"))]
            for k in stem_hits:
                covered.setdefault(k, f"{fname}:{e.get('id')}")
            if not stem_hits:
                rep.fail("manifest_file_missing", f"{fname}:{e.get('id')} made entry matches no file under assets/")
    total = 0
    for k, p in files.items():
        size = p.stat().st_size
        total += size
        if k not in covered:
            rep.fail("uncovered_file", f"{k} is in no manifest entry")
        if size > limits["max_file_bytes"]:
            rep.fail("file_too_big", f"{k} {size} bytes > {limits['max_file_bytes']}")
    if total > limits["max_total_bytes"]:
        rep.fail("total_too_big", f"assets/ is {total} bytes > {limits['max_total_bytes']}")
    check_reports(root, rep)
    rep.lines.append(f"[ASSETS] done errors={rep.errors} files={len(files)} bytes={total}")
    return rep


def run_fixtures() -> int:
    base = REPO / "tests" / "fixtures" / "validate" / "assets"
    bad = 0
    cases = sorted(d for d in base.iterdir() if d.is_dir()) if base.is_dir() else []
    if not cases:
        print("[ASSETS] fixtures fail no cases found")
        return 1
    for case in cases:
        rep = validate(case)
        fired = {ln.split()[2] for ln in rep.lines if ln.startswith("[ASSETS] fail")}
        if case.name == "ok":
            good = rep.errors == 0
        else:
            good = case.name.split("__")[0] in fired     # "<rule>__<variant>" = another way to break the same rule
        print(f"[ASSETS] fixture {case.name} {'caught' if good and case.name != 'ok' else 'clean' if good else 'WRONG'} "
              f"rules={sorted(fired)}")
        for ln in rep.lines:
            if ln.startswith("[ASSETS] fail"):
                print("    " + ln)
        if not good:
            bad += 1
    print(f"[ASSETS] fixtures done cases={len(cases)} wrong={bad}")
    return 1 if bad else 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=str(REPO))
    ap.add_argument("--fixtures", action="store_true")
    a = ap.parse_args()
    if a.fixtures:
        return run_fixtures()
    rep = validate(Path(a.root))
    print("\n".join(rep.lines))
    return 1 if rep.errors else 0


if __name__ == "__main__":
    sys.exit(main())
