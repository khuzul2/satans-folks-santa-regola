extends TestCase
## PM1-R2-T: the village basin has relief (banks, plot steps, hollows) yet the well and the building pads keep their
## levels (road grades: python tools/world/road_grades.py).

const FEET_PATH: String = "res://content_src/world/footprints.json"
const POIS_PATH: String = "res://content_src/world/pois.json"


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Dictionary = parsed
	return out


func test_well_is_the_origin() -> void:
	assert_almost(HeightField.shared().height_at(0.0, 0.0), 0.0, 0.001)


func test_village_basin_is_not_a_flat_meadow() -> void:
	var field: HeightField = HeightField.shared()
	var lo: float = 1000.0
	var hi: float = -1000.0
	var steep: int = 0
	var total: int = 0
	# Ring of open ground 60..110 m round the square, east and west of the road (the south side falls by design).
	for ix: int in range(-110, 111, 2):
		for iz: int in range(-20, 90, 2):
			var r: float = Vector2(float(ix), float(iz)).length()
			if r < 60.0 or r > 110.0 or absf(float(ix)) < 12.0:
				continue
			var h: float = field.height_at(float(ix), float(iz))
			var hx: float = field.height_at(float(ix) + 2.0, float(iz))
			var hz: float = field.height_at(float(ix), float(iz) + 2.0)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			total += 1
			if maxf(absf(hx - h), absf(hz - h)) / 2.0 > 0.15:
				steep += 1
	assert_true(total > 100, "sampled the ring (%d)" % total)
	assert_true(float(steep) / float(total) > 0.10, "banks and steps: %.0f%% of the ring is steeper than 15%%" % (100.0 * steep / total))


func test_building_pads_stay_level() -> void:
	var field: HeightField = HeightField.shared()
	var feet: Dictionary = _json(FEET_PATH)["feet"]
	var pois: Array = _json(POIS_PATH)["pois"]
	var checked: int = 0
	for entry: Dictionary in pois:
		var pid: String = entry["id"]
		if not feet.has(pid) or pid == "poi_square" or pid == "poi_crossroads" or pid == "poi_church":
			continue
		var foot: Dictionary = feet[pid]
		var yaw_deg: float = entry.get("yaw", 0.0)
		var yaw: float = deg_to_rad(yaw_deg)
		var px: float = entry["x"]
		var pz: float = entry["z"]
		var lo: float = 1000.0
		var hi: float = -1000.0
		var x0: float = foot["x0"]
		var x1: float = foot["x1"]
		var z0: float = foot["z0"]
		var z1: float = foot["z1"]
		for u: float in [x0 + 0.5, (x0 + x1) * 0.5, x1 - 0.5]:
			for v: float in [z0 + 0.5, (z0 + z1) * 0.5, z1 - 0.5]:
				var wx: float = px + u * cos(yaw) + v * sin(yaw)
				var wz: float = pz - u * sin(yaw) + v * cos(yaw)
				var h: float = field.height_at(wx, wz)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		assert_true(hi - lo < 0.15, "%s: the pad is level (%.2f m)" % [pid, hi - lo])
		checked += 1
	assert_true(checked >= 10, "checked the pads (%d)" % checked)

