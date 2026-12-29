class_name HouseShell
extends RefCounted
## The forged outside of a village house (tools/forge/houses): single stones, uneven plaster, hewn beams and boards, each surface with
## its own levels of detail. The bake lays it over the kit's house: of the kit only what one sees from inside stays, with the doors,
## the panes (set a little deeper) and all collision.

const DIR: String = "res://content_src/houses/"
const PANE_IN_M: float = 0.09           # PANE_IN in tools/forge/houses/build.py
const INNER_FACE_Z: float = -0.19       # a kit wall's inner plaster lies 0.2 behind its outer face, z = 0
## Pieces the shell replaces whole; of a window its glass stays.
const WHOLE: PackedStringArray = ["_corner-exterior-", "_window-shutters-", "_door-frame-", "_prop-chimney", "_window-wide-", "_window-thin-", "_roof-front-",
		"_overhang-roof-"]
## Of a tiled roof only the tiles go: the boards and rafters under them are still seen from below the eaves.
const ROOF: String = "_roof-round-tiles-"
const TILES: String = "mat_slate_roof"
const WALL: String = "_wall-"
const STONE_BOX: String = "mat_church_stone"
## The church is built of another kit: its walls, its gables and its buttresses. Its tower with door and frame stays, and so do its panes.
const CHURCH: String = "poi_church"
## A house may have its inside forged as well (tools/forge/houses/nave.py): drawn near it only, as its "Room". The part of this material is never
## seen: it is what of it casts a shadow, coarse.
const INSIDE_END: String = "_nave"
const SHADOW: String = "shadow"
const CHURCH_FLOOR: String = "_floor-uneven-brick"      # lies below the forged slabs, for its collision alone
const CHURCH_WHOLE: PackedStringArray = ["_roof-front-"]
const SMITHY: String = "poi_smith"
const SMITHY_FLOOR: String = "_floor-brick"             # likewise
const CHURCH_WALL: String = "-ruins_wall"
const BUTTRESS_BOX: String = "mat_ruin_stone"
const POST_BOX: String = "mat_timber"
## Of the square only the market cross is forged.
const SQUARE: String = "poi_square"
const MARKET_CROSS: String = "/market_cross"
## Of the churchyard the kit's fence, stones and column are, and the wood of the crosses; the earth round their feet stays.
const YARD: String = "poi_church__yard"
const YARD_WHOLE: PackedStringArray = ["_iron-fence-border", "_gravestone-", "_cross-column_"]
const YARD_CROSS: String = "/grave_cross_"
const CROSS_WOOD: PackedStringArray = ["mat_timber", "mat_house_wood"]

## One surface: arrays for ArrayMesh and its levels of detail.
class Part:
	extends RefCounted
	var material: String = ""
	var verts: PackedVector3Array
	var normals: PackedVector3Array
	var colors: PackedColorArray
	var marks: PackedVector2Array
	var uvs: PackedVector2Array
	var tangents: PackedFloat32Array
	var indices: PackedInt32Array
	var lods: Dictionary = {}

	func arrays() -> Array:
		var out: Array = []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = verts
		out[Mesh.ARRAY_NORMAL] = normals
		out[Mesh.ARRAY_COLOR] = colors
		out[Mesh.ARRAY_TEX_UV2] = marks
		if not uvs.is_empty():
			out[Mesh.ARRAY_TEX_UV] = uvs
			out[Mesh.ARRAY_TANGENT] = tangents
		out[Mesh.ARRAY_INDEX] = indices
		return out


var parts: Array[Part] = []
var id: String = ""


## The shell of a house, null where none is forged.
static func of(house: String) -> HouseShell:
	var path: String = DIR + house + ".shell"
	if not FileAccess.file_exists(path):
		return null
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	if raw.size() < 8:
		push_error("HouseShell: cannot read %s" % path)
		return null
	var start: int = 4 + raw.decode_u32(0)
	var head: Array = JSON.parse_string(raw.slice(4, start).get_string_from_utf8())
	var out: HouseShell = HouseShell.new()
	out.id = house
	for entry: Dictionary in head:
		out.parts.append(_part(entry, raw, start))
	return out


## The shell alone as one mesh, a surface for each part.
func mesh() -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for part: Part in parts:
		if part.material == SHADOW:
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.arrays(), [], part.lods)
		out.surface_set_material(out.get_surface_count() - 1, VillageBuilder.material(part.material))
	return out


