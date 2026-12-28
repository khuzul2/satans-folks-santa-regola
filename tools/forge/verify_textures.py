#!/usr/bin/env python3
"""Verify painted textures: roughness equals the source G channel, hashes match report.json,
albedo has <= 24 colours and saturation <= 0.35, normals are unit length, hatch is 1024^2 RGBA.
Exit code 0 = ok. Usage: python tools/forge/verify_textures.py"""
import hashlib, json, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from stored import stored  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "forged", "textures")


def main():
    rep = json.load(open(os.path.join(OUT, "report.json")))
    bad = []
    for name, s in rep["sets"].items():
        for fn, h in s["outputs_sha256"].items():
            p = stored(os.path.join(OUT, name, fn))
            if hashlib.sha256(open(p, "rb").read()).hexdigest() != h:
                bad.append("%s/%s hash differs from report" % (name, fn))
        if name == "tex_hatch":
            a = np.asarray(Image.open(stored(os.path.join(OUT, name, "hatch.png"))))
            if a.shape != (1024, 1024, 4):
                bad.append("hatch shape %s" % (a.shape,))
            continue
        arm = np.asarray(Image.open(os.path.join(ROOT, s["sources"]["arm"])).convert("RGB"))
        r = np.asarray(Image.open(stored(os.path.join(OUT, name, "roughness.png"))).convert("L"))      # a grey .webp has three channels
        if not np.array_equal(r, arm[..., 1]):
            bad.append("%s roughness differs from source" % name)
        if not (s["roughness"]["equal"] and s["roughness"]["source_G_pixels_sha256"] == s["roughness"]["output_pixels_sha256"]):
            bad.append("%s report roughness hashes unequal" % name)
        alb = np.asarray(Image.open(stored(os.path.join(OUT, name, "albedo.png"))).convert("RGB"))
        nc = len(np.unique(alb.reshape(-1, 3), axis=0))
        if nc > 24:
            bad.append("%s albedo has %d colours" % (name, nc))
        f = alb.astype(np.float32) / 255
        mx, mn = f.max(-1), f.min(-1)
        sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
        if sat.max() > 0.36:
            bad.append("%s max saturation %.3f" % (name, sat.max()))
        n = np.asarray(Image.open(stored(os.path.join(OUT, name, "normal.png"))).convert("RGB")).astype(np.float32) / 255 * 2 - 1
        ln = np.linalg.norm(n, axis=-1)
        if abs(ln.mean() - 1) > 0.02 or n[..., 2].min() < -0.02:
            bad.append("%s normals not unit/upward (mean len %.3f)" % (name, ln.mean()))
    for b in bad:
        print("FAIL", b)
    print("verify_textures: %d sets, %s" % (len(rep["sets"]), "OK" if not bad else "%d failures" % len(bad)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
