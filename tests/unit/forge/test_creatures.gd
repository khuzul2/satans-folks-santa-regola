extends TestCase
## M2-16: forged creatures load, carry their clips with the documented loop flags, and stay inside the budgets.

const IDS: Array[String] = ["en_wolf", "en_dog", "en_dog_grey", "en_dog_dark", "en_hen", "en_crow", "en_goat", "en_sheep"]
const NEEDED: Dictionary[String, Array] = {
	"en_wolf": ["Idle", "Walk", "Run", "Attack", "Hit", "Death"],
	"en_dog": ["Idle", "Walk", "Run", "Attack", "Hit", "Death"],
	"en_hen": ["Idle", "Peck", "Walk", "Flutter"],
	"en_crow": ["Idle", "Hop", "Takeoff", "Fly"],
	"en_goat": ["Idle", "Idle_Look", "Eat", "Eat_Walk", "Walk", "Trot", "Run", "LieDown", "Lie", "GetUp", "Bleat", "Hit", "Death"],
	"en_sheep": ["Idle", "Idle_Look", "Eat", "Eat_Walk", "Walk", "Trot", "Run", "LieDown", "Lie", "GetUp", "Bleat", "Hit", "Death"],
}


func _player(root: Node) -> AnimationPlayer:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		var found: AnimationPlayer = current as AnimationPlayer
		if found != null:
			return found
		for child: Node in current.get_children():
			todo.append(child)
	return null


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Dictionary = parsed
	return out


func _clips_doc(id: String) -> Dictionary:
	return _json("res://scenes/props/creatures/%s.clips.json" % id)


func _sub(d: Dictionary, key: String) -> Dictionary:
	var out: Dictionary = d[key]
	return out


func _num(d: Dictionary, key: String) -> float:
	var out: float = d[key]
	return out


func test_scenes_have_clips_with_documented_lengths_and_loops() -> void:
	for id: String in IDS:
		var packed: PackedScene = load("res://scenes/props/creatures/%s.tscn" % id) as PackedScene
		assert_true(packed != null, id + " scene loads")
		var node: Node = packed.instantiate()
		var player: AnimationPlayer = _player(node)
		assert_true(player != null, id + " has an AnimationPlayer")
		var doc: Dictionary = _clips_doc(id)
		var clips: Dictionary = _sub(doc, "clips")
		var key: String = "en_dog" if id.begins_with("en_dog") else id
		for clip: String in NEEDED[key]:
			assert_true(player.has_animation(clip), "%s has %s" % [id, clip])
		for clip: String in clips:
			var anim: Animation = player.get_animation(clip)
			var entry: Dictionary = _sub(clips, clip)
			assert_true(absf(anim.length - _num(entry, "length_s")) < 0.06, "%s %s length %s vs %s" % [id, clip, anim.length, entry["length_s"]])
			var looped: bool = entry["loop"]
			assert_eq(anim.loop_mode != Animation.LOOP_NONE, looped, "%s %s loop flag" % [id, clip])
		node.free()


func test_wolf_bite_window_is_documented_inside_the_clip() -> void:
	var clips: Dictionary = _sub(_clips_doc("en_wolf"), "clips")
	var attack: Dictionary = _sub(clips, "Attack")
	var hit: Dictionary = _sub(attack, "hit")
	var windup: float = _num(hit, "windup_s")
	var active: float = _num(hit, "active_s")
	assert_true(windup > 0.05 and active > 0.03, "windup and active are real durations")
	assert_true(windup + active < _num(attack, "length_s"), "the bite ends before the clip does")


func test_reports_stay_inside_budget_and_size() -> void:
	for id: String in IDS:
		var rep: Dictionary = _json("res://assets/forged/creatures/%s.json" % id)
		var tris: int = rep["triangles"]
		var budget: int = rep["budget_triangles"]
		assert_true(tris <= budget, id + " triangles within budget")
		var bounds: Dictionary = _sub(rep, "bounds")
		var size: Array = bounds["size"]
		var height: float = size[1]
		assert_true(height < 1.2 and height > 0.25, id + " height in metres")
