class_name WoundIndicator
extends Control
## The wound as a compact life bar at the bottom left (game-design.md 8.3, 14; P3-C redo, P3-N: plain words, P3-Q: small and out of the fight view, at the edge of the screen). No numbers, no health pack: a woodcut plate that says
##  1. how hurt you are: one bar that is full when unhurt and drains to the left; five segments, one per tier (Unhurt, Glancing, Minor,
##     Major, Grievous), all in bone, worse tiers hatched more densely; the segment you are in is taller and framed;
##  2. how near the next tier is: the bar drains inside the segment with every blow (the blood behind the current wound point);
##  3. what the tier means: its name in words, and under the plate a line saying what it does to you (shown for a few seconds when
##     the tier changes, and for good while bleeding out, with the seconds left);
##  4. the bandage: a roll of linen with the count, lit when binding is possible, with "Hold [H] n s: what it will do"; while it is held
##     the bar shows the life coming back as a ghost of bone strokes.
## No red and no orange in the plate: red belongs to the Cede prompt (art-direction.md 12). All text is at least 24 px at 1080p.
## Losing a tier pulses the plate and darkens the picture: black with no hue at the screen edges, and for half a second the whole
## view dims (gentler with Settings.reduce_flash). Never red (VIS-15). The flash lies on its own canvas layer under every part of the
## interface, so that no plate, prompt or line of text is darkened by it.
## Driven by Bus.player_wounded and Bus.bandage_progress; the player is polled ten times a second for the blood bar and the bandage rule.

const COMBAT_TUNING: String = "res://content/rules/combat.tres"
const WOUND_TUNING: String = "res://content/rules/wounds.tres"
const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const POLL_S: float = 0.1
const FX_HOLD_S: float = 8.0
const FX_FADE_S: float = 1.2
const PULSE_S: float = 1.1
const VIGNETTE_S: float = 1.6
const VIGNETTE_STOPS: int = 16                  # steps of the edge's fade: the colour runs smoothly between them, so no banding
const VIGNETTE_DEPTH: float = 0.28             # how far in from each edge, as a share of the screen's short side
const VIGNETTE_CURVE: float = 1.8              # the fade inwards: higher hugs the edge
const VIGNETTE_STRENGTH: float = 0.85          # opacity at the very edge at the peak
const VIGNETTE_STRENGTH_GRIEVOUS: float = 0.92
const DIP: float = 0.4                         # the whole view darkens by this much at the peak: a dark edge alone is lost at night
const DIP_SOFT: float = 0.18                   # with reduce_flash
const DIP_SHARE: float = 0.3                   # the dip is over after this share of the flash (0.48 s; 0.67 s when reduced)
const SOFT_PEAK: float = 0.45                  # `vignette` at its peak with reduce_flash
const FLASH_LAYER: int = 6                     # over the picture (the Dream's look is 5), under the yard hint 8, subtitles 9 and the HUD 10
const UNHURT_LINGER_S: float = 5.0
const MAX_POINTS: float = 9.0
const PLATE_W: float = 420.0                    # design px at 1080p (22% of the width at most); the plate stands at the bottom left corner
const MARGIN_X: float = 28.0
const MARGIN_Y: float = 26.0
const PAD: float = 11.0
const BAR_H: float = 18.0
const BAR_STAND: float = 4.0                    # the segment you are in stands this much taller than the rest
const ROW_GAP: float = 4.0
const TIER_FS: float = 30.0                     # the tier name, serif, design px (at least 28 at 1080p)
const TEXT_FS: float = 24.0                     # every other line: the art direction's minimum at 1080p
const ROLL_W: float = 50.0
const ROLL_H: float = 34.0
const FRAME_W: float = 3.0                      # the woodcut border: mean width, step of the cuts and how far they wander out
const FRAME_STEP: float = 17.0
const FRAME_JITTER: float = 2.0
const HATCH_W: float = 1.8
const GHOST_STEP: float = 12.0                  # open strokes in dim bone: the ghost must weigh far less than the life beside it
const GHOST_INSET: float = 2.0                  # inside the segment's frame, so that no stroke spills over it
const LIFE_END_W: float = 2.0                   # the bone line where the real life ends, while it is bound
const ROLL_STEPS: int = 16                      # the roll is redrawn this many times over one bandaging
const SEG_BONE: Color = Color(0.902, 0.863, 0.769, 1.0)         # #e6dcc4
const FLARE: Color = Color(1.0, 0.99, 0.95, 1.0)                # the plate after a tier is lost: white, not red
const OUTLINE: Color = Color(0.0, 0.0, 0.0, 0.92)
const VIGNETTE_COLOUR: Color = Color(0.015, 0.015, 0.015, 1.0)  # no hue: Cede is the only red thing on screen

