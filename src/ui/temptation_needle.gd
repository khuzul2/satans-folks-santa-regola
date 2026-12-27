class_name TemptationNeedle
extends Control
## The picture of a temptation check (game-design.md 4; art-direction.md 12): a dark plate, a cream track, the band between two
## cuts and the needle. No red: that is the Cede plate's. The sin that pulls stands above it, how to resist below.

const TRACK_W: float = 420.0                 # design px at 1080p
const PLATE_PAD: Vector2 = Vector2(28.0, 26.0)
const TOP_PER_HEIGHT: float = 0.54
const BAND_H: float = 14.0
const NEEDLE_H: float = 26.0
const NEEDLE_W: float = 11.0
const KEY_FS: float = 22.0
const PULL_KEYS: Dictionary[int, StringName] = {
	Enums.Sin.IRE: &"TEMPT_PULL_IRE",
	Enums.Sin.LUST: &"TEMPT_PULL_LUST",
	Enums.Sin.AVARICE: &"TEMPT_PULL_AVARICE",
	Enums.Sin.PRIDE: &"TEMPT_PULL_PRIDE",
}

var _player: Player = null


func _ready() -> void:
	UiTheme.fill(self)
	visible = false


func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	visible = _player != null and _player.temptation != null and _player.temptation.active and Soul.temptation_active()
	if visible:
		queue_redraw()


func _draw() -> void:
	if _player == null or not Soul.temptation_active():
		return
	var u: float = UiTheme.pixel_scale(size.y)
	var half: float = TRACK_W * 0.5 * u
	var mid: Vector2 = Vector2(size.x * 0.5, size.y * TOP_PER_HEIGHT)
	var words: float = KEY_FS * 1.5 * u
	var pad: Vector2 = PLATE_PAD * u
	var plate: Rect2 = Rect2(mid - Vector2(half, NEEDLE_H * u + words) - pad, Vector2(half * 2.0, (NEEDLE_H * u + words) * 2.0) + pad * 2.0)
	draw_rect(plate, InteractPrompt.PLATE_COLOR)
	draw_rect(plate, InteractPrompt.PLATE_EDGE, false, 1.0)
	draw_line(mid - Vector2(half, 0.0), mid + Vector2(half, 0.0), WoodcutDraw.BONE_DIM, 2.0 * u)
	var band: float = half * Soul.temptation_band_width()
	draw_rect(Rect2(mid - Vector2(band, BAND_H * 0.5 * u), Vector2(band * 2.0, BAND_H * u)), Color(WoodcutDraw.BONE, 0.28))
	for side: float in [-1.0, 1.0]:
		var x: float = mid.x + band * side
		draw_line(Vector2(x, mid.y - BAND_H * u), Vector2(x, mid.y + BAND_H * u), WoodcutDraw.BONE, 3.0 * u)
	var tip: Vector2 = Vector2(mid.x + half * _player.temptation.needle, mid.y + NEEDLE_H * 0.5 * u)
	WoodcutDraw.gash(self, tip - Vector2(0.0, NEEDLE_H * u), tip, NEEDLE_W * u, WoodcutDraw.BONE)
	_line(tr(PULL_KEYS[Soul.temptation_sin()]), mid.y - NEEDLE_H * u - words * 0.4, half + pad.x, u, WoodcutDraw.BONE)
	_line(how_text(_player.temptation.single), mid.y + NEEDLE_H * u + words, half + pad.x, u, WoodcutDraw.BONE_DIM)


## What to do, with the keys as they are set.
static func how_text(single: bool) -> String:
	if single:
		return "[%s]  %s" % [InteractPrompt.key_for(InputActions.INTERACT), TranslationServer.translate(&"TEMPT_HOW_PRESS")]
	return "[%s] [%s]  %s" % [InteractPrompt.key_for(InputActions.MOVE_LEFT), InteractPrompt.key_for(InputActions.MOVE_RIGHT),
			TranslationServer.translate(&"TEMPT_HOW_HOLD")]


## One centred line, made smaller where a translation is longer than the plate.
func _line(text: String, baseline: float, half: float, u: float, colour: Color) -> void:
	var font: Font = get_theme_default_font()
	var fs: int = roundi(KEY_FS * u)
	var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	if wide > half * 1.9:
		fs = floori(float(fs) * half * 1.9 / wide)
	draw_string(font, Vector2(size.x * 0.5 - half, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, fs, colour)
