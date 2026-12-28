"""Shared Blender helpers for forge_held.py, forge_props.py and forge_arms.py (art-direction.md 4.4, 8; architecture.md 13).

Not run by itself: the forge scripts import it (they add their own folder to sys.path).
Blender 5.3 Python only (bpy, bmesh, numpy come with it). Everything here is deterministic.

Conventions:
  Blender is Z up; the glTF exporter turns it into Y up with -Y forward = Godot -Z. So in Blender terms
  "forward" (the way a crossbow points, the way a shield faces) is +Y, "up" (blade tip) is +Z, and a Blender
  point (x, y, z) is the Godot point (x, z, -y). Reports are written in Godot coordinates.
  Forged files are in metres (the scale of the AD table is applied here and nowhere else).
"""
from __future__ import annotations

import json
import math
import os
import struct
import sys
import tempfile
import zlib
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from stored import stored

ROOT = Path(__file__).resolve().parents[2]
TEX_DIR = ROOT / "assets" / "forged" / "textures"
LIB_DIR = ROOT / "assets" / "library"
HELD_OUT = ROOT / "assets" / "forged" / "held"
PROPS_OUT = ROOT / "assets" / "forged" / "props"
ARMS_OUT = ROOT / "assets" / "forged" / "fp_arms"
TEX_SIZE = 512                     # painted sets are 1024; embedded size (PNG in the .glb: Godot drops JPEG albedo). forge_held uses 256
TILE_M = 0.5                       # one texture tile per half metre on every box-projected surface

# AD 2.1 palette, used for the flat (unpainted) materials. Amber, red and sulphur only for flame and blood.
PALETTE = {"ink": "#0E0D0F", "soot": "#1E1C1D", "mud": "#3A2F26", "stone": "#5A5A57", "plaster": "#8C857A",
           "pine": "#232B25", "amber": "#D98A3A", "dried_blood": "#3D1412"}

# Painted-set classes: (texture set, albedo darkening, roughness gain). "Dark, pitted, slightly wet" metal.
PAINTED = {
    "iron": ("tex_iron", 0.80, 0.85),
    "rust": ("tex_rust", 0.80, 0.95),
    "timber": ("tex_timber", 0.80, 1.0),
    "planks": ("tex_planks", 0.85, 1.0),
    "cloth": ("tex_cloth", 1.05, 1.0),
}
# Flat classes: colour, roughness, metallic, emission (colour, strength) or None, double sided
FLAT = {
    "wax": ("#9B8F72", 0.75, 0.0, None, False),
    "flame": ("#D98A3A", 0.5, 0.0, ("#D98A3A", 1.2), True),
    "pewter": ("#4F4C46", 0.45, 0.85, None, False),
    "garlic": ("#A9A18A", 0.8, 0.0, None, False),
    "garlic_skin": ("#6B4A52", 0.8, 0.0, None, False),
    "herb": ("#34402C", 0.9, 0.0, None, True),
    "herb_dry": ("#4D4A33", 0.95, 0.0, None, True),
    "soil": ("#3A2F26", 1.0, 0.0, None, False),
    "root": ("#7C6C55", 0.9, 0.0, None, False),
    "straw": ("#6E6244", 0.95, 0.0, None, False),
    "ember": ("#3D1412", 0.9, 0.0, ("#D98A3A", 2.0), False),
    "ink": ("#0E0D0F", 0.9, 0.0, None, False),
    "skin": ("#8C7566", 0.75, 0.0, None, False),
    "bandage": ("#A8A08E", 0.95, 0.0, None, True),
    "stain": ("#3D1412", 0.9, 0.0, None, False),
    "water": ("#1D2021", 0.3, 0.0, None, False),    # still water in a basin: dark grey, only blood may read red
}

_tmp_dir = Path(tempfile.mkdtemp(prefix="forge_held_"))
_painted_cache: dict[str, bpy.types.Material] = {}
_texture_files: dict[str, dict[str, Path]] = {}      # painted-set PNGs written once per run, reused after every scene reset


def log(msg: str) -> None:
    print("[forge] " + msg, flush=True)


