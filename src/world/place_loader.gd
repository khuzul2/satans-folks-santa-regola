class_name PlaceLoader
extends Node3D
## Puts every authored place into the slice world (studio integration point for M1-09 … M1-12).
## For each POI in content_src/world/pois.json, `res://scenes/world/poi/<id>.tscn`, if it exists,
## is instanced at the POI centre, on the ground. The place scene's origin is the POI centre at
## ground height; an optional "yaw" (degrees) in the POI entry turns it. Places outside the slice
## load too; streaming of places is not needed at slice size.
## Writers add a place by adding its scene file only; nobody edits the slice world scenes.

const POIS_PATH: String = "res://content_src/world/pois.json"
const POI_SCENE_DIR: String = "res://scenes/world/poi/"
const GROUP: StringName = &"place_loader"
const CONFESSIONAL_SCENE: String = "res://scenes/props/forged/confessional.tscn"
## Where the middle of the confessional's back stands, from the church's origin: seven metres in from the great door, a hand's breadth
## off the right-hand wall, where the painted dance outside leaves no window. The nave has no walking ground for villagers, so no bake knows of it.
const CONFESSIONAL_AT: Vector3 = Vector3(3.33, 0.13, -8.0)
const CONFESSIONAL_YAW_DEG: float = -90.0      # its front to the nave

var placed: Dictionary[StringName, Node3D] = {}


func _ready() -> void:
	add_to_group(GROUP)
	TerrainConsts.tune_nav_map(get_world_3d())
	load_places()


func load_places() -> void:
	if not placed.is_empty():
		return
	var text: String = FileAccess.get_file_as_string(POIS_PATH)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("PlaceLoader: cannot read %s" % POIS_PATH)
		return
	var root_dict: Dictionary = data
	var field: HeightField = HeightField.shared()
	if field == null:
		return
	var pois: Array = JsonUtil.get_array(root_dict, "pois")
	for entry: Variant in pois:
		if not entry is Dictionary:
			continue
		var poi: Dictionary = entry
		var id: String = JsonUtil.get_string(poi, "id")
		var path: String = POI_SCENE_DIR + id + ".tscn"
		if id == "" or not ResourceLoader.exists(path):
			continue
		var packed: PackedScene = load(path) as PackedScene
		if packed == null:
			push_error("PlaceLoader: cannot load %s" % path)
			continue
		var node: Node3D = packed.instantiate() as Node3D
		if node == null:
			push_error("PlaceLoader: %s root is not a Node3D" % path)
			continue
		var x: float = JsonUtil.get_float(poi, "x")
		var z: float = JsonUtil.get_float(poi, "z")
		node.name = id
		node.position = Vector3(x, field.height_at(x, z), z)
		node.rotation.y = deg_to_rad(JsonUtil.get_float(poi, "yaw"))
		add_child(node)
		ShadowPieces.apply(node)     # VIS-17: a merged building casts in ground-plan pieces
		if id == "poi_church":
			node.add_child(BurialDirector.new())     # LOOK-5: the churchyard's burials (the Dream's church gets none)
			node.add_child(DanceOfDeath.new())       # LORE-2: the arrows in the painted dance (the same)
			var box: Node3D = (load(CONFESSIONAL_SCENE) as PackedScene).instantiate() as Node3D
			box.position = CONFESSIONAL_AT
			box.rotation.y = deg_to_rad(CONFESSIONAL_YAW_DEG)
			node.add_child(box)                      # not in the Dream's church, which builds its own nave
		placed[StringName(id)] = node
	if ResourceLoader.exists(SkyShare.PATH):
		add_child(SkyShare.new())     # the baked share of the sky's light under eaves, stalls and walls


## The placed root of a POI, or null if that place has no scene yet.
func place(id: StringName) -> Node3D:
	return placed[id] if placed.has(id) else null


## The first PlaceLoader in the tree, or null.
static func current(tree: SceneTree) -> PlaceLoader:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GROUP) as PlaceLoader
