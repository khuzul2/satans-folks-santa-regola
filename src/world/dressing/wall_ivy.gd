class_name WallIvy
extends Node3D
## The old ivy on the village's walls. Each plant is grown on the stones of its own house (content_src/world/ivy.json,
## tools/forge/build_ivy.py), so it stands in that house's frame, with the ground at the house's middle as height 0, and cannot be moved
## to another one. Built by DressingField.

const PLANTS_PATH: String = "res://content_src/world/ivy.json"
const MESHES: String = "res://assets/forged/nature/ivy/%s.res"
## A plant is drawn this far, and further the higher it climbs: the church tower's is seen across the valley.
const NEAR_M: float = 45.0
const PER_METRE_HIGH: float = 14.0


## `poses`: x, z and yaw in degrees of each place; `origin`: where this node stands in the world.
func build(poses: Dictionary, field: HeightField, origin: Vector3) -> void:
	name = "WallIvy"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANTS_PATH))
	if not parsed is Dictionary:
		push_error("WallIvy: cannot read %s" % PLANTS_PATH)
		return
	var data: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(data, "plants"):
		var plant: Dictionary = entry
		var id: String = JsonUtil.get_string(plant, "id")
		var mesh: Mesh = load(MESHES % id) as Mesh
		if mesh == null or not poses.has(JsonUtil.get_string(plant, "house")):
			push_error("WallIvy: no mesh or no house for %s (run tools/forge/build_ivy.py and tools/world/bake_ivy.tscn)" % id)
			continue
		var pose: Vector3 = poses[JsonUtil.get_string(plant, "house")]
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.name = id
		inst.mesh = mesh
		inst.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(pose.z)), Vector3(pose.x, field.height_at(pose.x, pose.y), pose.y) - origin)
		inst.visibility_range_end = NEAR_M + PER_METRE_HIGH * JsonUtil.get_float(plant, "high")
		inst.visibility_range_end_margin = 4.0
		add_child(inst)
