class_name RiseClip
extends RefCounted
## The Revived's climb out of the earth (P3-B): a pose clip kept as JSON (content/actors/clips/rise_from_grave.json, written by
## tools/forge/make_rise_clip.py, the same format as the pose files of tools/forge/pose_clips.py) and built into an Animation when the
## first actor that needs it is made, then added to the shared humanoid library in memory. Nothing binary is touched, so it does not
## merge with the other animation work. Rotations are degrees in CHARACTER axes (the skeleton's own space: X to the left, Y back, Z up),
## applied on top of everything the parent already does, exactly as pose_clips.py does in Blender.

const CLIP: StringName = &"Rise_From_Grave"
const PATH: String = "res://content/actors/clips/rise_from_grave.json"


## Adds the clip to `library` for the skeleton at `skeleton` (path relative to `root`) when it is not there yet and the skeleton is a humanoid.
static func ensure(library: AnimationLibrary, root: Node, skeleton: Skeleton3D) -> void:
	if library.has_animation(CLIP) or skeleton == null or skeleton.find_bone(&"upperarm_l") < 0:
		return
	var text: String = FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("RiseClip: %s did not parse" % PATH)
		return
	var spec: Dictionary = parsed
	library.add_animation(CLIP, build(spec, root.get_path_to(skeleton), skeleton))


## The Animation of a pose-clip spec on `skeleton` (reached by `skeleton_path` from the animation root).
static func build(spec: Dictionary, skeleton_path: NodePath, skeleton: Skeleton3D) -> Animation:
	var count: int = skeleton.get_bone_count()
	var rest_local: Array[Basis] = []
	var rest_global: Array[Basis] = []
	var rest_origin_global: Array[Vector3] = []
	var parents: Array[int] = []
	for i: int in range(count):
		var r: Transform3D = skeleton.get_bone_rest(i)
		var p: int = skeleton.get_bone_parent(i)
		parents.append(p)
		rest_local.append(r.basis)
		rest_global.append(r.basis if p < 0 else rest_global[p] * r.basis)
		rest_origin_global.append(r.origin if p < 0 else rest_origin_global[p] + rest_global[p] * r.origin)
	var keys: Array = spec["keys"]
	var sym: bool = _flag(spec.get("sym", false))
	var moved: Dictionary[int, bool] = {}
	for k: Variant in keys:
		var kd: Dictionary = k
		var bones: Dictionary = kd.get("bones", {})
		for name: Variant in bones.keys():
			var bi: int = skeleton.find_bone(_str(name))
			if bi >= 0:
				moved[bi] = true
	var anim: Animation = Animation.new()
	anim.length = _num(spec["length"])
	var rot_track: Dictionary[int, int] = {}
	for bi: int in moved.keys():
		var t: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("%s:%s" % [skeleton_path, skeleton.get_bone_name(bi)]))
		rot_track[bi] = t
	var pelvis: int = skeleton.find_bone(&"pelvis")
	var pos_track: int = -1
	if pelvis >= 0:
		pos_track = anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(pos_track, NodePath("%s:pelvis" % skeleton_path))
	for k: Variant in keys:
		var key: Dictionary = k
		var deltas: Dictionary[int, Basis] = _deltas(key, sym, skeleton)
		var total: Array[Basis] = []
		for i: int in range(count):
			var parent_total: Basis = total[parents[i]] if parents[i] >= 0 else Basis.IDENTITY
			var mine: Basis = deltas[i] if deltas.has(i) else Basis.IDENTITY
			total.append(mine * parent_total)
		var at: float = _num(key["t"])
		for bi: int in rot_track.keys():
			var parent_total: Basis = total[parents[bi]] if parents[bi] >= 0 else Basis.IDENTITY
			var des_arm: Basis = total[bi] * rest_global[bi]
			var par_pose: Basis = parent_total * (rest_global[parents[bi]] if parents[bi] >= 0 else Basis.IDENTITY)
			var local_pose: Basis = par_pose.inverse() * des_arm
			anim.rotation_track_insert_key(rot_track[bi], at, local_pose.orthonormalized().get_rotation_quaternion())
		if pos_track >= 0:
			var off: Array = key.get("pelvis_offset", [0, 0, 0])
			var delta: Vector3 = Vector3(_num(off[0]), _num(off[1]), _num(off[2]))
			var parent: int = parents[pelvis]
			var parent_rest: Basis = rest_global[parent] if parent >= 0 else Basis.IDENTITY
			var rest_origin: Vector3 = skeleton.get_bone_rest(pelvis).origin
			anim.position_track_insert_key(pos_track, at, rest_origin + parent_rest.inverse() * delta)
	return anim


static func _deltas(key: Dictionary, sym: bool, skeleton: Skeleton3D) -> Dictionary[int, Basis]:
	var out: Dictionary[int, Basis] = {}
	var bones: Dictionary = key.get("bones", {})
	for name: Variant in bones.keys():
		var e: Array = bones[name]
		var bi: int = skeleton.find_bone(_str(name))
		if bi >= 0:
			out[bi] = _euler(_num(e[0]), _num(e[1]), _num(e[2]))
	if sym:
		for name: Variant in bones.keys():
			var s: String = _str(name)
			if s.ends_with("_l") and not bones.has(s.trim_suffix("_l") + "_r"):
				var e: Array = bones[name]
				var bi: int = skeleton.find_bone(s.trim_suffix("_l") + "_r")
				if bi >= 0:
					out[bi] = _euler(_num(e[0]), -_num(e[1]), -_num(e[2]))
	return out


## Euler XYZ in degrees as Blender builds it (Rz * Ry * Rx).
static func _euler(rx: float, ry: float, rz: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(rz)) * Basis(Vector3.UP, deg_to_rad(ry)) * Basis(Vector3.RIGHT, deg_to_rad(rx))


static func _num(v: Variant) -> float:
	var f: float = v
	return f


static func _str(v: Variant) -> String:
	var s: String = v
	return s


static func _flag(v: Variant) -> bool:
	var b: bool = v
	return b
