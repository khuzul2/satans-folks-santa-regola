extends CaptureRunner
## P2-C proof: the blood bar at several levels, the bandage count and hint, the bandage hold bar, Cede to Ire (the moment, the
## timer, the red pass) over a night view. python tools/gd.py capture p2c_capture --out <dir> --size=1280x720

const HUD: String = "res://scenes/ui/hud.tscn"
const HOURS: Array[float] = [23.0]
const HOUR_NAMES: Array[String] = ["night"]
const SETTLE_S: float = 1.1

var _hud: CanvasLayer
var _player: Player                       # a real player: the indicator reads its blood bar and hint, nothing is forced on the indicator


func _build_scene() -> void:
	var mat: ShaderMaterial = MakeWorldMaterial.make("tex_cobble", {"use_triplanar": true, "tile_metres": 2.0})
	var ground: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(60.0, 1.0, 60.0)
	ground.mesh = bm
	ground.material_override = mat
	ground.position = Vector3(0.0, -0.5, 0.0)
	world_root.add_child(ground)
	var wall: MeshInstance3D = MeshInstance3D.new()
	var wm: BoxMesh = BoxMesh.new()
	wm.size = Vector3(8.0, 3.0, 0.4)
	wall.mesh = wm
	wall.material_override = MakeWorldMaterial.make("tex_inn_plaster", {"use_triplanar": true, "tile_metres": 2.0})
	wall.position = Vector3(0.0, 1.5, -6.0)
	world_root.add_child(wall)
	point_camera(Vector3(0.0, 1.65, 2.0), Vector3(0.0, 1.5, -6.0), 70.0)
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	world_root.add_child(_player)
	_player.global_position = Vector3(40.0, 0.05, 40.0)               # off to the side, out of every shot
	_player.visible = false
	camera.make_current()
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	viewport.add_child(_hud)
	# the HUD hides itself under the pause menu only; nothing to wire here


func _settle() -> void:
	await get_tree().create_timer(SETTLE_S).timeout


func _bar(points: int, blood: float, bandages: int, hint: String, tag: String) -> void:
	Game.state.player.wound_points = points
	Game.state.player.bandage_charge = bandages
	_player.wounds.blood = blood
	_player.wounds.hint_key = StringName(hint)
	_player.wounds.hint_left_s = 30.0 if hint != "" else 0.0
	Bus.player_wounded.emit(points, Game.tier_of(points))
	await _settle()                                                    # the indicator polls the player ten times a second
	var wound: WoundIndicator = _hud.get_node("WoundIndicator") as WoundIndicator
	if not is_equal_approx(wound.blood, blood):
		fail("the blood bar shows %.2f, not %.2f" % [wound.blood, blood])
	await save_shot(tag)


func _run_shots() -> void:
	apply_hour(23.0)
	Clock.hold(&"p2c_capture", true)
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	await _settle()
	await _bar(0, 0.55, 3, "", "01_bar_unhurt_55pct")
	await _bar(2, 0.9, 3, "", "02_bar_glancing_90pct")
	await _bar(2, 0.5, 3, "", "03_bar_glancing_50pct")
	await _bar(4, 0.12, 2, "", "04_bar_minor_12pct")
	await _bar(6, 0.7, 1, "", "05_bar_major_70pct")
	await _bar(3, 1.0, 0, "BANDAGE_NONE", "06_hint_no_bandages")
	await _bar(3, 0.4, 3, "", "07_bandage_count_3")
	Bus.bandage_progress.emit(0.62)
	await _settle()
	await save_shot("08_bandage_hold_bar")
	Bus.bandage_progress.emit(0.0)
	await _bar(0, 1.0, 3, "", "09_idle")
	# Cede to Ire, through Soul
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.COMBAT
	Soul.cede(Enums.Sin.IRE, ctx)
	await get_tree().create_timer(0.12).timeout
	await save_shot("10_ire_activation_pulse")
	await get_tree().create_timer(1.2).timeout
	await save_shot("11_ire_active_timer_full")
	Clock.advance(7.0)
	Soul.update_effects()
	await get_tree().create_timer(0.3).timeout
	await save_shot("12_ire_active_timer_half")
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	await get_tree().create_timer(0.6).timeout
	await save_shot("13_ire_fading_back")
	await get_tree().create_timer(2.0).timeout
	await save_shot("14_ire_gone")
	Clock.hold(&"p2c_capture", false)
