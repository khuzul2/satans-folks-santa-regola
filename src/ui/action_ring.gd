class_name ActionRing
extends Control
## The ring for timed actions (P3-100): in the middle of the screen it fills clockwise from the top round the key's cap,
## with the action and the whole seconds left below. Used by a hold on interact (lock picking and any later one), the
## bandage and the crossbow's crank. Not by Cede, the bow or the heavy blow. It reads the game and owns no state of it.
## The static functions are its layout and numbers; sizes are design pixels at 1080p (UiTheme.pixel_scale).

enum Kind { NONE, INTERACT, BANDAGE, CRANK }

const APPEAR_S: float = 0.1
const CENTRE_DOWN: float = 24.0             # the ring sits this far below the middle of the screen
const DISC_R: float = 72.0
const OUTER_R: float = 62.0
const INNER_R: float = 49.0
const TICKS: int = 80                       # hatch strokes of a full ring
const TICK_WIDTH: float = 3.0
const LINE_WIDTH: float = 1.5
const KEY_SIDE: float = 52.0
const KEY_PAD: float = 20.0
const KEY_FONT: float = 40.0
const MOUSE_SIZE: Vector2 = Vector2(32.0, 46.0)
const LABEL_FONT: float = 37.0
const LABEL_BASE: float = 115.0             # baselines, below the ring's centre
const SECONDS_FONT: float = 29.0
const SECONDS_BASE: float = 154.0
const OUTLINE: float = 7.0
const TEXT_WIDTH: float = 800.0
const DISC_COLOR: Color = Color(0.035, 0.03, 0.026, 0.62)
const LINE_COLOR: Color = Color(0.62, 0.58, 0.5, 0.75)
## Holds whose line under the ring is not their prompt's text.
const ACTION_KEYS: Dictionary[StringName, StringName] = {&"PROMPT_PICK": &"RING_PICKING", &"PROMPT_WASH": &"RING_WASHING"}

var kind: Kind = Kind.NONE
var ratio: float = 0.0
var total_s: float = 0.0
var line: String = ""
var key_text: String = ""
var mouse_button: int = 0                   # shown instead of a key when the action has no key

var _bandage: float = -1.0                  # Bus.bandage_progress while between 0 and 1
var _player_id: int = 0
var _watched: Interactable = null
var _prompt: InteractPrompt = null


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0
	_prompt = get_parent().get_node_or_null("InteractPrompt") as InteractPrompt
	Bus.bandage_progress.connect(_on_bandage)


func _exit_tree() -> void:
	if Bus.bandage_progress.is_connected(_on_bandage):
		Bus.bandage_progress.disconnect(_on_bandage)
	_watch(null)


static func centre(screen: Vector2) -> Vector2:
	return screen * 0.5 + Vector2(0.0, CENTRE_DOWN * UiTheme.pixel_scale(screen.y))


static func ticks_filled(share: float) -> int:
	return clampi(roundi(share * float(TICKS)), 0, TICKS)


## The whole seconds still to go: 2 from 2.0 down to just above 1.0. 0 when nothing is left or the length is unknown.
static func seconds_left(total: float, share: float) -> int:
	var left: float = total * (1.0 - clampf(share, 0.0, 1.0))
	return maxi(ceili(left - 0.001), 1) if left > 0.0 else 0


static func action_key(prompt_key: StringName) -> StringName:
	return ACTION_KEYS.get(prompt_key, prompt_key)


## The first mouse button bound to `action`, 0 if none.
static func mouse_for(action: StringName) -> int:
	for ev: InputEvent in InputMap.action_get_events(action):
		var m: InputEventMouseButton = ev as InputEventMouseButton
		if m != null:
			return m.button_index
	return 0


func is_showing() -> bool:
	return kind != Kind.NONE and modulate.a > 0.01


func seconds_text() -> String:
	var s: int = seconds_left(total_s, ratio)
	return tr(&"RING_SECONDS") % s if s > 0 else ""


func _process(delta: float) -> void:
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	var id: int = player.get_instance_id() if player != null else 0
	if id != _player_id:
		if _player_id != 0:
			_bandage = -1.0               # that player is gone, and its bandage with it
		_player_id = id
	var interactor: PlayerInteractor = _interactor_of(player)
	var held: Interactable = interactor.held() if interactor != null else null
	if held != null:
		_watch(held)
	var ranged: PlayerRanged = player.ranged if player != null else null
	var active: bool = true
	if held != null and held.hold_time > 0.0:
		_show_action(Kind.INTERACT, action_key(held.prompt_key), InputActions.INTERACT, "E",
				interactor.held_s() / held.hold_time, held.hold_time)
	elif _bandage >= 0.0:
		var secs: float = player.wounds.bandage_duration() if player != null and player.wounds != null else 0.0
		_show_action(Kind.BANDAGE, &"BANDAGE_BINDING", InputActions.BANDAGE, "H", _bandage, secs)
	elif ranged != null and ranged.is_cranking():
		_show_action(Kind.CRANK, &"CRANK_WINDING", InputActions.ATTACK, "", ranged.crank_progress(), ranged.t.crank_s)
	else:
		active = false
		if kind == Kind.CRANK and (ranged == null or not ranged.loaded):
			_vanish()                         # the winding was broken off
	if _prompt != null:
		_prompt.hold_back(held != null)
	modulate.a = move_toward(modulate.a, 1.0 if active else 0.0, delta / APPEAR_S)
	if not active and modulate.a <= 0.0:
		kind = Kind.NONE
	queue_redraw()


