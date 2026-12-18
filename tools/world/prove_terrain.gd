extends Node
## Runs the M1-07 physics proofs on scenes/world/slice_world.tscn and quits.
## Run: python tools/gd.py tool res://tools/world/prove_terrain.tscn  (or Godot --headless directly)


func _ready() -> void:
	var prover: TerrainProver = TerrainProver.new()
	add_child(prover)
	if not prover.setup():
		print("[PROOF] FAIL setup")
		get_tree().quit(1)
		return
	await prover.wait_physics(5)
	var all_ok: bool = true
	var walk: Dictionary = await prover.walk_road()
	print("[PROOF] walk %s" % [walk])
	all_ok = all_ok and walk["ok"]
	var balls: Dictionary = await prover.ball_proof()
	print("[PROOF] balls %s" % [balls])
	all_ok = all_ok and balls["ok"]
	var edge: Dictionary = await prover.edge_proof()
	print("[PROOF] edge %s" % [edge])
	all_ok = all_ok and edge["ok"]
	prover.free()  # its world must not overlap the test terrain
	var test_prover: TerrainProver = TerrainProver.new()
	add_child(test_prover)
	var test_ok: bool = test_prover.setup(true)
	await test_prover.wait_physics(5)
	var test_balls: Dictionary = await test_prover.ball_proof()
	print("[PROOF] balls on test terrain (with test holes) %s" % [test_balls])
	all_ok = all_ok and test_ok and test_balls["ok"]
	print("[PROOF] done ok=%s" % all_ok)
	get_tree().quit(0 if all_ok else 1)
