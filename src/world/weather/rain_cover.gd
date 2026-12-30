class_name RainCover
extends RefCounted
## What keeps the rain off: the height field over the camera (WeatherSystem) is drawn from the world alone, not from people and
## animals. Godot draws that field without bringing meshes with a skin or blend shapes up to date first, so one that has not been in
## the picture since it got its mesh (a villager behind the camera, the earth of a grave) stood in it as whatever its memory held, and
## could stop every drop far around it.

const LIVING_LAYER: int = 1 << 3         # render layer 4: what moves by its bones or shapes, in place of layer 1
const WORLD_LAYER: int = 1
# the arms stay in it: they share their layer with the outside of the inn (InnDressing), whose roof has to keep the rain off
const FIELD_MASK: int = 0xFFFFF & ~(LIVING_LAYER | OwnBody.LAYER | OwnBody.SHADE_LAYER)


## Takes the meshes under `model` that have a skin or blend shapes out of the height field. Other layers they are on (a room's) stay.
static func leave_out(model: Node) -> void:
	if model == null:
		return
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		spare(node as MeshInstance3D)


static func spare(body: MeshInstance3D) -> void:
	if (body.skin != null or body.get_blend_shape_count() > 0) and body.layers & WORLD_LAYER != 0:
		body.layers = body.layers & ~WORLD_LAYER | LIVING_LAYER
