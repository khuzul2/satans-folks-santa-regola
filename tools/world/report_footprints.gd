extends Node
## Reports, for every POI scene, the footprint of its meshes and the terrain height spread under it.
## Run: python tools/gd.py tool res://tools/world/report_footprints.tscn

const POIS_PATH: String = "res://content_src/world/pois.json"
const OUT_PATH: String = "res://content_src/world/footprints.json"


func _ready() -> void:
	var field: HeightField = HeightField.load_default()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	var pois: Array = data["pois"]
	var feet: Dictionary = {}
	for entry: Variant in pois:
		var poi: Dictionary = entry
		var id: String = poi["id"]
		var path: String = "res://scenes/world/poi/%s.tscn" % id
		var x: float = poi["x"]
		var z: float = poi["z"]
		var h0: float = field.height_at(x, z)
		if not ResourceLoader.exists(path):
			print("[FOOT] %s no scene h=%.2f" % [id, h0])
			continue
		var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		add_child(node)
		var yaw: float = deg_to_rad(JsonUtil.get_float(poi, "yaw"))
		node.rotation.y = yaw
		var lo: Vector2 = Vector2(1e9, 1e9)
		var hi: Vector2 = Vector2(-1e9, -1e9)
		var miny: float = 1e9
		for child: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = child as MeshInstance3D
			if mi.mesh == null:
				continue
			var aabb: AABB = mi.mesh.get_aabb()
			var rel: Transform3D = node.global_transform.affine_inverse() * mi.global_transform
			for cx: int in range(2):
				for cy: int in range(2):
					for cz: int in range(2):
						var p: Vector3 = rel * (aabb.position + aabb.size * Vector3(cx, cy, cz))
						lo.x = minf(lo.x, p.x)
						lo.y = minf(lo.y, p.z)
						hi.x = maxf(hi.x, p.x)
						hi.y = maxf(hi.y, p.z)
						miny = minf(miny, p.y)
		var hmin: float = 1e9
		var hmax: float = -1e9
		var steps: int = 8
		for a: int in range(steps + 1):
			for b: int in range(steps + 1):
				var local: Vector3 = Vector3(lerpf(lo.x, hi.x, a / float(steps)), 0.0, lerpf(lo.y, hi.y, b / float(steps)))
				var w: Vector3 = Basis(Vector3.UP, yaw) * local
				var h: float = field.height_at(x + w.x, z + w.z)
				hmin = minf(hmin, h)
				hmax = maxf(hmax, h)
		if hi.x > lo.x:
			feet[id] = {"x0": snappedf(lo.x, 0.1), "x1": snappedf(hi.x, 0.1), "z0": snappedf(lo.y, 0.1), "z1": snappedf(hi.y, 0.1)}
		print("[FOOT] %s h=%.2f foot=[%.1f..%.1f]x[%.1f..%.1f] miny=%.2f under: min %+.2f max %+.2f" % [id, h0, lo.x, hi.x, lo.y, hi.y, miny, hmin - h0, hmax - h0])
		node.free()
	var out: FileAccess = FileAccess.open(OUT_PATH, FileAccess.WRITE)
	out.store_string(JSON.stringify({"_comment": "Footprint of every POI scene in its local frame (x0, x1, z0, z1), written by tools/world/report_footprints.tscn; height_base.py pads the ground under them.", "feet": feet}, " "))
	out.close()
	get_tree().quit(0)
