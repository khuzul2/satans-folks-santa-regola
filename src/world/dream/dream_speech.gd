class_name DreamSpeech
extends Node
## The Dream's voice: one speech at a time, a sequence of lines on a subtitle label. Each line fades in,
## is held long enough to read, fades out, and the next follows. Starting a speech replaces the running one.
## The owner gives it the label (`setup`); time passes in `_physics_process` or by `tick()`.

## A speech ran to its end (its last line faded out). Not emitted for a speech that was replaced.
signal ended(id: StringName)
## A line has come up, by time or by `advance`.
signal line_started(id: StringName, index: int)

enum Phase { SILENT, FADE_IN, HOLD, FADE_OUT }

const FADE_IN_S: float = 0.7
const FADE_OUT_S: float = 0.6
const HOLD_MIN_S: float = 3.5
const HOLD_BASE_S: float = 1.6
const HOLD_PER_CHAR_S: float = 0.055

var label: Label = null
var phase: Phase = Phase.SILENT
var id: StringName = &""
var keys: Array[StringName] = []
var index: int = 0
var _t: float = 0.0


## The text keys of the speech `p_id` of `count` lines: DREAM_<ID>_1..count.
static func line_keys(p_id: StringName, count: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for n: int in range(1, count + 1):
		out.append(StringName("DREAM_%s_%d" % [p_id, n]))
	return out


static func hold_s(text: String) -> float:
	return maxf(HOLD_MIN_S, HOLD_BASE_S + HOLD_PER_CHAR_S * float(text.length()))


func setup(p_label: Label) -> void:
	label = p_label
	_show(0.0)


## `from`: the line to begin with (a speech taken up again where it was cut off).
func say(p_id: StringName, p_keys: Array[StringName], from: int = 0) -> void:
	if p_keys.is_empty():
		return
	id = p_id
	keys = p_keys
	_start_line(clampi(from, 0, p_keys.size() - 1))


## The next line at once; on the last line, it starts to fade away.
func advance() -> void:
	if phase == Phase.SILENT:
		return
	if index + 1 < keys.size():
		_start_line(index + 1)
	elif phase != Phase.FADE_OUT:
		_t = (1.0 - label.modulate.a) * FADE_OUT_S     # from the brightness it has now
		phase = Phase.FADE_OUT


## Silent at once; `ended` is not emitted.
func stop() -> void:
	phase = Phase.SILENT
	_show(0.0)


func is_speaking() -> bool:
	return phase != Phase.SILENT


## The speech that is being said, or &"".
func speaking_id() -> StringName:
	return id if phase != Phase.SILENT else &""


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if phase == Phase.SILENT:
		return
	_t += delta
	match phase:
		Phase.FADE_IN:
			_show(sin(clampf(_t / FADE_IN_S, 0.0, 1.0) * PI * 0.5))
			if _t >= FADE_IN_S:
				phase = Phase.HOLD
				_t = 0.0
		Phase.HOLD:
			if _t >= hold_s(label.text):
				phase = Phase.FADE_OUT
				_t = 0.0
		Phase.FADE_OUT:
			_show(1.0 - clampf(_t / FADE_OUT_S, 0.0, 1.0))
			if _t >= FADE_OUT_S:
				_next()


func _next() -> void:
	if index + 1 < keys.size():
		_start_line(index + 1)
		return
	phase = Phase.SILENT
	_show(0.0)
	ended.emit(id)


func _start_line(n: int) -> void:
	index = n
	_t = 0.0
	phase = Phase.FADE_IN
	label.text = tr(keys[n])
	_show(0.0)
	line_started.emit(id, n)


func _show(alpha: float) -> void:
	if label != null:
		label.modulate.a = alpha
