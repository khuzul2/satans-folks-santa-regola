extends TestCase
## WeaponDef.hit_box: what a blow strikes with does not follow the drawn model, but the two may not drift apart either.

const DIR: String = "res://content/weapons/"
const APART_M: float = 0.03


func test_every_hit_box_lies_on_its_model() -> void:
	var seen: int = 0
	for file: String in DirAccess.get_files_at(DIR):
		var w: WeaponDef = load(DIR + file) as WeaponDef if file.begins_with("wpn_") and file.ends_with(".tres") else null
		if w == null or w.model == null:
			continue
		seen += 1
		assert_true(w.hit_box.has_volume(), "%s has no hit box" % w.id)
		var model: Node3D = w.model.instantiate() as Node3D
		var drawn: AABB = WeaponTip._local_bounds(model, Transform3D.IDENTITY)
		model.free()
		var from: Vector3 = (drawn.position - w.hit_box.position).abs()
		var to: Vector3 = (drawn.end - w.hit_box.end).abs()
		var worst: float = maxf(from[from.max_axis_index()], to[to.max_axis_index()])
		assert_true(worst <= APART_M, "%s: the model ends %.1f cm from its hit box" % [w.id, worst * 100.0])
	assert_true(seen >= 5, "only %d weapons found" % seen)
