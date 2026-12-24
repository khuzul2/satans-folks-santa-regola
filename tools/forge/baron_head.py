"""The Baron's wolf's head: a dense sculpt baked down to a light mesh, with a mane of hair cards (LOOK-10).

    python tools/forge/baron_head.py -- <out_dir>      writes head.glb (jaws open) and its textures

Metres, Z up, the muzzle points along -Y, the origin is the base of the skull. A man's eyes in a wolf's skull:
broad face, heavy brow, short thick muzzle drawn up in a snarl, torn ears lost in the mane.
"""
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from baron_looks import Look, smooth_path  # noqa: E402

V = Vector
UP = V((0, 0, 1))
JAW = math.radians(27)
PIVOT = V((0, -.015, -.055))


def crease(co: np.ndarray, nor: np.ndarray, pts: list, width: float, depth: float, ridge: float = .7) -> np.ndarray:
    """A fold of skin along a polyline: a groove with a raised lip on both sides. It fades at both ends."""
    p = np.array(smooth_path([tuple(q) for q in pts], 6))
    best, along = np.full(len(co), 1e9), np.zeros(len(co))
    for i in range(len(p) - 1):
        a, d = p[i], p[i + 1] - p[i]
        t = np.clip(((co - a) @ d) / (d @ d), 0, 1)
        q = np.linalg.norm(co - (a + t[:, None] * d), axis=1)
        m = q < best
        best[m], along[m] = q[m], ((i + t) / (len(p) - 1))[m]
    fade = np.sin(np.pi * np.clip(along, .04, .96)) ** .5
    h = -depth * np.exp(-(best / width) ** 2) + ridge * depth * np.exp(-((best - 2 * width) / width) ** 2)
    return nor * (h * fade)[:, None]


def bulge(co: np.ndarray, c: tuple, r: float, d: tuple) -> np.ndarray:
    q = np.linalg.norm(co - np.array(c), axis=1) / r
    return np.where(q < 1, (1 - np.minimum(q, 1) ** 2) ** 2, 0)[:, None] * np.array(d)


def mirrored(fn, *pts) -> list:
    return [fn([(s * x, y, z) for x, y, z in pts]) for s in (-1, 1)]


def dense(L: Look, parts: list, voxel: float) -> bpy.types.Object:
    ob = L.fuse(parts, voxel, 10 ** 9)
    return ob


def arrays(ob: bpy.types.Object) -> tuple:
    me = ob.data
    co, no = np.empty(len(me.vertices) * 3), np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    me.vertices.foreach_get("normal", no)
    return co.reshape(-1, 3), no.reshape(-1, 3)


def store(ob: bpy.types.Object, co: np.ndarray) -> None:
    ob.data.vertices.foreach_set("co", co.ravel())
    ob.data.update()


def paint(ob: bpy.types.Object, tone: np.ndarray) -> None:
    at = ob.data.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
    at.data.foreach_set("color", np.column_stack([tone, tone * .96, tone * .9, np.ones(len(tone))]).ravel())


