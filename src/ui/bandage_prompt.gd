class_name BandagePrompt
extends Control
## The bandage hold bar (P2-C): the Cede plate's look, bone edged, filling while the bandage key is held (Bus.bandage_progress).
## It shows from the first frame of the hold and goes when the bandage is done or cancelled. The line says what is being bound.

const FADE_IN_S: float = 0.12
const FADE_OUT_S: float = 0.35
const BONE_EDGE: Color = Color(0.82, 0.76, 0.62, 1.0)

var plate: HoldPlate
var ratio: float = 0.0
var holding: bool = false
var _tween: Tween = null


func _ready() -> void:
	UiTheme.fill(self)
	plate = HoldPlate.make(BONE_EDGE)
	plate.modulate.a = 0.0
	add_child(plate)
	_layout()
	resized.connect(_layout)
	Bus.bandage_progress.connect(_on_progress)


func _exit_tree() -> void:
	if Bus.bandage_progress.is_connected(_on_progress):
		Bus.bandage_progress.disconnect(_on_progress)


func _layout() -> void:
	var h: float = get_viewport_rect().size.y
	plate.place(h, -h * 0.08)                    # P3-N: the wound plate stands at the bottom centre: the hold bar sits above it


func is_showing() -> bool:
	return holding and plate.modulate.a > 0.01


func _on_progress(value: float) -> void:
	var now: bool = value > 0.0 and value < 1.0
	ratio = clampf(value, 0.0, 1.0)
	if now:
		plate.set_line(tr(&"BANDAGE_BINDING"))
		plate.set_ratio(ratio)
	if now != holding:
		holding = now
		_fade(1.0 if now else 0.0, FADE_IN_S if now else FADE_OUT_S)


func _fade(to: float, secs: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(plate, "modulate:a", to, secs)
