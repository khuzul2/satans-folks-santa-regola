class_name MistPosts
extends AmbushStagingCapture
## P3-P: how far the player really sees in the thick ambush mist, measured in the rendered image (not from AmbushMist.visibility_m()).
##   python tools/gd.py capture mist_posts --out <dir> --size=1280x720 [--dists=3,5,6,8,10,13] [--lantern=1] [--strict=1]
## For each distance, a dark man-sized post (a capsule, 1.8 m, albedo 0.05) stands 15 degrees right of ahead and a dark ground slab 1.5 m to its
## right. The image is cut round both: contrast = Weber, |L(bg) - L(shape)| / L(bg) in display luma, against the fog beside them.
## Prints "[MIST] d=..", writes mist_posts.json next to report.json, and with --strict=1 fails when a distance is outside the band.

const POST_ALBEDO: Color = Color(0.05, 0.05, 0.055)
## Display-luma contrast (post against the fog beside it) the mist must give at each distance: [min, max].
## 6 m: a clear silhouette. 8 m: faint. 10 m and beyond: gone.
const BANDS: Dictionary = {
	3.0: Vector2(0.10, 1.0),
	5.0: Vector2(0.09, 1.0),
	6.0: Vector2(0.09, 1.0),
	8.0: Vector2(0.04, 0.13),
	10.0: Vector2(0.0, 0.09),
	13.0: Vector2(0.0, 0.045),
}
## The ground slab must still read at this distance.
const BEARING_RAD: float = 0.26
const GROUND_MIN: Dictionary = {3.0: 0.012, 5.0: 0.012, 6.0: 0.008}

var _rows: Array[Dictionary] = []


static func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


## Mean display luma of the pixels in `rect` (clipped to the image).
static func box_luma(img: Image, rect: Rect2i) -> float:
	var r: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if r.size.x <= 0 or r.size.y <= 0:
		return 0.0
	var sum: float = 0.0
	var n: int = 0
	for y: int in range(r.position.y, r.end.y, 2):
		for x: int in range(r.position.x, r.end.x, 2):
			sum += luma(img.get_pixel(x, y))
			n += 1
	return sum / float(maxi(n, 1))


## Contrast of the shape in `inner` against the ring of fog left and right of it (`off` pixels away).
static func contrast(img: Image, inner: Rect2i, off: int) -> Dictionary:
	var l_in: float = box_luma(img, inner)
	var l_l: float = box_luma(img, Rect2i(inner.position.x - off - inner.size.x, inner.position.y, inner.size.x, inner.size.y))
	var l_r: float = box_luma(img, Rect2i(inner.end.x + off, inner.position.y, inner.size.x, inner.size.y))
	var l_bg: float = 0.5 * (l_l + l_r)
	return {"shape": l_in, "bg": l_bg, "c": absf(l_bg - l_in) / maxf(l_bg, 0.02)}