def skull(L: Look) -> bpy.types.Object:
    T = lambda pts, n=16, up=UP: L.tube("skull", smooth_path(pts, 4), n, "skin", up)  # noqa: E731
    p = [T([(0, .13, -.02, .05, .06), (0, .1, .0, .1, .1), (0, .02, .022, .122, .118), (0, -.05, .022, .122, .108), (0, -.1, .008, .104, .085), (0, -.135, -.005, .07, .06)]),
         T([(0, -.06, -.012, .085, .06), (0, -.13, -.018, .07, .055), (0, -.19, -.022, .057, .046), (0, -.25, -.024, .052, .041), (0, -.285, -.026, .043, .035), (0, -.3, -.026, .02, .018)])]
    for s in (-1, 1):
        p += [T([(s * .008, -.144, .026, .016, .016), (s * .042, -.144, .048, .02, .018), (s * .08, -.112, .07, .019, .018), (s * .108, -.055, .05, .02, .022), (s * .112, .01, .04, .02, .03)], 10),   # brow, lower in the middle
              T([(s * .05, -.165, -.026, .013, .012), (s * .086, -.112, -.02, .019, .017), (s * .114, -.04, -.01, .018, .02), (s * .125, .03, .0, .014, .02)], 10),   # cheekbone
              T([(s * .02, -.292, -.047, .011, .012), (s * .042, -.255, -.044, .012, .017), (s * .053, -.19, -.046, .012, .017), (s * .072, -.11, -.056, .014, .018), (s * .09, -.04, -.072, .014, .02)], 10),  # drawn-up lip
              T([(s * .012, -.3, -.012, .016, .013), (s * .02, -.28, -.004, .014, .012)], 10)]    # wing of the nose
    p.append(T([(0, -.315, -.014, .016, .012), (0, -.3, -.008, .026, .02), (0, -.27, -.004, .024, .016)], 10))
    ob = dense(L, p, .0026)
    co, no = arrays(ob)
    d = np.zeros_like(co)
    for s in (-1, 1):
        d += bulge(co, (s * .05, -.15, .018), .034, (-s * .008, .034, .002))      # eye socket
        d += bulge(co, (s * .034, -.165, .012), .02, (-s * .008, .012, 0))        # inner corner, down to the nose
        d += bulge(co, (s * .098, -.085, -.045), .04, (-s * .024, .004, 0))       # hollow cheek
        d += bulge(co, (s * .115, -.02, .045), .045, (-s * .02, 0, 0))            # temple
        d += bulge(co, (s * .012, -.322, -.016), .011, (0, .02, .002))            # nostril
        d += bulge(co, (s * .03, -.27, -.068), .03, (0, 0, .02))                  # lip lifted off the fangs
    d += bulge(co, (0, -.175, .035), .04, (0, .012, -.012))                         # root of the nose
    co += d
    store(ob, co)
    co, no = arrays(ob)
    d = np.zeros_like(co)

    def fold(w: float, k: float):
        return lambda pts: crease(co, no, pts, w, k)
    for k in range(5):      # the snarl: folds across the muzzle that run back to the eye
        y = -.272 + .024 * k
        for r in mirrored(fold(.0036, .0062), (.004, y - .004, .03), (.026, y - .008, .012), (.05, y + .004, -.012), (.06, y + .022, -.034)):
            d += r
    for r in mirrored(fold(.0055, .011), (.03, -.296, -.022), (.052, -.262, -.026), (.068, -.2, -.034), (.09, -.15, -.052), (.1, -.1, -.08)):
        d += r              # the long furrow from the nose round the mouth
    for k in range(3):      # bags under the eyes
        for r in mirrored(fold(.0032, .0052), (.03, -.175, .002 - .009 * k), (.055, -.168 + .004 * k, -.01 - .009 * k), (.085, -.13, -.002 - .008 * k)):
            d += r
    for x in (.0, .011, .023):      # frown between the brows
        for r in mirrored(fold(.0036, .0068), (x, -.165, .032), (x * 1.15, -.158, .055), (x * 1.8, -.13, .088)):
            d += r * (.5 if x == 0 else 1)
    for k in range(3):      # forehead
        for r in mirrored(fold(.004, .0045), (.0, -.125 + .02 * k, .092 + .012 * k), (.04, -.118 + .02 * k, .1 + .012 * k), (.085, -.075 + .02 * k, .094 + .01 * k)):
            d += r
    for k in range(3):      # crow's feet and the drawn cheek
        for r in mirrored(fold(.0034, .005), (.086, -.12, .012 - .012 * k), (.105, -.08, .008 - .02 * k), (.12, -.03, .0 - .026 * k)):
            d += r
    co += d
    n1 = np.array([noise.noise(V(c) * 38) + .5 * noise.noise(V(c) * 90) for c in co])
    co += no * (n1 * .0016)[:, None]
    store(ob, co)
    # tone: dark hide, black sockets, nose and lips, lighter on the bones
    hollow = np.linalg.norm(d, axis=1) * np.sign((d * no).sum(1))
    tone = .088 + .045 * n1 + np.clip(hollow, -.008, .006) * 9
    tone += .07 * np.exp(-((co[:, 2] - .066) / .018) ** 2) * (co[:, 1] < -.05)
    tone += .06 * np.exp(-((np.abs(co[:, 0]) - .1) / .025) ** 2 - ((co[:, 2] + .012) / .02) ** 2)
    tone += .05 * np.exp(-(co[:, 0] / .022) ** 2) * (co[:, 2] > 0) * (co[:, 1] < -.15)
    for s in (-1, 1):
        q = np.linalg.norm(co - np.array((s * .05, -.148, .016)), axis=1)
        tone *= 1 - .85 * np.exp(-(q / .024) ** 4)
    tone *= np.where(co[:, 1] < -.296, .28, 1)
    tone *= np.where((co[:, 2] < -.062) & (co[:, 1] < -.03), .35, 1)
    paint(ob, np.clip(tone, .008, .4))
    return ob


