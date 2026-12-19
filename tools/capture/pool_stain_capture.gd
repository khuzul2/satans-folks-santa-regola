extends CaptureRunner
## M2-AA proof: the ground pool (edge, colour, gloss) and the stain on a small mesh (hood, hair). Night yard, player lantern lit.
## python tools/gd.py capture pool_stain_capture --out <dir> --size=1600x900

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0

var _arena: CombatArena
var _p: Player


func _ready() -> void:
	hour = 23.0
	super._ready()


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
	_p = _arena.spawn()
	_p.set_physics_process(false)
	_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(0.0, 0.05, 6.0)
	_p.set_look(0.0, -0.05)
	_p.set_lantern_lit(true)
	_p.camera.make_current()
	BloodFx.ensure(world_root)
	await _frames(10)
	for i: int in range(40):
		Clock.advance(DT)
		_p._physics_process(DT)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().physics_frame


func _run_shots() -> void:
	var here: Vector3 = _p.global_position
	var fx: BloodFx = BloodFx.instance()
	# bodies lying: pools of the three sizes the game asks for, one beside the other
	var base: Vector3 = here + Vector3(0.0, 0.1, -2.0)
	BloodFx.pool(base + Vector3(-1.6, 0.0, 0.0), 0.3)
	BloodFx.pool(base, 0.55)
	BloodFx.pool(base + Vector3(1.7, 0.0, 0.0), 0.8)
	fx._advance_pools(10.0)
	await _frames(3)
	camera.make_current()
	point_camera(here + Vector3(0.0, 2.2, 1.2), base + Vector3(0.0, 0.0, 0.2), 60.0)
	await _frames(3)
	await save_shot("pool_oblique")
	point_camera(base + Vector3(0.0, 4.5, 0.4), base, 50.0)
	await _frames(3)
	await save_shot("pool_top")
	# an aged pool, wet to dry
	fx.clear_decals()
	BloodFx.pool(base, 0.55)
	fx._advance_pools(10.0)
	point_camera(here + Vector3(0.0, 1.6, 0.8), base, 55.0)
	await _frames(3)
	await save_shot("pool_wet_low")
	# a villager: stain the hood and head with several wounds
	var v: CombatActor = YardFights.spawn_one(_arena, YardFights.VILLAGER, here + Vector3(0.0, 0.0, -2.0), here, 3)
	await _frames(3)
	v.set_physics_process(false)
	var head: Vector3 = v.global_position + Vector3(0.0, 1.55, 0.0)
	for k: int in range(int(arg("stains", "5"))):
		BloodFx.stain_at(v, head + Vector3(0.02 * k, 0.04 - 0.02 * k, 0.1), 0.8)
	fx._advance_pools(1.0)
	if arg("debug", "") != "":
		for mi: MeshInstance3D in fx._bloody_meshes(v):
			print("DBG mesh ", mi.name, " aabb=", mi.get_aabb(), " splats=", fx.splat_count(mi), " amount=", fx.stain_amount(mi), " scale=", mi.global_transform.basis.get_scale())
	point_camera(v.global_position + Vector3(0.0, 1.55, 1.1), head, 40.0)
	await _frames(4)
	await save_shot("hood_close")
	point_camera(v.global_position + Vector3(0.0, 1.3, 2.6), v.global_position + Vector3(0.0, 1.2, 0.0), 50.0)
	await _frames(3)
	await save_shot("hood_body")
