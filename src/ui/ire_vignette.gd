class_name IreVignette
extends Control
## The Ire surge as it shows in play (P2-C, over the first ink version):
##  - the moment: a red pulse from the screen edges (the `flash` of shaders/ire_red.gdshader) as the Cede is made;
##  - while it runs: "seeing red" (the world drained of colour but blood and red, a heavy red vignette that pulses like a heart),
##    the ink edges with hatching, and a bone-edged timer plate (the hold bar's style) that drains over the 12 s;
##  - at the end: it all fades back over `ire_fade_out_s`.
## Driven by Soul.effect_started/effect_ended for the ire_surge window; nothing while Ire is quiet. Settings.reduce_flash (or
## reduce_motion) when it exists: the pulse is gentler and slower and the heartbeat of the vignette stops.

const GROUP: StringName = &"ire_vignette"          # the film pass leaves out its dark corners while this red edge is up
const FADE_IN_S: float = 0.3
const FADE_OUT_S: float = 1.5
const MAX_ALPHA: float = 0.8
const BANDS: int = 48
const HATCH_STEP: float = 26.0
const TRACE: Color = Color(0.2, 0.03, 0.025, 1.0)
const SHADER: String = "res://shaders/ire_red.gdshader"
const FLASH_S: float = 0.45
const BEAT_HZ: float = 1.5
const PLATE_EDGE: Color = Color(0.82, 0.76, 0.62, 1.0)      # bone: red on a plate is the Cede prompt's alone
const PLATE_EXTRA_PER_HEIGHT: float = 0.08

var active: bool = false
var red: ColorRect                      # the "seeing red" pass
var plate: HoldPlate                    # the timer
var timer_ratio: float = 0.0            # 1 at the start of the surge, 0 at its end
var flash: float = 0.0                  # the red pulse, 1 to 0
var _tween: Tween = null
var _screen_copy: BackBufferCopy = null
var _flash_tween: Tween = null
var _material: ShaderMaterial = null
var _total_s: float = 12.0
var _t: float = 0.0


func _ready() -> void:
	UiTheme.fill(self)
	add_to_group(GROUP)
	modulate.a = 0.0
	_build_red()
	plate = HoldPlate.make(PLATE_EDGE)
	plate.set_line(tr(&"IRE_ACTIVE"))
	plate.visible = false
	add_child(plate)
	_layout()
	resized.connect(_layout)
	Soul.effect_started.connect(_on_started)
	Soul.effect_ended.connect(_on_ended)
	if Soul.is_in_ire():
		_set_active(true)


func _exit_tree() -> void:
	if Soul.effect_started.is_connected(_on_started):
		Soul.effect_started.disconnect(_on_started)
	if Soul.effect_ended.is_connected(_on_ended):
		Soul.effect_ended.disconnect(_on_ended)


func _build_red() -> void:
	var shader: Shader = load(SHADER) as Shader
	red = ColorRect.new()
	red.name = "SeeingRed"
	red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	red.set_anchors_preset(Control.PRESET_FULL_RECT)
	if shader != null:
		_material = ShaderMaterial.new()
		_material.shader = shader
		red.material = _material
	else:
		red.color = Color(0.4, 0.0, 0.0, 0.0)
	red.visible = false
	add_child(red)
	move_child(red, 0)
	# A fresh copy of the screen for the red pass: the film pass below has already read it once this frame.
	_screen_copy = BackBufferCopy.new()
	_screen_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_screen_copy.visible = false
	add_child(_screen_copy)
	move_child(_screen_copy, 0)


func _layout() -> void:
	plate.place(get_viewport_rect().size.y, get_viewport_rect().size.y * PLATE_EXTRA_PER_HEIGHT)


func is_showing() -> bool:
	return modulate.a > 0.01


## True while the red pass is on screen (the surge, or its fade).
func red_showing() -> bool:
	return red != null and red.visible and modulate.a > 0.01


## Settings.reduce_flash, or reduce_motion, when they exist (Settings is a stub; the key may not be there yet).
static func reduced_flash() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	if settings == null:
		return false
	for key: String in ["reduce_flash", "reduce_motion"]:
		if key in settings and settings.get(key) == true:
			return true
	return false


