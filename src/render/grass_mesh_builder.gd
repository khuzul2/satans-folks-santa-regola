class_name GrassMeshBuilder
extends RefCounted
## Bakes one patch of ground cover: a square of jittered clumps, each clump a handful of curved, tapered, multi-segment
## blades, optionally with seed-head strips and a flower. Pure geometry; shaders/grass.gdshader places it on the terrain.
##
## Vertex layout (read by grass.gdshader):
##   VERTEX   xz: offset from the blade base across the blade (metres, tapered), y: height fraction v 0..1
##   NORMAL   facing of the blade (xz), also its lean direction
##   UV       x: -1..1 across the blade, y: v;   UV2: blade base offset from the clump root (metres)
##   COLOR    r: blade random, g: part (0 blade, 0.5 seed head, 1 petal), b: lean 0..1, a: 1 for the central blade
##   CUSTOM0  xyz: clump root in the patch (metres), w: clump random 0..1

const PART_BLADE: float = 0.0
const PART_HEAD: float = 0.5
const PART_PETAL: float = 1.0
const PETAL_POINTS: int = 4


## Deterministic 0..1 hash (visual-only geometry: no RNG stream is touched).
static func hash01(n: float) -> float:
	var s: float = sin(n * 12.9898 + 78.233) * 43758.5453
	return s - floor(s)


## `variant` changes every clump position and blade, so neighbouring cells do not repeat.
static func build(patch_m: float, clumps_per_m2: float, blades: int, segments: int, width_scale: float, heads: int,
		flowers: int, half_width_m: float, clump_radius_m: float, variant: int) -> ArrayMesh:
	var grid: int = maxi(1, ceili(sqrt(patch_m * patch_m * clumps_per_m2)))
	var cell: float = patch_m / float(grid)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var custom: PackedFloat32Array = PackedFloat32Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for gz: int in range(grid):
		for gx: int in range(grid):
			var id: float = float(gz * grid + gx) + float(variant) * 7919.0
			var root: Vector3 = Vector3((float(gx) + hash01(id * 1.31)) * cell, 0.0, (float(gz) + hash01(id * 2.17)) * cell)
			var clump_seed: float = hash01(id * 3.77)
			var radius: float = clump_radius_m * width_scale
			for b: int in range(blades):
				var bid: float = id * 11.0 + float(b)
				var ang: float = hash01(bid * 1.7) * TAU
				var rad: float = radius * sqrt(hash01(bid * 2.9)) * (0.25 if b == 0 else 1.0)
				var base: Vector2 = Vector2(cos(ang), sin(ang)) * rad
				var yaw: float = hash01(bid * 4.1) * TAU
				if b > 0:
					# blades splay outward from the clump centre, with scatter
					yaw = ang + (hash01(bid * 5.3) - 0.5) * 2.2
				var facing: Vector2 = Vector2(cos(yaw), sin(yaw))
				var perp: Vector2 = Vector2(-facing.y, facing.x)
				var blade_rand: float = hash01(bid * 6.1)
				var lean: float = 0.12 if b == 0 else 0.15 + 1.0 * hash01(bid * 7.3)
				var w0: float = half_width_m * width_scale * (0.75 + 0.5 * hash01(bid * 8.9))
				var first: int = verts.size()
				for l: int in range(segments + 1):
					var v: float = float(l) / float(segments)
					var half: float = w0 * (1.0 - pow(v, 3.0)) * (1.0 - 0.25 * v)
					var tip: bool = l == segments
					var across: Array[float] = _across(tip)
					for side: float in across:
						var off: Vector2 = perp * half * side
						verts.append(Vector3(off.x, v, off.y))
						normals.append(Vector3(facing.x, 0.0, facing.y))
						colors.append(Color(blade_rand, PART_BLADE, lean, 1.0 if b == 0 else 0.0))
						uvs.append(Vector2(side, v))
						uv2s.append(base)
						custom.append_array(PackedFloat32Array([root.x, 0.0, root.z, clump_seed]))
				_strip_indices(indices, first, segments)
				if b < heads:
					_add_head(verts, normals, colors, uvs, uv2s, custom, indices, root, clump_seed, base, yaw, blade_rand,
							lean, w0)
				if b == 0 and flowers > 0:
					_add_flower(verts, normals, colors, uvs, uv2s, custom, indices, root, clump_seed, base, blade_rand,
							width_scale)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0), Vector3(patch_m + 2.0, 4.0, patch_m + 2.0))
	return mesh


## Triangles of a strip whose levels hold two vertices each, the last level one (the tip).
static func _strip_indices(indices: PackedInt32Array, first: int, segments: int) -> void:
	for l: int in range(segments):
		var a: int = first + l * 2
		if l == segments - 1:
			indices.append_array(PackedInt32Array([a, a + 1, a + 2]))
		else:
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))


## A seed head: a bulge on the top of the blade, two crossed strips. The shader collapses it onto the tip for species without.
static func _add_head(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, custom: PackedFloat32Array, indices: PackedInt32Array,
		root: Vector3, clump_seed: float, base: Vector2, yaw: float, blade_rand: float, lean: float, w0: float) -> void:
	var levels: Array[float] = [0.80, 0.91, 1.0]
	var widths: Array[float] = [0.35, 0.85, 0.0]
	for cross: int in range(1):
		var facing: Vector2 = Vector2(cos(yaw + float(cross) * PI * 0.5), sin(yaw + float(cross) * PI * 0.5))
		var perp: Vector2 = Vector2(-facing.y, facing.x)
		var first: int = verts.size()
		for l: int in range(levels.size()):
			var tip: bool = l == levels.size() - 1
			var across: Array[float] = _across(tip)
			for side: float in across:
				var off: Vector2 = perp * w0 * widths[l] * side
				verts.append(Vector3(off.x, levels[l], off.y))
				normals.append(Vector3(facing.x, 0.0, facing.y))
				colors.append(Color(blade_rand, PART_HEAD, lean, 0.0))
				uvs.append(Vector2(side, levels[l]))
				uv2s.append(base)
				custom.append_array(PackedFloat32Array([root.x, 0.0, root.z, clump_seed]))
		_strip_indices(indices, first, levels.size() - 1)


