class_name OutdoorPaint
extends RefCounted
## Warmer paint for thatch and village wood while the camera is outdoors (MOOD-21, MoodTuning.outdoor_paint). The materials are
## shared with the rooms, whose look stays as it is, so the weight follows the grade's own way in and out of a door.

const TINT: StringName = &"tint"
const SATURATION: StringName = &"saturation"

static var _authored: Dictionary[String, Vector4] = {}
static var _held: Dictionary[String, ShaderMaterial] = {}      # a reload from disk would drop the paint


## `weight` 1 outdoors, 0 indoors: the authored values.
static func apply(weight: float, t: MoodTuning) -> void:
	for path: String in t.outdoor_paint:
		if not _held.has(path):
			_held[path] = load(path) as ShaderMaterial
			_authored[path] = _read(_held[path])
		var want: Vector4 = _authored[path].lerp(t.outdoor_paint[path], clampf(weight, 0.0, 1.0) * t.film_share)
		if not _read(_held[path]).is_equal_approx(want):
			_held[path].set_shader_parameter(TINT, Color(want.x, want.y, want.z))
			_held[path].set_shader_parameter(SATURATION, want.w)


static func _read(mat: ShaderMaterial) -> Vector4:
	var tint: Color = mat.get_shader_parameter(TINT)
	var saturation: float = mat.get_shader_parameter(SATURATION)
	return Vector4(tint.r, tint.g, tint.b, saturation)
