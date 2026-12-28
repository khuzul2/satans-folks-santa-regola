class_name GravePit
extends BurialEarth
## One grave, dug and filled while one looks. Origin: ground level in the middle of the pit; it runs along Z, the head to -Z, the spoil heap on +X.
## `depth` 0 is untouched ground (nothing is drawn), then the turf is cut from the head end on (up to TURF), knee deep (KNEE), waist deep (WAIST),
## finished (1). `fill` puts the earth back; 1 is the fresh mound that stays. Both change without a jump, however little is added.
## The ground needs a hole: cut `cut_rect` out of its surface, the crumbled rim lies over the edge. On a slope call `fit_ground` once. No collision.

const DEEP_M: float = 1.5
## Share of the work -> metres of the floor under the ground.
const FLOORS: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.04, 0.10), Vector2(TURF, 0.15), Vector2(KNEE, 0.55), Vector2(WAIST, 1.0), Vector2(1.0, DEEP_M)]
const HALF: Vector2 = Vector2(0.5, 1.1)                  # the pit
const CUT: Vector2 = Vector2(0.54, 1.14)                 # the hole in the ground, wholly under the rim
const CLOSED: float = 0.97                               # from this fill on the mound covers everything: no hole any more
const SOILED_LAID: float = 0.1                           # `soiled` of the one laid down in it; what they throw in soils him more
const MOUND_M: float = 0.24
const HEAP: Rect2 = Rect2(0.5, -1.8, 1.75, 3.6)          # what heap and rim take of the ground, at most (x, z)
const RIM: Rect2 = Rect2(-1.05, -1.65, 2.1, 3.25)
## Where a man stands for a clip and looks (x, z, yaw of his CombatActor), so that his spade meets the earth and it lands on the heap or in the pit.
const STANDS: Dictionary[StringName, Vector3] = {
	&"Dig": Vector3(0.0, -1.72, 180.0), &"Dig_R": Vector3(0.0, 1.72, 0.0), &"Dig_Lean": Vector3(-0.15, -1.78, 180.0), &"Dig_In_Pit": Vector3(0.0, -0.38, 180.0), &"Dig_In_Pit_R": Vector3(0.0, 0.38, 0.0),
	&"Pit_Climb_Out": Vector3(0.0, 0.58, 180.0), &"Pit_Step_Down": Vector3(0.0, -1.72, 180.0), &"Pit_Step_Down_R": Vector3(0.0, 1.72, 0.0),
	&"Fill_In": Vector3(0.95, 2.15, 0.0), &"Fill_In_R": Vector3(0.95, -2.15, 180.0),
}

@export_range(0.0, 1.0) var fill: float = 0.0:
	set(value):
		fill = clampf(value, 0.0, 1.0)
		_changed()
@export_range(0, 1) var dead: int = 0:
	set(value):
		dead = clampi(value, 0, 1)
		_changed()

@onready var lying: WrappedDead = $Dead


## Metres of the floor under the ground at `share` of the work.
static func metres(share: float) -> float:
	return along(FLOORS, share)


## The hole the ground needs, x and z in this node's own frame; no size before the first cut and once the mound lies over it.
func cut_rect() -> Rect2:
	if depth <= 0.0 or fill >= CLOSED:
		return Rect2()
	return Rect2(-CUT.x, -HALF.y - (CUT.y - HALF.y) * opened(), CUT.x * 2.0, CUT.y * 2.0 * opened())


## Where the feet of a man in it are (its own frame).
func floor_y() -> float:
	return _bed_y() + MOUND_M * _mound()


## A digger's place for `clip` in this node's own frame: on the ground, or on the floor for the clips that are played in the pit.
func stand(clip: StringName) -> Transform3D:
	var at: Vector3 = STANDS.get(clip, Vector3(0.0, -1.72, 180.0))
	var inside: bool = clip == &"Pit_Climb_Out" or String(clip).begins_with("Dig_In_Pit")
	return Transform3D(Basis(Vector3.UP, deg_to_rad(at.z)), Vector3(at.x, floor_y() if inside else 0.0, at.y))


func _bed_y() -> float:
	return -metres(depth) * (1.0 - fill)


## How far the earth put back has been rounded to a mound.
func _mound() -> float:
	return smoothstep(0.70, 1.0, fill)


func _footprint() -> Rect2:
	return RIM


func _show() -> void:
	visible = depth > 0.0
	ground.basis = _leaning()
	var open: float = maxf(opened(), 0.001)
	var from_head: Vector3 = Vector3(0.0, 0.0, -HALF.y * (1.0 - open))
	walls.transform = Transform3D(Basis.from_scale(Vector3(1.0, 1.0, open)), from_head)
	_raise_rim()
	rim.transform = Transform3D(Basis.from_scale(Vector3(1.0, 1.0, open)), from_head + Vector3.DOWN * 0.24 * smoothstep(0.80, 1.0, fill))
	_lay_bed(Transform3D(Basis.from_scale(Vector3(1.0, _raised(), open)), from_head), _bed_y(), maxf(fill, 1.0 - smoothstep(0.0, KNEE, depth)))
	bed.set_blend_shape_value(0, sin(PI * clampf(fill * 1.15, 0.0, 1.0)) * (1.0 - _mound()))
	bed.set_blend_shape_value(1, _mound())
	walls.visible = fill < 1.0
	rim.visible = fill < 1.0
	_pile(metres(depth) / DEEP_M * opened() * (1.0 - fill))
	lying.visible = dead > 0 and fill < 0.6
	lying.position = Vector3(0.0, -metres(depth) + WrappedDead.RESTS_M + 0.02, 0.0)
	lying.light = light_at(metres(depth) - 1.1)
	lying.soiled = lerpf(SOILED_LAID, 1.0, minf(fill * 3.0, 1.0))