## A flower: a star of petals flat on top of the central stem (v = 1), centre vertex first.
static func _add_flower(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, custom: PackedFloat32Array, indices: PackedInt32Array,
		root: Vector3, clump_seed: float, base: Vector2, blade_rand: float, width_scale: float) -> void:
	var first: int = verts.size()
	var points: int = PETAL_POINTS * 2
	for p: int in range(points + 1):
		var centre: bool = p == points
		var ang: float = TAU * float(p) / float(points)
		var radius: float = 0.0 if centre else (0.034 if p % 2 == 0 else 0.014) * width_scale
		verts.append(Vector3(cos(ang) * radius, 1.0, sin(ang) * radius))
		normals.append(Vector3(0.0, 1.0, 0.0))
		colors.append(Color(blade_rand, PART_PETAL, 0.0, 1.0))
		uvs.append(Vector2(0.0 if centre else 1.0, 1.0))
		uv2s.append(base)
		custom.append_array(PackedFloat32Array([root.x, 0.0, root.z, clump_seed]))
	for p: int in range(points):
		indices.append_array(PackedInt32Array([first + points, first + p, first + (p + 1) % points]))


static func _across(tip: bool) -> Array[float]:
	var out: Array[float] = []
	if tip:
		out.append(0.0)
	else:
		out.append(-1.0)
		out.append(1.0)
	return out


## VIS-36: of the day mesh's turf cards, one in this many stays a flat four-corner card (see build_cover).
const DAY_FLAT_EVERY: int = 8


## The ground-cover level: one small card per clump, a four-triangle bowl (centre vertex plus four corners) so the leaves arch up
## at the rim. Vertex layout (read by grass_cover.gdshader): VERTEX.xz the corner (-1..1, centre 0), UV the atlas cell uv 0..1,
## COLOR.r card random, COLOR.g 1 for a sward card, CUSTOM0 xyz clump root in the patch, w clump random.
static func build_cover(patch_m: float, clumps_per_m2: float, variant: int, sward_share: float = 0.0,
		day: bool = false) -> ArrayMesh:
	var grid: int = maxi(1, ceili(sqrt(patch_m * patch_m * clumps_per_m2)))
	var cell: float = patch_m / float(grid)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var custom: PackedFloat32Array = PackedFloat32Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var corners: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
	var sward_cards: int = 0
	for gz: int in range(grid):
		for gx: int in range(grid):
			var id: float = float(gz * grid + gx) + float(variant) * 6151.0
			var root: Vector3 = Vector3((float(gx) + hash01(id * 1.31)) * cell, 0.0, (float(gz) + hash01(id * 2.17)) * cell)
			var clump_seed: float = hash01(id * 3.77)
			var rnd: float = hash01(id * 5.9)
			var first: int = verts.size()
			var all_pts: Array[Vector2] = [Vector2.ZERO]
			all_pts.append_array(corners)
			for c: Vector2 in all_pts:
				verts.append(Vector3(c.x, 0.0, c.y))
				normals.append(Vector3(0.0, 1.0, 0.0))
				colors.append(Color(rnd, 0.0, 0.0, 1.0))
				uvs.append(c * 0.5 + Vector2(0.5, 0.5))
				custom.append_array(PackedFloat32Array([root.x, 0.0, root.z, clump_seed]))
			for k: int in range(4):
				indices.append_array(PackedInt32Array([first, first + 1 + k, first + 1 + (k + 1) % 4]))
			# a few clumps also carry one big flat sward card (COLOR.g = 1; the shader sizes, thins and tints it)
			if hash01(id * 9.1) < sward_share:
				# VIS-36: by day the card has a middle vertex, so it bends over a ridge that would otherwise cut a straight edge
				# into the turf (COLOR.b = 1); every DAY_FLAT_EVERY-th stays flat, which keeps the day mesh inside the triangle
				# budget. The night mesh holds the four-corner card as approved. One mesh or the other is drawn, never both.
				var fan: bool = day and sward_cards % DAY_FLAT_EVERY != 0
				sward_cards += 1
				var sfirst: int = verts.size()
				var card: Array[Vector2] = []
				if fan:
					card.append(Vector2.ZERO)
				card.append_array(corners)
				for c: Vector2 in card:
					verts.append(Vector3(c.x, 0.0, c.y))
					normals.append(Vector3(0.0, 1.0, 0.0))
					colors.append(Color(rnd, 1.0, 1.0 if day else 0.0, 1.0))
					uvs.append(c * 0.5 + Vector2(0.5, 0.5))
					custom.append_array(PackedFloat32Array([root.x, 0.0, root.z, clump_seed]))
				if fan:
					for k: int in range(4):
						indices.append_array(PackedInt32Array([sfirst, sfirst + 1 + k, sfirst + 1 + (k + 1) % 4]))
				else:
					indices.append_array(PackedInt32Array([sfirst, sfirst + 1, sfirst + 2, sfirst, sfirst + 2, sfirst + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0), Vector3(patch_m + 2.0, 4.0, patch_m + 2.0))
	return mesh
