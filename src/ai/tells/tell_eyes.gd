class_name TellEyes
extends AmbushTell
## Red Eyes in the Night: pairs of red eyes stand out in the dark at 20 to 40 m, a few more every few seconds, the held flame gutters
## blue and the whispers come. The pairs stand where the shades will come from.

const GLOW: Color = Color(1.0, 0.07, 0.03, 1.0)
const FLAME_BLUE: Color = Color(0.35, 0.5, 1.0, 1.0)
const GUTTER_DEPTH: float = 0.6
const EYE_HEIGHT_M: float = 1.6
const FAR_EYE_UNIT_M: float = 6.0          # a pair this far or nearer is life size; farther it grows with the distance...
const FAR_EYE_MAX_SCALE: float = 5.0       # ...up to this many times

var pairs: Array[EyePair] = []
var _flame_color: Color = Color.WHITE
var _flame_depth: float = 0.0
var _flame: HeldFlame
var _shown: int = 0
var _time_s: float = 0.0


func _begin() -> void:
	for m: Vector3 in marks:
		var e: EyePair = EyePair.make(GLOW, 0.06)
		director.add_child(e)
		e.global_position = m + Vector3.UP * EYE_HEIGHT_M
		e.set_open(false)
		pairs.append(e)
	var held: PlayerLantern = director.player.off_hand.held_light() if director.player.off_hand != null else null
	if held != null and held.flame != null:
		_flame = held.flame
		_flame_color = _flame.light_color
		_flame_depth = _flame.flicker_depth
		_flame.light_color = FLAME_BLUE
		_flame.flicker_depth = GUTTER_DEPTH
		_flame.set_process(true)


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	var want: int = mini(ceili(progress / 0.85 * float(pairs.size())), pairs.size())
	while _shown < want:
		var e: EyePair = pairs[_shown]
		e.set_open(true)
		director.play_tell(&"ambush_blink", e.global_position, -6.0, 0.0)
		_shown += 1
	for i: int in range(_shown):
		var e: EyePair = pairs[i]
		if is_instance_valid(e):
			var far: float = e.global_position.distance_to(director.player.global_position)
			e.scale = Vector3.ONE * clampf(far / FAR_EYE_UNIT_M, 1.0, FAR_EYE_MAX_SCALE)      # a pair at 30 m must be more than a speck
			e.position.y = marks[i].y + EYE_HEIGHT_M + 0.05 * sin(_time_s * 0.9 + float(i))
			e.set_level(0.8 + 0.2 * sin(_time_s * 1.7 + float(i) * 2.3))


## The shades are out of the dark: the pairs of the tell are theirs now, the standing ones go.
func _finish() -> void:
	for e: EyePair in pairs:
		if is_instance_valid(e):
			e.queue_free()
	pairs.clear()


func _cleanup() -> void:
	_finish()
	if _flame != null and is_instance_valid(_flame):
		_flame.light_color = _flame_color
		_flame.flicker_depth = _flame_depth
		_flame.set_process(_flame_depth > 0.0)
		_flame = null


func visible_marks() -> int:
	var n: int = 0
	for e: EyePair in pairs:
		if is_instance_valid(e) and e.open:
			n += 1
	return n
