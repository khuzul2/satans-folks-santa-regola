class_name FirstStart
extends RefCounted
## Whether this version of the game has come to play before with this graphics card and its driver. The first time the driver
## prepares every surface of the valley, which can take minutes. The loading screen and, before it can be drawn, the engine's
## own start picture then say so.

const PATH: String = "user://prepared.txt"
const PICTURE: String = "res://assets/ui/boot_splash_first.png"   # assets/ui/boot_splash.png with LoadingScreen.first_line


## Changes with the game's files, the graphics card and the driver.
static func mark() -> String:
	var device: RenderingDevice = RenderingServer.get_rendering_device()
	var card: String = device.get_device_pipeline_cache_uuid() if device != null else ""
	var game: String = OS.get_executable_path()
	return "%s %d %d" % [card, _changed(game), _changed(game.get_basename() + ".pck")]


static func is_first(path: String = PATH) -> bool:
	return not FileAccess.file_exists(path) or FileAccess.get_file_as_string(path) != mark()


## The game has come to play: the next start is no first one.
static func is_over(path: String = PATH) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(mark())


## At once, without a frame of the main loop: the next one comes only when the valley is built and prepared.
static func show_picture() -> void:
	var picture: Texture2D = load(PICTURE) as Texture2D
	if picture != null:
		RenderingServer.set_boot_image_with_stretch(picture.get_image(), LoadingScreen.BACKGROUND, RenderingServer.SPLASH_STRETCH_MODE_KEEP)


static func _changed(file: String) -> int:
	return FileAccess.get_modified_time(file) if FileAccess.file_exists(file) else 0
