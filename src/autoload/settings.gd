extends Node
## Autoload Settings (architecture.md 5). Stub: a few keys in user://settings.cfg.
## Fuller video/audio/input pages arrive with the UI tasks.

signal test_doors_changed
signal graphics_changed

const PATH: String = "user://settings.cfg"
const TOOL_SCENES: Array[String] = ["res://tests/", "res://tools/", "res://captures/"]   # tests, captures, checks, throwaway scenes
const WINDOW_FULL: int = 2                 # the last of window_mode
const CHILDREN_LOCK: String = "sfsr/content/children_protected_locked"   # a store version sets it true
const GRAPHICS_CINEMATIC: int = 2          # the last of graphics_level
const FILM_STRONG: int = MoodTuning.STRONG_PRESET
const FILM_CUSTOM: int = FILM_STRONG + 1
const FILM_STRENGTH_MAX: float = 2.0       # the grain slider goes to twice Strong
const FILM_SIZE_MIN: float = 1.0           # grain size in px at 1080 lines
const FILM_SIZE_MAX: float = 3.0
const GAMMA_MIN: float = 0.6
const GAMMA_MAX: float = 1.8
const CONTRAST_MIN: float = 0.6
const CONTRAST_MAX: float = 1.5
## What settings.cfg holds, section by section: each key is the variable of the same name. Saving writes this list and
## closing the window compares it.
const SAVED: Dictionary = {
	"input": ["mouse_sensitivity", "invert_y"],
	"video": ["window_mode", "graphics_level", "fov", "gamma", "contrast", "film_grain", "film_base", "film_strength", "film_size_px", "film_corners", "film_edges", "motion_blur"],
	"audio": ["master_volume", "music_volume", "sfx_volume", "voice_volume", "player_voice"],
	"access": ["subtitles", "head_bob", "gore_level", "temptation_single_press", "hold_toggle"],
	"gameplay": ["difficulty", "children_can_be_harmed"],
}
## With a preset these follow from `film_grain`: they are the player's own choice only while Custom.
const FILM_CUSTOM_ONLY: Array[String] = ["film_base", "film_strength", "film_size_px", "film_corners", "film_edges"]

var mouse_sensitivity: float = 1.0
var invert_y: bool = false
var fov: float = 75.0
var window_mode: int = 0          # 0 Windowed, 1 Windowed full screen, 2 Full screen (PauseMenu.apply_window_mode)
var master_volume: float = 1.0
var music_volume: float = 1.0    # the Music bus: the tracks and the Shadow layers (Drone)
var sfx_volume: float = 1.0      # the Sfx bus: every other sound
var voice_volume: float = 1.0    # the Voice bus: the spoken lines of the talks
var player_voice: int = 0        # who speaks the player's answers: 0 a man, 1 a woman (TalkVoice.PLAYER)
var gamma: float = 1.0           # DisplayAdjust: 1 leaves the picture as made
var contrast: float = 1.0
var subtitles: bool = true
var temptation_single_press: bool = false    # a temptation check is one timed press instead of a held needle
var hold_toggle: bool = false        # at the bench a press starts a held action and the next one stops it
var head_bob: int = 2            # 0 Off, 1 Reduced, 2 Full (accessibility: the walking camera motion)
var motion_blur: bool = true     # MotionBlur: the film shutter's smear (never on Graphics Low)
var film_grain: int = FILM_STRONG    # 0 Off, 1 Fine, 2 Strong, 3 Custom (the film texture, FilmPass)
# The Custom sliders (VIS-28), read only while film_grain is Custom: the presets live in MoodTuning.
var film_strength: float = 1.0   # grain, share of Strong
var film_size_px: float = FILM_SIZE_MIN
var film_corners: float = 1.0    # dark corners, share of Strong
var film_edges: float = 1.0      # soft edges, share of Strong
var film_base: int = FILM_STRONG # the preset Custom started from: it gives the faint glow, which has no slider
# How bloody, a DismemberGuard.Gore: 0 Normal, 1 High, 2 Extreme. Looks only. Handed to DismemberGuard on every change.
# There is nothing below Normal: an older file's "reduced_gore" is not read and goes with the next save.
var gore_level: int = 0:
	set(value):
		gore_level = clampi(value, 0, DismemberGuard.Gore.EXTREME)
		DismemberGuard.gore_level = gore_level as DismemberGuard.Gore

# How hard the fights are, a Difficulty.Level (game-design.md 8.9): 0 Easy, 1 Medium, 2 Hard. Read through Difficulty.now().
var difficulty: int = 1:
	set(value):
		difficulty = clampi(value, 0, Difficulty.Level.HARD)

# "Children can be harmed" (game-design.md 12.3): off by default. Read through `protects`, at every use.
var children_can_be_harmed: bool = false

# The picture against speed, 0 Low, 1 High, 2 Cinematic (GraphicsTuning). GraphicsQuality applies it on every change.
var graphics_level: int = 1:
	set(value):
		var level: int = clampi(value, 0, GRAPHICS_CINEMATIC)
		if level != graphics_level:
			graphics_level = level
			graphics_changed.emit()

