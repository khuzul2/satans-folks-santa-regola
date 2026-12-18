extends TestCase
## PM1-T1 bug repro: OpeningDirector._place_player (src/meta/opening.gd) and DreamWorld.enter/leave set
## `player.head.rotation.x = 0` behind Player's own `_pitch`, so the first mouse move after waking snaps
## the view back to the pitch the player had at the bed (measured in the real game: 0.000 -> -0.453 rad
## on a 0.0005 rad look, captures/pm1-t1 run5 log, "PITCH after wake"). This test FAILS until the player
## offers a way to set the pitch (or reads it back from the head).

const PLAYER: String = "res://scenes/player/player.tscn"

var _tree: SceneTree
var _port: SubViewport
var _p: Player


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_p = (load(PLAYER) as PackedScene).instantiate() as Player
	_port.add_child(_p)
	await _tree.physics_frame


func after_each() -> void:
	_tree.root.remove_child(_port)
	_port.free()
	_port = null
	_p = null


func test_a_scripted_level_view_survives_the_next_mouse_move() -> void:
	var c: PlayerCommand = PlayerCommand.new()
	c.look = Vector2(0.0, -0.45)            # look down at the bed
	_p.feed(c)
	await _tree.physics_frame
	await _tree.physics_frame
	assert_almost(_p.head.rotation.x, -0.45, 0.01, "looking down")
	_p.head.rotation.x = 0.0               # what the opening does when it places the player at the wake point
	var tiny: PlayerCommand = PlayerCommand.new()
	tiny.look = Vector2(0.0, 0.0005)
	_p.feed(tiny)
	await _tree.physics_frame
	await _tree.physics_frame
	assert_almost(_p.head.rotation.x, 0.0005, 0.02, "a tiny mouse move keeps the level view (no snap)")
