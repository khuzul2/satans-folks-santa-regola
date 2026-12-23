extends CaptureRunner
## P3-C proof: the wound life bar. A real Player in the combat yard at night with the real HUD; each tier at the start, the middle and
## the end of its segment, the moment a tier is lost (plate flare and dark screen flash), bandaging in progress, the refusal line.
## python tools/gd.py capture p3c_capture --out <dir> --size=1920x1080     (then tools/capture/p3c_sheet.py <dir> <sheet.png>)

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const HUD: String = "res://scenes/ui/hud.tscn"
## Start, middle and end of each tier: wound points and blood left in the current bar.
var _names: PackedStringArray = PackedStringArray(["unhurt_full", "unhurt_half", "unhurt_near", "glancing_full", "glancing_half", "glancing_near", "minor_full", "minor_half", "minor_near", "major_full", "major_half", "major_near", "grievous_full", "grievous_half", "grievous_near"])
var _points: PackedInt32Array = PackedInt32Array([0, 0, 0, 1, 2, 2, 3, 4, 4, 5, 6, 6, 7, 8, 8])
var _bloods: PackedFloat32Array = PackedFloat32Array([1.0, 0.5, 0.12, 1.0, 1.0, 0.12, 1.0, 1.0, 0.12, 1.0, 1.0, 0.12, 1.0, 1.0, 0.12])

var _arena: CombatArena
var _player: Player


func _ready() -> void:
	hour = 23.0
	super._ready()


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	_player = _arena.player
	_player.set_look(0.0, 0.0)
	_player.set_lantern_lit(true)
	_player.camera.make_current()
	BloodFx.ensure(world_root)
	Game.state.player.bandage_charge = 3
	viewport.add_child((load(HUD) as PackedScene).instantiate() as CanvasLayer)
	await get_tree().create_timer(0.5).timeout


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Puts the real player's wound where the shot needs it; the indicator reads it through the Bus and its poll.
func _wound(points: int, blood: float) -> void:
	_player.wounds._set_points(points)
	_player.wounds.blood = blood
	_player.wounds.since_combat_s = 99.0


func _run_shots() -> void:
	apply_hour(23.0)
	Clock.hold(&"p3c_capture", true)
	await _wait(0.5)
	await save_shot("00_unhurt_nothing_shown")
	for i: int in range(_names.size()):
		_wound(_points[i], _bloods[i])
		await _wait(2.3 if not _names[i].ends_with("_full") else 0.45)     # the flare of a lost tier is shot on its own below
		await save_shot("t_" + _names[i])
	# the moment a tier is lost: Minor to Major, a quarter second in
	_wound(4, 0.1)
	await _wait(2.5)
	_wound(5, 1.0)
	await _wait(0.3)
	await save_shot("20_tier_lost_flare")
	await _wait(2.0)
	# bandaging: a Grievous wound half bound, and a Minor one
	_wound(8, 0.6)
	await _wait(1.2)
	Bus.bandage_progress.emit(0.5)
	await _wait(0.3)
	await save_shot("21_bandaging_grievous")
	Bus.bandage_progress.emit(0.0)
	_wound(4, 0.7)
	await _wait(0.8)
	Bus.bandage_progress.emit(0.6)
	await _wait(0.3)
	await save_shot("22_bandaging_minor")
	Bus.bandage_progress.emit(0.0)
	# no bandage left, and H pressed
	Game.state.player.bandage_charge = 0
	_player.wounds.refuse_bandage()
	await _wait(0.4)
	await save_shot("23_no_bandage_refused")
	Game.state.player.bandage_charge = 3
	_wound(0, 1.0)
	Clock.hold(&"p3c_capture", false)
