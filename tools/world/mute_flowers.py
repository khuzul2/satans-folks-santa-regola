"""One-off (PM1-R2-V): mutes the petals of assets/forged/textures/foliage/Flowers.webp to the palette of art-direction.md 1
(no flat saturated colour: saturation x0.42, value x0.58, a faint warm cast). Reads the original from git (HEAD) when run
again, so it is idempotent: python tools/world/mute_flowers.py"""
import io
import os
import subprocess
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
REL = "assets/forged/textures/foliage/Flowers" + ".png"      # the name in git's history, and what it writes
SRC = os.environ.get("FLOWERS_ORIGINAL", "")
raw = subprocess.run(["git", "show", "9b7a795:" + REL], cwd=ROOT, capture_output=True).stdout if not SRC else open(SRC, "rb").read()
if raw.startswith(b"version https://git-lfs"):
    raw = subprocess.run(["git", "lfs", "smudge"], input=raw, cwd=ROOT, capture_output=True).stdout
img = Image.open(io.BytesIO(raw)).convert("RGBA")
rgb = img.convert("RGB").convert("HSV")
h, s, v = rgb.split()
s = s.point(lambda x: int(x * 0.42))
v = v.point(lambda x: int(x * 0.58))
out = Image.merge("HSV", (h, s, v)).convert("RGB")
r, g, b = out.split()
out = Image.merge("RGBA", (r.point(lambda x: min(255, int(x * 1.03))), g, b.point(lambda x: int(x * 0.96)), img.split()[3]))
out.save(os.path.join(ROOT, REL))
print("muted", REL)
