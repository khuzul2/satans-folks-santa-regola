class_name WoundIndicator
extends Control
## The wound as a life bar at the bottom centre (game-design.md 8.3, 14; P3-C redo, P3-N: where the eye is, plain words, named segments). No numbers, no health pack: a woodcut plate that says
##  1. how hurt you are: one bar that is full when unhurt and drains to the left; five segments, one per tier (Unhurt, Glancing, Minor,
##     Major, Grievous), worse tiers redder; the segment you are in is framed and a small arrow marks the edge of the life;
##  2. how near the next tier is: the bar drains inside the segment with every blow (the blood behind the current wound point);
##  3. what the tier means: its name in words, and under the plate a line saying what it does to you (shown for a few seconds when
##     the tier changes, and for good while bleeding out, with the seconds left);
##  4. the bandage: a roll with the count, lit when binding is possible, with "Hold [H] n s: what it will do"; while it is held the bar
##     shows the life coming back as a hatched ghost.
## Losing a tier pulses the plate and washes the screen edges red (gentler with Settings.reduce_flash).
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
const VIGNETTE_BANDS: int = 36
const UNHURT_LINGER_S: float = 5.0
const MAX_POINTS: float = 9.0
const PLATE_W: float = 660.0                    # design px at 1080p; the plate stands at the bottom centre, above the stamina line
const MARGIN_Y: float = 132.0
const PAD: float = 18.0
const BAR_H: float = 22.0
const TIER_FS: float = 34.0                     # the tier name, serif, design px (at least 26 at 1080p)
const FX_FS: float = 26.0
const SEG_FS: float = 21.0
const BIND_FS: float = 24.0
const BLOOD_RED: Color = Color(0.62, 0.05, 0.04, 1.0)

## Segments from the left (the worst) to the right (unhurt): tier, wound points it spans, fill colour.
const SEGMENTS: Array[Enums.WoundTier] = [Enums.WoundTier.GRIEVOUS, Enums.WoundTier.MAJOR, Enums.WoundTier.MINOR,
		Enums.WoundTier.GLANCING, Enums.WoundTier.UNHURT]
const SEG_POINTS: Array[float] = [2.0, 2.0, 2.0, 2.0, 1.0]
const SEG_COLOURS: Array[Color] = [Color(0.74, 0.09, 0.08), Color(0.8, 0.23, 0.15), Color(0.86, 0.46, 0.28),
		Color(0.9, 0.72, 0.52), Color(0.93, 0.89, 0.78)]
const TIER_KEYS: Array[StringName] = [&"WOUND_UNHURT", &"WOUND_GLANCING", &"WOUND_MINOR", &"WOUND_MAJOR", &"WOUND_GRIEVOUS", &"WOUND_DEAD"]
const SEG_KEYS: Array[StringName] = [&"WOUND_SEG_GRIEVOUS", &"WOUND_SEG_MAJOR", &"WOUND_SEG_MINOR", &"WOUND_SEG_GLANCING", &"WOUND_SEG_UNHURT"]   # same order as SEGMENTS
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
var vignette: float = 0.0:                     # 1 to 0 after a tier is lost: the screen edges
	set(v):
		vignette = v
		queue_redraw()
var fx_alpha: float = 0.0:                     # the line about what the tier does
	set(v):
		fx_alpha = v
		queue_redraw()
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
	if not is_equal_approx(f, bleed_fraction) or secs != _bleed_left_s:
		bleed_fraction = f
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
		text = tr(&"WOUND_BIND_GRIEVOUS" if grievous else &"WOUND_BIND") % [_bind_key(), roundi(secs)]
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


## A worse tier: the plate flares and the screen edges go red.
func _flare() -> void:
	var soft: bool = IreVignette.reduced_flash()
	if _pulse_tween != null:
		_pulse_tween.kill()
	pulse = 1.0
	vignette = 0.45 if soft else 1.0
	_pulse_tween = create_tween().set_parallel(true)
	_pulse_tween.tween_property(self, "pulse", 0.0, PULSE_S * (1.6 if soft else 1.0))
	_pulse_tween.tween_property(self, "vignette", 0.0, VIGNETTE_S * (1.4 if soft else 1.0))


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


func _text(font: Font, pos: Vector2, text: String, fs: int, col: Color, outline: int = 5) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, outline, Color(0.0, 0.0, 0.0, 0.92))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)