func _run_shots() -> void:
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var dists: PackedStringArray = arg("dists", "3,5,6,8,10,13").split(",")
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = POST_ALBEDO
	mat.roughness = 0.9
	var slab_mat: StandardMaterial3D = StandardMaterial3D.new()
	slab_mat.albedo_color = POST_ALBEDO
	slab_mat.roughness = 0.9
	_p.set_look(0.0, 0.0)
	_p.set_lantern_lit(arg("lantern", "1") == "1")
	var fwd: Vector3 = -_p.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP)
	for k: String in ["mist_density", "mist_ground_density_x", "mist_emission", "mist_albedo_scale", "mist_noise_floor", "mist_extinction_k"]:
		if arg(k, "") != "":
			tuning.set(k, arg(k).to_float())          # tuning probes: --mist_density=0.3
	var mist: AmbushMist = AmbushMist.make(_arena, _p, tuning)
	var failed: bool = false
	for s: String in dists:
		var d: float = s.to_float()
		var post: MeshInstance3D = MeshInstance3D.new()
		var cm: CapsuleMesh = CapsuleMesh.new()
		cm.radius = 0.3
		cm.height = 1.8
		post.mesh = cm
		post.material_override = mat
		_arena.add_child(post)
		var space: PhysicsDirectSpaceState3D = _arena.get_world_3d().direct_space_state
		var foot: Vector3 = _p.global_position + (fwd * cos(BEARING_RAD) + right * sin(BEARING_RAD)) * d    # off to the right: the lantern and the sword stay out of the cut
		var g: Vector3 = WaveDirector.ground_at(space, foot)
		var gy: float = g.y if g != Vector3.INF else _p.global_position.y
		post.global_position = Vector3(foot.x, gy + 0.9, foot.z)
		var slab: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(1.2, 0.04, 1.2)
		slab.mesh = bm
		slab.material_override = slab_mat
		_arena.add_child(slab)
		slab.global_position = Vector3(foot.x, gy + 0.03, foot.z) + right * 0.0 - fwd * 0.0 + right * (1.4 + 0.1 * d)
		var row: Dictionary = {"d": d}
		for state: String in ["clear", "mist"]:
			mist.set_strength(1.0 if state == "mist" else 0.0)
			await _frames(70 if state == "mist" else 20)
			var img: Image = await capture_image("p%02d_%s" % [int(d), state], 6)
			var c: Vector2 = _p.camera.unproject_position(post.global_position)
			var top: Vector2 = _p.camera.unproject_position(post.global_position + Vector3(0, 0.55, 0))
			var half_h: int = maxi(int(absf(c.y - top.y)), 2)
			var half_w: int = maxi(int(half_h * 0.22), 2)
			var inner: Rect2i = Rect2i(int(c.x) - half_w, int(c.y) - half_h, half_w * 2, half_h)          # the upper half: the blade of the sword crosses the lower
			var pc: Dictionary = contrast(img, inner, half_w * 3)
			var pc_c: float = pc["c"]
			var pc_shape: float = pc["shape"]
			var pc_bg: float = pc["bg"]
			var sc: Vector2 = _p.camera.unproject_position(slab.global_position)
			var sx: int = maxi(int(half_h * 0.6), 3)
			var sy: int = maxi(int(half_h * 0.08), 2)
			var sin_r: Rect2i = Rect2i(int(sc.x) - sx / 2, int(sc.y) - sy / 2, sx, sy)
			var sbg: float = box_luma(img, Rect2i(sin_r.position.x, sin_r.position.y - sy * 3, sin_r.size.x, sy * 2))
			var gc: float = absf(sbg - box_luma(img, sin_r)) / maxf(sbg, 0.02)
			row[state] = {"post_c": snappedf(pc_c, 0.0001), "post_l": snappedf(pc_shape, 0.0001), "bg_l": snappedf(pc_bg, 0.0001), "ground_c": snappedf(gc, 0.0001)}
		var rc: Dictionary = row["clear"]
		var rm: Dictionary = row["mist"]
		var mc: float = rm["post_c"]
		var mg: float = rm["ground_c"]
		var cc: float = rc["post_c"]
		var mbg: float = rm["bg_l"]
		print("[MIST] d=%.0f post_c clear=%.3f mist=%.3f ground_c mist=%.3f (bg %.3f)" % [d, cc, mc, mg, mbg])
		_rows.append(row)
		post.queue_free()
		slab.queue_free()
		if BANDS.has(d):
			var band: Vector2 = BANDS[d]
			if mc < band.x or mc > band.y:
				print("[MIST] FAIL d=%.0f contrast %.3f outside %.3f..%.3f" % [d, mc, band.x, band.y])
				failed = true
		var gmin: float = GROUND_MIN.get(d, 0.0)
		if GROUND_MIN.has(d) and mg < gmin:
			print("[MIST] FAIL d=%.0f ground contrast %.3f under %.3f" % [d, mg, gmin])
			failed = true
	extra_report["mist_posts"] = _rows
	extra_report["model_visibility_m"] = snappedf(mist.visibility_m(), 0.01)
	print("[MIST] %s" % ("FAIL" if failed else "PASS"))
	if failed and arg("strict", "0") == "1":
		fail("mist visibility out of band")