## Segments from the left (the worst) to the right (unhurt): tier, wound points it spans, gap between its hatch strokes (design px).
const SEGMENTS: Array[Enums.WoundTier] = [Enums.WoundTier.GRIEVOUS, Enums.WoundTier.MAJOR, Enums.WoundTier.MINOR,
		Enums.WoundTier.GLANCING, Enums.WoundTier.UNHURT]
const SEG_POINTS: Array[float] = [2.0, 2.0, 2.0, 2.0, 1.0]
const SEG_HATCH: Array[float] = [5.5, 7.5, 10.0, 14.0, 20.0]
const TIER_KEYS: Array[StringName] = [&"WOUND_UNHURT", &"WOUND_GLANCING", &"WOUND_MINOR", &"WOUND_MAJOR", &"WOUND_GRIEVOUS", &"WOUND_DEAD"]
const FX_KEYS: Array[StringName] = [&"", &"WOUND_FX_GLANCING", &"WOUND_FX_MINOR", &"WOUND_FX_MAJOR", &"WOUND_FX_GRIEVOUS", &""]

var tier: Enums.WoundTier = Enums.WoundTier.UNHURT
var bandage_ratio: float = 0.0
var bleed_fraction: float = 0.0                # share of the bleed-out left while Grievous, 1 to 0
var blood: float = 1.0                         # the bar behind the current wound point, 1 = full
var bandages: int = 0
var hint: String = ""                          # why H did nothing, while the player says so
var can_bind: bool = false                     # a bandage can be started now
var bind_line: String = ""                     # what the bandage says under the bar
var pulse: float = 0.0:                        # 1 to 0 after a tier is lost: the plate flares
	set(v):
		pulse = v
		queue_redraw()
var vignette: float = 0.0:                     # 1 to 0 after a tier is lost: the dark flash (SOFT_PEAK to 0 when reduced)
	set(v):
		vignette = v
		if flash != null:
			flash.queue_redraw()
var flash: Control = null                      # where the dark flash is drawn
var drawn_dim: float = 0.0                     # opacity of the dim and of the outermost edge as last drawn, for the tests
var drawn_edge: float = 0.0
var _soft: bool = false                        # the running flash is the reduced one
var _flash_layer: CanvasLayer = null
var fx_alpha: float = 0.0                      # the telling of the line about what the tier does, 0 to 1 (the line itself stays on)
var fx_text: String = ""
var _bleed_max_s: float = 1.0
var _bleed_left_s: int = -1
var _tween: Tween = null
var _fx_tween: Tween = null
var _pulse_tween: Tween = null
var _linger_tween: Tween = null
var _want: float = 0.0
var _player: Player = null
var _bind_s: float = 4.0
var _bind_grievous_s: float = 10.0
var _face: Control = null                       # border, words and roll on their own canvas item: the bar redraws every frame of a
var _face_key: Array = []                       # bandaging, these only when what they show changes
var _panel: PanelLayout = null


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0
	var tuning: CombatTuning = load(COMBAT_TUNING) as CombatTuning
	if tuning != null:
		_bleed_max_s = maxf(tuning.bleed_out_s, 1.0)
		_bind_grievous_s = tuning.bandage_s
	var wt: WoundTuning = load(WOUND_TUNING) as WoundTuning
	if wt != null:
		_bind_s = wt.bandage_light_s
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	add_child(_face)
	_build_flash()
	Bus.player_wounded.connect(_on_wounded)
	Bus.bandage_progress.connect(_on_bandage)
	if Game.state != null and Game.state.player.wound_points > 0:
		_apply_tier(Game.tier_of(Game.state.player.wound_points), false)
	set_process(tier == Enums.WoundTier.GRIEVOUS)
	var poll: Timer = Timer.new()                      # the bar, the bandages and the hint are read ten times a second
	poll.wait_time = POLL_S
	poll.autostart = true
	poll.timeout.connect(_poll)
	add_child(poll)


