extends CaptureRunner
## P3-Z proof: the moments of the artist's comparison sheets, through the player's own camera: bow raise, crossbow crank (in, turn, out), raise and shot, knife
## throw; by day and at night with the lantern. One sheet of six frames per moment and light.
## `python tools/gd.py capture ranged_moments --out <dir> --size=1280x720 [--conds=day,lantern] [--moments=bow_raise,...]`

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const TILE: Vector2i = Vector2i(640, 360)
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const BOTH: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]
const NONE: Array[StringName] = []
## moment -> [weapon slot, ticks of the six frames]
const MOMENTS: Dictionary[String, Array] = {
	"bow_raise": [5, [2, 4, 6, 8, 10, 30]],
	"crossbow_crank_in": [6, [1, 3, 5, 7, 9, 12]],
	"crossbow_crank_turn": [6, [36, 43, 49, 56, 62, 68]],
	"crossbow_crank_out": [6, [180, 183, 185, 187, 189, 196]],
	"crossbow_raise": [6, [1, 3, 5, 7, 9, 30]],
	"crossbow_shot": [6, [1, 4, 9, 16, 24, 34]],
	"knife_throw": [7, [1, 4, 8, 11, 18, 26]],
}

var _arena: CombatArena
var _p: Player


func _build_scene() -> void:
	Game.new_game(7)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	var baked: Node = _arena.get_node_or_null("Environment")
	if baked != null and use_env:
		_arena.remove_child(baked)
		baked.free()
	world_root.add_child(_arena)
	Clock.hold(CombatArena.HOLD, false)
	Clock.set_hour(hour)
	apply_hour(hour)


func _spawn() -> void:
	if _p != null:
		_p.free()
	ProjectilePool.reset()
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_p.combat.rig.interpolate_bones = false
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	_p.camera.make_current()


func _tick(cmd: PlayerCommand) -> void:
	_p.feed(cmd)
	_p._physics_process(DT)
	await get_tree().physics_frame


func _command(moment: String, i: int) -> PlayerCommand:
	if moment.begins_with("crossbow_crank") or moment == "knife_throw":
		return PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK) if i == 1 else PlayerCommand.new()
	if moment == "crossbow_shot":
		return PlayerCommand.make(Vector2.ZERO, BOTH, BOTH) if i == 1 else PlayerCommand.make(Vector2.ZERO, BLOCK)
	return PlayerCommand.make(Vector2.ZERO, BLOCK)


func _run_shots() -> void:
	for cond: String in arg("conds", "day,lantern").split(",", false):
		var at_hour: float = 12.0 if cond == "day" else 23.0
		Clock.set_hour(at_hour)
		apply_hour(at_hour)
		for moment: String in arg("moments", ",".join(PackedStringArray(MOMENTS.keys()))).split(",", false):
			var entry: Array = MOMENTS[moment]
			var slot: int = entry[0]
			var at: Array = entry[1]
			_spawn()
			_p.set_lantern_lit(cond == "lantern")
			_p.combat.equip_slot(slot)
			for i: int in range(60):
				await _tick(PlayerCommand.new())
			if moment == "crossbow_raise" or moment == "crossbow_shot":
				await _tick(PlayerCommand.make(Vector2.ZERO, ATTACK, ATTACK))
				for i: int in range(roundi(Projectile.tuning().crank_s / DT) + 40):
					await _tick(PlayerCommand.new())
			if moment == "crossbow_shot":
				for i: int in range(30):
					await _tick(PlayerCommand.make(Vector2.ZERO, BLOCK))
			var sheet: Image = Image.create(TILE.x * 3, TILE.y * 2, false, Image.FORMAT_RGBA8)
			var done: int = 0
			for k: int in range(at.size()):
				var want: int = at[k]
				while done < want:
					done += 1
					await _tick(_command(moment, done))
				var img: Image = await capture_image("%s_%s_%d" % [cond, moment, k], 2, false)
				img.convert(Image.FORMAT_RGBA8)
				img.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i((k % 3) * TILE.x, (k / 3) * TILE.y))
			var file: String = "%s_%s.png" % [cond, moment]
			if sheet.save_png(out_dir.path_join(file)) != OK:
				fail("could not save " + file)
			else:
				outputs.append(file)