func _draw() -> void:
	var s: float = _scale()
	var body: Font = get_theme_default_font()
	var w: float = PLATE_W * s
	var pad: float = PAD * s
	var hurt: bool = _hurt()
	var tier_fs: int = maxi(roundi(TIER_FS * s), 22)
	var fx_fs: int = maxi(roundi(FX_FS * s), 17)
	var seg_fs: int = maxi(roundi(SEG_FS * s), 14)
	var bind_fs: int = maxi(roundi(BIND_FS * s), 16)
	var row_a: float = (40.0 if hurt else 54.0) * s
	var bar_h: float = BAR_H * s
	var cur_extra: float = 8.0 * s                      # the segment you are in stands this much taller than the rest
	var row_fx: float = (fx_fs + 22.0 * s) if hurt else 0.0
	var row_lbl: float = seg_fs + 8.0 * s
	var row_bind: float = (bind_fs + 12.0 * s) if hurt else 0.0
	var h: float = pad * 2.0 + row_a + row_fx + bar_h + cur_extra + row_lbl + row_bind
	var x0: float = (size.x - w) * 0.5
	var y0: float = size.y - MARGIN_Y * s - h
	_draw_vignette()
	var plate: Rect2 = Rect2(x0, y0, w, h)
	draw_rect(plate, WoodcutDraw.INK, true)
	var edge: Color = WoodcutDraw.BONE.lerp(Color(0.85, 0.12, 0.08), pulse)
	draw_rect(plate.grow(pulse * 3.0 * s), edge, false, maxf(2.5 * s, 2.0) + pulse * 2.0 * s)
	var cy: float = y0 + pad
	# row A: the tier in a plain serif, the bandages (icon and count) at the right
	var name_col: Color = WoodcutDraw.BONE.lerp(Color(1.0, 0.35, 0.28), pulse)
	var tier_name: String = tr(TIER_KEYS[clampi(tier, 0, TIER_KEYS.size() - 1)])
	_text(body, Vector2(x0 + pad, cy + row_a * 0.78), tier_name, tier_fs, name_col, 6)
	_draw_bandage_chip(Vector2(x0 + w - pad, cy + 2.0 * s), s, body)
	cy += row_a
	# row B: what the tier does, in plain words (for good while hurt; Grievous shows the clock)
	if hurt:
		var fx_key: StringName = FX_KEYS[clampi(tier, 0, FX_KEYS.size() - 1)]
		var text: String = tr(fx_key) if fx_key != &"" else ""
		if tier == Enums.WoundTier.GRIEVOUS:
			text = text % maxi(ceili(Game.state.player.bleed_out_left_s if Game.state != null else 0.0), 0)
		var fx_col: Color = WoodcutDraw.BONE.lerp(Color(1.0, 0.8, 0.6), 0.5 * fx_alpha)
		_text(body, Vector2(x0 + pad, cy + fx_fs * 0.86), text, fx_fs, fx_col, 4)
		cy += row_fx
	# row C: the life bar, the segments named under it
	_draw_bar(Rect2(x0 + pad, cy, w - pad * 2.0, bar_h), s, cur_extra, seg_fs, body)
	cy += bar_h + cur_extra + row_lbl
	# row D: the bandage line
	if hurt:
		var lit: bool = can_bind or hint != ""
		var col: Color = WoodcutDraw.BONE if lit else WoodcutDraw.BONE_DIM
		var line: String = hint if hint != "" else bind_line
		draw_string(body, Vector2(x0 + pad, cy + bind_fs * 0.9), line, HORIZONTAL_ALIGNMENT_LEFT, w - pad * 2.0, bind_fs, col)


## A rolled cloth and the count, right aligned to `right_top`. Lit (bone, framed) when binding is possible; dim otherwise.
func _draw_bandage_chip(right_top: Vector2, s: float, body: Font) -> void:
	var fs: int = maxi(roundi(28.0 * s), 18)
	var count: String = "x %d" % bandages
	var tw: float = body.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs).x
	var lit: bool = can_bind
	var col: Color = WoodcutDraw.BONE if lit else WoodcutDraw.BONE_DIM
	col.a = 1.0 if (lit or bandages > 0) else 0.45
	var roll: Rect2 = Rect2(right_top.x - tw - 12.0 * s - 26.0 * s, right_top.y, 26.0 * s, 32.0 * s)
	if lit:
		var glow: Color = WoodcutDraw.BONE
		glow.a = 0.22 + 0.1 * sin(float(Time.get_ticks_msec()) * 0.006)
		draw_rect(roll.grow(6.0 * s), glow, true)
	draw_rect(roll, WoodcutDraw.INK, true)
	draw_rect(roll, col, false, maxf(2.0 * s, 1.5))
	for i: int in range(1, 4):
		var yy: float = roll.position.y + roll.size.y * float(i) / 4.0
		draw_line(Vector2(roll.position.x, yy), Vector2(roll.end.x, yy), col, maxf(1.5 * s, 1.0))
	if bandage_ratio > 0.0:                                          # the roll empties as the cloth goes on
		var gone: float = roll.size.y * bandage_ratio
		draw_rect(Rect2(roll.position.x, roll.position.y, roll.size.x, gone), WoodcutDraw.INK, true)
		draw_rect(roll, col, false, maxf(2.0 * s, 1.5))
	_text(body, Vector2(right_top.x - tw, right_top.y + 27.0 * s), count, fs, col, 4)