func _exit_tree() -> void:
	if Bus.player_wounded.is_connected(_on_wounded):
		Bus.player_wounded.disconnect(_on_wounded)
	if Bus.bandage_progress.is_connected(_on_bandage):
		Bus.bandage_progress.disconnect(_on_bandage)


## A loaded game: the wounds of the file are shown, without a flash and without telling anybody else.
func show_loaded() -> void:
	if Game.state.player.wound_points > 0:
		_apply_tier(Game.tier_of(Game.state.player.wound_points), false)


## The flash's own layer. A canvas layer does not hide with its parent's, so it follows the HUD's visibility by hand.
func _build_flash() -> void:
	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = FLASH_LAYER
	add_child(_flash_layer)
	flash = Control.new()
	UiTheme.fill(flash)
	flash.draw.connect(_draw_vignette)
	_flash_layer.add_child(flash)
	var hud: CanvasLayer = get_parent() as CanvasLayer
	if hud != null:
		_flash_layer.visible = hud.visible
		hud.visibility_changed.connect(func() -> void: _flash_layer.visible = hud.visible)


func is_showing() -> bool:
	return modulate.a > 0.01


## The wound level in points: whole wound points plus the part of the next one that the drained blood bar has used.
func level() -> float:
	var pts: float = 0.0
	if Game.state != null:
		pts = float(Game.state.player.wound_points)
	return clampf(pts + (1.0 - clampf(blood, 0.0, 1.0)), 0.0, MAX_POINTS)


## Share of the life bar left, 1 = unhurt, 0 = dead.
func life() -> float:
	return 1.0 - level() / MAX_POINTS


func _process(_delta: float) -> void:
	if tier != Enums.WoundTier.GRIEVOUS or Game.state == null:
		return
	var f: float = clampf(Game.state.player.bleed_out_left_s / _bleed_max_s, 0.0, 1.0)
	var secs: int = ceili(Game.state.player.bleed_out_left_s)
	bleed_fraction = f
	if secs != _bleed_left_s:                       # only the whole second is shown
		_bleed_left_s = secs
		queue_redraw()


func _poll() -> void:
	if Game.state == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	var b: float = 1.0
	var line: String = ""
	var reason: StringName = &""
	var secs: float = _bind_s
	if _player != null and _player.wounds != null:
		b = _player.wounds.blood
		if _player.wounds.hint_left_s > 0.0:
			line = tr(_player.wounds.hint_key)
		reason = _player.wounds.bandage_block_reason()
		secs = _player.wounds.bandage_duration()
	else:
		reason = &"BANDAGE_NONE" if Game.state.player.bandage_charge <= 0 else (&"BANDAGE_UNHURT" if Game.state.player.wound_points <= 0 else &"")
		if tier == Enums.WoundTier.GRIEVOUS:
			secs = _bind_grievous_s
	var n: int = Game.state.player.bandage_charge
	var ok: bool = reason == &""
	var text: String = ""
	if ok:
		var grievous: bool = tier == Enums.WoundTier.GRIEVOUS
		text = tr(&"WOUND_BIND_GRIEVOUS" if grievous else &"WOUND_BIND") % [_bind_key(), seconds_text(secs)]
	elif tier != Enums.WoundTier.UNHURT:
		text = tr(reason)
	if not is_equal_approx(b, blood) or n != bandages or line != hint or ok != can_bind or text != bind_line:
		var drained: bool = b < blood - 0.0001 or b > blood + 0.0001
		blood = b
		bandages = n
		hint = line
		can_bind = ok
		bind_line = text
		if drained:
			_linger()
		_refresh()


func _bind_key() -> String:
	var k: String = InteractPrompt.key_for(InputActions.BANDAGE)
	return k if not k.is_empty() else "H"