func _process(delta: float) -> void:
	if not active and not red.visible:
		return
	_t += delta
	if active:
		_total_s = maxf(_total_s, Soul.effect_time_left(CedeRules.IRE_SURGE))
		var left: float = Soul.effect_time_left(CedeRules.IRE_SURGE)
		timer_ratio = clampf(left / maxf(_total_s, 0.01), 0.0, 1.0)
		plate.set_ratio(timer_ratio)
		plate.set_line("%s  %d" % [tr(&"IRE_ACTIVE"), ceili(left)])
	var beat: float = 0.0 if reduced_flash() else 0.5 + 0.5 * sin(_t * TAU * BEAT_HZ)
	if _material != null:
		_material.set_shader_parameter(&"intensity", 1.0)
		_material.set_shader_parameter(&"pulse", beat)
		_material.set_shader_parameter(&"flash", flash)


func _on_started(effect_id: StringName) -> void:
	if effect_id == CedeRules.IRE_SURGE:
		_set_active(true)


func _on_ended(effect_id: StringName) -> void:
	if effect_id == CedeRules.IRE_SURGE:
		_set_active(false)


func _set_active(on: bool) -> void:
	active = on
	if _tween != null:
		_tween.kill()
	if on:
		_total_s = maxf(Soul.effect_time_left(CedeRules.IRE_SURGE), 0.01)
		timer_ratio = 1.0
		_t = 0.0
		red.visible = true
		_screen_copy.visible = true
		plate.visible = true
		plate.set_ratio(1.0)
		_pulse_flash()
	else:
		plate.visible = false
	var fade_in: float = FADE_IN_S
	if on and not reduced_flash():
		modulate.a = 1.0                         # the moment: full at once, then it settles
		fade_in = _flash_s()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", MAX_ALPHA if on else 0.0, fade_in if on else _fade_out_s())
	if not on:
		_tween.tween_callback(_hide_red)
	queue_redraw()


func _fade_out_s() -> float:
	var tuning: WoundTuning = load("res://content/rules/wounds.tres") as WoundTuning
	return tuning.ire_fade_out_s if tuning != null else FADE_OUT_S


func _flash_s() -> float:
	var tuning: WoundTuning = load("res://content/rules/wounds.tres") as WoundTuning
	return tuning.ire_flash_s if tuning != null else FLASH_S


## The red pulse from the screen edges: up at once, down over the flash time (gentler and slower when flashes are reduced).
func _pulse_flash() -> void:
	var secs: float = _flash_s()
	var peak: float = 1.0
	if reduced_flash():
		peak = 0.35
		secs *= 2.5
	if _flash_tween != null:
		_flash_tween.kill()
	flash = peak
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "flash", 0.0, secs)


func _hide_red() -> void:
	if not active:
		red.visible = false
		_screen_copy.visible = false


func _draw() -> void:
	var s: float = UiTheme.pixel_scale(size.y)
	var depth: float = size.y * 0.22
	var band: float = depth / float(BANDS)
	for i: int in range(BANDS):
		var t: float = 1.0 - float(i) / float(BANDS)
		var col: Color = TRACE.lerp(WoodcutDraw.INK, 0.6)
		col.a = t * t * t * 0.5
		var inset: float = band * float(i)
		var w: float = size.x - inset * 2.0
		var h: float = size.y - inset * 2.0
		draw_rect(Rect2(inset, inset, w, band), col)                       # top strip
		draw_rect(Rect2(inset, size.y - inset - band, w, band), col)       # bottom strip
		draw_rect(Rect2(inset, inset + band, band, h - band * 2.0), col)   # left strip
		draw_rect(Rect2(size.x - inset - band, inset + band, band, h - band * 2.0), col)
	# charcoal hatching in the corners
	var step: float = HATCH_STEP * s
	var corner: float = size.y * 0.3
	for i: int in range(int(corner / step)):
		var d: float = step * float(i)
		var a: float = 0.5 * (1.0 - d / corner)
		var hc: Color = WoodcutDraw.INK
		hc.a = a
		draw_line(Vector2(0.0, d), Vector2(d, 0.0), hc, maxf(2.0 * s, 1.5))
		draw_line(Vector2(size.x, d), Vector2(size.x - d, 0.0), hc, maxf(2.0 * s, 1.5))
		draw_line(Vector2(0.0, size.y - d), Vector2(d, size.y), hc, maxf(2.0 * s, 1.5))
		draw_line(Vector2(size.x, size.y - d), Vector2(size.x - d, size.y), hc, maxf(2.0 * s, 1.5))
