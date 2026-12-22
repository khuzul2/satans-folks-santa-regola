extends CaptureRunner
## M2-13 proof: every indicator state, driven by fake Bus and Soul signals, over a day and a night view.
## python tools/gd.py capture ui_indicators_capture --out C:\dev\sfsr-review\m2-13 --size=1280x720
## then python tools/capture/contact_sheet.py <out> --cols 4

const HUD: String = "res://scenes/ui/hud.tscn"
const HOURS: Array[float] = [12.0, 23.0]
const HOUR_NAMES: Array[String] = ["day", "night"]
const SETTLE_S: float = 1.1

var _hud: CanvasLayer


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
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	viewport.add_child(_hud)
	# the HUD hides itself under the pause menu only; nothing to wire here


func _settle() -> void:
	await get_tree().create_timer(SETTLE_S).timeout


func _reset() -> void:
	Game.state.player.wound_points = 0
	Game.state.player.bleed_out_left_s = 0.0
	Bus.player_wounded.emit(0, Enums.WoundTier.UNHURT)
	Bus.bandage_progress.emit(0.0)
	Bus.stamina_changed.emit(1.0, false)
	Bus.cede_withdrawn.emit()
	Soul.effect_ended.emit(CedeRules.IRE_SURGE)
	await _settle()


func _wound(points: int, bleed_s: float) -> void:
	Game.set_wounds(points, bleed_s)
	await get_tree().create_timer(0.4).timeout


func _run_shots() -> void:
	for h: int in range(HOURS.size()):
		apply_hour(HOURS[h])
		var tag: String = HOUR_NAMES[h]
		await _reset()
		await save_shot("01_idle_" + tag)
		await _wound(2, 0.0)
		await _settle()
		await save_shot("02_glancing_" + tag)
		await _wound(4, 0.0)
		await _settle()
		await save_shot("03_minor_" + tag)
		await _wound(6, 0.0)
		await _settle()
		await save_shot("04_major_" + tag)
		await _wound(8, 45.0)
		await _settle()
		await save_shot("05_grievous_full_" + tag)
		Game.state.player.bleed_out_left_s = 14.0
		await get_tree().create_timer(0.3).timeout
		await save_shot("06_grievous_14s_" + tag)
		Bus.bandage_progress.emit(0.6)
		await _settle()
		await save_shot("07_bandaging_" + tag)
		await _reset()
		Bus.stamina_changed.emit(0.55, false)
		await _settle()
		await save_shot("08_stamina_spent_" + tag)
		Bus.stamina_changed.emit(0.18, true)
		await _settle()
		await save_shot("09_winded_" + tag)
		await _reset()
		Bus.parry_landed.emit(Vector3.ZERO)
		await get_tree().create_timer(0.07).timeout
		await save_shot("10_parry_" + tag)
		await _reset()
		Bus.cede_offered.emit(Enums.Sin.IRE, false)
		await _settle()
		await save_shot("11_cede_" + tag)
		Bus.cede_offered.emit(Enums.Sin.IRE, true)
		await _settle()
		await save_shot("12_cede_brink_" + tag)
		await _reset()
		Soul.effect_started.emit(CedeRules.IRE_SURGE)
		await _settle()
		await save_shot("13_ire_" + tag)
		await _reset()
		await _settle()                                                # the Ire red outlasts one settle: keep it out of the next idle shot