## Seconds as the player reads them: "4", or "5.2" when a mark stretches the bandage.
static func seconds_text(seconds: float) -> String:
	var tenths: float = snappedf(seconds, 0.1)
	return "%d" % roundi(tenths) if is_equal_approx(tenths, roundf(tenths)) else "%.1f" % tenths


func _hurt() -> bool:
	return tier != Enums.WoundTier.UNHURT


func _on_wounded(_points: int, new_tier: Enums.WoundTier) -> void:
	_apply_tier(new_tier, true)
	if _player != null and is_instance_valid(_player) and _player.wounds != null:
		blood = _player.wounds.blood


## `loud`: a change that happened now (the plate flares and the line is told) rather than one found on a load.
func _apply_tier(new_tier: Enums.WoundTier, loud: bool) -> void:
	var old: Enums.WoundTier = tier
	tier = new_tier
	if tier == Enums.WoundTier.GRIEVOUS and Game.state != null:
		bleed_fraction = clampf(Game.state.player.bleed_out_left_s / _bleed_max_s, 0.0, 1.0)
	set_process(tier == Enums.WoundTier.GRIEVOUS)
	if not loud or int(tier) < int(old):
		_end_flare()                              # no flash on a load, and none left over once the wound is better
	if loud and tier != old:
		_tell_effect()
		if int(tier) > int(old):
			_flare()
	_refresh()


## The line about what the tier does fades in, stays a few seconds, fades out. Grievous keeps it (the clock is what matters).
func _tell_effect() -> void:
	if _fx_tween != null:
		_fx_tween.kill()
	var key: StringName = FX_KEYS[clampi(tier, 0, FX_KEYS.size() - 1)]
	if key == &"":
		fx_alpha = 0.0
		return
	fx_text = tr(key)
	_fx_tween = create_tween()
	_fx_tween.tween_property(self, "fx_alpha", 1.0, 0.25)
	if tier != Enums.WoundTier.GRIEVOUS:
		_fx_tween.tween_interval(FX_HOLD_S)
		_fx_tween.tween_property(self, "fx_alpha", 0.0, FX_FADE_S)


## A worse tier: the plate flares and the picture goes dark.
func _flare() -> void:
	var soft: bool = IreVignette.reduced_flash()
	_soft = soft
	if _pulse_tween != null:
		_pulse_tween.kill()
	pulse = 1.0
	vignette = SOFT_PEAK if soft else 1.0
	_pulse_tween = create_tween().set_parallel(true)
	_pulse_tween.tween_property(self, "pulse", 0.0, PULSE_S * (1.6 if soft else 1.0))
	_pulse_tween.tween_property(self, "vignette", 0.0, VIGNETTE_S * (1.4 if soft else 1.0))


func _end_flare() -> void:
	if _pulse_tween != null:
		_pulse_tween.kill()
	pulse = 0.0
	vignette = 0.0


func _on_bandage(ratio: float) -> void:
	bandage_ratio = clampf(ratio, 0.0, 1.0)
	if bandage_ratio >= 1.0:
		bandage_ratio = 0.0
	_refresh()


## Unhurt with a drained bar: the plate shows for a few seconds after the last blow, then goes.
func _linger() -> void:
	if _hurt():
		return
	if _linger_tween != null:
		_linger_tween.kill()
	_linger_tween = create_tween()
	_linger_tween.tween_interval(UNHURT_LINGER_S)
	_linger_tween.tween_callback(_refresh)


func _wanted_alpha() -> float:
	if bandage_ratio > 0.0 or hint != "" or _hurt():
		return 1.0
	if blood < 0.999 and _linger_tween != null and _linger_tween.is_valid() and _linger_tween.is_running():
		return 1.0
	return 0.0


func _refresh() -> void:
	var want: float = _wanted_alpha()
	if not is_equal_approx(want, _want):
		_want = want
		if _tween != null:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", want, FADE_IN_S if want > modulate.a else FADE_OUT_S)
	queue_redraw()


# --- drawing -------------------------------------------------------------------------------------------------------

func _scale() -> float:
	return maxf(UiTheme.pixel_scale(size.y), 0.8)


