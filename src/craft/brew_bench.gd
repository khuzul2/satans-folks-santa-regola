class_name BrewBench
extends Interactable
## A bench to brew at (game-design.md 9.1): the work table of the rented room and the table in the herbalist's house. VillageWatch
## places both with `place_all`, as it does the wash spots. The node's frame is the bench's: its origin on the table's top at the
## middle of the work, +Z to whoever brews. Using it is StateBrew's, which asks `pending` which bench is meant.

const INN_POI: StringName = &"poi_inn"
const HERBALIST_POI: StringName = &"poi_herbalist"
const PROMPT: StringName = &"PROMPT_BREW"
const LEAF_PROMPT: StringName = &"PROMPT_TAKE_LEAF"
const INN_NAME: StringName = &"BrewBenchInn"
const HERBALIST_NAME: StringName = &"BrewBenchHerbalist"
const LEAF_SCENE: String = "recipe_leaf"
const LEAF_TEACHES: Array[StringName] = [&"rec_silver_wax", &"rec_poultice"]

static var pending: BrewBench = null

var view: BrewViewTuning
var things: BrewThings
var session: BrewSession
var leaf: Interactable                      # only on the inn's bench
var _left_frame: int = -10


static func make(bench_name: StringName, with_leaf: bool) -> BrewBench:
	var b: BrewBench = BrewBench.new()
	b.name = String(bench_name)
	b.view = load(BrewViewTuning.PATH) as BrewViewTuning
	b.prompt_key = PROMPT
	_box(b, b.view.reach_size)
	b.things = BrewThings.new()
	b.things.name = "Things"
	b.add_child(b.things)
	b.things.setup(b.view)
	b.condition = b._offered
	b.interacted.connect(b._use)
	if with_leaf:
		b._make_leaf()
	return b


static func place_all(loader: PlaceLoader) -> void:
	var view_of: BrewViewTuning = load(BrewViewTuning.PATH) as BrewViewTuning
	_place(loader.place(INN_POI), INN_NAME, true, view_of.inn_at, view_of.inn_yaw_deg)
	_place(loader.place(HERBALIST_POI), HERBALIST_NAME, false, view_of.herbalist_at, view_of.herbalist_yaw_deg)


static func _place(poi: Node3D, bench_name: StringName, with_leaf: bool, at: Vector3, yaw_deg: float) -> void:
	if poi == null or poi.get_node_or_null(String(bench_name)) != null:
		return
	var b: BrewBench = make(bench_name, with_leaf)
	b.position = at
	b.rotation.y = deg_to_rad(yaw_deg)
	poi.add_child(b)


static func _box(area: Area3D, size: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = Vector3(0.0, size.y * 0.5, 0.0)
	area.add_child(shape)


func _offered(actor: Node) -> bool:
	var p: Player = actor as Player
	return p != null and p.state_id != PlayerFsm.Id.BREW and Engine.get_physics_frames() > _left_frame + 1


func _use(actor: Node) -> void:
	var p: Player = actor as Player
	if p == null:
		return
	pending = self
	p.request_state(PlayerFsm.Id.BREW)
	pending = null


## StateBrew is entered at this bench.
func begin(p: Player) -> BrewSession:
	if is_instance_valid(session):
		session.close_now()
	session = BrewSession.new()
	session.name = "Session"
	add_child(session)
	session.setup(self, p, view)
	return session


func left() -> void:
	_left_frame = Engine.get_physics_frames()


## The stained leaf: there until it is taken, which teaches its two formulas.
func _make_leaf() -> void:
	leaf = Interactable.new()
	leaf.name = "Leaf"
	leaf.prompt_key = LEAF_PROMPT
	leaf.position = view.leaf_at
	leaf.rotation.y = deg_to_rad(view.leaf_yaw_deg)
	_box(leaf, view.leaf_reach_size)
	var paper: Node3D = BrewThings.scene(LEAF_SCENE)
	if paper != null:
		leaf.add_child(paper)
	leaf.interacted.connect(take_leaf)
	add_child(leaf)
	_show_leaf()


func take_leaf(_actor: Node = null) -> void:
	for id: StringName in LEAF_TEACHES:
		Craft.learn(id)
	_show_leaf()
	Audio.play_cue(&"cue_brew_leaf", global_position if is_inside_tree() else Vector3.INF)


func leaf_taken() -> bool:
	return LEAF_TEACHES.all(func(id: StringName) -> bool: return Craft.known().has(id))


func _show_leaf() -> void:
	var there: bool = not leaf_taken()
	leaf.visible = there
	leaf.enabled = there
	leaf.collision_layer = Layers.INTERACT if there else 0


func _process(_delta: float) -> void:
	if leaf != null and leaf.visible == leaf_taken():       # a save loaded, another run begun
		_show_leaf()
