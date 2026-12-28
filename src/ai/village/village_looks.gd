class_name VillageLooks
extends Resource
## Who wears which film body in the village: the wardrobe (faces and dyes by sex and stage of life), each grown person's sex, stage and,
## for who has their own, body; and each child's sex, with a body by sex and age (they are not of the wardrobe; they have dyes of their own, and are never cut). Written by tools/village/build_people.py from content_src/village/people.json. The director deals faces and
## dyes by the valley's seed (VillageDirector._dress); nothing of it is saved.

const PATH: String = "res://content/rules/village_looks.tres"
const SCENES: String = "res://scenes/actors/%s.tscn"
const MATERIALS: String = "res://assets/forged/materials/characters/mat_%s%s_skin.tres"
const WATCH_BODY: StringName = &"en_folk_watch"
const WATCH_SCENE: String = "en_folk_watchman"       # the watchman's scene (lantern and bell on the hips) round the watch's body
const CHILD_INDEX: int = 1000                        # ...of the children's looks, clear of the wardrobe's
const CHILD_DYE_STEP: int = 100                      # ...and between two dyes of one child body
const HEAD_REF_M: float = 1.6                        # the head bone of the body the archetypes were tuned on (en_villager)

@export var wardrobe: Dictionary = {}                # family -> {"faces": [body ids, the first owns the textures], "dyes": ["", ...]}
@export var people: Dictionary = {}                  # actor id -> {"sex", "stage", "wears": body id or "", and with "wears" maybe "dye" and "dye_of": whose cloth it shares}
@export var child_bodies: Dictionary = {}            # sex -> [body of 3 to 6, of 7 to 12, of 13 to 16]
@export var child_sex: Dictionary = {}               # child actor id -> "m"/"f"
@export var child_dyes: Dictionary = {}              # child body id -> ["", dye, ...]

## One look: a body (face) and a dye of its clothes.
class Look:
	var body: StringName
	var dye: StringName
	var owner: StringName                            # whose textures and materials the face wears
	var index: int = 0
	var _dyed: Material = null

	func key() -> StringName:
		return StringName("%s/%s" % [body, dye])

	func scene() -> PackedScene:
		return load(SCENES % (WATCH_SCENE if body == WATCH_BODY else String(body))) as PackedScene

	## Held here, not by its wearers alone: a body made and thrown away between two pictures (VillageDirector._prewarm) would else
	## take the last hold on its dye along, and the renderer, which still lists it, says 'Parameter "material" is null'.
	func material() -> Material:
		if _dyed == null and dye != &"":
			_dyed = load(MATERIALS % [owner, "_" + dye]) as Material
		return _dyed


var _all: Array[Look] = []
var _by_family: Dictionary = {}                      # family -> Array[Look]
var _fixed: Dictionary = {}                          # "body/dye" -> Look
static var _sizes: Dictionary[StringName, Vector2] = {}


static func load_default() -> VillageLooks:
	return load(PATH) as VillageLooks


func sex_of(id: StringName) -> String:
	var row: Dictionary = people.get(String(id), {})
	return row.get("sex", "")


## The family of faces and dyes of this person; &"" for who has a body of their own.
func family_of(id: StringName) -> StringName:
	var row: Dictionary = people.get(String(id), {})
	if row.is_empty() or str(row.get("wears", "")) != "":
		return &""
	return StringName("%s_%s" % [row["sex"], row["stage"]])


## The looks this person can be given: their family's, or their own body alone. Empty for who is not in the wardrobe.
func looks_for(id: StringName) -> Array:
	_index()
	var row: Dictionary = people.get(String(id), {})
	if row.is_empty():
		return []
	var wears: StringName = StringName(str(row.get("wears", "")))
	if wears != &"":
		return [_fixed[_key_of(row)]]
	return _by_family.get(family_of(id), [])


## The body of a child of this age: `band` 0 the little ones, 1 the middle, 2 the big ones; null for who is not listed.
func child_look(id: StringName, band: int) -> Look:
	var sex: String = child_sex.get(String(id), "")
	if sex == "":
		return null
	var bodies: Array = child_bodies[sex]
	var look: Look = Look.new()
	look.body = StringName(str(bodies[band]))
	look.dye = &""
	look.owner = look.body
	look.index = CHILD_INDEX + band * 2 + (1 if sex == "f" else 0)
	return look


## The dyes a child's body comes in ("" is undyed), in a fixed order.
func dyes_of_child(body: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for dye: String in child_dyes.get(String(body), [""]):
		out.append(StringName(dye))
	return out


## A child's look in one of its body's dyes: a look of its own number.
static func child_dyed(plain: Look, dye: StringName, nth: int) -> Look:
	var look: Look = Look.new()
	look.body = plain.body
	look.dye = dye
	look.owner = plain.owner
	look.index = plain.index + CHILD_DYE_STEP * nth
	return look


## Every grown look of the village, in a fixed order: a person's `index` is their place in it.
func all_looks() -> Array[Look]:
	_index()
	return _all


func _index() -> void:
	if not _all.is_empty():
		return
	var families: Array = wardrobe.keys()
	families.sort()
	for family: String in families:
		var row: Dictionary = wardrobe[family]
		var made: Array[Look] = []
		var faces: Array = row["faces"]
		var dyes: Array = row["dyes"]
		for face: String in faces:
			for dye: String in dyes:
				made.append(_add(StringName(face), StringName(dye), StringName(str(faces[0]))))
		_by_family[StringName(family)] = made
	var ids: Array = people.keys()
	ids.sort()
	for id: String in ids:
		var row: Dictionary = people[id]
		var wears: StringName = StringName(str(row.get("wears", "")))
		var key: StringName = _key_of(row)
		if wears != &"" and not _fixed.has(key):
			_fixed[key] = _add(wears, StringName(str(row.get("dye", ""))), StringName(str(row.get("dye_of", wears))))


func _key_of(row: Dictionary) -> StringName:
	return StringName("%s/%s" % [row.get("wears", ""), row.get("dye", "")])


func _add(body: StringName, dye: StringName, owner: StringName) -> Look:
	var look: Look = Look.new()
	look.body = body
	look.dye = dye
	look.owner = owner
	look.index = _all.size()
	_all.append(look)
	return look


## x: the scale of the body's skeleton, which is the share of the library's bone lengths it has (its stride); y: the height of its head
## bone in metres. Read once per body from its model.
static func size_of(body: StringName) -> Vector2:
	if not _sizes.has(body):
		var root: Node3D = (load("res://assets/forged/characters/%s/%s.glb" % [body, body]) as PackedScene).instantiate() as Node3D
		var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var scale: float = sk.transform.basis.get_scale().y
		var parent: Node3D = sk.get_parent() as Node3D
		while parent != null and parent != root:
			scale *= parent.transform.basis.get_scale().y
			parent = parent.get_parent() as Node3D
		_sizes[body] = Vector2(scale, sk.get_bone_global_rest(sk.find_bone("Head")).origin.y * scale)
		root.free()
	return _sizes[body]


## The dye put on the body mesh of a model (the light mesh and the cut body keep it: it sits on the instance).
static func dye(model: Node, material: Material) -> void:
	if material == null:
		return
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.skin != null:
			mi.set_surface_override_material(0, material)
