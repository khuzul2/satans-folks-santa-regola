extends Node
## Builds the dream village (DreamTownBuild) into its bake, and reads the sleepers' lid colours into their table. Run
## after the buildings, the terrain, content_src/world/pois.json or a villager's body changed (bake_village.sh does):
##   python tools/gd.py tool tools/world/bake_dream_town.tscn


func _ready() -> void:
	var started: int = Time.get_ticks_msec()
	var town: DreamTownBuild.Town = DreamTownBuild.build()
	var houses: int = town.houses.size()
	var err: Error = ResourceSaver.save(DreamTownBake.of(town), DreamTownBake.PATH, ResourceSaver.FLAG_COMPRESS)
	var lids: DreamLidColors = DreamLidColors.new()
	for body: StringName in DreamLidColors.bodies():
		var color: Color = DreamSleeper.body_lid_color(body)
		if color.a > 0.0:
			lids.colors[body] = color
	var lid_err: Error = ResourceSaver.save(lids, DreamLidColors.PATH)
	var ok: bool = err == OK and lid_err == OK and houses > 0
	print("[BAKE] dream town=%s houses=%d lids=%d bytes=%d ms=%d" % [ok, houses, lids.colors.size(),
			FileAccess.get_file_as_bytes(DreamTownBake.PATH).size(), Time.get_ticks_msec() - started])
	get_tree().quit(0 if ok else 1)

