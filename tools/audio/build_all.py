"""Regenerate every synthesized sound: python tools/audio/build_all.py

Runs the bell, drone and ambience synths, writes assets/audio/synth/*.ogg and the manifest
content_src/assets/manifest/audio.json, then prints the loudness table and the SHA-256 of every output.
"""
from __future__ import annotations

import hashlib
import json

import common as C
import synth_ambience
import synth_bell
import synth_drone

MANIFEST = C.ROOT / "content_src" / "assets" / "manifest" / "audio.json"


def main() -> None:
    entries: list[dict] = []
    for mod in (synth_bell, synth_drone, synth_ambience):
        _, e = mod.build()
        entries += e
    entries.sort(key=lambda e: e["id"])
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(json.dumps(entries, indent=2, sort_keys=True) + "\n")
    print("manifest:", MANIFEST, len(entries), "entries")
    for p in sorted(C.OUT_DIR.glob("*.ogg")):
        print(hashlib.sha256(p.read_bytes()).hexdigest()[:16], p.name)


if __name__ == "__main__":
    main()