def lower_jaw(L: Look) -> bpy.types.Object:
    p = [L.tube("jaw", smooth_path([(0, .0, -.085, .085, .04), (0, -.08, -.1, .07, .032), (0, -.16, -.102, .052, .026), (0, -.23, -.1, .042, .023), (0, -.265, -.096, .028, .018), (0, -.275, -.094, .012, .008)], 4), 14, "skin", UP)]
    for s in (-1, 1):
        p.append(L.tube("jaw", smooth_path([(s * .085, .0, -.06, .016, .03), (s * .066, -.09, -.084, .012, .018), (s * .046, -.17, -.086, .01, .014), (s * .036, -.235, -.084, .01, .013), (s * .012, -.268, -.085, .008, .01)], 4), 8, "skin", UP))
    ob = dense(L, p, .0028)
    co, no = arrays(ob)
    d = bulge(co, (0, -.13, -.07), .08, (0, 0, -.012))
    for k in range(3):
        for r in mirrored(lambda pts: crease(co, no, pts, .004, .005), (.02, -.262 + .03 * k, -.11), (.045, -.22 + .03 * k, -.098), (.06, -.17 + .03 * k, -.088)):
            d += r
    n1 = np.array([noise.noise(V(c) * 38) + .5 * noise.noise(V(c) * 90) for c in co])
    co += d + no * (n1 * .0016)[:, None]
    store(ob, co)
    tone = .08 + .035 * n1
    tone *= np.where(co[:, 2] > -.085, .3, 1)
    paint(ob, np.clip(tone, .008, .4))
    return ob


def high_material(ob: bpy.types.Object, streak: tuple) -> None:
    """Short hair combed back over the hide: stretched noise in tone and height, picked up by the bake."""
    m = bpy.data.materials.new("sculpt")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    out, b, em = n.new("ShaderNodeOutputMaterial"), n.new("ShaderNodeBsdfPrincipled"), n.new("ShaderNodeEmission")
    tc, mp, tx = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeMapping"), n.new("ShaderNodeTexNoise")
    mp.inputs["Scale"].default_value = streak
    tx.inputs["Scale"].default_value, tx.inputs["Detail"].default_value, tx.inputs["Distortion"].default_value = 1, 5, .6
    l.new(tc.outputs["Object"], mp.inputs[0])
    l.new(mp.outputs[0], tx.inputs["Vector"])
    at, mr, mx = n.new("ShaderNodeAttribute"), n.new("ShaderNodeMapRange"), n.new("ShaderNodeVectorMath")
    at.attribute_name = "tone"
    mr.inputs[1].default_value, mr.inputs[2].default_value, mr.inputs[3].default_value, mr.inputs[4].default_value = .36, .66, .3, 1.7
    mx.operation = "SCALE"
    l.new(tx.outputs[0], mr.inputs[0])
    l.new(at.outputs["Color"], mx.inputs[0])
    l.new(mr.outputs[0], mx.inputs["Scale"])
    bu = n.new("ShaderNodeBump")
    bu.inputs["Strength"].default_value, bu.inputs["Distance"].default_value = .6, .003
    l.new(tx.outputs[0], bu.inputs["Height"])
    l.new(bu.outputs[0], b.inputs["Normal"])
    l.new(mx.outputs[0], em.inputs[0])
    ob["emit"], ob["bsdf"] = em.name, b.name
    l.new(b.outputs[0], out.inputs[0])
    ob.data.materials.clear()
    ob.data.materials.append(m)


