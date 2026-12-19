class_name StandInActor
extends Node3D
## A stand-in for an AI actor in combat tests and captures (M2-K): the receiver contract (defender_state, apply_hit), the
## execution contract (is_staggered, is_down, is_child, is_dead), head and torso HitZones and, when asked, the forged villager
## with a Dismemberment child. It does nothing by itself.

const GLB: String = "res://assets/forged/characters/en_villager/en_villager.glb"

var staggered: bool = false
var down: bool = false
var child: bool = false
var dead: bool = false
var health: float = 100.0
var hits: Array[HitInfo] = []
var results: Array[HitResult] = []
var dismemberment: Dismemberment
var body: Node


## Builds one under `parent` at `at`. `with_body`: the villager mesh and a Dismemberment node (needs the GLB).
static func spawn(parent: Node, at: Vector3, is_child_actor: bool = false, with_body: bool = true) -> StandInActor:
	var a: StandInActor = StandInActor.new()
	a.name = "StandIn"
	a.child = is_child_actor
	parent.add_child(a)
	a.global_position = at
	a._build(with_body)
	return a


func _build(with_body: bool) -> void:
	_zone(Enums.BodyPart.HEAD, 1.65, 0.2)
	_zone(Enums.BodyPart.TORSO, 1.15, 0.28)
	if not with_body:
		return
	body = (load(GLB) as PackedScene).instantiate()
	add_child(body)
	var mi: MeshInstance3D = _find_body(body)
	if mi != null:
		mi.material_override = SkinMaterial.make({})
	var def: ActorDef = ActorDef.new()
	def.id = &"npc_stand_in"
	def.age_group = Enums.AgeGroup.CHILD if child else Enums.AgeGroup.ADULT
	def.faction = Enums.Faction.VILLAGE
	dismemberment = Dismemberment.new()
	dismemberment.name = "Dismemberment"
	dismemberment.actor_def = def
	add_child(dismemberment)


func _find_body(n: Node) -> MeshInstance3D:
	var sk: Skeleton3D = n as Skeleton3D
	if sk != null:
		for c: Node in sk.get_children():
			var mi: MeshInstance3D = c as MeshInstance3D
			if mi != null and mi.skin != null:
				return mi
	for c: Node in n.get_children():
		var f: MeshInstance3D = _find_body(c)
		if f != null:
			return f
	return null


func _zone(part: Enums.BodyPart, height: float, radius: float) -> void:
	var z: HitZone = HitZone.new()
	z.part = part
	z.name = "Zone%d" % int(part)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = radius
	cap.height = radius * 2.6
	cs.shape = cap
	z.add_child(cs)
	z.position = Vector3(0.0, height, 0.0)
	add_child(z)


func defender_state() -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.health = health
	d.health_max = 100.0
	d.age_group = Enums.AgeGroup.CHILD if child else Enums.AgeGroup.ADULT
	return d


func apply_hit(info: HitInfo, result: HitResult) -> void:
	hits.append(info)
	results.append(result)
	health -= result.damage_dealt
	if result.killed:
		dead = true


func is_staggered() -> bool:
	return staggered


func is_down() -> bool:
	return down


func is_child() -> bool:
	return child


func is_dead() -> bool:
	return dead
