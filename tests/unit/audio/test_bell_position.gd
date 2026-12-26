extends TestCase
## The church bell sounds where it hangs: in the bell chamber of the tower, not in the middle of the church.

const TOWER_REPORT: String = "res://assets/forged/props/bell_tower.json"
const POIS: String = "res://content_src/world/pois.json"
const CHURCH: String = "res://content_src/buildings/poi_church.tscn"


func test_the_bell_sounds_from_the_bell_of_the_tower() -> void:
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TOWER_REPORT))
	var bell: Vector3 = JsonUtil.get_vec3(JsonUtil.get_dict(made, "markers"), "bell")
	var church: Node3D = (load(CHURCH) as PackedScene).instantiate() as Node3D
	var tower: Node3D = church.find_child("extra_bell_tower*", true, false) as Node3D
	assert_not_null(tower, "the church has its bell tower")
	var local: Vector3 = tower.transform * bell
	church.free()
	var at: Vector3 = Vector3.INF
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		if JsonUtil.get_string(poi, "id") == "poi_church":
			var x: float = JsonUtil.get_float(poi, "x")
			var z: float = JsonUtil.get_float(poi, "z")
			at = Vector3(x, HeightField.load_default().height_at(x, z), z) \
					+ Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * local
	var tuning: AudioTuning = load("res://content/audio/audio_tuning.tres") as AudioTuning
	assert_true(tuning.bell_position.distance_to(at) < 0.5, "bell at %s, sound at %s" % [at, tuning.bell_position])
