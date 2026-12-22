class_name WoundUiCapture
extends CaptureRunner
## P3-N proof: the redesigned wound plate (bottom centre) at every tier, ready to bandage / bandaging / out of bandages.
##   python tools/gd.py capture wound_ui_capture --out <dir> --size=1920x1080   (and 1280x720 for the readability check)

const HUD: String = "res://scenes/ui/hud.tscn"
const HOURS: Array[float] = [12.0, 23.0]
const HOUR_NAMES: Array[String] = ["day", "night"]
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
	await get_tree().create_timer(maxf(WoundIndicator.VIGNETTE_S * 1.4 - SETTLE_S, 0.0)).timeout    # the hit flash is over
	await save_shot(tag)


func _run_shots() -> void:
	Clock.hold(&"wound_ui_capture", true)
	var tiers: Array = [[0, 0.55, "unhurt"], [2, 0.6, "glancing"], [4, 0.5, "minor"], [6, 0.6, "major"], [8, 0.5, "grievous"]]
	for h: int in range(HOURS.size()):
		apply_hour(HOURS[h])
		await _settle()
		for t: Array in tiers:
			var points: int = t[0]
			var blood: float = t[1]
			var tag: String = "%s_%s" % [t[2], HOUR_NAMES[h]]
			Game.state.player.bleed_out_left_s = 31.0
			Bus.bandage_progress.emit(0.0)
			await _bar(points, blood, 3, "", "%s_ready" % tag)
			Bus.bandage_progress.emit(0.5)
			await _settle()
			await save_shot("%s_bandaging" % tag)
			Bus.bandage_progress.emit(0.0)
			await _bar(points, blood, 0, "BANDAGE_NONE", "%s_no_bandages" % tag)
		Game.state.player.bandage_used_tonight = true
		await _bar(8, 0.5, 2, "", "grievous_%s_used_tonight" % HOUR_NAMES[h])
		Game.state.player.bandage_used_tonight = false
		await _bar(8, 0.5, 3, "", "grievous_%s_before_cede" % HOUR_NAMES[h])
		Bus.cede_offered.emit(Enums.Sin.IRE, false)
		await _settle()
		await save_shot("cede_%s" % HOUR_NAMES[h])
		var prompt: CedePrompt = _hud.get_node("CedePrompt") as CedePrompt
		prompt.set_process(false)                                      # the hold bar held half way for the picture
		prompt.fill.value = 0.5
		await get_tree().process_frame
		await save_shot("cede_half_%s" % HOUR_NAMES[h])
		prompt.set_process(true)
		Bus.cede_offered.emit(Enums.Sin.IRE, true)
		await _settle()
		await save_shot("cede_brink_%s" % HOUR_NAMES[h])
		Bus.cede_withdrawn.emit()
		await _bar(6, 0.6, 3, "", "major_%s_before_flash" % HOUR_NAMES[h])
		Bus.cede_offered.emit(Enums.Sin.IRE, false)
		await _settle()
		Game.state.player.wound_points = 8                             # a tier is lost while the prompt is up
		Game.state.player.bleed_out_left_s = 45.0
		Bus.player_wounded.emit(8, Game.tier_of(8))
		await get_tree().create_timer(0.1).timeout
		await save_shot("cede_flash_%s" % HOUR_NAMES[h])
		Bus.cede_withdrawn.emit()
	Clock.hold(&"wound_ui_capture", false)