## Five named segments of life. Filled up to the edge of the life; the segment you are in is taller, framed, and split in its two wound
## steps; the arrow marks the edge. The name of every segment stands under it (the one you are in in bone, the others dim).
func _draw_bar(r: Rect2, s: float, extra: float, seg_fs: int, body: Font) -> void:
	var gap: float = maxf(3.0 * s, 2.0)
	var total_gap: float = gap * float(SEGMENTS.size() - 1)
	var unit: float = (r.size.x - total_gap) / MAX_POINTS
	var life_pts: float = MAX_POINTS - level()                       # points of life left, from the left edge
	var restored: float = life_pts
	if bandage_ratio > 0.0:
		restored = life_pts + bandage_ratio * _bind_gain()
	var from_pts: float = 0.0
	var edge_x: float = r.position.x
	var cur_rect: Rect2 = Rect2()
	for i: int in range(SEGMENTS.size()):
		var span: float = SEG_POINTS[i]
		var inside: bool = SEGMENTS[i] == tier
		var top: float = r.position.y - (extra if inside else 0.0)
		var seg: Rect2 = Rect2(r.position.x + from_pts * unit + gap * float(i), top, span * unit, r.size.y + (extra if inside else 0.0))
		draw_rect(seg, WoodcutDraw.INK, true)
		var col: Color = SEG_COLOURS[i]
		var fill_pts: float = clampf(life_pts - from_pts, 0.0, span)
		var ghost_pts: float = clampf(restored - from_pts, 0.0, span)
		if ghost_pts > fill_pts:                                       # the life coming back: hatched
			var gx: float = seg.position.x + fill_pts * unit
			var gw: float = (ghost_pts - fill_pts) * unit
			var gc: Color = col
			gc.a = 0.9
			var hx: float = gx
			while hx < gx + gw:
				draw_line(Vector2(hx, seg.end.y), Vector2(minf(hx + seg.size.y, gx + gw), seg.position.y + maxf(seg.size.y - (minf(hx + seg.size.y, gx + gw) - hx), 0.0)), gc, maxf(2.0 * s, 1.5))
				hx += 6.0 * s
		if fill_pts > 0.0:
			draw_rect(Rect2(seg.position.x, seg.position.y, fill_pts * unit, seg.size.y), col, true)
			if SEGMENTS[i] == Enums.WoundTier.GRIEVOUS:                # told by pattern as well as by colour
				var hx2: float = seg.position.x + 4.0 * s
				while hx2 < seg.position.x + fill_pts * unit - 3.0 * s:
					draw_line(Vector2(hx2, seg.end.y - 2.0), Vector2(hx2 + 6.0 * s, seg.position.y + 2.0), WoodcutDraw.INK, maxf(1.5 * s, 1.0))
					hx2 += 8.0 * s
		if span > 1.5:                                                 # the two wound steps of the tier
			var mid_x: float = seg.position.x + seg.size.x * 0.5
			draw_line(Vector2(mid_x, seg.position.y), Vector2(mid_x, seg.end.y), WoodcutDraw.INK, maxf(2.0 * s, 1.5))
		draw_rect(seg, WoodcutDraw.BONE if inside else WoodcutDraw.BONE_DIM, false, maxf(3.0 * s, 2.0) if inside else maxf(1.5 * s, 1.0))
		var label: String = tr(SEG_KEYS[i])
		var lw: float = body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, seg_fs).x
		var lx: float = seg.position.x + (seg.size.x - lw) * 0.5
		_text(body, Vector2(lx, r.end.y + 4.0 * s + seg_fs * 0.95), label, seg_fs, WoodcutDraw.BONE if inside else WoodcutDraw.BONE_DIM, 3)
		if inside:
			cur_rect = seg
			edge_x = seg.position.x + fill_pts * unit
		from_pts += span
	if cur_rect.size.x > 0.0:                                          # the arrow above the edge of the life, in the taller segment
		var a: float = 6.0 * s
		var tip: Vector2 = Vector2(clampf(edge_x, cur_rect.position.x, cur_rect.end.x), r.position.y - extra - 1.0 * s)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-a, -a * 1.4), tip + Vector2(a, -a * 1.4)]), WoodcutDraw.BONE)


## Wound points the bandage in hand would give back.
func _bind_gain() -> float:
	var pts: int = Game.state.player.wound_points if Game.state != null else 0
	if tier == Enums.WoundTier.GRIEVOUS:
		return float(maxi(pts - 6, 1)) + (1.0 - blood)
	return 1.0


## Red bands from the four screen edges, fading inwards.
func _draw_vignette() -> void:
	if vignette <= 0.01:
		return
	var depth: float = minf(size.x, size.y) * 0.22
	var strong: float = 0.55 if tier == Enums.WoundTier.GRIEVOUS else 0.42
	for i: int in range(VIGNETTE_BANDS):
		var t: float = float(i) / float(VIGNETTE_BANDS)
		var a: float = strong * vignette * pow(1.0 - t, 2.2)
		var c: Color = Color(0.5, 0.02, 0.02, a)
		var d: float = depth / float(VIGNETTE_BANDS)
		var o: float = d * float(i)
		draw_rect(Rect2(0.0, o, size.x, d), c, true)
		draw_rect(Rect2(0.0, size.y - o - d, size.x, d), c, true)
		draw_rect(Rect2(o, 0.0, d, size.y), c, true)
		draw_rect(Rect2(size.x - o - d, 0.0, d, size.y), c, true)