## One line (or wrapped block) of text of the plate.
class TextRow:
	var text: String
	var rect: Rect2
	var font_size: int
	var colour: Color

	func _init(row_text: String, row_rect: Rect2, size_px: int, row_colour: Color) -> void:
		text = row_text
		rect = row_rect
		font_size = size_px
		colour = row_colour


## Where everything of the plate stands for a screen size: drawn by _draw, measured by the tests.
class PanelLayout:
	var plate: Rect2
	var rows: Array[TextRow] = []
	var roll: Rect2
	var bar: Rect2                      # without the lift of the segment you are in (BAR_STAND above it)


func panel_layout(view: Vector2) -> PanelLayout:
	var s: float = maxf(UiTheme.pixel_scale(view.y), 0.8)
	var font: Font = get_theme_default_font()
	var out: PanelLayout = PanelLayout.new()
	var w: float = PLATE_W * s
	var pad: float = PAD * s
	var inner: float = w - pad * 2.0
	var hurt: bool = _hurt()
	var tier_fs: int = roundi(TIER_FS * s)
	var fs: int = roundi(TEXT_FS * s)
	var name_col: Color = WoodcutDraw.BONE.lerp(FLARE, pulse)
	var tier_name: String = tr(TIER_KEYS[clampi(tier, 0, TIER_KEYS.size() - 1)])
	var row_a: float = maxf(font.get_height(tier_fs), ROLL_H * s)
	var fx: String = ""
	var line: String = ""
	if hurt:
		var fx_key: StringName = FX_KEYS[clampi(tier, 0, FX_KEYS.size() - 1)]
		fx = tr(fx_key) if fx_key != &"" else ""
		if tier == Enums.WoundTier.GRIEVOUS:
			fx = fx % maxi(ceili(Game.state.player.bleed_out_left_s if Game.state != null else 0.0), 0)
		line = hint if hint != "" else bind_line
	var fx_h: float = _block(font, fx, inner, fs).y
	var line_h: float = _block(font, line, inner, fs).y
	var bar_block: float = (ROW_GAP + BAR_STAND + BAR_H) * s
	var h: float = pad * 2.0 + row_a + fx_h + bar_block + (line_h + ROW_GAP * s if line_h > 0.0 else 0.0)
	var x: float = MARGIN_X * s
	var y: float = view.y - MARGIN_Y * s - h
	out.plate = Rect2(x, y, w, h)
	var left: float = x + pad
	var cy: float = y + pad
	# row A: the tier in a plain serif, the bandages (roll and count) at the right
	var name_size: Vector2 = font.get_string_size(tier_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tier_fs)
	out.rows.append(TextRow.new(tier_name, Rect2(Vector2(left, cy + (row_a - name_size.y) * 0.5), name_size), tier_fs, name_col))
	var count: String = "x %d" % bandages
	var count_size: Vector2 = font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
	var count_pos: Vector2 = Vector2(x + w - pad - count_size.x, cy + (row_a - count_size.y) * 0.5)
	out.rows.append(TextRow.new(count, Rect2(count_pos, count_size), fs, WoodcutDraw.BONE if can_bind else WoodcutDraw.BONE_DIM))
	out.roll = Rect2(count_pos.x - (ROLL_W + 8.0) * s, cy + (row_a - ROLL_H * s) * 0.5, ROLL_W * s, ROLL_H * s)
	cy += row_a
	# row B: what the tier does, in plain words (for good while hurt; Grievous shows the clock)
	if fx_h > 0.0:
		out.rows.append(TextRow.new(fx, Rect2(left, cy, inner, fx_h), fs, WoodcutDraw.BONE))
		cy += fx_h
	# row C: the life bar (the tier is named above it)
	cy += (ROW_GAP + BAR_STAND) * s
	out.bar = Rect2(left, cy, inner, BAR_H * s)
	cy += BAR_H * s
	# row D: the bandage line
	if line_h > 0.0:
		var lit: bool = can_bind or hint != ""
		out.rows.append(TextRow.new(line, Rect2(left, cy + ROW_GAP * s, inner, line_h), fs,
				WoodcutDraw.BONE if lit else WoodcutDraw.BONE_DIM))
	return out


