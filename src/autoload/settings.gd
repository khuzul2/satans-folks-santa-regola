extends Node
## Autoload Settings (architecture.md 5). Stub: a few keys in user://settings.cfg.
## Fuller video/audio/input pages arrive with the UI tasks.

const PATH: String = "user://settings.cfg"
const TOOL_SCENES: Array[String] = ["res://tests/", "res://tools/"]   # what tools/gd.py starts for tests, captures and checks
const FILM_STRONG: int = MoodTuning.STRONG_PRESET
const FILM_CUSTOM: int = FILM_STRONG + 1
const FILM_STRENGTH_MAX: float = 2.0       # the grain slider goes to twice Strong
const FILM_SIZE_MIN: float = 1.0           # grain size in px at 1080 lines
const FILM_SIZE_MAX: float = 3.0

var mouse_sensitivity: float = 1.0
var invert_y: bool = false
var fov: float = 75.0
var master_volume: float = 1.0
var subtitles: bool = true
var head_bob: int = 2            # 0 Off, 1 Reduced, 2 Full (accessibility: the walking camera motion)
var film_grain: int = FILM_STRONG    # 0 Off, 1 Fine, 2 Strong, 3 Custom (the film texture, FilmPass)
# The Custom sliders (VIS-28), read only while film_grain is Custom: the presets live in MoodTuning.
var film_strength: float = 1.0   # grain, share of Strong
var film_size_px: float = FILM_SIZE_MIN
var film_corners: float = 1.0    # dark corners, share of Strong
var film_edges: float = 1.0      # soft edges, share of Strong
var film_base: int = FILM_STRONG # the preset Custom started from: it gives the faint glow, which has no slider
# game-design.md 12: no spray, no pools, no gore sounds. Handed to DismemberGuard, which does the work, on every change.
var reduced_gore: bool = false:
	set(value):
		reduced_gore = value
		DismemberGuard.reduced_gore = value

## True under the test runner, the capture and check tools and background bot runs: PATH is the player's own file and
## they never write it. A file of their own, given by path, is written as usual.
var tool_run: bool = OS.has_feature("editor") and started_by_tools(OS.get_cmdline_args(), OS.get_cmdline_user_args())

const HEAD_BOB_SCALE: Array[float] = [0.0, 0.5, 1.0]


func _ready() -> void:
	load_settings()


func load_settings(path: String = PATH) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	mouse_sensitivity = JsonUtil.to_float(cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity))
	invert_y = _b(cfg.get_value("input", "invert_y", invert_y), invert_y)
	fov = JsonUtil.to_float(cfg.get_value("video", "fov", fov))
	master_volume = JsonUtil.to_float(cfg.get_value("audio", "master_volume", master_volume))
	subtitles = _b(cfg.get_value("access", "subtitles", subtitles), subtitles)
	head_bob = clampi(JsonUtil.to_int(cfg.get_value("access", "head_bob", head_bob)), 0, 2)
	if takes_gore_from(path):
		reduced_gore = _b(cfg.get_value("access", "reduced_gore", false), false)
	_load_film(cfg)
	return true


## Tests and captures run with the gore on, whatever the player has chosen in their own file.
func takes_gore_from(path: String) -> bool:
	return not (tool_run and path == PATH)


## What FilmPass is to draw now.
func film_values(t: MoodTuning) -> FilmValues:
	if film_grain != FILM_CUSTOM:
		return t.film_preset(film_grain)
	var strong: FilmValues = t.film_preset(FILM_STRONG)
	var v: FilmValues = FilmValues.new()
	v.grain_amp = film_strength * strong.grain_amp
	v.grain_px = film_size_px
	v.corner = film_corners * strong.corner
	v.soft_px = film_edges * strong.soft_px
	v.glow = t.film_preset(film_base).glow
	return v


## Turns the preset in use into Custom with the same values, ready for one of them to be changed.
func film_customise(t: MoodTuning) -> void:
	if film_grain == FILM_CUSTOM:
		return
	film_base = clampi(film_grain, 0, FILM_STRONG)
	_film_sliders_from(t, film_base)
	film_grain = FILM_CUSTOM


func _film_sliders_from(t: MoodTuning, level: int) -> void:
	var p: FilmValues = t.film_preset(level)
	var strong: FilmValues = t.film_preset(FILM_STRONG)
	film_strength = p.grain_amp / strong.grain_amp
	film_size_px = p.grain_px
	film_corners = p.corner / strong.corner
	film_edges = p.soft_px / strong.soft_px


## A file from before the sliders has only `film_grain`, and its preset looks as it did. Anything that is not a finite
## number keeps the value it would have had without the key.
func _load_film(cfg: ConfigFile) -> void:
	film_grain = roundi(clampf(_number(cfg, "film_grain", film_grain), 0.0, FILM_CUSTOM))
	if film_grain != FILM_CUSTOM:
		return
	film_base = roundi(clampf(_number(cfg, "film_base", FILM_STRONG), 0.0, FILM_STRONG))
	_film_sliders_from(load(MoodTuning.PATH) as MoodTuning, film_base)
	film_strength = clampf(_number(cfg, "film_strength", film_strength), 0.0, FILM_STRENGTH_MAX)
	film_size_px = clampf(_number(cfg, "film_size_px", film_size_px), FILM_SIZE_MIN, FILM_SIZE_MAX)
	film_corners = clampf(_number(cfg, "film_corners", film_corners), 0.0, 1.0)
	film_edges = clampf(_number(cfg, "film_edges", film_edges), 0.0, 1.0)


func _number(cfg: ConfigFile, key: String, def: float) -> float:
	var v: Variant = cfg.get_value("video", key, def)
	if v is float or v is int:
		var f: float = JsonUtil.to_float(v)
		if is_finite(f):
			return f
	return def


## How the game was started: with a scene of tests/ or tools/, or in the background (BackgroundMode).
static func started_by_tools(engine_args: PackedStringArray, user_args: PackedStringArray) -> bool:
	if user_args.has(BackgroundMode.ARG):
		return true
	for a: String in engine_args:
		for dir: String in TOOL_SCENES:
			if a.begins_with(dir):
				return true
	return false


## Multiplier of the walking head motion for the Head bob option.
func head_bob_scale() -> float:
	return HEAD_BOB_SCALE[clampi(head_bob, 0, 2)]


func save_settings(path: String = PATH) -> bool:
	if tool_run and path == PATH:
		return false
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "film_grain", film_grain)
	_save_film(cfg)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("access", "subtitles", subtitles)
	cfg.set_value("access", "head_bob", head_bob)
	cfg.set_value("access", "reduced_gore", reduced_gore)
	return cfg.save(path) == OK


## Every film value is written; with a preset they are that preset's.
func _save_film(cfg: ConfigFile) -> void:
	if film_grain != FILM_CUSTOM:
		film_base = clampi(film_grain, 0, FILM_STRONG)
		_film_sliders_from(load(MoodTuning.PATH) as MoodTuning, film_base)
	cfg.set_value("video", "film_base", film_base)
	cfg.set_value("video", "film_strength", film_strength)
	cfg.set_value("video", "film_size_px", film_size_px)
	cfg.set_value("video", "film_corners", film_corners)
	cfg.set_value("video", "film_edges", film_edges)


func _b(v: Variant, def: bool) -> bool:
	if v is bool:
		var b: bool = v
		return b
	return def