## What casts the shadow of the shell where that is a part of its own, else null: places and triangles only.
func shadow_mesh() -> ArrayMesh:
	for part: Part in parts:
		if part.material != SHADOW:
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part.verts
		arrays[Mesh.ARRAY_INDEX] = part.indices
		var out: ArrayMesh = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(0, load(ShadowPieces.PLAIN[BaseMaterial3D.CULL_DISABLED]) as Material)
		return out
	return null


static func _bytes(entry: Dictionary, raw: PackedByteArray, start: int, name: String) -> PackedByteArray:
	var at: Dictionary = entry["at"]
	var place: Array = at[name]
	var from: float = place[0]
	var size: float = place[1]
	return raw.slice(start + int(from), start + int(from) + int(size))


static func _part(entry: Dictionary, raw: PackedByteArray, start: int) -> Part:
	var part: Part = Part.new()
	part.material = entry["material"]
	part.verts = _bytes(entry, raw, start, "p").to_vector3_array()
	part.normals = _bytes(entry, raw, start, "n").to_vector3_array()
	part.marks = _bytes(entry, raw, start, "mark").to_vector2_array()
	for tone: int in _bytes(entry, raw, start, "tone"):
		part.colors.append(Color8(tone, tone, tone))
	if entry["grain"]:
		part.uvs = _bytes(entry, raw, start, "uv").to_vector2_array()
		part.tangents = _bytes(entry, raw, start, "t").to_float32_array()
	part.indices = _bytes(entry, raw, start, "i0").to_int32_array()
	# Nothing may vanish from afar altogether: a level without triangles is left out.
	var edges: Array = entry["lod_edge"]
	for i: int in range(edges.size()):
		var edge: float = edges[i]
		var coarser: PackedInt32Array = _bytes(entry, raw, start, "i%d" % (i + 1)).to_int32_array()
		if not coarser.is_empty() and coarser.size() < part.indices.size():
			part.lods[edge] = coarser
	return part


## Whether the shell stands in the place of this whole mesh of the kit's house.
func replaces(mesh_node: MeshInstance3D, piece_path: String, mat: Material) -> bool:
	var name: String = mat.resource_path.get_file().get_basename()
	var box: BoxMesh = mesh_node.mesh as BoxMesh
	if id == SQUARE:
		return piece_path.contains(MARKET_CROSS)
	if id == YARD:
		for part: String in YARD_WHOLE:
			if piece_path.contains(part):
				return true
		return mesh_node.mesh.resource_path.contains(YARD_CROSS) and name in CROSS_WOOD     # it hangs in a body of its own, so the piece has no path
	if box != null:
		if name == BUTTRESS_BOX:
			return id == CHURCH and box.size.y > 3.5
		if name == POST_BOX:
			return box.size.x > 6.5 or box.size.y > 3.0                          # the smithy's open front
		return name == STONE_BOX and (box.size.x > 3.0 or box.size.y > 2.9)      # the plinth and the corners of brick
	if mat.resource_path.ends_with(VillageBuilder.GLASS):
		return false
	if piece_path.contains(ROOF):
		return name == TILES
	if id == CHURCH and piece_path.contains(CHURCH_FLOOR) or id == SMITHY and piece_path.contains(SMITHY_FLOOR):
		return true
	for part: String in CHURCH_WHOLE if id == CHURCH else WHOLE:
		if piece_path.contains(part):
			return true
	return false


## Whether a triangle of a wall piece belongs to its outside; `middle` in the piece's own frame.
func outside(piece_path: String, middle: Vector3) -> bool:
	return id != SQUARE and id != YARD and (piece_path.contains(WALL) or piece_path.contains(CHURCH_WALL)) and middle.z > INNER_FACE_Z


## How far this mesh moves within its piece: panes and glass sit deeper in a forged wall.
func shift(mat: Material) -> Vector3:
	if id == CHURCH or id == SQUARE or id == YARD:
		return Vector3.ZERO
	if mat.resource_path.ends_with("window_glow.tres") or mat.resource_path.ends_with(VillageBuilder.GLASS):
		return Vector3(0.0, 0.0, -PANE_IN_M)
	return Vector3.ZERO


## What a kit piece is drawn with: the wicks of the church's candles share the iron of its doors, one draw call less.
func material(mat: Material) -> Material:
	return VillageBuilder.material("mat_iron") if id == CHURCH and mat.resource_path.ends_with("/mat_black.tres") else mat