## The human tester's switch: every locked Door behaves as if the key were carried. Not in SAVED: every start has it off.
var test_doors_unlocked: bool = false:
	set(v):
		if v != test_doors_unlocked:
			test_doors_unlocked = v
			test_doors_changed.emit()

## True under the test runner, the capture and check tools and background bot runs: PATH is the player's own file and
## they never write it. A file of their own, given by path, is written as usual.
var tool_run: bool = OS.has_feature("editor") and started_by_tools(OS.get_cmdline_args(), OS.get_cmdline_user_args())

const HEAD_BOB_SCALE: Array[float] = [0.0, 0.5, 1.0]

## The file read at start and written when the window is closed. PATH for the game; a test gives its own.
var file_path: String = PATH
var _saved: Array = []           # the values as `file_path` last had them (or as a new player has them)


func _init() -> void:
	_saved = _state()


func _ready() -> void:
	load_settings(file_path)


## Closing the window (X, Alt+F4) does not pass through the menu: what was changed since the last save is written here.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _state() != _saved:
		save_settings(file_path)


func load_settings(path: String = PATH) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	mouse_sensitivity = JsonUtil.to_float(cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity))
	invert_y = _b(cfg.get_value("input", "invert_y", invert_y), invert_y)
	window_mode = roundi(clampf(_number(cfg, "window_mode", window_mode), 0.0, WINDOW_FULL))
	fov = JsonUtil.to_float(cfg.get_value("video", "fov", fov))
	master_volume = JsonUtil.to_float(cfg.get_value("audio", "master_volume", master_volume))
	music_volume = clampf(_number(cfg, "music_volume", music_volume, "audio"), 0.0, 1.0)
	sfx_volume = clampf(_number(cfg, "sfx_volume", sfx_volume, "audio"), 0.0, 1.0)
	voice_volume = clampf(_number(cfg, "voice_volume", voice_volume, "audio"), 0.0, 1.0)
	player_voice = roundi(clampf(_number(cfg, "player_voice", player_voice, "audio"), 0.0, 1.0))
	gamma = clampf(_number(cfg, "gamma", gamma), GAMMA_MIN, GAMMA_MAX)
	contrast = clampf(_number(cfg, "contrast", contrast), CONTRAST_MIN, CONTRAST_MAX)
	motion_blur = _b(cfg.get_value("video", "motion_blur", motion_blur), motion_blur)
	subtitles = _b(cfg.get_value("access", "subtitles", subtitles), subtitles)
	temptation_single_press = _b(cfg.get_value("access", "temptation_single_press", temptation_single_press), temptation_single_press)
	hold_toggle = _b(cfg.get_value("access", "hold_toggle", hold_toggle), hold_toggle)
	head_bob = clampi(JsonUtil.to_int(cfg.get_value("access", "head_bob", head_bob)), 0, 2)
	if ExactCuts.enabled and takes_gore_from(path):     # the gore choices come with the exact cuts for now
		gore_level = roundi(clampf(_number(cfg, "gore_level", 0.0, "access"), 0.0, DismemberGuard.Gore.EXTREME))
	if takes_gore_from(path):     # a test or a capture runs on the difficulty it sets, not the player's
		difficulty = roundi(clampf(_number(cfg, "difficulty", difficulty, "gameplay"), 0.0, Difficulty.Level.HARD))
		graphics_level = roundi(clampf(_number(cfg, "graphics_level", graphics_level), 0.0, GRAPHICS_CINEMATIC))
		children_can_be_harmed = _b(cfg.get_value("gameplay", "children_can_be_harmed", false), false)
	_load_film(cfg)
	if path == file_path:
		_saved = _state()
	return true


## Tests and captures run with the gore on and their own difficulty and graphics, whatever the player has chosen in their own file.
func takes_gore_from(path: String) -> bool:
	return not (tool_run and path == PATH)


## True when nothing may hurt this person now (ChildRules): a child while the setting is off or locked off, an infant always.
func protects(def: ActorDef) -> bool:
	return ChildRules.is_child(def) and ChildRules.protected(def, children_can_be_harmed, children_locked())


func children_locked() -> bool:
	var locked: Variant = ProjectSettings.get_setting(CHILDREN_LOCK, false)
	return locked is bool and locked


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


func _number(cfg: ConfigFile, key: String, def: float, section: String = "video") -> float:
	var v: Variant = cfg.get_value(section, key, def)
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
	if film_grain != FILM_CUSTOM:        # every film value is written; with a preset they are that preset's
		film_base = clampi(film_grain, 0, FILM_STRONG)
		_film_sliders_from(load(MoodTuning.PATH) as MoodTuning, film_base)
	var cfg: ConfigFile = ConfigFile.new()
	for section: String in SAVED:
		for key: String in SAVED[section]:
			cfg.set_value(section, key, get(key))
	if cfg.save(path) != OK:
		return false
	if path == file_path:
		_saved = _state()
	return true


## The player's choices among what a save writes.
func _state() -> Array:
	var state: Array = []
	for section: String in SAVED:
		for key: String in SAVED[section]:
			if film_grain == FILM_CUSTOM or not FILM_CUSTOM_ONLY.has(key):
				state.append(get(key))
	return state


func _b(v: Variant, def: bool) -> bool:
	if v is bool:
		var b: bool = v
		return b
	return def
