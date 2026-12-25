class_name GroundMaterials
extends RefCounted
## The ground's material and its copy for ground that is no terrain (P3-97): the earth over the hole of the crypt stair.
## Only the terrain may use terrain_master.tres: with the cover sharing it, views that do not even see the churchyard cost
## up to 8 % more GPU time (measured; why is not proven). What the game sets on the ground at run time goes to all().

const TERRAIN: String = "res://scenes/world/terrain_master.tres"
const EARTH_COVER: String = "res://scenes/world/crypt_earth.tres"    # generated from TERRAIN, never edited by hand

static var _all: Array[ShaderMaterial] = []      # held, so that what was set on a copy stays when its chunk goes


## Every material that draws the ground, the terrain's first.
static func all() -> Array[ShaderMaterial]:
	if _all.is_empty():
		for path: String in [TERRAIN, EARTH_COVER] as Array[String]:
			_all.append(load(path) as ShaderMaterial)
	return _all


## Writes EARTH_COVER anew from `terrain` (tools/world/author_village.gd, tools/import/make_world_material.gd).
static func save_cover(terrain: ShaderMaterial) -> Error:
	var copy: ShaderMaterial = terrain.duplicate() as ShaderMaterial
	copy.resource_name = "crypt_earth"
	copy.take_over_path(EARTH_COVER)
	return ResourceSaver.save(copy, EARTH_COVER)


## The names of the values the material's shader takes (the headings of its uniform groups are none).
static func uniforms(material: ShaderMaterial) -> Array[StringName]:
	var out: Array[StringName] = []
	for info: Dictionary in material.shader.get_shader_uniform_list():
		out.append(StringName(JsonUtil.get_string(info, "name")))
	return out
