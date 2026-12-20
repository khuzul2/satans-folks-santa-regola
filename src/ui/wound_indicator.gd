class_name WoundIndicator
extends Control
## The wound as a woodcut at the lower left edge (game-design.md 8.3, 14): no health bar.
## Glancing: one gash; Minor: two; Major: three and a broken ring; Grievous: three crossed gashes, a drop of blood
## and a ring of twelve ticks that go out as the bleed-out runs (game-design.md 8.3: 45 s, unbandaged).
## Bandaging draws a solid arc around the medallion. Tier is told by shape and count, never by colour.
## P2-C: a thin bar under the medallion is the blood left behind the current wound point (it drains with every blow and refills when a
## new point is added), little rolled bandages beside it count what is left, and a short line says why H did nothing.
## Driven by Bus.player_wounded and Bus.bandage_progress; the countdown reads Game.state.player.bleed_out_left_s.

const COMBAT_TUNING: String = "res://content/rules/combat.tres"
const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const RADIUS: float = 32.0                     # 64 px glyph at 1080p
const MARGIN: float = 78.0
const TICKS: int = 12
const POLL_S: float = 0.1
const TIER_ALPHA: Array[float] = [0.0, 0.62, 0.78, 0.92, 1.0, 1.0]

var tier: Enums.WoundTier = Enums.WoundTier.UNHURT
var bandage_ratio: float = 0.0
var bleed_fraction: float = 0.0                # share of the bleed-out left while Grievous, 1 to 0
var _bleed_max_s: float = 1.0
var blood: float = 1.0                         # the bar behind the current wound point, 1 = full
var bandages: int = 0
var hint: String = ""
var _tween: Tween = null
var _want: float = 0.0
var _player: Player = null


func _ready() -> void:
	UiTheme.fill(self)
	modulate.a = 0.0
	var tuning: CombatTuning = load(COMBAT_TUNING) as CombatTuning
	if tuning != null:
		_bleed_max_s = maxf(tuning.bleed_out_s, 1.0)
	Bus.player_wounded.connect(_on_wounded)
	Bus.bandage_progress.connect(_on_bandage)
	if Game.state != null and Game.state.player.wound_points > 0:
		_on_wounded(Game.state.player.wound_points, Game.tier_of(Game.state.player.wound_points))
	set_process(false)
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


func _process(_delta: float) -> void:
	if tier != Enums.WoundTier.GRIEVOUS or Game.state == null:
		return
	var f: float = clampf(Game.state.player.bleed_out_left_s / _bleed_max_s, 0.0, 1.0)
	if not is_equal_approx(f, bleed_fraction):
		bleed_fraction = f
		queue_redraw()


func _poll() -> void:
	if Game.state == null:
		return
	var dirty: bool = false
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	var b: float = 1.0
	var line: String = ""
	if _player != null and _player.wounds != null:
		b = _player.wounds.blood
		if _player.wounds.hint_left_s > 0.0:
			line = tr(_player.wounds.hint_key)
	var n: int = Game.state.player.bandage_charge
	if not is_equal_approx(b, blood) or n != bandages or line != hint:
		blood = b
		bandages = n
		hint = line
		dirty = true
	if dirty:
		_refresh()


## Whether the medallion has anything to say: a wound, a drained bar, a bandage in hand, a hint.
func _wanted() -> bool:
	return tier != Enums.WoundTier.UNHURT or bandage_ratio > 0.0 or blood < 0.999 or hint != ""


func _on_wounded(_points: int, new_tier: Enums.WoundTier) -> void:
	tier = new_tier
	if tier == Enums.WoundTier.GRIEVOUS and Game.state != null:
		bleed_fraction = clampf(Game.state.player.bleed_out_left_s / _bleed_max_s, 0.0, 1.0)
	set_process(tier == Enums.WoundTier.GRIEVOUS)
	_refresh()


func _on_bandage(ratio: float) -> void:
	bandage_ratio = clampf(ratio, 0.0, 1.0)
	if bandage_ratio >= 1.0:
		bandage_ratio = 0.0
	_refresh()


func _refresh() -> void:
	var want: float = TIER_ALPHA[clampi(tier, 0, TIER_ALPHA.size() - 1)]
	if bandage_ratio > 0.0 or hint != "":
		want = 1.0
	elif want <= 0.0 and blood < 0.999:
		want = TIER_ALPHA[1]
	if not is_equal_approx(want, _want):
		_want = want
		if _tween != null:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", want, FADE_IN_S if want > modulate.a else FADE_OUT_S)
	queue_redraw()


