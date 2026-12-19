extends Node
## Prints every IndoorZone box of every POI scene in the POI's local frame (x east of the door, z towards the lane, building at -z):
## "[ZONE] poi cx cz hx hz yaw". Used to check the authored footprints of tools/world/author_dressing.py against the real interiors.
## It also writes content_src/world/out/doors.json: {poi: [[x, z], ...]}, the door leaves in the same frame (author_dressing.py keeps solid dressing clear of them).
## Run: python tools/gd.py tool res://tools/world/report_zones.tscn


func _ready() -> void:
	var doors: Dictionary = {}
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/pois.json"))
	for entry: Variant in JsonUtil.get_array(data, "pois"):
		var poi: Dictionary = entry
		var id: String = JsonUtil.get_string(poi, "id")
		var path: String = "res://scenes/world/poi/%s.tscn" % id
		if not ResourceLoader.exists(path):
			continue
		var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		add_child(node)
		for z: Node in node.find_children("*", "IndoorZone", true, false):
			for c: Node in z.get_children():
				var cs: CollisionShape3D = c as CollisionShape3D
				if cs == null:
					continue
				var box: BoxShape3D = cs.shape as BoxShape3D
				if box == null:
					continue
				var xf: Transform3D = node.global_transform.affine_inverse() * cs.global_transform
				var hx: float = box.size.x * xf.basis.x.length() * 0.5
				var hz: float = box.size.z * xf.basis.z.length() * 0.5
				print("[ZONE] %s cx=%.2f cz=%.2f hx=%.2f hz=%.2f yaw=%.1f" % [id, xf.origin.x, xf.origin.z, hx, hz, rad_to_deg(atan2(-xf.basis.x.z, xf.basis.x.x))])
		for d: Node in node.find_children("door_*", "Node3D", true, false):
			var d3: Node3D = d as Node3D
			if d3 == null or d3.get_script() == null:
				continue
			var rel: Vector3 = (node.global_transform.affine_inverse() * d3.global_transform).origin
			var list: Array = doors.get(id, [])
			list.append([snappedf(rel.x, 0.01), snappedf(rel.z, 0.01)])
			doors[id] = list
			print("[DOOR] %s %s x=%.2f z=%.2f" % [id, d3.name, rel.x, rel.z])
		node.queue_free()
	var f: FileAccess = FileAccess.open("res://content_src/world/out/doors.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"doors": doors}))
	f.close()
	get_tree().quit(0)
