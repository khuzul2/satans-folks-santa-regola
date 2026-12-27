class_name DreamTownBake
extends Resource
## The dream village as DreamTownBuild makes it, kept in one file so that the loading only has to read it. Written by
## tools/world/bake_dream_town.tscn (run by bake_village.sh); test_dream_town_bake fails when it is out of date.
## Materials that have a file of their own stay references to it. A surface whose material lives inside a mesh file
## (the yards' held things, textures and all) is saved without it and borrows it from that mesh again on loading; the
## windows' and the wet ground's materials are made in code and are put back the same way.

const PATH: String = "res://scenes/world/poi/dream_town_bake.res"
const LOD_MERGE_DEG: float = 25.0          # as bake_buildings.gd
const LOD_SPLIT_DEG: float = 60.0

@export var water_h: float = 0.0
# one entry a house
@export var ids: Array[StringName] = []
@export var at: PackedVector3Array = PackedVector3Array()
@export var yaw: PackedFloat64Array = PackedFloat64Array()
@export var far_from_well: PackedFloat64Array = PackedFloat64Array()
@export var box: Array[AABB] = []
@export var mesh: Array[ArrayMesh] = []
@export var panes: Array[ArrayMesh] = []
@export var forge: Array[ArrayMesh] = []
# one entry a window
@export var window_at: PackedVector3Array = PackedVector3Array()
@export var window_out: PackedVector3Array = PackedVector3Array()
@export var window_place: Array[StringName] = []
# one entry a collision shape
@export var shapes: Array[Shape3D] = []
@export var shape_at: Array[Transform3D] = []
@export var ground: ArrayMesh = null
@export var floor_shape: HeightMapShape3D = null
@export var inn_faces: PackedVector3Array = PackedVector3Array()
# one entry a borrowed material: surface `into_surface` of `into` wears that of surface `from_surface` of `from`
@export var into: Array[ArrayMesh] = []
@export var into_surface: PackedInt32Array = PackedInt32Array()
@export var from: Array[ArrayMesh] = []
@export var from_surface: PackedInt32Array = PackedInt32Array()


## A bake of `town`. Takes the town over: its meshes lose the materials made in code, so build one for this alone.
static func of(town: DreamTownBuild.Town) -> DreamTownBake:
	var out: DreamTownBake = DreamTownBake.new()
	out.water_h = town.water_h
	for h: DreamTownBuild.House in town.houses:
		out.ids.append(h.id)
		out.at.append(h.at)
		out.yaw.append(h.yaw)
		out.far_from_well.append(h.far_from_well)
		out.box.append(h.box)
		h.mesh = _with_levels(h.mesh)
		out._lend_back(h.mesh)
		out.mesh.append(h.mesh)
		_paint(h.panes, null)
		out.panes.append(h.panes)
		out.forge.append(h.forge)
	for w: DreamTownBuild.Pane in town.windows:
		out.window_at.append(w.at)
		out.window_out.append(w.out)
		out.window_place.append(w.place)
	out.shapes = town.shapes
	out.shape_at = town.shape_at
	_paint(town.ground, null)
	out.ground = town.ground
	out.floor_shape = town.floor_shape
	out.inn_faces = town.inn_faces
	return out


## The town again; `wet` is the ground's material. Null when the file holds no town.
func to_town(pane: Material, wet: Material) -> DreamTownBuild.Town:
	if ids.is_empty() or ground == null or floor_shape == null:
		return null
	var t: DreamTownBuild.Town = DreamTownBuild.Town.new()
	t.water_h = water_h
	for i: int in range(ids.size()):
		var h: DreamTownBuild.House = DreamTownBuild.House.new()
		h.id = ids[i]
		h.at = at[i]
		h.yaw = yaw[i]
		h.far_from_well = far_from_well[i]
		h.box = box[i]
		h.mesh = mesh[i]
		h.panes = panes[i]
		h.forge = forge[i]
		_paint(h.panes, pane)
		t.houses.append(h)
	for i: int in range(into.size()):
		into[i].surface_set_material(into_surface[i], from[i].surface_get_material(from_surface[i]))
	for i: int in range(window_at.size()):
		var w: DreamTownBuild.Pane = DreamTownBuild.Pane.new()
		w.at = window_at[i]
		w.out = window_out[i]
		w.place = window_place[i]
		t.windows.append(w)
	t.shapes = shapes
	t.shape_at = shape_at
	_paint(ground, wet)
	t.ground = ground
	t.floor_shape = floor_shape
	t.inn_faces = inn_faces
	return t


## `m` with coarser index lists for the distance: the houses' masonry is detailed, and the mirror draws the town a second time.
## The mesh itself stays as it was built.
static func _with_levels(m: ArrayMesh) -> ArrayMesh:
	if m == null:
		return null
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in range(m.get_surface_count()):
		var arrays: Array = m.surface_get_arrays(s)
		var importer: ImporterMesh = ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		importer.generate_lods(LOD_MERGE_DEG, LOD_SPLIT_DEG, [])
		var levels: Dictionary = {}
		for i: int in range(importer.get_surface_lod_count(0)):
			levels[importer.get_surface_lod_size(0, i)] = importer.get_surface_lod_indices(0, i)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels)
		out.surface_set_material(s, m.surface_get_material(s))
	return out


## Notes where the materials of `m` that are part of another mesh's file come from, and takes them off.
func _lend_back(m: ArrayMesh) -> void:
	for s: int in range(m.get_surface_count() if m != null else 0):
		var mat: Material = m.surface_get_material(s)
		var path: String = mat.resource_path.get_slice("::", 0)
		if not mat.resource_path.contains("::") or path.get_extension() != "res":
			continue
		var source: ArrayMesh = load(path) as ArrayMesh
		for i: int in range(source.get_surface_count() if source != null else 0):
			if source.surface_get_material(i) == mat:
				into.append(m)
				into_surface.append(s)
				from.append(source)
				from_surface.append(i)
				m.surface_set_material(s, null)
				break


static func _paint(m: ArrayMesh, mat: Material) -> void:
	if m == null:
		return
	for s: int in range(m.get_surface_count()):
		m.surface_set_material(s, mat)
