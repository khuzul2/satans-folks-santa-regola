extends Node
## Cuts content/light/candle_wax.res from the built places (run after build_inn and bake_buildings):
##   python tools/gd.py tool tools/world/bake_candle_wax.tscn


func _ready() -> void:
	var t: LivingFlameTuning = load(LivingFlameTuning.PATH) as LivingFlameTuning
	var baked: CandleWaxPieces = CandleWaxPieces.new()
	baked.radius_m = t.wax_radius_m
	baked.fade_m = t.wax_fade_m
	var started: int = Time.get_ticks_msec()
	for path: String in t.candles:
		var place: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		baked.pieces[path] = Array(LivingFlames.wax_meshes(place, t.candles[path], t.wax_radius_m, t.wax_fade_m))
		baked.wicks[path] = t.candles[path]
		place.free()
	var err: Error = ResourceSaver.save(baked, CandleWaxPieces.PATH)
	print("[BUILD] candle wax: places=%d ms=%d err=%d" % [baked.pieces.size(), Time.get_ticks_msec() - started, err])
	get_tree().quit(0 if err == OK else 1)