def recipe_args() -> list[str]:
    argv = sys.argv
    return argv[argv.index("--") + 1:] if "--" in argv else []


def load_json(path: Path) -> dict:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _painted_cache.clear()


# ---------------------------------------------------------------------------------------------- textures

def _hex(c: str) -> tuple[float, float, float]:
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) / 255.0 for i in (0, 2, 4))  # type: ignore[return-value]


def _srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _write_png(path: Path, arr: np.ndarray) -> None:
    """Minimal deterministic 8-bit PNG writer. arr is uint8 (h, w, 3)."""
    h, w, c = arr.shape
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    ctype = {1: 0, 3: 2}[c]
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ctype, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    path.write_bytes(png)


def _read_png(path: Path) -> np.ndarray:
    """Returns float (h, w, 4) in 0..1 exactly as the bytes are (no colour management)."""
    img = bpy.data.images.load(str(stored(path)), check_existing=False)
    w, h = img.size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    return arr.reshape(h, w, 4)


def _shrink(a: np.ndarray, size: int) -> np.ndarray:
    f = a.shape[0] // size
    if f <= 1:
        return a
    return a.reshape(size, f, size, f, a.shape[2]).mean(axis=(1, 3))


def _load_image(path: Path, colorspace: str) -> bpy.types.Image:
    img = bpy.data.images.load(str(stored(path)), check_existing=False)
    img.colorspace_settings.name = colorspace
    img.pack()
    return img


def painted_material(cls: str) -> bpy.types.Material:
    """Principled material from a painted set: albedo, ORM-style packed roughness/metal, normal. Embedded at TEX_SIZE."""
    name = "held_" + cls
    if name in _painted_cache:
        return _painted_cache[name]
    set_name, darken, rough_gain = PAINTED[cls]
    if name not in _texture_files:
        _texture_files[name] = _pack_painted(name, set_name, darken, rough_gain)
    files = _texture_files[name]
    mat = bpy.data.materials.new(name)
    _wire_painted(mat, files)
    _painted_cache[name] = mat
    return mat


def _pack_painted(name: str, set_name: str, darken: float, rough_gain: float) -> dict[str, Path]:
    base = TEX_DIR / set_name
    alb = _shrink(_read_png(base / "albedo.png")[..., :3], TEX_SIZE) * darken
    rough = np.clip(_shrink(_read_png(base / "roughness.png")[..., :1], TEX_SIZE) * rough_gain, 0.0, 1.0)
    metal = _shrink(_read_png(base / "metallic.png")[..., :1], TEX_SIZE) * 0.55     # never a perfect mirror
    nrm = _shrink(_read_png(base / "normal.png")[..., :3], TEX_SIZE)
    ao = _shrink(_read_png(base / "ao.png")[..., :1], TEX_SIZE)
    alb = np.clip(alb * (0.75 + 0.25 * ao), 0.0, 1.0)            # bake the occlusion into the albedo: no AO slot in Principled
    orm = np.concatenate([np.ones_like(rough), rough, metal], axis=2)   # glTF metallic-roughness: G rough, B metal
    files = {}
    for key, arr in (("albedo", alb), ("orm", orm), ("normal", nrm)):
        p = _tmp_dir / f"{name}_{key}.png"
        _write_png(p, np.round(np.clip(arr, 0, 1) * 255.0).astype(np.uint8))
        files[key] = p
    return files