func _show_action(what: Kind, text_key: StringName, action: StringName, fallback: String, share: float, total: float) -> void:
	if what != kind and kind != Kind.NONE:
		modulate.a = 0.0
	kind = what
	line = tr(text_key)
	ratio = clampf(share, 0.0, 1.0)
	total_s = total
	key_text = InteractPrompt.key_for(action)
	mouse_button = mouse_for(action) if key_text.is_empty() else 0
	if key_text.is_empty() and mouse_button == 0:
		key_text = fallback


func _vanish() -> void:
	kind = Kind.NONE
	modulate.a = 0.0
	if _prompt != null:
		_prompt.hold_back(false)
	queue_redraw()


## A hold that is let go, looked away from or broken by a hit is announced by the thing itself, not by a finished one.
func _watch(i: Interactable) -> void:
	if is_instance_valid(_watched):
		if _watched == i:
			return
		if _watched.cancelled.is_connected(_on_cancelled):
			_watched.cancelled.disconnect(_on_cancelled)
	_watched = i
	if i != null and not i.cancelled.is_connected(_on_cancelled):
		i.cancelled.connect(_on_cancelled)


func _on_cancelled() -> void:
	if kind == Kind.INTERACT:
		_vanish()


func _on_bandage(value: float) -> void:
	_bandage = value if value > 0.0 and value < 1.0 else -1.0
	if kind != Kind.BANDAGE:
		return
	if value <= 0.0:
		_vanish()
	elif value >= 1.0:
		ratio = 1.0


func _interactor_of(player: Player) -> PlayerInteractor:
	if player == null:
		return null
	for c: Node in player.get_children():
		if c is PlayerInteractor:
			return c as PlayerInteractor
	return null


func _draw() -> void:
	if kind == Kind.NONE or modulate.a <= 0.0:
		return
	var s: float = UiTheme.pixel_scale(size.y)
	var c: Vector2 = centre(size)
	draw_circle(c, DISC_R * s, DISC_COLOR, true, -1.0, true)
	for r: float in [OUTER_R, INNER_R]:
		draw_arc(c, r * s, 0.0, TAU, 96, LINE_COLOR, LINE_WIDTH * s, true)
	for i: int in range(ticks_filled(ratio)):
		var a: float = TAU * (float(i) + 0.5) / float(TICKS)
		var out: Vector2 = Vector2(sin(a), -cos(a))
		draw_line(c + out * INNER_R * s, c + out * OUTER_R * s, WoodcutDraw.BONE, TICK_WIDTH * s, true)
	var font: Font = get_theme_default_font()
	if mouse_button != 0:
		_draw_mouse(c, s)
	else:
		_draw_keycap(c, s, font)
	_draw_line_of_text(font, c, s, line, LABEL_FONT, LABEL_BASE)
	_draw_line_of_text(font, c, s, seconds_text(), SECONDS_FONT, SECONDS_BASE)


func _draw_line_of_text(font: Font, c: Vector2, s: float, text: String, font_size: float, base: float) -> void:
	if text.is_empty():
		return
	var at: Vector2 = c + Vector2(-TEXT_WIDTH * 0.5, base) * s
	var fs: int = roundi(font_size * s)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, TEXT_WIDTH * s, fs, roundi(OUTLINE * s), Color(0.0, 0.0, 0.0, 0.9))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, TEXT_WIDTH * s, fs, WoodcutDraw.BONE)


func _draw_keycap(c: Vector2, s: float, font: Font) -> void:
	var fs: int = roundi(KEY_FONT * s)
	var text_w: float = font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var side: Vector2 = Vector2(maxf(KEY_SIDE * s, text_w + KEY_PAD * s), KEY_SIDE * s)
	draw_style_box(_box(WoodcutDraw.INK, 2.5 * s, roundi(6.0 * s), roundi(6.0 * s)), Rect2(c - side * 0.5, side))
	var base: float = (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, c + Vector2(-text_w * 0.5, base), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, WoodcutDraw.BONE)


## A mouse with the bound button filled; another button is named under its outline.
func _draw_mouse(c: Vector2, s: float) -> void:
	var body: Vector2 = MOUSE_SIZE * s
	var rect: Rect2 = Rect2(c - body * 0.5, body)
	var round_px: int = roundi(body.x * 0.5)
	var split: float = rect.position.y + body.y * 0.42
	draw_style_box(_box(WoodcutDraw.INK, 2.5 * s, round_px, round_px), rect)
	if mouse_button == MOUSE_BUTTON_LEFT or mouse_button == MOUSE_BUTTON_RIGHT:
		var left: bool = mouse_button == MOUSE_BUTTON_LEFT
		var half: StyleBoxFlat = _box(WoodcutDraw.BONE, 0.0, 0, 0)
		half.corner_radius_top_left = round_px if left else 0
		half.corner_radius_top_right = 0 if left else round_px
		var x: float = rect.position.x if left else c.x
		draw_style_box(half, Rect2(x, rect.position.y, body.x * 0.5, split - rect.position.y))
	else:
		_draw_line_of_text(get_theme_default_font(), c, s, "M%d" % mouse_button, SECONDS_FONT, MOUSE_SIZE.y * 0.4)
	draw_line(Vector2(rect.position.x, split), Vector2(rect.end.x, split), WoodcutDraw.BONE, 2.0 * s, true)
	draw_line(Vector2(c.x, rect.position.y), Vector2(c.x, split), WoodcutDraw.BONE, 2.0 * s, true)


func _box(bg: Color, border: float, top: int, bottom: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = WoodcutDraw.BONE
	box.set_border_width_all(roundi(border))
	box.corner_radius_top_left = top
	box.corner_radius_top_right = top
	box.corner_radius_bottom_left = bottom
	box.corner_radius_bottom_right = bottom
	return box
