class_name SkyShare
extends Node
## Gives the materials the village's baked share of the sky's light (shaders/inc/sky_share.gdshaderinc) while the village stands;
## PlaceLoader hangs it in. Baked by tools/forge/sky.
## Indoors it fades out: a room without baked light of its own keeps its flat light, as before.

const PATH: String = "res://content/light/sky_share.tres"

## What the globals were last given (the textures as their RIDs). Reading them back from the server is slow.
static var written: Dictionary[StringName, Variant] = {}

@export var def: SkyShareDef


func _enter_tree() -> void:
	if def == null:
		def = load(PATH) as SkyShareDef
	_set_global(&"g_sky_share", def.share.get_rid())
	_set_global(&"g_sky_ground", def.ground.get_rid())
	_set_global(&"g_sky_box", Vector4(def.box.position.x, def.box.position.y, def.box.size.x, def.box.size.y))
	_write(1.0)


func _exit_tree() -> void:
	_set_global(&"g_sky_box", Vector4.ZERO)      # the textures stay with whoever holds the def


func _process(_delta: float) -> void:
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	_write(1.0 - controller.inside_weight if controller != null else 1.0)


func _write(outside: float) -> void:
	_set_global(&"g_sky_mix", Vector3(def.strength * outside, def.gain, def.top_m))


static func _set_global(key: StringName, value: Variant) -> void:
	if written.has(key) and written[key] == value:
		return
	written[key] = value
	RenderingServer.global_shader_parameter_set(key, value)