def bake(L: Look, high: bpy.types.Object, name: str, tris: int, size: int, out: Path) -> bpy.types.Object:
    """Reduce a copy, unwrap it and bake tone, folds and shadowed hollows of the sculpt into its textures."""
    bpy.ops.object.select_all(action="DESELECT")
    low = high.copy()
    low.data = high.data.copy()
    low.name = name
    bpy.context.scene.collection.objects.link(low)
    bpy.context.view_layer.objects.active = low
    low.select_set(True)
    m = low.modifiers.new("d", "DECIMATE")
    m.ratio = tris / sum(len(p.vertices) - 2 for p in low.data.polygons)
    m.use_symmetry = False
    bpy.ops.object.modifier_apply(modifier="d")
    low.data.color_attributes.remove(low.data.color_attributes["tone"])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    low.data.materials.clear()
    low.data.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine, sc.cycles.samples = "CYCLES", 16
    high.select_set(True)
    hn, hl = high.data.materials[0].node_tree.nodes, high.data.materials[0].node_tree.links
    outn = next(x for x in hn if x.type == "OUTPUT_MATERIAL")
    img = {}
    for kind, typ in (("tone", "EMIT"), ("normal", "NORMAL"), ("ao", "AO")):
        im = bpy.data.images.new(f"{name}_{kind}", size, size)
        im.colorspace_settings.name = "Non-Color" if kind != "tone" else "sRGB"
        t = n.new("ShaderNodeTexImage")
        t.image = im
        n.active = t
        hl.new(hn[high["emit"] if kind == "tone" else high["bsdf"]].outputs[0], outn.inputs[0])
        bpy.ops.object.bake(type=typ, use_selected_to_active=True, cage_extrusion=.012, max_ray_distance=.03, margin=6)
        img[kind] = np.array(im.pixels[:]).reshape(size, size, 4)
        if kind == "ao":
            n.remove(t)
        elif kind == "normal":
            nm = n.new("ShaderNodeNormalMap")
            l.new(t.outputs[0], nm.inputs["Color"])
            l.new(nm.outputs[0], n["Principled BSDF"].inputs["Normal"])
        else:
            tone = im
            l.new(t.outputs[0], n["Principled BSDF"].inputs["Base Color"])
    c = img["tone"]
    c[..., :3] *= np.clip(img["ao"][..., :1], 0, 1) ** 1.6
    tone.pixels = c.ravel()
    for im in (tone, bpy.data.images[f"{name}_normal"]):
        im.filepath_raw, im.file_format = str(out / f"{im.name}.png"), "PNG"
        im.save()
        im.pack()
    n["Principled BSDF"].inputs["Roughness"].default_value = .62
    L.objs.remove(high)
    bpy.data.objects.remove(high)
    L.objs.append(low)
    return low


def hair_texture(path: Path) -> None:
    """Four matted locks side by side, root at the top: strands that part and fray toward the tip."""
    r = random.Random(4)
    w, h, k = 1024, 1024, 4
    tone, alpha = Image.new("L", (w, h), 40), Image.new("L", (w, h), 0)
    dt, da = ImageDraw.Draw(tone), ImageDraw.Draw(alpha)
    for c in range(k):
        cx = (c + .5) * w / k
        for i in range(190):
            x0, ln = cx + r.uniform(-86, 86), h * (.28 + .7 * r.random() ** 1.7)
            x1 = cx + (x0 - cx) * r.uniform(.0, .75) + r.gauss(0, 9)
            bow, sh = r.gauss(0, 16), r.randint(35, 175) * (.55 + .45 * i / 190)
            pts = [(x0 + (x1 - x0) * t ** 1.4 + bow * math.sin(t * 3.0), ln * t) for t in [j / 14 for j in range(15)]]
            for j in range(14):
                t = j / 14
                wd = max(1, round((7 if i < 70 else 4) * (1 - t) ** .7))
                dt.line([pts[j], pts[j + 1]], fill=int(sh * (.35 + .75 * t)), width=wd + 2)
                da.line([pts[j], pts[j + 1]], fill=255, width=wd)
    a = alpha.filter(ImageFilter.GaussianBlur(.7))
    g = np.asarray(tone, np.float32)
    Image.merge("RGBA", [Image.fromarray(np.uint8(np.clip(g * q, 0, 255))) for q in (1, .965, .91)] + [a]).save(path)