func _draw() -> void:
	if not _wanted():
		return
	var s: float = UiTheme.pixel_scale(size.y)
	var r: float = RADIUS * s
	var c: Vector2 = Vector2(MARGIN * s + 12.0 * s, size.y - MARGIN * s - 12.0 * s)
	WoodcutDraw.plate(self, c, r, 1.0)
	var w: float = maxf(3.0 * s, 2.0)
	var bone: Color = WoodcutDraw.BONE
	match tier:
		Enums.WoundTier.GLANCING:
			WoodcutDraw.gash(self, c + Vector2(-12.0, -14.0) * s, c + Vector2(12.0, 14.0) * s, w, bone)
		Enums.WoundTier.MINOR:
			WoodcutDraw.gash(self, c + Vector2(-14.0, -12.0) * s, c + Vector2(6.0, 16.0) * s, w, bone)
			WoodcutDraw.gash(self, c + Vector2(-4.0, -16.0) * s, c + Vector2(16.0, 12.0) * s, w, bone)
		Enums.WoundTier.MAJOR, Enums.WoundTier.GRIEVOUS, Enums.WoundTier.DEAD:
			for i: int in range(3):
				var x: float = -12.0 + 12.0 * float(i)
				WoodcutDraw.gash(self, c + Vector2(x - 5.0, -17.0) * s, c + Vector2(x + 5.0, 14.0) * s, w * 1.1, bone)
			if tier == Enums.WoundTier.MAJOR:
				# a broken ring inside the rim: the gap is the Major's mark
				WoodcutDraw.arc(self, c, r - 6.0 * s, 0.6, 2.6, w * 0.6, bone)
				WoodcutDraw.arc(self, c, r - 6.0 * s, 3.4, 5.7, w * 0.6, bone)
			else:
				WoodcutDraw.gash(self, c + Vector2(-17.0, 4.0) * s, c + Vector2(17.0, -6.0) * s, w * 1.1, bone)
				WoodcutDraw.drop(self, c + Vector2(0.0, 14.0) * s, 4.0 * s, bone)
	if tier == Enums.WoundTier.GRIEVOUS:
		_draw_countdown(c, r + 9.0 * s, s)
	if bandage_ratio > 0.0:
		WoodcutDraw.arc(self, c, r + 17.0 * s, 0.0, TAU * bandage_ratio, maxf(4.0 * s, 3.0), bone)
	_draw_blood_bar(c, r, s)
	_draw_bandages(c, r, s)
	if hint != "":
		var font: Font = ThemeDB.fallback_font
		var fs: int = maxi(roundi(20.0 * s), 14)
		var at: Vector2 = c + Vector2(r + 22.0 * s, 6.0 * s)
		draw_string(font, at + Vector2(2.0, 2.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, WoodcutDraw.INK)
		draw_string(font, at, hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, bone)


## Twelve short ticks around the medallion; one goes out for each twelfth of the bleed-out gone.
func _draw_countdown(c: Vector2, ring_r: float, s: float) -> void:
	var left: int = ceili(bleed_fraction * float(TICKS) - 0.0001)
	for i: int in range(TICKS):
		var a: float = TAU * float(i) / float(TICKS)
		var dir: Vector2 = Vector2(sin(a), -cos(a))
		var lit: bool = i < left
		var col: Color = WoodcutDraw.BONE if lit else WoodcutDraw.BONE_DIM
		col.a = 1.0 if lit else 0.28
		var len: float = (7.0 if lit else 3.0) * s
		draw_line(c + dir * ring_r, c + dir * (ring_r + len), col, maxf(3.0 * s, 2.0), true)


## The blood left behind the current wound point: a thin ink bar edged in bone, filled with bone (bone reads on ink at night).
func _draw_blood_bar(c: Vector2, r: float, s: float) -> void:
	var w: float = r * 2.0
	var h: float = maxf(7.0 * s, 5.0)
	var top: float = c.y + r + 22.0 * s
	var x0: float = c.x - r
	draw_rect(Rect2(x0, top, w, h), WoodcutDraw.INK, true)
	var inner: float = maxf(blood, 0.0) * (w - 4.0 * s)
	if inner > 0.0:
		draw_rect(Rect2(x0 + 2.0 * s, top + 2.0 * s, inner, h - 4.0 * s), WoodcutDraw.BONE, true)
	draw_rect(Rect2(x0, top, w, h), WoodcutDraw.BONE, false, maxf(1.5 * s, 1.0))


## One small rolled cloth for each bandage left, to the right of the medallion.
func _draw_bandages(c: Vector2, r: float, s: float) -> void:
	var x: float = c.x + r + 22.0 * s
	var y: float = c.y - 20.0 * s
	for i: int in range(clampi(bandages, 0, 9)):
		var roll: Rect2 = Rect2(x + float(i) * 17.0 * s, y, 12.0 * s, 20.0 * s)
		draw_rect(roll, WoodcutDraw.INK, true)
		draw_rect(roll, WoodcutDraw.BONE, false, maxf(1.5 * s, 1.0))
		draw_line(roll.position + Vector2(0.0, 7.0 * s), roll.position + Vector2(12.0 * s, 7.0 * s), WoodcutDraw.BONE, maxf(1.5 * s, 1.0))
		draw_line(roll.position + Vector2(0.0, 13.0 * s), roll.position + Vector2(12.0 * s, 13.0 * s), WoodcutDraw.BONE, maxf(1.5 * s, 1.0))
