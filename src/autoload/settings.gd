extends Node
## Autoload Settings (architecture.md 5). Stub: a few keys in user://settings.cfg.
## Fuller video/audio/input pages arrive with the UI tasks.

const PATH: String = "user://settings.cfg"

var mouse_sensitivity: float = 1.0
var invert_y: bool = false
var fov: float = 75.0
var master_volume: float = 1.0
var subtitles: bool = true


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
	return true


func save_settings(path: String = PATH) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("input", "invert_y", invert_y)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("access", "subtitles", subtitles)
	return cfg.save(path) == OK


func _b(v: Variant, def: bool) -> bool:
	if v is bool:
		var b: bool = v
		return b
	return def
