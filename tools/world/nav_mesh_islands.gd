class_name NavMeshIslands
extends Node
## Lists the connected groups of polygons inside each chunk navigation mesh (edges shared by vertex index), so a split
## inside one baked mesh is visible (PM1-R2-T). Run: python tools/gd.py tool res://tools/world/nav_mesh_islands.tscn

func _ready() -> void:
	for key: Vector2i in TerrainConsts.slice_chunks():
		var mesh: NavigationMesh = load(ChunkNav.nav_path(key.x, key.y)) as NavigationMesh
		var verts: PackedVector3Array = mesh.get_vertices()
		var n: int = mesh.get_polygon_count()
		var parent: Array[int] = []
		for i: int in range(n):
			parent.append(i)
		var edges: Dictionary = {}
		for p: int in range(n):
			var poly: PackedInt32Array = mesh.get_polygon(p)
			for k: int in range(poly.size()):
				var a: int = poly[k]
				var b: int = poly[(k + 1) % poly.size()]
				var ek: Vector2i = Vector2i(mini(a, b), maxi(a, b))
				if edges.has(ek):
					var r1: int = _find(parent, p)
					var other: int = edges[ek]
					var r2: int = _find(parent, other)
					if r1 != r2:
						parent[r1] = r2
				else:
					edges[ek] = p
		var groups: Dictionary = {}
		for p: int in range(n):
			var r: int = _find(parent, p)
			if not groups.has(r):
				var fresh: Array[int] = []
				groups[r] = fresh
			var lst: Array[int] = groups[r]
			lst.append(p)
		if groups.size() > 1:
			var origin: Vector3 = TerrainConsts.chunk_origin(key.x, key.y)
			for r: int in groups:
				var members: Array[int] = groups[r]
				var lo: Vector2 = Vector2(1e9, 1e9)
				var hi: Vector2 = Vector2(-1e9, -1e9)
				for p2: int in members:
					for idx: int in mesh.get_polygon(p2):
						var v: Vector3 = verts[idx]
						lo = Vector2(minf(lo.x, v.x + origin.x), minf(lo.y, v.z + origin.z))
						hi = Vector2(maxf(hi.x, v.x + origin.x), maxf(hi.y, v.z + origin.z))
				print("[ISLAND] c_%d_%d polys=%d bounds x %.1f..%.1f z %.1f..%.1f" % [key.x, key.y, members.size(), lo.x, hi.x, lo.y, hi.y])
	print("[ISLAND] done")
	get_tree().quit(0)


func _find(parent: Array[int], i: int) -> int:
	var r: int = i
	while parent[r] != r:
		r = parent[r]
	var c: int = i
	while parent[c] != r:
		var nx: int = parent[c]
		parent[c] = r
		c = nx
	return r