## The size of `text` wrapped to `width` (nothing for no text).
func _block(font: Font, text: String, width: float, fs: int) -> Vector2:
	if text == "":
		return Vector2.ZERO
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, fs)


func _draw() -> void:
	# everything the words, the border and the roll depend on; the layout and the face are remade only when it changes
	var secs: int = 0
	if tier == Enums.WoundTier.GRIEVOUS and Game.state != null:
		secs = ceili(Game.state.player.bleed_out_left_s)
	var key: Array = [size, UiTheme.user_scale, tier, bandages, can_bind, hint, bind_line, secs, pulse,
			roundi(bandage_ratio * ROLL_STEPS)]
	if key != _face_key:
		_face_key = key
		_panel = panel_layout(size)
		_face.queue_redraw()
	draw_rect(_panel.plate, WoodcutDraw.INK, true)
	_draw_bar(_panel.bar, _scale())


func _draw_face() -> void:
	if _panel == null:
		return
	var s: float = _scale()
	var font: Font = get_theme_default_font()
	WoodcutDraw.frame(_face, _panel.plate.grow(pulse * 3.0 * s), (FRAME_W + pulse * 2.0) * s, WoodcutDraw.BONE.lerp(FLARE, pulse),
			FRAME_STEP * s, FRAME_JITTER * s)
	for row: TextRow in _panel.rows:
		var base: Vector2 = row.rect.position + Vector2(0.0, font.get_ascent(row.font_size))
		var width: float = row.rect.size.x + 1.0
		_face.draw_multiline_string_outline(font, base, row.text, HORIZONTAL_ALIGNMENT_LEFT, width, row.font_size, -1, 4, OUTLINE)
		_face.draw_multiline_string(font, base, row.text, HORIZONTAL_ALIGNMENT_LEFT, width, row.font_size, -1, row.colour)
	var roll_col: Color = WoodcutDraw.BONE if can_bind else WoodcutDraw.BONE_DIM
	roll_col.a = 1.0 if (can_bind or bandages > 0) else 0.55
	WoodcutDraw.bandage_roll(_face, _panel.roll, roll_col, float(roundi(bandage_ratio * ROLL_STEPS)) / ROLL_STEPS)


## Five segments of life, bone with diagonal cuts (closer in the worse tiers). Filled up to the edge of the life; the segment you are
## in is taller, framed, and split in its two wound steps.
func _draw_bar(r: Rect2, s: float) -> void:
	var gap: float = maxf(3.0 * s, 2.0)
	var total_gap: float = gap * float(SEGMENTS.size() - 1)
	var unit: float = (r.size.x - total_gap) / MAX_POINTS
	var life_pts: float = MAX_POINTS - level()                       # points of life left, from the left edge
	var restored: float = life_pts
	if bandage_ratio > 0.0:
		restored = life_pts + bandage_ratio * _bind_gain()
	var from_pts: float = 0.0
	for i: int in range(SEGMENTS.size()):
		var span: float = SEG_POINTS[i]
		var inside: bool = SEGMENTS[i] == tier
		var lift: float = BAR_STAND * s if inside else 0.0
		var seg: Rect2 = Rect2(r.position.x + from_pts * unit + gap * float(i), r.position.y - lift, span * unit, r.size.y + lift)
		draw_rect(seg, WoodcutDraw.INK, true)
		var fill_pts: float = clampf(life_pts - from_pts, 0.0, span)
		var ghost_pts: float = clampf(restored - from_pts, 0.0, span)
		var life_x: float = seg.position.x + fill_pts * unit
		if ghost_pts > fill_pts:                                       # the life coming back: open dim strokes the other way, no fill
			var ghost: Rect2 = Rect2(life_x, seg.position.y, (ghost_pts - fill_pts) * unit, seg.size.y).grow(-maxf(GHOST_INSET * s, 1.5))
			WoodcutDraw.hatch(self, ghost, GHOST_STEP * s, maxf(HATCH_W * s, 1.5), WoodcutDraw.BONE_DIM, false)
		if fill_pts > 0.0:
			var filled: Rect2 = Rect2(seg.position, Vector2(fill_pts * unit, seg.size.y))
			draw_rect(filled, SEG_BONE, true)
			WoodcutDraw.hatch(self, filled, SEG_HATCH[i] * s, maxf(HATCH_W * s, 1.2), WoodcutDraw.INK, true)
		if span > 1.5:                                                 # the two wound steps of the tier
			var mid_x: float = seg.position.x + seg.size.x * 0.5
			draw_line(Vector2(mid_x, seg.position.y), Vector2(mid_x, seg.end.y), WoodcutDraw.INK, maxf(2.0 * s, 1.5))
		draw_rect(seg, SEG_BONE if inside else WoodcutDraw.BONE_DIM, false, maxf(3.0 * s, 2.0) if inside else maxf(1.5 * s, 1.0))
		if ghost_pts > fill_pts and life_pts >= from_pts:              # where the real life ends
			draw_line(Vector2(life_x, seg.position.y), Vector2(life_x, seg.end.y), SEG_BONE, maxf(LIFE_END_W * s, 2.0))
		from_pts += span


