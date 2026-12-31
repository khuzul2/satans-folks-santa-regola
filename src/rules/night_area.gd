class_name NightArea
extends Resource
## One shape of the valley's region map (content/rules/night.tres): a circle where radius > 0, else a rectangle (x, z).

@export var region: StringName = &""
@export var centre: Vector2 = Vector2.ZERO
@export var radius: float = 0.0
@export var rect: Rect2 = Rect2()


func holds(xz: Vector2) -> bool:
	if radius > 0.0:
		return xz.distance_to(centre) <= radius
	return rect.has_point(xz)