def _wire_painted(mat: bpy.types.Material, files: dict[str, Path]) -> None:
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    t_alb = nt.nodes.new("ShaderNodeTexImage")
    t_alb.image = _load_image(files["albedo"], "sRGB")
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    t_orm = nt.nodes.new("ShaderNodeTexImage")
    t_orm.image = _load_image(files["orm"], "Non-Color")
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    t_n = nt.nodes.new("ShaderNodeTexImage")
    t_n.image = _load_image(files["normal"], "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(t_n.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    mat.use_backface_culling = True


def flat_material(cls: str) -> bpy.types.Material:
    name = "held_" + cls
    if name in _painted_cache:
        return _painted_cache[name]
    colour, rough, metal, emit, double = FLAT[cls]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    r, g, b = _hex(colour)
    bsdf.inputs["Base Color"].default_value = (_srgb_to_linear(r), _srgb_to_linear(g), _srgb_to_linear(b), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        er, eg, eb = _hex(emit[0])
        bsdf.inputs["Emission Color"].default_value = (_srgb_to_linear(er), _srgb_to_linear(eg), _srgb_to_linear(eb), 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit[1]
    mat.use_backface_culling = not double
    _painted_cache[name] = mat
    return mat


def material(cls: str) -> bpy.types.Material:
    return painted_material(cls) if cls in PAINTED else flat_material(cls)


# ------------------------------------------------------------------------------------------------- meshes

def import_glb(path: Path) -> bpy.types.Object:
    """Import a library .glb, bake every transform into one mesh object, drop the rest. Origin stays at the world origin."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("no mesh in " + str(path))
    for o in meshes:                                                # bake world matrices
        mw = o.matrix_world.copy()
        o.parent = None
        o.data.transform(mw)
        o.matrix_world = Matrix.Identity(4)
    for o in new:
        if o not in meshes:
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def mesh_transform(obj: bpy.types.Object, m: Matrix) -> None:
    obj.data.transform(m)
    obj.data.update()


def bounds(obj: bpy.types.Object) -> tuple[Vector, Vector]:
    co = np.empty(len(obj.data.vertices) * 3, dtype=np.float32)
    obj.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    return Vector(co.min(axis=0)), Vector(co.max(axis=0))


def box_uv(obj: bpy.types.Object, tile: float = TILE_M) -> None:
    """Box projection by face normal, one UV unit per `tile` metres (the painted sets tile)."""
    me = obj.data
    uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][ax]
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (v[a] / tile, v[b] / tile)


def set_materials(obj: bpy.types.Object, classes_per_poly: list[str]) -> None:
    """Replace all slots: polygon i gets the material of classes_per_poly[i]. Slot order = sorted class names."""
    obj.data.materials.clear()
    names = sorted(set(classes_per_poly))
    for c in names:
        obj.data.materials.append(material(c))
    idx = {c: i for i, c in enumerate(names)}
    for poly, c in zip(obj.data.polygons, classes_per_poly):
        poly.material_index = idx[c]
    obj.data.update()


def triangle_count(obj: bpy.types.Object) -> int:
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def add_marker(name: str, blender_pos: Vector, size: float = 0.02) -> bpy.types.Object:
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "ARROWS"
    e.empty_display_size = size
    e.location = blender_pos
    bpy.context.scene.collection.objects.link(e)
    return e


def to_godot(v: Vector) -> list[float]:
    return [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]


def bounds_godot(lo: Vector, hi: Vector) -> dict:
    a, b = to_godot(lo), to_godot(hi)
    mn = [min(a[i], b[i]) for i in range(3)]
    mx = [max(a[i], b[i]) for i in range(3)]
    return {"min": mn, "max": mx, "size": [round(mx[i] - mn[i], 4) for i in range(3)]}


def export_glb(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", export_image_format="AUTO",
        export_yup=True, export_apply=True, use_selection=False, export_materials="EXPORT",
        export_cameras=False, export_lights=False, export_extras=False, export_animations=False)


def rename_in_glb(path: Path, mapping: dict[str, str]) -> None:
    """Rewrites node/joint names inside a .glb (JSON chunk only) and re-pads it. Used to undo temporary bone names."""
    data = path.read_bytes()
    jlen = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + jlen])
    for node in doc.get("nodes", []):
        if node.get("name") in mapping:
            node["name"] = mapping[node["name"]]
    blob = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    blob += b" " * (-len(blob) % 4)
    rest = data[20 + jlen:]
    out = data[:8] + struct.pack("<I", 12 + 8 + len(blob) + len(rest)) + struct.pack("<I", len(blob)) + data[16:20] + blob + rest
    path.write_bytes(out)


def write_report(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, sort_keys=True)
        f.write("\n")


def finish_item(obj: bpy.types.Object, out_dir: Path, item_id: str, markers: dict[str, Vector], report: dict) -> dict:
    """Origin is already placed. Adds the markers, exports <id>.glb and writes <id>.json. Returns the report."""
    for name, pos in markers.items():
        add_marker(name, pos)
    lo, hi = bounds(obj)
    report.update({
        "id": item_id,
        "triangles": triangle_count(obj),
        "bounds": bounds_godot(lo, hi),
        "markers": {k: to_godot(v) for k, v in markers.items()},
        "materials": [m.name for m in obj.data.materials],
        "units": "metres, Y up, forward -Z (Godot)",
    })
    dims = [hi[i] - lo[i] for i in range(3)]
    report["length_m"] = round(max(dims), 4)
    glb = out_dir / (item_id + ".glb")
    export_glb(glb)
    report["file"] = glb.relative_to(ROOT).as_posix()
    report["bytes"] = glb.stat().st_size
    write_report(out_dir / (item_id + ".json"), report)
    log(f"{item_id}: tris={report['triangles']} length={report['length_m']} m bytes={report['bytes']}")
    return report


# ----------------------------------------------------------------------------------- scripted primitives

class Builder:
    """Collects low-poly primitives into one bmesh. Every primitive gets a material class. Deterministic."""

    def __init__(self) -> None:
        self.bm = bmesh.new()
        self._layer = self.bm.faces.layers.int.new("cls")   # per-face class id
        self._names: dict[str, int] = {}

    def _tag(self, faces: set, cls: str) -> None:
        for f in faces:
            f[self._layer] = self._names.setdefault(cls, len(self._names))

    def _faces_of(self, verts) -> set:
        return {f for v in verts for f in v.link_faces}

    def cylinder(self, cls: str, radius1: float, radius2: float, depth: float, pos=(0, 0, 0), axis: str = "z",
                 segments: int = 6, caps: bool = True, rot: float = 0.0) -> None:
        """Truncated cone. Centre at pos, along the axis (x, y, z); radius1 at the -axis end."""
        m = self._axis_matrix(axis, pos, rot)
        r = bmesh.ops.create_cone(self.bm, cap_ends=caps, cap_tris=False, segments=segments, radius1=radius1,
                                  radius2=radius2, depth=depth, matrix=m, calc_uvs=False)
        self._tag(self._faces_of(r["verts"]), cls)

    def bar(self, cls: str, p0, p1, radius: float, segments: int = 4, caps: bool = True, radius1: float | None = None) -> None:
        """A prism or tapered bar between two points (radius1 at p0 if given)."""
        a, b2 = Vector(p0), Vector(p1)
        d = b2 - a
        q = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized())
        m = Matrix.Translation((a + b2) / 2) @ q.to_matrix().to_4x4()
        r = bmesh.ops.create_cone(self.bm, cap_ends=caps, cap_tris=False, segments=segments,
                                  radius1=radius if radius1 is None else radius1, radius2=radius, depth=d.length,
                                  matrix=m, calc_uvs=False)
        self._tag(self._faces_of(r["verts"]), cls)

    def box(self, cls: str, size, pos=(0, 0, 0), rot=(0.0, 0.0, 0.0)) -> None:
        m = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") \
            @ Matrix.Rotation(rot[0], 4, "X") @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m, calc_uvs=False)
        self._tag(self._faces_of(r["verts"]), cls)

    def sphere(self, cls: str, radius, pos=(0, 0, 0), segments: int = 6, rings: int = 4, squash=(1.0, 1.0, 1.0)) -> None:
        m = Matrix.Translation(Vector(pos)) @ Matrix.Diagonal((radius * squash[0], radius * squash[1], radius * squash[2], 1.0))
        r = bmesh.ops.create_uvsphere(self.bm, u_segments=segments, v_segments=rings, radius=1.0, matrix=m, calc_uvs=False)
        self._tag(self._faces_of(r["verts"]), cls)

    def poly_prism(self, cls: str, outline: list[tuple[float, float]], depth: float, plane: str = "xz",
                   pos=(0, 0, 0)) -> None:
        """Extrude a simple 2D outline. plane 'xz': outline (x, z), thickness along y; 'xy': (x, y), thickness along z; 'yz': (y, z), thickness along x."""
        h = depth / 2.0
        ring_a, ring_b = [], []
        for (u, v) in outline:
            if plane == "yz":
                ring_a.append(self.bm.verts.new((pos[0] - h, pos[1] + u, pos[2] + v)))
                ring_b.append(self.bm.verts.new((pos[0] + h, pos[1] + u, pos[2] + v)))
            elif plane == "xz":
                ring_a.append(self.bm.verts.new((pos[0] + u, pos[1] - h, pos[2] + v)))
                ring_b.append(self.bm.verts.new((pos[0] + u, pos[1] + h, pos[2] + v)))
            else:
                ring_a.append(self.bm.verts.new((pos[0] + u, pos[1] + v, pos[2] - h)))
                ring_b.append(self.bm.verts.new((pos[0] + u, pos[1] + v, pos[2] + h)))
        faces = set()
        faces.add(self.bm.faces.new(ring_a))
        faces.add(self.bm.faces.new(list(reversed(ring_b))))
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            faces.add(self.bm.faces.new((ring_a[i], ring_a[j], ring_b[j], ring_b[i])))
        self._tag(faces, cls)
        bmesh.ops.recalc_face_normals(self.bm, faces=list(self.bm.faces))

    def lathe(self, cls: str, profile: list[tuple[float, float]], segments: int = 10, pos=(0, 0, 0),
              close_bottom: bool = False, close_top: bool = False) -> None:
        """Surface of revolution about Z. profile = [(radius, z), ...] from bottom to top. radius 0 collapses to a point."""
        rings = []
        for (r, z) in profile:
            if r <= 1e-6:
                rings.append([self.bm.verts.new((pos[0], pos[1], pos[2] + z))])
            else:
                rings.append([self.bm.verts.new((pos[0] + r * math.cos(math.tau * k / segments),
                                                 pos[1] + r * math.sin(math.tau * k / segments), pos[2] + z))
                              for k in range(segments)])
        faces = set()
        for a, b in zip(rings[:-1], rings[1:]):
            for k in range(segments):
                k2 = (k + 1) % segments
                if len(a) == 1:
                    faces.add(self.bm.faces.new((a[0], b[k2], b[k])))
                elif len(b) == 1:
                    faces.add(self.bm.faces.new((a[k], a[k2], b[0])))
                else:
                    faces.add(self.bm.faces.new((a[k], a[k2], b[k2], b[k])))
        if close_bottom and len(rings[0]) > 1:
            faces.add(self.bm.faces.new(list(reversed(rings[0]))))
        if close_top and len(rings[-1]) > 1:
            faces.add(self.bm.faces.new(rings[-1]))
        self._tag(faces, cls)

    def quad(self, cls: str, p0, p1, p2, p3) -> None:
        vs = [self.bm.verts.new(p) for p in (p0, p1, p2, p3)]
        self._tag({self.bm.faces.new(vs)}, cls)

    def tri(self, cls: str, p0, p1, p2) -> None:
        vs = [self.bm.verts.new(p) for p in (p0, p1, p2)]
        self._tag({self.bm.faces.new(vs)}, cls)

    @staticmethod
    def _axis_matrix(axis: str, pos, rot: float) -> Matrix:
        t = Matrix.Translation(Vector(pos))
        if axis == "z":
            r = Matrix.Rotation(rot, 4, "Z")
        elif axis == "x":
            r = Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Rotation(rot, 4, "Z")
        else:
            r = Matrix.Rotation(-math.pi / 2, 4, "X") @ Matrix.Rotation(rot, 4, "Z")
        return t @ r

    def to_object(self, name: str) -> bpy.types.Object:
        """Finishes the mesh: normals out, materials per class, box UVs, object linked to the scene."""
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        lay = self._layer
        inv = {v: k for k, v in self._names.items()}
        per_poly = [inv[f[lay]] for f in bm.faces]
        bm.faces.layers.int.remove(lay)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        set_materials(obj, per_poly)
        box_uv(obj)
        for p in me.polygons:
            p.use_smooth = False
        return obj