def hair_material(path: Path) -> bpy.types.Material:
    m = bpy.data.materials.get("mane") or bpy.data.materials.new("mane")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    t = n.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(str(path))
    t.image.pack()
    b = n["Principled BSDF"]
    b.inputs["Roughness"].default_value = .7
    l.new(t.outputs[0], b.inputs["Base Color"])
    l.new(t.outputs[1], b.inputs["Alpha"])
    return m


def cards(L: Look, name: str, locks: list, droop: float = .3) -> bpy.types.Object:
    """Hair cards. locks: (root, direction, outward normal, length, width). Normals follow the body, not the card."""
    vs, fs, uv, ns = [], [], [], []
    r = L.rng
    for p, d, o, ln, w in locks:
        d = (d + V((r.gauss(0, .14), r.gauss(0, .14), r.gauss(0, .14)))).normalized()
        side = d.cross(o)
        side = side.normalized() if side.length > .05 else V((1, 0, 0))
        side = (side + o * r.uniform(-.45, .45)).normalized()
        ln *= r.uniform(.7, 1.25)
        u0, i = r.randrange(4) / 4, len(vs)
        for j in range(3):
            t = j / 2
            q = p + d * ln * t + o * ln * .1 * math.sin(math.pi * t) - UP * droop * ln * t * t * .5
            ww = w * (1, 1.05, .8)[j]
            vs += [q - side * ww, q + side * ww]
            uv += [(u0 + .01, 1 - t * .985), (u0 + .24, 1 - t * .985)]
            ns += [(o + d * .35 * t).normalized()] * 2
        for j in range(2):
            fs.append((i + 2 * j, i + 2 * j + 1, i + 2 * j + 3, i + 2 * j + 2))
    ob = L.add(name, vs, fs, "mane")
    lay = ob.data.uv_layers.new(name="UVMap")
    for lp in ob.data.loops:
        lay.data[lp.index].uv = uv[lp.vertex_index]
    ob.data.normals_split_custom_set_from_vertices([tuple(x) for x in ns])
    return ob