## Wound points the bandage in hand would give back.
func _bind_gain() -> float:
	var pts: int = Game.state.player.wound_points if Game.state != null else 0
	if tier == Enums.WoundTier.GRIEVOUS:
		return float(maxi(pts - 6, 1)) + (1.0 - blood)
	return 1.0


## Share of the view's brightness taken away now: deepest as the blow lands, gone after DIP_SHARE of the flash.
func dip() -> float:
	var peak: float = SOFT_PEAK if _soft else 1.0
	var gone: float = 1.0 - clampf(vignette / peak, 0.0, 1.0)      # share of the flash that has passed
	if vignette <= 0.01:
		return 0.0
	return (DIP_SOFT if _soft else DIP) * clampf(1.0 - gone / DIP_SHARE, 0.0, 1.0)


## The dark flash: the dip over the whole view, then a fade from each of the four edges inwards (they add up in the corners).
## At full strength from the first frame: it does not fade in with the plate.
func _draw_vignette() -> void:
	drawn_dim = 0.0
	drawn_edge = 0.0
	if vignette <= 0.01:
		return
	var area: Vector2 = flash.size
	drawn_dim = dip()
	if drawn_dim > 0.0:
		flash.draw_rect(Rect2(Vector2.ZERO, area), Color(VIGNETTE_COLOUR, drawn_dim), true)
	var depth: float = minf(area.x, area.y) * VIGNETTE_DEPTH
	var strong: float = VIGNETTE_STRENGTH_GRIEVOUS if tier == Enums.WoundTier.GRIEVOUS else VIGNETTE_STRENGTH
	drawn_edge = strong * vignette
	for i: int in range(VIGNETTE_STOPS):
		var t0: float = float(i) / float(VIGNETTE_STOPS)
		var t1: float = float(i + 1) / float(VIGNETTE_STOPS)
		var out_col: Color = Color(VIGNETTE_COLOUR, strong * vignette * pow(1.0 - t0, VIGNETTE_CURVE))
		var in_col: Color = Color(VIGNETTE_COLOUR, strong * vignette * pow(1.0 - t1, VIGNETTE_CURVE))
		var a: float = depth * t0
		var b: float = depth * t1
		_band(Vector2(0.0, a), Vector2(area.x, a), Vector2(area.x, b), Vector2(0.0, b), out_col, in_col)
		_band(Vector2(0.0, area.y - a), Vector2(area.x, area.y - a), Vector2(area.x, area.y - b), Vector2(0.0, area.y - b), out_col, in_col)
		_band(Vector2(a, 0.0), Vector2(a, area.y), Vector2(b, area.y), Vector2(b, 0.0), out_col, in_col)
		_band(Vector2(area.x - a, 0.0), Vector2(area.x - a, area.y), Vector2(area.x - b, area.y), Vector2(area.x - b, 0.0), out_col, in_col)


## One quad of the fade: the first two corners are the outer side, the last two the inner.
func _band(o0: Vector2, o1: Vector2, i1: Vector2, i0: Vector2, out_col: Color, in_col: Color) -> void:
	flash.draw_polygon(PackedVector2Array([o0, o1, i1, i0]), PackedColorArray([out_col, out_col, in_col, in_col]))
