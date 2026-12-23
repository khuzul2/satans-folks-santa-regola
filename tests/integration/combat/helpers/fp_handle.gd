class_name FpHandleProbe
extends RefCounted
## P3-V: the REAL handle at the place a hand holds it, measured on the weapon's own mesh. The authored carried arms hold each weapon where the artist put the fist (the club
## well below its grip marker, the second hand of the pitchfork far along the shaft), so a window round the marker measures air. Not a test file.

const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const NEAR_M: float = 0.07       # surface points further from the grip axis than this are not the handle (guard, head, tines)

## Where a handle does not run along the weapon's Y: the "axis" the hand was authored on (tools/forge/fp_arms_carried.py), [main hand, other hand].
const AXES: Dictionary[StringName, Array] = {&"wpn_crossbow": [Vector3(0.0, 0.922, -0.387), Vector3(0.0, 0.0, -1.0)]}

static var _faces: Dictionary[Mesh, PackedVector3Array] = {}


## The grip frame (world, orthonormal) of hand `s`, turned so that its Y is the axis of the handle that hand is on.
static func handle_frame(rig: FpRig, s: StringName) -> Transform3D:
	var raw: Transform3D = rig.arms.skeleton.global_transform * rig.arms.sides[s].grip_skel
	var basis: Basis = raw.basis.orthonormalized()
	var id: StringName = rig.weapon.id if rig.weapon != null else &""
	if AXES.has(id):
		var said: Vector3 = AXES[id][0 if s == rig.main_hand() else 1]
		var want: Vector3 = said.normalized()
		basis = basis * Basis(Quaternion(Vector3.UP, want))
	return Transform3D(basis, raw.origin)


## Where along the handle's axis (world metres from the grip origin) the four finger pads of hand `s` are.
static func along(rig: FpRig, s: StringName) -> float:
	var grip: Transform3D = handle_frame(rig, s)
	var axis: Vector3 = grip.basis.y.normalized()
	var sum: float = 0.0
	for chain: String in FINGERS:
		sum += (rig.arms.pad_world(s, chain) - grip.origin).dot(axis)
	return sum / float(FINGERS.size())


## The handle's cross-section at the hand: {"found", "frame" (world: the grip axes, origin at the section's middle), "radius", "along"}. When no surface of the weapon is
## there (the hand holds air), "found" is false and the frame is the grip frame itself.
static func at_hand(rig: FpRig, s: StringName) -> Dictionary:
	var grip: Transform3D = handle_frame(rig, s)
	var y: float = along(rig, s)
	var inv: Transform3D = grip.affine_inverse()
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for node: Node in rig.model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if not _faces.has(mi.mesh):
			_faces[mi.mesh] = mi.mesh.get_faces()
		var faces: PackedVector3Array = _faces[mi.mesh]
		var xf: Transform3D = inv * mi.global_transform
		for k: int in range(0, faces.size(), 3):
			var tri: Array[Vector3] = [xf * faces[k], xf * faces[k + 1], xf * faces[k + 2]]
			for e: int in range(3):
				var a: Vector3 = tri[e]
				var b: Vector3 = tri[(e + 1) % 3]
				if (a.y - y) * (b.y - y) > 0.0 or is_equal_approx(a.y, b.y):
					continue
				var p: Vector3 = a.lerp(b, (y - a.y) / (b.y - a.y))
				var flat: Vector2 = Vector2(p.x, p.z)
				if flat.length() > NEAR_M:
					continue
				lo = lo.min(flat)
				hi = hi.max(flat)
	if lo.x > hi.x:
		return {"found": false, "frame": grip, "radius": 0.0, "along": y}
	var mid: Vector2 = (lo + hi) * 0.5
	var size: Vector2 = hi - lo
	return {"found": true, "frame": Transform3D(grip.basis, grip * Vector3(mid.x, y, mid.y)), "radius": (size.x + size.y) * 0.25, "along": y}