def head(L: Look, out: Path, jaw_open: float = JAW, down: Vector = V((0, 0, -1)), covered: bool = False) -> list:
    """All pieces of the head, at the origin. down: gravity seen from the head. covered: no hair where a cloth lies on it."""
    first = len(L.objs)
    hi = skull(L)
    high_material(hi, (230, 20, 180))
    bake(L, hi, "baron_face", 1150, 1024, out)
    hj = lower_jaw(L)
    high_material(hj, (230, 20, 180))
    jaw = [bake(L, hj, "baron_jaw", 330, 512, out)]
    # fangs: curved, uneven, dark at the root
    def fang(x: float, y: float, z: float, ln: float, r: float, up: int, lean: float = 0) -> bpy.types.Object:
        e = L.rng.uniform(.85, 1.12)
        return L.tube("tooth", [(x, y, z - up * .008, r, r * 1.15), (x * 1.02, y - .003 * lean, z + up * ln * .5 * e, r * .74, r * .85), (x * .98, y + .006 * lean, z + up * ln * e, r * .12, r * .12)], 5, "tooth", V((0, 1, 0)))
    top = []
    for s in (-1, 1):
        top.append(fang(s * .036, -.268, -.06, .05, .0088, -1, 1))
        for x, y, h, q in ((.007, -.292, .015, .005), (.0195, -.288, .019, .0056), (.047, -.232, .017, .0062), (.051, -.207, .021, .007), (.056, -.178, .024, .0078), (.064, -.146, .022, .008)):
            top.append(fang(s * x, y, -.061, h, q, -1))
        jaw.append(fang(s * .031, -.243, -.086, .044, .008, 1, 1))
        for x, y, h, q in ((.007, -.264, .013, .0046), (.018, -.258, .016, .005), (.041, -.212, .015, .006), (.046, -.184, .019, .007), (.053, -.152, .02, .0075)):
            jaw.append(fang(s * x, y, -.088, h, q, 1))
    jaw.append(L.tube("tongue", smooth_path([(0, -.05, -.08, .03, .012), (0, -.12, -.074, .03, .01), (0, -.19, -.076, .024, .008), (0, -.235, -.088, .012, .005)], 2), 7, "gum", UP))
    piv = Matrix.Translation(PIVOT) @ Matrix.Rotation(jaw_open, 4, "X") @ Matrix.Translation(-PIVOT)
    # spit hangs between the jaws
    L.moved(jaw, piv)
    for a, b in () if jaw_open < .2 else (((.034, -.262, -.105), (.031, -.245, -.2)), ((-.02, -.27, -.078), (-.026, -.25, -.19)), ((-.05, -.19, -.08), (-.047, -.17, -.17))):
        m = V(a).lerp(V(b), .5)
        L.tube("spit", [(*a, .002, .002), (*m, .0007, .0007), (*b, .0018, .0018)], 3, "spit")
    L.tube("maw", [(0, .02, -.08, .07, .06), (0, -.05, -.085, .07, .055), (0, -.1, -.08, .05, .03)], 8, "dark", UP)
    for s in (-1, 1):
        c = V((s * .049, -.1235, .0165))
        look = V((s * .1, -1, -.02)).normalized()
        ball = [(*(c + look * y), q, q) for y, q in ((0, .009), (.007, .0125), (.0135, .0112), (.0178, .007), (.0195, .002))]
        L.tube("eye", ball, 9, "eye", UP)
        L.tube("pupil", [(*(c + look * .0148), .0064, .0064), (*(c + look * .0194), .0054, .0054)], 8, "iris", UP)
        L.tube("pupil", [(*(c + look * .0186), .0024, .0024), (*(c + look * .0202), .002, .002)], 5, "dark", UP)
        # the lids slant down to the nose; the brow presses on the eye and leaves a slit
        L.tube("lid", smooth_path([(s * .026, -.142, .014, .003, .004), (s * .04, -.1455, .0235, .006, .0075), (s * .057, -.141, .0315, .0065, .0085), (s * .074, -.121, .032, .004, .006)], 2), 6, "skin_dark", UP)
        L.tube("lid", smooth_path([(s * .026, -.142, .0115, .003, .003), (s * .042, -.1455, .0035, .005, .0055), (s * .06, -.139, .005, .005, .006), (s * .074, -.12, .018, .003, .004)], 2), 6, "skin_dark", UP)
        if down.z > -.9:      # flat against the skull, lost under the hanging mane
            continue
        # torn ears, low and pressed back
        e = [(s * .1, .0, .075, .034, .012), (s * .135, .03, .11, .033, .009), (s * .165, .065, .135, .02, .005), (s * .182, .09, .14, .003, .002)]
        L.tube("ear", e, 7, "lid", V((s * .6, -1, 0)))
    # the mane: short over the brow and the cheeks, long over the neck and under the jaw
    r, locks = L.rng, []
    for _ in range(300):
        g, t = r.uniform(-math.pi, math.pi), r.random() ** .8
        o = V((math.sin(g), 0, math.cos(g)))
        y = -.085 + .2 * t + (.03 if abs(g) > 2.2 else 0) + (.03 * math.cos(g) if abs(g) < 1 else 0)
        rad = .106 + .02 * t
        p = V((o.x * rad, y, .012 + o.z * (rad if o.z > 0 else rad * 1.0)))
        low = max(0, -o.z)
        d = o * (.42 + .35 * (1 - t)) + V((0, .85, 0)) + UP * (-1.1 * low)
        if covered:
            continue
        if down.z > -.9:      # a bowed head: the mane hangs, it does not stand
            d = d.normalized() * .35 + down
            d -= o * min(0, d.dot(o) - .12)
        locks.append((p, d.normalized(), (o + V((0, -.45, 0))).normalized(), .085 + .13 * t + .06 * low, .022 + .014 * t))
    for _ in range(60 if down.z > -.9 and not covered else 0):      # from the back of the skull, now the highest point, it parts to all sides
        g, q = r.uniform(-math.pi, math.pi), r.random() ** .5
        o = V((math.sin(g) * q, .25 + .75 * (1 - q), math.cos(g) * q)).normalized()
        p = V((math.sin(g) * .1 * q, .15 - .06 * q * q, .01 + math.cos(g) * .1 * q))
        locks.append((p, (V((math.sin(g), 0, math.cos(g))) * (.75 - .5 * q) + down * (.35 + q)).normalized(), o, .24, .036))
    for _ in range(70):       # beard along the jaw bone, turned with the jaw
        s, t = r.choice((-1, 1)), r.random()
        p = piv @ V((s * (.082 - .045 * t), -.0 - .2 * t, -.1))
        locks.append((p, V((s * .35, .45, -1)).normalized(), V((s * .8, -.5, -.2)).normalized(), .1 - .045 * t, .017))
    for _ in range(0 if covered or down.z > -.9 else 46):       # stiff hair on brow and temples
        s, x = r.choice((-1, 1)), r.uniform(.01, .1)
        locks.append((V((s * x, -.13 + x * .55, .068 + .1 * x)), V((s * .5, .75, .55)).normalized(), V((s * .2, -.7, .7)).normalized(), .055, .012))
    short = []
    for _ in range(0 if covered else 170):      # short hair over the cheekbones, the brow and the bridge breaks up the edge of the face
        s, k = r.choice((-1, 1)), r.random()
        if k < .55:
            t, z = r.random(), r.uniform(-.045, .055)
            p, d, o = V((s * (.108 + .012 * t), -.09 + .1 * t, z)), V((s * .35, .9, -.25 if z < 0 else .3)), V((s * .85, -.5, .1))
        elif k < .85:
            x = r.uniform(.03, .11)
            p, d, o = V((s * x, -.15 + x * .6 + r.uniform(0, .05), .07 + r.uniform(0, .035) - max(0, x - .08) * .7)), V((s * .55, .8, .3)), V((s * .3, -.6, .75))
        else:
            t = r.random()
            p, d, o = V((s * (.05 + .035 * t), -.2 + .1 * t, -.04 - .012 * t)), V((s * .4, .85, -.45)), V((s * .9, -.35, -.1))
        short.append((p - o.normalized() * .003, d.normalized(), o.normalized(), .055, .011))
    for _ in range(0 if covered else 90):      # the hairline comes low over the forehead
        x, t = r.uniform(-.095, .095), r.random()
        p = V((x, -.108 + .06 * t + abs(x) * .3, .112 + .024 * t - x * x * 3.4))
        if x > .055 or x < -.055:      # and down over the ends of the brow
            p = V((math.copysign(r.uniform(.088, .116), x), -.115 + .06 * t, r.uniform(.05, .085)))
        short.append((p, V((x * 2.5, .8, .55)).normalized(), V((x * 4, -.55, .8)).normalized(), .085, .014))
    cards(L, "face_hair", short, .15)
    cards(L, "mane", locks)
    return L.objs[first:]


def main() -> None:
    out = Path(sys.argv[sys.argv.index("--") + 1])
    out.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    L = Look(11)
    hair_texture(out / "baron_mane.png")
    hair_material(out / "baron_mane.png")
    head(L, out)
    n = sum(len(p.vertices) - 2 for o in L.objs for p in o.data.polygons)
    print(f"[baron head] {n} triangles")
    bpy.ops.export_scene.gltf(filepath=str(out / "head.glb"), export_format="GLB")


if __name__ == "__main__":
    main()
