class_name WoundIndicator
extends Control
## The wound as a woodcut at the lower left edge (game-design.md 8.3, 14): no health bar.
## Glancing: one gash; Minor: two; Major: three and a broken ring; Grievous: three crossed gashes, a drop of blood
## and a ring of twelve ticks that go out as the bleed-out runs (game-design.md 8.3: 45 s, unbandaged).
## Bandaging draws a solid arc around the medallion. Tier is told by shape and count, never by colour.
## Driven by Bus.player_wounded and Bus.bandage_progress; the countdown reads Game.state.player.bleed_out_left_s.

const COMBAT_TUNING: String = "res://content/rules/combat.tres"
const FADE_IN_S: float = 0.2
const FADE_OUT_S: float = 0.8
const RADIUS: float = 32.0                     # 64 px glyph at 1080p
const MARGIN: float = 78.0
const TICKS: int = 12
const TIER_ALPHA: Array[float] = [0.0, 0.62, 0.78, 0.92, 1.0, 1.0]

var tier: Enums.WoundTier = Enums.WoundTier.UNHURT
var bandage_ratio: float = 0.0
var bleed_fraction: float = 0.0                # share of the bleed-out left while Grievous, 1 to 0
var _bleed_max_s: float = 1.0
var _tween: Tween = null
var _want: float = 0.0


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
	if bandage_ratio > 0.0:
		want = 1.0
	if not is_equal_approx(want, _want):
		_want = want
		if _tween != null:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", want, FADE_IN_S if want > modulate.a else FADE_OUT_S)
	queue_redraw()


func _draw() -> void:
	if tier == Enums.WoundTier.UNHURT and bandage_ratio <= 0.0:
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
