"""Cycles preview of a finished person with their textures: `python3 view.py <id> [face]` writes <work>/view.png."""
import sys

from base import *

import look


def main() -> None:
    rec = recipe(sys.argv[1])
    d = WORK / rec["id"]
    from PIL import Image
    T = np.load(d / "tex.npz")
    for n, a in (("a", np.dstack([T["A"], T["AL"]])), ("n", T["N"]), ("r", T["R"])):
        Image.fromarray(a[::-1]).resize((2048, 2048) if "face" not in sys.argv else a.shape[1::-1]).save(d / f"v_{n}.png", compress_level=1)
    top = Person(rec).top
    bpy.ops.wm.open_mainfile(filepath=str(d / "all.blend"))
    m = bpy.data.materials.new("v")
    m.use_nodes = True
    t = m.node_tree
    b = t.nodes["Principled BSDF"]
    img = {}
    for n in "anr":
        i = img[n] = t.nodes.new("ShaderNodeTexImage")
        i.image = bpy.data.images.load(str(d / f"v_{n}.png"))
        if n != "a":
            i.image.colorspace_settings.name = "Non-Color"
    t.links.new(img["a"].outputs[0], b.inputs["Base Color"])
    c = t.nodes.new("ShaderNodeMath")
    c.operation = "GREATER_THAN"
    c.inputs[1].default_value = 0.42
    t.links.new(img["a"].outputs[1], c.inputs[0])
    t.links.new(c.outputs[0], b.inputs["Alpha"])
    t.links.new(img["r"].outputs[0], b.inputs["Roughness"])
    q = t.nodes.new("ShaderNodeNormalMap")
    t.links.new(img["n"].outputs[0], q.inputs["Color"])
    t.links.new(q.outputs[0], b.inputs["Normal"])
    b.inputs["Specular IOR Level"].default_value = 0.25
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            if o.get("hi", 1):
                bpy.data.objects.remove(o)
                continue
            o.data.materials.clear()
            o.data.materials.append(m)
    h = top - 0.11
    if "face" in sys.argv:
        cams = [("1", (-0.12, -0.80, h), (0, 0, h - 0.03), 70, (700, 800)), ("2", (-0.62, -0.50, h), (0, 0, h - 0.03), 70, (700, 800)), ("3", (0.05, -0.36, h), (0.02, 0, h - 0.01), 70, (700, 800))]
        look.sheet(look.shots(str(d / "face"), cams, samples=20, key=22, world=0.25), str(d / "face.png"))
    else:
        look.body(str(d / "view"), top)


main()
