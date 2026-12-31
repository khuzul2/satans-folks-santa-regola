class_name CombatActor
extends CharacterBody3D
## An enemy (M2-07, M2-08): a CharacterBody3D with a body from the forge, hit zones on its bones, an AnimationTree, a
## Perception, a Brain and the receiver contract of combat (`defender_state`, `apply_hit`, `is_behind`). Which enemy it
## is comes from two resources: the ActorDef (`en_*`: health, armour, severity, poise, weapon) and the ArchetypeDef
## (how it moves and fights). Scenes: scenes/actors/en_dummy, en_villager, en_watchman, en_wolf.
##
## The body reacts to blows by itself (poise, stagger, knockdown, disarm, guard break, death); the Brain decides only
## what to do when the body is free. Dismemberment: a child node named "Dismemberment" (src/combat/dismemberment) is
## handed every applied hit through `on_hit(info, result)`; `_on_sever(part)` is the hook a severing blow calls.

signal damaged(info: HitInfo, result: HitResult)
signal died(actor: CombatActor, info: HitInfo)
signal reacted(kind: StringName)          # stagger, knockdown, disarm, guard_break, flinch, flee, parried
signal got_up()

enum Body { LIVE, STAGGER, KNOCKDOWN, DEAD, RISING, DOWNED }

const RULES_PATH: String = "res://content/rules/combat.tres"
const DETECTION_PATH: String = "res://content/rules/detection.tres"
const PAIN_COOLDOWN_S: float = 0.7
const CORPSE_LIMIT: int = 8
const KEPT_CORPSE_GROUP: StringName = &"kept_corpse"    # evidence nobody has seen: the limit passes it over
const MIN_FLINCH_DAMAGE: float = 1.0
const LOCOMOTION_LOGICAL: Array[StringName] = [&"idle", &"walk", &"run", &"flee", &"block", &"cower", &"kneel", &"strafe_l", &"strafe_r", &"walk_back", &"guard", &"advance"]    # long crossfades into these (fade_locomotion_s)
const CHILD_GAIT_BAND: float = 0.02           # m/s past the speed where a child's two clips slide alike, before it changes
const STANCE_STEPS: Array[StringName] = [&"advance", &"strafe_l", &"strafe_r", &"walk_back", &"run"]    # steps in a fight: the hands hold as they do in the stance (SecondHand)
const REACTION_LOGICAL: Array[StringName] = [&"stagger", &"stagger_head", &"stagger_l", &"stagger_r", &"knockdown"]    # the poise breaks (fade_poise_break_s)
const KILLER_FIRE: StringName = &"fire"
const RISE_DEPTH_M: float = 1.5            # a body coming up out of the ground starts this far under it
const HEAD_BONE: StringName = &"Head"
const PHASED_LOGICAL: Array[StringName] = [&"guard", &"advance"]    # loops that start at a place of the body's own
const STAGGER_SIDE_MIN: float = 0.15       # a blow with less than this share of its way to a side throws the body to neither
const STAGGER_RATE_MIN: float = 0.8
const STAGGER_RATE_MAX: float = 1.5
const STAGGER_STEP_S: float = 0.3          # the step back of a stagger (stagger_step_m) is covered in this, easing out
const REEL_UNDER_M: float = 0.36          # a knock-back up to this ends in centimetres on the ground: the stagger's step carries the body
const FRESH_BLOW_S: float = 0.05           # a stagger this soon after a hit is that blow's

static var _serial: int = 0
static var _serial_state: int = 0        # the instance id of the GameState the serial was last carried past


static func reset_serial() -> void:
	_serial = 0
	_serial_state = 0


## The serial goes past the highest "#N" the save knows, so that a fresh body never takes over a dead one's entry after a load.
static func _carry_serial() -> void:
	if _serial_state == Game.state.get_instance_id():
		return
	_serial_state = Game.state.get_instance_id()
	for ids: Array in [Game.state.npcs.keys(), Game.state.valley.dead_npcs.keys()]:
		for id: StringName in ids:
			var s: String = String(id)
			if s.contains("#"):
				_serial = maxi(_serial, s.get_slice("#", 1).to_int())
static var _corpses: Array[CombatActor] = []

@export var actor_def_id: StringName = &""        # looked up in Content (ActorDef.scene points back here, so no direct reference)
@export var archetype_id: StringName = &""
@export var actor_def: ActorDef
@export var archetype: ArchetypeDef
@export var variant: int = -1
@export var own_body: bool = false                  # the Model of this scene is this one person: no other body is put in its place
@export var start_aware: bool = false

var fixed_id: StringName = &""         # M3-06: a named person (amb_07, npc_baker) keeps this id; set before it enters the tree
var civil: bool = false                # M3-06: lives in the village: not in the HOSTILE group; set before it enters the tree
var infant_held: bool = false               # an infant in the arms (VillageInfants): nothing may hurt who has it
var brain_maker: Callable = Callable() # M3-06: () -> Brain instead of the archetype's own brain; set before it enters the tree

var actor_id: StringName = &""
var weapon_def: WeaponDef
var health: float = 100.0
var health_max: float = 100.0      # the ActorDef's, times the difficulty's health_mult (not for fodder), fixed at spawn
var poise: float = 100.0
var poise_max: float = 100.0
var part_damage: Dictionary[Enums.BodyPart, float] = {}
var body: Body = Body.LIVE
var body_left_s: float = 0.0
var blocking: bool = false
var block_age_s: float = 99.0
var guard: float = 0.0
var guard_broken_left_s: float = 0.0
var slowed: bool = false
var poisoned_hits: int = 0            # blows with hemlock on them that bit (CraftTuning: the first slows, the third puts it down)
var legs_lost: int = 0               # severed legs: the body never runs again, whatever it recovers from
var arms_lost: int = 0
var _arms_cut: Dictionary[bool, bool] = {}   # by side: a hand, then the arm above it, is one arm
var _legs_cut: Dictionary[bool, bool] = {}
var disarmed: bool = false
var last_hit_age_s: float = 99.0
var hits_taken: int = 0
var ragdoll: ActorRagdoll
var _poses: ActorRagdoll.Recorder             # the last two ticks (see _keep_pose)
var skeleton: Skeleton3D
var zones: Array[HitZone] = []
var animator: ActorAnimator
var brain: Brain
var manner: FightManner            # the way of fighting this body was dealt (FightRing), or null
var pair_key: int = 0              # bodies of one number come side by side
var perception: Perception
var rules: CombatTuning
var detection: DetectionTuning
var nav: NavigationAgent3D
var model_root: Node3D
var hand_mount: Node3D
var weapon_node: Node3D
var swing_id: int = 0              # increments per attack: tests count blows
var attacks_landed: int = 0
var attacks_started: int = 0
var last_info: HitInfo
var last_result: HitResult
var exact_blow: BladePlane.Blow = null      # trial "exact cuts": the drawn blade's plane, set by PlayerCombat for this one blow
var staged: bool = false               # LOOK-8: held by a reveal (AmbushReveal): no perception, no brain; blows land as ever
var seated: bool = false                # M3-09: on a seat (the inn bench): not moved, not dropped by gravity; whoever seats it places it
var lies_in_hole: bool = false          # down in an open grave, where the ground's collision still runs over him: no ragdoll, nothing moves the dead
var holds_place: bool = false           # LOOK-5: stands where it was put (a mourner): neighbours closer than the usual room do not push it
var light_wake: Callable = Callable()  # plan-66 A: set while the village moves this body itself with its tick asleep; wakes it
var dormant: bool = false              # LOOK-11: built ahead and out of the world (EnemySpawner.prepare): no id, no groups, no brain until `wake`
var _ahead_of: int = 0                 # ...how many variants it drew one of while it was built: the draw is given back, and made again by `wake`
var _built: int = 0                    # ...and how many of its BUILD_STEPS are done
const BUILD_STEPS: int = 5
var _map_ahead: ExactBody.Warm = null    # where the skin of a body that is never cut (a wolf) lies: read on a worker while it comes near

var _wish: Vector3 = Vector3.ZERO
var _reel_dir: Vector3 = Vector3.ZERO      # the step back of a stagger: its way, and how much of STAGGER_STEP_S has gone (-1: none)
var _reel_t: float = -1.0
var _reel_m: float = 0.0
var _target: Node3D
var _pain_left_s: float = 0.0
var _rng: RandomNumberGenerator
var _dead_timer_s: float = 0.0
var _stuck_s: float = 0.0
var _detour_left_s: float = 0.0
var _detour_sign: float = 1.0
var _last_floor: Vector3 = Vector3.INF
var _wears_forged: bool = false
var revives_used: int = 0                  # the Revived: times it has got up again
var rises_made: int = 0                    # ...and times it came up out of the ground or off the floor
var ended_by_head_blow: bool = false       # the last blow was a strong one to the head that ended a Revived for good
var eyes: EyePair                          # the shades' glowing eyes, only when the body has none of its own (see _find_model_eyes)
var _eyes_on: bool = true
var _eye_meshes: Array[MeshInstance3D] = []  # bodies whose "_eyes" surface carries the glow (a forged shade or demon)
var torch_light: OmniLight3D               # the brigands' torch
var weapon_grip: ActorGrip                 # the hand closed round the weapon (archetype.weapon_grip), or null
var torch_grip: ActorGrip                  # ...and the hand closed round it
var _torch_let_go: bool = false             # P3-46: dropped while the hand is still there: nothing holds the arm up any more
const TORCH_PUSH_MPS: float = 0.5           # ...how a falling torch leaves the hand: a little away from the body,
const TORCH_TOSS_MPS: float = 0.3           # ...a little up,
const TORCH_SPIN_RAD: float = 3.0           # ...and turning, at most
var bleed_left_s: float = 0.0               # P3-D: a knife cut bleeds (game-design.md 8.2: 3 damage per second for 5 s, a new cut restarts it)
var _bleed_dps: float = 0.0
var _bled_by: StringName = KILLER_FIRE         # who made the cut that bleeds: a death by it is theirs
var _burned: bool = false                  # fire touched it: it does not get up again
var _rise_total_s: float = 0.0
var _rise_sinks: bool = false
var _rise_started: bool = true             # false while a delayed rise still waits under the ground
var _rise_depth_m: float = RISE_DEPTH_M
var _sunk: bool = false                    # a downed Revived being taken by the earth
var _gone_mps: float = 0.0                 # ...one that goes for good (its wave dissolved) sinks this fast, and is freed
var _rest_y: float = 0.0
var _tuning_ambush: AmbushTuning


func _ready() -> void:
	if actor_def == null and actor_def_id != &"":
		actor_def = Content.actor(actor_def_id)
	if archetype == null and archetype_id != &"":
		archetype = Content.get_def(archetype_id) as ArchetypeDef
	assert(actor_def != null and archetype != null, "CombatActor needs an ActorDef and an ArchetypeDef")
	if not dormant:
		_take_id()
	rules = load(RULES_PATH) as CombatTuning
	detection = load(DETECTION_PATH) as DetectionTuning
	_rng = Rng.stream(&"ai_actor")
	apply_difficulty_health()
	poise_max = actor_def.poise_max if actor_def.poise_max > 0.0 else rules.poise_default
	poise = poise_max
	guard = archetype.guard
	collision_layer = Layers.BODY
	collision_mask = Layers.WORLD | Layers.PIT
	floor_snap_length = 0.3
	space = ActorSpaceTuning.load_default()
	capsule_radius = _scene_capsule_radius()
	nav = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	_repath_ticks = REPATH_TICKS + _bodies_made % REPATH_SPREAD
	_bodies_made += 1
	if not dormant:
		finish_build()
		_join()


## Full health again, scaled by the difficulty (game-design.md 8.9): at spawn, and once more when a body is made fodder after it.
func apply_difficulty_health() -> void:
	health_max = actor_def.health * (1.0 if is_fodder() else Difficulty.now().health_mult)
	health = health_max


## LOOK-11: the body is put together in BUILD_STEPS parts, so that one built ahead costs no single long frame (a spawn does them all at once).
## True while parts are left.
func build_step() -> bool:
	match _built:
		0:
			_build_model()
		1:
			_bind_body()
		2:
			if skeleton != null:
				zones = ActorZones.build(skeleton, ActorZones.wolf() if archetype.brain == ArchetypeDef.BrainKind.WOLF else ActorZones.humanoid(), self)
		3:
			if skeleton != null:
				_build_animator()
		4:
			_build_gear()
	_built = mini(_built + 1, BUILD_STEPS)
	return _built < BUILD_STEPS


func finish_build() -> void:
	while _built < BUILD_STEPS:
		build_step()


func _build_model() -> void:
	_pick_variant()
	model_root = get_node_or_null("Model") as Node3D
	_rest_y = model_root.position.y if model_root != null else 0.0
	_apply_skin_look()


func _bind_body() -> void:
	skeleton = _find_skeleton(self)
	var cutter: Dismemberment = get_node_or_null("Dismemberment") as Dismemberment
	if cutter != null and skeleton != null:
		cutter.bind_auto()                              # the body may have just been swapped (variants): bind to the one worn
	if reads_exact(actor_def):
		ExactBody.prewarm(cutter)                       # trial "exact cuts": read the mesh now, not on the first hit
	elif cutter == null and model_root != null:
		var skin: MeshInstance3D = Dismemberment.skinned_body(model_root)
		if skin != null and not SegmentMap.cached(skin.mesh):
			_map_ahead = ExactBody.warm(skin.mesh, skin.skin, true)    # null: another of the pack reads it
	RagdollTuning.load_default()                        # read (once) at the first body, not in the tick of the first death
	HitReactionRules.load_default()
	if actor_def.weapon_id != &"" and Content.has_def(actor_def.weapon_id):
		weapon_def = Content.weapon(actor_def.weapon_id)


## Whether a body of `def` reads its exact wounds as it is made (AmbushWarmup reads them ahead).
static func reads_exact(def: ActorDef) -> bool:
	return ExactCuts.enabled and ExactCuts.tuning().actor_ids.has(def.id) and def.age_group == Enums.AgeGroup.ADULT


func _build_gear() -> void:
	if skeleton != null:
		_mount_weapon()
		_mount_torch()
	_find_model_eyes()
	if _eye_meshes.is_empty():
		_mount_eyes()
	PaleDetail.mount(self)
	RainCover.leave_out(model_root)
	BodyDistance.mount(self, model_root)
	SkirtBend.mount(self, model_root)
	FeetOnGround.mount(self)
	ClothSway.mount(self, model_root)
	FaceMoves.mount(self, model_root)
	Gaze.mount(self)


func _take_id() -> void:
	if fixed_id != &"":
		actor_id = fixed_id
		name = String(fixed_id)
		return                                          # whether this person lives is the save's word, not ours
	_carry_serial()
	_serial += 1
	actor_id = StringName("%s#%d" % [actor_def.id, _serial])
	name = String(actor_id).replace("#", "_")
	Game.npc(actor_id).alive = true                     # a fresh body: ids repeat when a harness restarts the serial


## Everything that others can know this body by: its groups, its senses and brain, the signals it listens to.
func _join() -> void:
	add_to_group(GroupNames.ACTOR)
	if not civil:
		add_to_group(GroupNames.HOSTILE)
	add_to_group(&"combat_actor")
	perception = Perception.new(self, detection, archetype.perception_beast, archetype.sight_cone_deg, archetype.eye_height)
	manner = FightRing.of(self).deal(self)
	brain = brain_maker.call() if brain_maker.is_valid() else _make_brain()
	brain.setup(self)
	_set_loop_phases()
	Bus.actor_died.connect(_on_actor_died)
	bind_dismemberment(get_node_or_null("Dismemberment") as Dismemberment)
	if start_aware:
		aggro()


## LOOK-11: a dormant body comes into the world where it stands now, as a spawn would, in the variant it was built with. It uses up the one
## draw of the actors' random stream that a spawn would, whatever others have drawn since it was built.
func wake() -> void:
	finish_build()                                       # the shaft came before the last part was built
	if _ahead_of > 0:
		_rng.randi_range(0, _ahead_of - 1)
	dormant = false
	apply_difficulty_health()                            # the level may have changed since it was built
	_take_id()
	_name_face()
	process_mode = Node.PROCESS_MODE_INHERIT             # its capsule and hit zones are back in the physics space
	visible = true
	for z: HitZone in zones:
		(z.get_parent() as ZoneMount).sync_zone()
	if torch_light != null:
		torch_light._ready()                             # the flame's flicker phase comes from the body's name
	_join()


## The face and the eyes of a body built ahead were made before it had a name: the resting look, a light iris, who stares.
func _name_face() -> void:
	var face: FaceMoves = FaceMoves.of(self)
	if face != null:
		face.belongs_to(actor_id)
	var eyes: Gaze = Gaze.of(self)
	if eyes != null:
		eyes.belongs_to(actor_id)


## The stance loops of this body start at a point of its own (by its id, no random draw).
func _set_loop_phases() -> void:
	if animator == null:
		return
	var at: float = fposmod(float(_serial) * 0.618034 if fixed_id == &"" else float(String(fixed_id).hash() % 1000) * 0.001, 1.0)
	for logical: StringName in PHASED_LOGICAL:
		if archetype.clips.has(logical):
			animator.start_s[archetype.clips[logical]] = at * animator.length_of(archetype.clips[logical])


var space: ActorSpaceTuning
var capsule_radius: float = 0.32           # of the scene's own capsule (archetype.body_radius is the AI's round number)
var walk_rate_max: float = 1.4              # the walk clip is played at most this fast (a child's small steps come quicker)
var stride: float = 1.0                     # legs as a share of the library's: the run clip covers that much less ground a step
var legs: float = 1.0                       # of a body worn from `model_candidates` (legs_of): every gait covers that much ground a step


func _scene_capsule_radius() -> float:
	var shape: CollisionShape3D = get_node_or_null("Body") as CollisionShape3D
	var cap: CapsuleShape3D = shape.shape as CapsuleShape3D if shape != null else null
	return cap.radius if cap != null else archetype.body_radius


## How near the centre of this body comes to the centre of a player of `player_radius`: its standoff, and never inside the two capsules.
func keep_distance_m(player_radius: float) -> float:
	return maxf(archetype.standoff_m, player_radius + capsule_radius + space.standoff_skin_m)


## Listens to the cuts of a Dismemberment child (an actor scene may carry one; tests add it after the fact).
func bind_dismemberment(cutter: Dismemberment) -> void:
	if cutter != null and not cutter.severed.is_connected(_on_severed):
		cutter.severed.connect(_on_severed)
		if torch_grip != null:
			cutter.cutting.connect(torch_grip.apply.bind(0.0))       # the limb comes off in the pose that is seen
		if weapon_grip != null:
			cutter.cutting.connect(weapon_grip.apply.bind(0.0))


func _exit_tree() -> void:
	_corpses.erase(self)
	if _map_ahead != null:
		_map_ahead.drop()
		_map_ahead = null
	if perception != null:
		perception.detach()
	if Bus.actor_died.is_connected(_on_actor_died):
		Bus.actor_died.disconnect(_on_actor_died)
	var coord: Node = get_tree().get_first_node_in_group(AttackCoordinator.GROUP) if is_inside_tree() else null
	if coord != null:
		(coord as AttackCoordinator).release(self)


func _make_brain() -> Brain:
	match archetype.brain:
		ArchetypeDef.BrainKind.WOLF:
			return WolfBrain.new()
		ArchetypeDef.BrainKind.DUMMY:
			return DummyBrain.new()
		ArchetypeDef.BrainKind.FODDER:
			return FodderBrain.new()
		ArchetypeDef.BrainKind.SHADE:
			return ShadeBrain.new()
		ArchetypeDef.BrainKind.BRIGAND:
			return BrigandBrain.new()
		ArchetypeDef.BrainKind.STRAW:
			return StrawBrain.new()
		ArchetypeDef.BrainKind.PENITENT:
			return PenitentBrain.new()
	return HumanoidBrain.new()


var damage_mult: float = 1.0     # P3-F: the penitents hit harder below half health
var hit_ward: Callable = Callable()   # P3-J: () -> bool, no side effects; true = a blow on this body would be warded (the swing neither spends its one body on it nor moves it)
var hit_gate: Callable = Callable()   # P3-F: (info: HitInfo) -> bool; false = the blow does nothing (the Three Sisters die in order)

var in_wave: bool = false        # a body of a night ambush (WaveDirector sets it): its blows share the pressure window of EnemyHit
var of_ambush: StringName = &""  # the type of the ambush that brought this body, kept after it: such dead take no plot, the Mob's count for less


## Fodder of a night ambush (8.8): hit by up to 2 or 3 to a swing, knocked down in a line by a shove, tokens from its own pool.
func is_fodder() -> bool:
	return archetype != null and (archetype.brain == ArchetypeDef.BrainKind.FODDER or archetype.fodder_tier)


## Greys the body: the archetype's tint, saturation and value on a copy of each master_skin material of the model.
func _apply_skin_look() -> void:
	var a: ArchetypeDef = archetype
	if _wears_forged:
		return                                    # a forged body carries its own colours; the grey tints are for the borrowed villager skins
	if model_root == null or (a.skin_tint == Color.WHITE and a.skin_saturation < 0.0 and a.skin_value_gain < 0.0 and a.skin_sss_strength < 0.0 and a.skin_wear_amount < 0.0):
		return
	for node: Node in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
			if mat == null:
				continue
			var look: ShaderMaterial = mat.duplicate() as ShaderMaterial
			look.set_shader_parameter(&"tint", a.skin_tint)
			if a.skin_saturation >= 0.0:
				look.set_shader_parameter(&"saturation", a.skin_saturation)
			if a.skin_value_gain >= 0.0:
				look.set_shader_parameter(&"value_gain", a.skin_value_gain)
			if a.skin_sss_strength >= 0.0:
				look.set_shader_parameter(&"sss_strength", a.skin_sss_strength)
			if a.skin_wear_amount >= 0.0:
				look.set_shader_parameter(&"wear_amount", a.skin_wear_amount)
				look.set_shader_parameter(&"wear_color", a.skin_wear_color)
			mi.set_surface_override_material(s, look)


func _pick_variant() -> void:
	if own_body:
		_wears_forged = true
		return
	var forged: Array[PackedScene] = _forged_bodies()
	var list: Array[PackedScene] = forged if not forged.is_empty() else archetype.models
	_wears_forged = not forged.is_empty()
	if list.size() < 2 and forged.is_empty():
		return
	var state: int = _rng.state
	var idx: int = variant if variant >= 0 else _rng.randi_range(0, list.size() - 1)
	if dormant and variant < 0:
		_ahead_of = list.size()
		_rng.state = state
	if _wears_forged:
		legs = legs_of(list[idx % list.size()].resource_path, archetype.model_candidates)
	var old: Node = get_node_or_null("Model")
	if old != null:
		var fresh: Node3D = list[idx % list.size()].instantiate() as Node3D
		fresh.transform = (old as Node3D).transform
		old.name = "ModelBefore"
		fresh.name = "Model"
		add_child(fresh)
		_hand_on(_find_skeleton(old), _find_skeleton(fresh))
		old.free()


## What this scene hung on the bones of its own body (the watchman's lantern and bell) goes on to the body that takes its place.
func _hand_on(from: Skeleton3D, to: Skeleton3D) -> void:
	if from == null or to == null:
		return
	for hung: Node in from.get_children():
		if hung is BoneAttachment3D and hung.owner == self:
			var at: BoneAttachment3D = hung as BoneAttachment3D
			from.remove_child(at)
			to.add_child(at)
			at.owner = self
			at.bone_name = at.bone_name            # found anew: the bones may be listed in another order


## The bodies of `model_candidates` that exist on disk (the forge delivers them one by one); empty when none does: the archetype's own models are worn.
func _forged_bodies() -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for path: String in archetype.model_candidates:
		if ResourceLoader.exists(path):
			var packed: PackedScene = load(path) as PackedScene
			if packed != null:
				out.append(packed)
	return out


## The legs of the body at `path` as a share of those of the first of `candidates`, which the archetype's recorded clips are fitted to
## (recorded_moves.json).
static func legs_of(path: String, candidates: Array[String]) -> float:
	if candidates.is_empty() or path == candidates[0] or not candidates.has(path) or not ResourceLoader.exists(candidates[0]):
		return 1.0
	var own: Vector2 = VillageLooks.size_of(StringName(path.get_file().get_basename()))
	return own.x / VillageLooks.size_of(StringName(candidates[0].get_file().get_basename())).x


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c: Node in n.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _build_animator() -> void:
	var root: Node = skeleton.get_parent().get_parent()
	var library: AnimationLibrary = null
	var own: AnimationPlayer = root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if own != null:
		library = own.get_animation_library(&"")
		own.stop()
		own.free()
	var wanted: Array[StringName] = []
	for logical: StringName in archetype.clips:
		wanted.append(archetype.clips[logical])
	for atk: AttackDef in archetype.attacks:
		wanted.append(atk.clip)
	if archetype.unarmed_attack != null:
		wanted.append(archetype.unarmed_attack.clip)
	animator = ActorAnimator.new(self, root, library, wanted, archetype.clip_library)
	var loco: Array[StringName] = []
	for logical: StringName in LOCOMOTION_LOGICAL:
		if archetype.clips.has(logical):
			loco.append(archetype.clips[logical])
	var reactions: Array[StringName] = []
	for logical: StringName in REACTION_LOGICAL:
		if archetype.clips.has(logical):
			reactions.append(archetype.clips[logical])
	animator.set_roles(loco, reactions)
	animator.flows = archetype.clips.has(&"stagger_l")          # a body with movements of its own for a fight
	if animator.inertia != null:
		animator.inertia.loose = archetype.loose_arm_l
		var model: Node = get_node_or_null("Model")
		animator.inertia.wrist_off = model != null and PoseInertia.WRIST_OFF.has(StringName(model.scene_file_path.get_file().get_basename()))
		animator.inertia.empty_r = animator.inertia.wrist_off and archetype.weapon_grip == null
		if archetype.clips.has(&"guard") and archetype.loose_arm_l <= 0.0:
			var steps: Array[Animation] = []
			for logical: StringName in STANCE_STEPS:
				if archetype.clips.has(logical):
					steps.append(animator.animation_of(archetype.clips[logical]))
			animator.inertia.second = SecondHand.of(skeleton, animator.animation_of(archetype.clips[&"guard"]), ActorGrip.weapon_place_in_clip(archetype), steps)
	if archetype.clips.has(&"death"):
		var facing: Basis = (global_transform.basis.inverse() * skeleton.global_transform.basis).orthonormalized()
		animator.lay_down(archetype.clips[&"death"], archetype.death_tip_deg, facing.inverse() * Vector3.FORWARD)
	if archetype.clips.has(&"flinch"):
		animator.set_flinch_clip(archetype.clips[&"flinch"])


func _mount_weapon() -> void:
	if weapon_def == null:
		weapon_grip = ActorGrip.hold_weapon(skeleton, archetype.weapon_grip, self)      # the thing in the fist is part of the body (the penitent's scourge)
		return
	if weapon_def.model == null or skeleton.find_bone(archetype.hand_bone) < 0:
		return
	var attach: BoneAttachment3D = BoneAttachment3D.new()
	attach.name = "HandMount"
	attach.bone_name = archetype.hand_bone
	skeleton.add_child(attach)
	hand_mount = attach
	weapon_node = weapon_def.model.instantiate() as Node3D
	weapon_node.name = "Weapon"
	weapon_node.transform = ActorGrip.weapon_place(archetype)
	attach.add_child(weapon_node)
	weapon_grip = ActorGrip.hold_weapon(skeleton, archetype.weapon_grip, self)


const EYE_SHADER: String = "res://content/actors/eye_glow.gdshader"
static var _eye_shader: Shader = null


## A forged shade or demon carries its own eyes (the "_eyes" surface of its body). They are lit by a shader that follows the head and the
## life of the body, and no second pair is mounted over them (P2-G: two pairs of eyes).
func _find_model_eyes() -> void:
	_eye_meshes.clear()
	if archetype.eye_glow.a <= 0.0 or model_root == null:
		return
	if _eye_shader == null:
		_eye_shader = load(EYE_SHADER) as Shader
	for node: Node in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var base: Material = mi.mesh.surface_get_material(s)
			if base == null or not base.resource_name.ends_with("_eyes"):
				continue
			var mat: ShaderMaterial = ShaderMaterial.new()
			mat.shader = _eye_shader
			mat.set_shader_parameter(&"glow", archetype.eye_glow)
			mat.set_shader_parameter(&"head_mask", DismemberRules.bit(DismemberRules.HEAD) | DismemberRules.bit(DismemberRules.TORSO))
			mi.set_surface_override_material(s, mat)
			if not _eye_meshes.has(mi):
				_eye_meshes.append(mi)


## Eyes lit or dark: a blink, and the end of the body (the shade's eyes go out with it).
func set_eyes_open(open: bool) -> void:
	_eyes_on = open
	if eyes != null:
		eyes.set_open(open)
	for mi: MeshInstance3D in _eye_meshes:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter(&"eye_level", 1.0 if open else 0.0)


## True while some eye of this body is lit (a pair mounted, or the model's own, not put out).
func eyes_lit() -> bool:
	if eyes != null:
		return eyes.open
	var cutter: Dismemberment = get_node_or_null("Dismemberment") as Dismemberment
	var headless: bool = cutter != null and (cutter.severed_mask & DismemberRules.bit(DismemberRules.HEAD)) != 0
	return not _eye_meshes.is_empty() and _eyes_on and not headless


## The shades' pair of glowing eyes, on the head (the actor's root at the eye height; it does not follow the head bone).
func _mount_eyes() -> void:
	if archetype.eye_glow.a <= 0.0:
		return
	eyes = EyePair.make(archetype.eye_glow, archetype.eye_size_m)
	eyes.name = "Eyes"
	eyes.position = Vector3(0.0, archetype.eye_height, -0.11)
	add_child(eyes)


## The brigands' torch, in the closed left hand (ActorGrip.hold_torch, archetype.torch_grip).
func _mount_torch() -> void:
	if not archetype.carries_torch:
		return
	torch_grip = ActorGrip.hold_torch(skeleton, archetype.torch_grip, self, archetype.torch_range_m, archetype.torch_energy)
	if torch_grip != null:
		torch_light = torch_grip.flame


## P3-46: the torch leaves the hand, from where it is drawn now, and falls burning (archetype.torch_fallen_burn_s; DroppedLight). `torch_light`
## is null from then on. Safe to call at any time and more than once; null when there is no torch (left) to drop. The fallen torch goes with
## this body when it is freed. Called by itself when a cut takes the hand that holds it (`severed`); callable from outside.
func drop_torch() -> DroppedLight:
	if torch_grip == null or not is_instance_valid(torch_grip) or not is_instance_valid(torch_light):
		torch_light = null
		return null
	torch_light = null
	_torch_let_go = not _torch_hand_cut()
	var fallen: DroppedLight = null
	if is_inside_tree() and is_instance_valid(torch_grip.mesh) and is_instance_valid(torch_grip.flame) and is_instance_valid(torch_grip.mount):
		var away: Vector3 = torch_grip.mesh.global_position - global_position
		away.y = 0.0
		var rng: RandomNumberGenerator = Rng.stream(&"ai_drop")
		var spin: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * TORCH_SPIN_RAD
		var push: Vector3 = velocity + away.normalized() * TORCH_PUSH_MPS + Vector3.UP * TORCH_TOSS_MPS
		var t: PlayerTuning = load(PlayerLantern.TUNING_PATH) as PlayerTuning
		fallen = DroppedLight.make_fallen(get_parent(), torch_grip.mesh, torch_grip.flame, archetype.torch_fallen_burn_s, t)
		fallen.linear_velocity = push
		fallen.angular_velocity = spin
		tree_exiting.connect(fallen.queue_free)           # no light outlives its man (corpse limit, a cleared yard)
	if is_instance_valid(torch_grip.mount):
		torch_grip.mount.queue_free()
	return fallen


## A cut has taken the hand that holds the torch (any segment of that arm, by the mask of the Dismemberment node).
func _torch_hand_cut() -> bool:
	var cutter: Dismemberment = get_node_or_null("Dismemberment") as Dismemberment
	if cutter == null or torch_grip == null:
		return false
	var right: bool = String(torch_grip.def.hand_bone).ends_with("_r")
	var arm: int = DismemberRules.bit(DismemberRules.HAND_R) | DismemberRules.bit(DismemberRules.ARM_LO_R) | DismemberRules.bit(DismemberRules.ARM_UP_R) if right \
			else DismemberRules.bit(DismemberRules.HAND_L) | DismemberRules.bit(DismemberRules.ARM_LO_L) | DismemberRules.bit(DismemberRules.ARM_UP_L)
	return (cutter.severed_mask & arm) != 0


# --- the world around ------------------------------------------------------------------------------------------

func target() -> Node3D:
	if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		_target = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	return _target


func distance_to_target() -> float:
	var t: Node3D = target()
	if t == null:
		return INF
	var d: Vector3 = t.global_position - global_position
	d.y = 0.0
	return d.length()


## It has broken and run (a brigand at half its health, or with half its band down): it is beaten though it lives.
func is_routed() -> bool:
	return brain != null and brain.fled and is_alive() and (brain.state == Brain.S.FLEE or brain.state == Brain.S.COWER or body != Body.LIVE)


func is_alive() -> bool:
	return body != Body.DEAD


func is_dead() -> bool:
	return body == Body.DEAD


func is_staggered() -> bool:
	return body == Body.STAGGER


func is_down() -> bool:
	return body == Body.KNOCKDOWN


func is_child() -> bool:
	return ChildRules.is_child(actor_def)


## Nothing takes health from this body, moves it by force or kills it, and no blood (the setting, ChildRules). Its hit zones
## answer nobody (HitZone.receiver); the checks here catch whatever calls the body directly.
func is_protected() -> bool:
	return infant_held or Settings.protects(actor_def)


## The village may move a calm body with its own tick asleep (plan-66 A): whatever is done to it wakes it first.
func _stir() -> void:
	if light_wake.is_valid():
		light_wake.call()


## A shove (HitInfo kind SHOVE): the body is pushed `metres` along `dir`; a long shove or a slowed leg puts it on the ground.
func apply_knockback(dir: Vector3, metres: float) -> void:
	_stir()
	if body == Body.DEAD or body == Body.RISING or body == Body.DOWNED or archetype.immortal or is_protected():
		return
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z).normalized()
	velocity += flat * metres * archetype.shove_speed_per_m
	if metres >= archetype.shove_knockdown_m:
		knock_down(flat)
	else:
		apply_stagger(rules.stagger_duration_s * 0.5)
	if metres > REEL_UNDER_M:
		_reel_t = -1.0                                    # the knock-back moves it: no step of the stagger's on top


## A cut that bleeds (MeleeProfile.bleeds): `dps` for `seconds`; a new cut restarts the clock.
func apply_bleed(dps: float, seconds: float) -> void:
	_stir()
	if body == Body.DEAD or archetype == null or archetype.immortal or dps <= 0.0 or is_protected():
		return
	_bleed_dps = dps
	bleed_left_s = seconds
	_bled_by = last_info.attacker_id if last_info != null else KILLER_FIRE


func _tick_bleed(delta: float) -> void:
	bleed_left_s = maxf(bleed_left_s - delta, 0.0)
	if is_protected():
		bleed_left_s = 0.0                                # switched off while it bled
		return
	health -= _bleed_dps * delta
	if health <= 0.0 and body != Body.DEAD:
		bleed_left_s = 0.0
		die(null, null, _bled_by)


## Standing in fire (FireArea): `damage` per second for `dt`; no hit zones, no poise. `by`: who lit it (the player's torch).
func apply_fire(damage: float, dt: float, by: StringName = KILLER_FIRE) -> void:
	_stir()
	if body == Body.DEAD or archetype.immortal or is_protected():
		return
	_burned = true
	health -= damage * dt
	_pain_cue()
	if health <= 0.0:
		die(null, null, by)


## Alerted for good: knows where the player is.
func aggro() -> void:
	var t: Node3D = target()
	if t != null:
		perception.alert_to(t.global_position)


func forward() -> Vector3:
	return -global_transform.basis.z


const CHEST_FRACTION: float = 2.0 / 3.0       # the chest sits two thirds up the body: 1.2 m on a man, about 0.6 m on a wolf


func chest() -> Vector3:
	return global_position + Vector3.UP * (archetype.body_height * CHEST_FRACTION if archetype != null else 1.2)


# --- movement: the brain asks, the body integrates -------------------------------------------------------------

## Wish for this frame: `dir` (world, flat) at `speed` m/s.
func wish(dir: Vector3, speed: float) -> void:
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.001:
		return
	_wish = flat.normalized() * speed * (archetype.slowed_speed_mult if slowed else 1.0)


## A burst of speed along `dir` (the wolf's spring): sets the velocity at once instead of accelerating to it.
func lunge(dir: Vector3, speed: float) -> void:
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z).normalized() * speed
	velocity.x = flat.x
	velocity.z = flat.z
	_wish = flat


const REPATH_M: float = 0.1
const REPATH_TICKS: int = 15           # ...and no longer than this: the mesh under it may have changed (streaming)
const REPATH_SPREAD: int = 6           # ...each body a little later than the next, or all who set out together search in one tick for good
const REPATH_LOST_TICKS: int = 120     # there is no way to it: such a search goes through the whole valley (3 to 5 ms)
const REPATH_SHORT_M: float = 1.0      # a path that ends farther than this from the goal does not lead there
static var _bodies_made: int = 0
var _repath_ticks: int = REPATH_TICKS
var _repath_at: int = 0

## Toward a point, by the navigation mesh when the map has one, straight otherwise (with feelers when the archetype has them).
func go_to(point: Vector3, speed: float) -> void:
	var dest: Vector3 = point
	if nav != null and _nav_has_map():
		# set anew, the path is searched anew (a millisecond in the village): a standing goal keeps its path a moment
		if nav.target_position.distance_squared_to(point) > REPATH_M * REPATH_M or Engine.get_physics_frames() >= _repath_at:
			nav.target_position = point
			_repath_at = Engine.get_physics_frames() + _repath_ticks
			nav.get_next_path_position()          # searched here
			if _path_falls_short(point):
				_repath_at += REPATH_LOST_TICKS
		if not nav.is_navigation_finished():
			dest = _next_corner()
	elif archetype.feeler_steering:
		var way: Vector3 = _feel_way(dest - global_position)
		wish(way, speed)
		return
	wish(dest - global_position, speed)


func _path_falls_short(point: Vector3) -> bool:
	var path: PackedVector3Array = nav.get_current_navigation_path()
	if path.is_empty():
		return false                              # no map yet: asked again as usual
	var end: Vector3 = path[path.size() - 1]
	return Vector2(end.x - point.x, end.z - point.z).length() > REPATH_SHORT_M


## P3-101: the corner to walk to. The baked ground lies up to a metre off the true one between its samples (BakeNav), and the agent counts a
## corner as reached by its distance in space: a body on the ground never came near enough to one above it and circled below. So a corner is
## reached by its distance over the ground, as long as it is on this floor (NAV_CORNER_RISE_M, less than a storey).
const NAV_CORNER_RISE_M: float = 1.25

func _next_corner() -> Vector3:
	var next: Vector3 = nav.get_next_path_position()
	var path: PackedVector3Array = nav.get_current_navigation_path()
	var i: int = nav.get_current_navigation_path_index()
	while i < path.size() - 1:
		var d: Vector3 = path[i] - global_position
		if absf(d.y) > NAV_CORNER_RISE_M or Vector2(d.x, d.z).length() >= nav.path_desired_distance:
			break
		i += 1
		next = path[i]
	return next


## The heading to walk for `want` when the archetype feels its way (see go_to); `want` itself otherwise.
func steer_clear(want: Vector3) -> Vector3:
	if archetype.feeler_steering and not (nav != null and _nav_has_map()):
		return _feel_way(want)
	return want


const FEEL_LOOK_M: float = 1.6
const FEEL_ANGLES_DEG: Array[float] = [40.0, 80.0, 120.0, 160.0]
const FEEL_COMMIT_FRAMES: int = 36
var _feel_dir: Vector3 = Vector3.ZERO
var _feel_until: int = -1
var _feel_side: float = 1.0


## A heading to walk without a navigation mesh: straight when the way is open, else the nearest open heading to it, kept for
## FEEL_COMMIT_FRAMES so that the body follows a wall instead of shaking in front of it (the horde of M2-18 crosses a yard
## full of crates and platforms). Rays at knee height against the world layer.
func _feel_way(want: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(want.x, 0.0, want.z)
	if flat.length() < 0.01:
		return flat
	flat = flat.normalized()
	var frame: int = Engine.get_physics_frames()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if _way_open(space, flat):
		_feel_until = -1
		return flat
	if frame < _feel_until:
		return _feel_dir
	for deg: float in FEEL_ANGLES_DEG:
		for side: float in [_feel_side, -_feel_side]:
			var h: Vector3 = flat.rotated(Vector3.UP, deg_to_rad(deg) * side)
			if _way_open(space, h):
				_feel_dir = h
				_feel_side = side
				_feel_until = frame + FEEL_COMMIT_FRAMES
				return h
	_feel_side = -_feel_side
	return flat


func _way_open(space: PhysicsDirectSpaceState3D, dir: Vector3) -> bool:
	var from: Vector3 = global_position + Vector3.UP * 0.5
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * (FEEL_LOOK_M + archetype.body_radius), Layers.WORLD | Layers.PIT)
	return space.intersect_ray(q).is_empty()


func _nav_has_map() -> bool:
	var map: RID = get_world_3d().navigation_map
	return NavigationServer3D.map_get_regions(map).size() > 0


func turn_toward(point: Vector3, delta: float, rate_mult: float = 1.0) -> void:
	var d: Vector3 = point - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return
	var want: float = atan2(-d.x, -d.z)
	rotation.y = rotate_toward(rotation.y, want, deg_to_rad(archetype.turn_rate_deg) * rate_mult * delta)


func facing_error_deg(point: Vector3) -> float:
	var d: Vector3 = point - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return 0.0
	var want: float = atan2(-d.x, -d.z)
	return absf(rad_to_deg(angle_difference(rotation.y, want)))


func _physics_process(delta: float) -> void:
	if _map_ahead != null and _map_ahead.step():
		_map_ahead = null
	if body == Body.DEAD:
		if animator != null and (ragdoll == null or ragdoll.handing_over()):
			animator.set_fighting(false)          # no breath and no sway in the dead
			animator.tick(delta)          # a death clip: the crossfade into it is advanced here, or the body keeps the pose it died in
		if ragdoll != null and ragdoll.handing_over():
			_carry_on(delta)          # the step he was taking, or the drop he was in, goes on into the fall
		_clear_fallen(delta)
		if ragdoll == null or not ragdoll.handing_over():
			_tick_corpse(delta)
		if model_root != null and ragdoll == null:
			model_root.position.y = move_toward(model_root.position.y, _rest_y, space.corpse_surface_mps * delta)    # burned while it sank: up out of the earth again
		return
	last_hit_age_s += delta
	_pain_left_s = maxf(_pain_left_s - delta, 0.0)
	if bleed_left_s > 0.0:
		_tick_bleed(delta)
		if body == Body.DEAD:
			return
	block_age_s += delta
	poise = CombatRules.poise_regen(poise, poise_max, delta, rules)
	if guard_broken_left_s > 0.0:
		guard_broken_left_s -= delta
		if guard_broken_left_s <= 0.0:
			guard = archetype.guard
	if body_left_s > 0.0:
		body_left_s -= delta
		if body_left_s <= 0.0:
			_body_free()
	_keep_pose()
	_wish = Vector3.ZERO
	if animator != null:
		animator.set_fighting(_in_fight())
		if animator.inertia != null and animator.inertia.fighting:
			animator.inertia.tense = brain.state == Brain.S.WINDUP or brain.state == Brain.S.ACTIVE
			if animator.inertia.second != null:
				animator.inertia.second.free = not _holds_with_both()
		animator.tick(delta)
	if torch_grip != null:
		torch_grip.holding = not _torch_let_go and (body == Body.LIVE or body == Body.STAGGER)
	if not staged:
		perception.tick(delta, target())
		brain.tick(delta)
	_integrate(delta)
	if body == Body.DOWNED or body == Body.KNOCKDOWN:
		_clear_fallen(delta)
	_tick_rise()


## A weapon in the hand, both arms on the body, on its feet and not running away or cowering.
func _holds_with_both() -> bool:
	return not _empty_handed() and arms_lost == 0 and (body == Body.LIVE or body == Body.STAGGER) \
			and brain.state != Brain.S.FLEE and brain.state != Brain.S.COWER


## Alerted and up to something, or in the middle of a blow: its body moves as a fighter's (PoseInertia). Calm and unaware bodies cost nothing.
func _in_fight() -> bool:
	if brain == null or staged or body == Body.DOWNED or brain.state == Brain.S.IDLE or brain.state == Brain.S.DEAD:
		return false
	return perception.is_alerted() or brain.state == Brain.S.WINDUP or brain.state == Brain.S.ACTIVE or brain.state == Brain.S.RECOVER


## The root of a body killed a moment ago, until the bodies take over: the level speed it had, and in the air the fall it was in.
func _carry_on(delta: float) -> void:
	if is_on_floor():
		move_and_collide(Vector3(velocity.x, 0.0, velocity.z) * delta)
		return
	velocity.y = maxf(velocity.y - archetype.gravity * delta, -archetype.max_speed_mps)
	var hit: KinematicCollision3D = move_and_collide(velocity * delta)
	if hit != null:
		velocity.y = 0.0
		move_and_collide(hit.get_remainder().slide(hit.get_normal()))


func _integrate(delta: float) -> void:
	if seated:
		velocity = Vector3.ZERO
		return
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if body == Body.LIVE:
		var steered: Vector3 = _steer_around(_wish, horizontal, delta) + (Vector3.ZERO if holds_place else _separation())
		if brain != null and not staged:
			steered = brain.filter_wish(steered, delta)      # last word: a shade is never walked into the light by a crowd
		if is_child() and not is_fighting():                 # neighbours turn a small one aside, but don't hurry it past its own steps
			steered = steered.limit_length(maxf(_wish.length(), archetype.walk_speed * walk_rate_max))
		var accel: float = archetype.accel
		var easy: bool = brain != null and (brain.state == Brain.S.CIRCLE or brain.state == Brain.S.FEINT)
		if easy and _in_fight():
			accel = minf(accel, FightMotionTuning.load_default().walk_accel_mps2)
		horizontal = horizontal.move_toward(steered, accel * delta)
	else:
		horizontal = horizontal.move_toward(Vector3.ZERO, archetype.accel * 0.6 * delta)
	if _reel_t >= 0.0:
		horizontal = _reel(delta)
	horizontal = horizontal.limit_length(archetype.max_speed_mps)
	horizontal = _stop_short(horizontal, delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y = maxf(velocity.y - archetype.gravity * delta, -archetype.max_speed_mps)
	move_and_slide()
	_keep_standoff(delta)
	if _last_floor != Vector3.INF and global_position.y < _last_floor.y - archetype.fall_limit_m:
		global_position = _last_floor                       # through the floor or off the world: back to the last safe spot
		velocity = Vector3.ZERO
	elif is_on_floor():
		_last_floor = global_position


## The velocity of this tick of a stagger's step back (quadratic ease-out); walls stop it in move_and_slide, a ledge here.
func _reel(delta: float) -> Vector3:
	if body != Body.STAGGER or delta <= 0.0:
		_reel_t = -1.0
		return Vector3.ZERO
	var from: float = _reel_t / STAGGER_STEP_S
	var to: float = minf((_reel_t + delta) / STAGGER_STEP_S, 1.0)
	_reel_t = -1.0 if to >= 1.0 else _reel_t + delta
	var step: float = _reel_m * ((1.0 - from) * (1.0 - from) - (1.0 - to) * (1.0 - to))
	if is_on_floor() and not _floor_ahead(_reel_dir, step):
		_reel_t = -1.0
		return Vector3.ZERO
	return _reel_dir * (step / delta)


## `horizontal` without the part that would carry this body inside its standoff from the player: a lunge or a crowd ends there, it does not go in
## and get shoved out again.
func _stop_short(horizontal: Vector3, delta: float) -> Vector3:
	var p: Player = target() as Player
	if p == null:
		return horizontal
	var away: Vector3 = global_position - p.global_position
	away.y = 0.0
	var d: float = away.length()
	if d < 0.001 or delta <= 0.0:
		return horizontal
	var keep: float = keep_distance_m(p.tuning.radius)
	if _swinging():
		keep = maxf(keep, archetype.blow_keep_m)          # P3-W3: a long body does not walk on into the camera in its blow
	var inward: float = horizontal.dot(-away / d)
	var room: float = maxf(d - keep, 0.0) / delta
	return horizontal + away / d * (inward - room) if inward > room else horizontal


var _reach_bones: PackedInt32Array = PackedInt32Array()      # P3-Q: joints that carry mesh, and the box of it round each (BodyReach)
var _reach_boxes: Array[AABB] = []
var _reach_measured: bool = false
var _gap_flat: float = 1.0
var _held_off_m: float = 0.0
var _held_age_s: float = 0.0
const HELD_MEMORY_S: float = 0.5           # held out this recently: the blow may still start and land from where it is held
const MIN_GAP_FLAT: float = 0.4
var _push_mps: float = 0.0
const STANDOFF_LIMB_REACH_M: float = 2.6   # the joints are looked at while the centre is within the standoff plus this (the longest arm)


## Estimated distance from `eye` to the nearest vertex of the body: the nearest of the boxes the mesh occupies round each joint (BodyReach).
## `_gap_flat` is left as the share of the line to that joint that lies on the ground (a hand above the camera is not cleared by stepping back much).
func camera_gap_m(eye: Vector3) -> float:
	if not _reach_measured and skeleton != null:
		_measure_reach()
	var nearest: float = INF
	var skel_xf: Transform3D = skeleton.global_transform
	for i: int in range(_reach_bones.size()):
		var pose: Transform3D = skeleton.get_bone_global_pose(_reach_bones[i])
		if torch_grip != null and torch_grip.moves(_reach_bones[i]):
			pose = torch_grip.moved * pose               # the arm the torch raised, not the clip's
		if weapon_grip != null and weapon_grip.moves(_reach_bones[i]):
			pose = weapon_grip.moved * pose
		var xf: Transform3D = skel_xf * pose
		var gap: float = BodyReach.distance_to_box(xf.affine_inverse() * eye, _reach_boxes[i])
		if gap < nearest:
			nearest = gap
			var line: Vector3 = xf.origin - eye
			_gap_flat = Vector2(line.x, line.z).length() / maxf(line.length(), 0.001)
	return nearest


func _measure_reach() -> void:
	_reach_measured = true
	var boxes: Dictionary[StringName, AABB] = BodyReach.boxes(skeleton)
	for key: StringName in boxes:
		var idx: int = skeleton.find_bone(key)
		if idx >= 0:
			_reach_bones.append(idx)
			_reach_boxes.append(boxes[key])


## How far from the target a blow of `atk` may begin and land: its own reach, or the distance the camera clearance holds this body at (a
## robe or a long arm keeps it further out than its blow would reach: it must not stand there harmless).
func blow_reach_m(atk: AttackDef) -> float:
	var own: float = atk.reach_m + archetype.body_radius
	return maxf(own, _held_off_m + archetype.held_reach_slack_m) if _held_off_m > 0.0 else own


func engage_range_m(atk: AttackDef) -> float:
	var own: float = atk.max_range
	return maxf(own, _held_off_m + archetype.held_reach_slack_m) if _held_off_m > 0.0 else own


## In a blow (the arms are thrown at the player): only then is the mesh held off the camera. Walking in, or standing, the body comes as near as the
## standoff and no nearer, so a short blade still reaches it.
func _swinging() -> bool:
	if brain == null:
		return false
	if brain.state == Brain.S.ACTIVE:
		return true
	return brain.state == Brain.S.WINDUP and brain.state_time >= brain.plan.windup * archetype.clear_from_windup      # the arm is up and aimed only late in the wind-up


## P3-Q: the body never fills the camera. The centres stay `standoff_m` apart (its own movement ends there: see `_stop_short`), and no part of
## the mesh (the boxes of BodyReach) comes nearer than `camera_clear_m` to the camera while the body swings. What is left over (an arm thrown
## forward, a body put down too near) is answered by stepping back at space.standoff_push_mps, stopping at walls: nothing is shoved or teleports.
func _keep_standoff(delta: float) -> void:
	if body != Body.LIVE:
		return
	_held_age_s += delta
	if _held_age_s > HELD_MEMORY_S:
		_held_off_m = 0.0
	var p: Player = target() as Player
	if p == null:
		return
	var away: Vector3 = global_position - p.global_position
	away.y = 0.0
	var d: float = away.length()
	# Without the skin of keep_distance_m: a player who walks into it touches it, and that does not push it away.
	var floor_m: float = maxf(archetype.standoff_m, p.tuning.radius + capsule_radius)
	var need: float = floor_m - d if d < floor_m - space.standoff_slack_m else 0.0
	if skeleton != null and _swinging() and d < floor_m + STANDOFF_LIMB_REACH_M and p.camera != null:
		var short: float = archetype.camera_clear_m - camera_gap_m(p.camera.global_position)
		var back: float = minf(short / maxf(_gap_flat, MIN_GAP_FLAT), maxf(space.step_back_limit_m(), archetype.blow_keep_m) - d)      # by the shortest blade's reach, or out to a long body's blow_keep_m (a knife still finds it there)
		need = maxf(need, back)                        # stepping back clears a hand level with the camera, hardly one above it
	if need <= 0.0:
		_push_mps = 0.0
		return
	_push_mps = move_toward(_push_mps, space.standoff_push_mps, space.standoff_push_accel_mps2 * delta)
	var dir: Vector3 = away / d if d > 0.001 else -p.global_transform.basis.z
	var inward: float = Vector3(velocity.x, 0.0, velocity.z).dot(-dir)
	if inward > 0.0:
		velocity.x += dir.x * inward
		velocity.z += dir.z * inward
	move_and_collide(dir * minf(need, _push_mps * delta))
	_held_off_m = distance_to_target()
	_held_age_s = 0.0


var _fallen_mps: float = 0.0


## P3-W: a body that falls or lies never covers the camera (it may lie at the player's feet). While some part of it is within `camera_clear_m`
## of the eye it is carried away from the player: the root for a death or knockdown clip, the physics bones for a ragdoll (the root does not
## move them). The speed ramps up, so nothing jumps.
func _clear_fallen(delta: float) -> void:
	var p: Player = target() as Player
	if p == null or p.camera == null or skeleton == null or lies_in_hole:
		return
	var eye: Vector3 = p.camera.global_position
	var from: Vector3 = ragdoll.bones[0].global_position if ragdoll != null and not ragdoll.bones.is_empty() else global_position
	var away: Vector3 = Vector3(from.x - p.global_position.x, 0.0, from.z - p.global_position.z)
	var near: bool = away.length() < space.fallen_reach_m and (_ragdoll_gap_m(eye) if ragdoll != null else camera_gap_m(eye)) < archetype.camera_clear_m + space.fallen_margin_m
	_fallen_mps = move_toward(_fallen_mps, space.fallen_clear_mps if near else 0.0, space.fallen_accel_mps2 * delta)
	if _fallen_mps <= 0.0:
		return
	var dir: Vector3 = away.normalized() if away.length() > 0.001 else -p.global_transform.basis.z
	if ragdoll == null or ragdoll.handing_over():       # the root still carries the body
		if _floor_ahead(dir, _fallen_mps * delta):
			move_and_collide(dir * _fallen_mps * delta)
		else:
			_fallen_mps = 0.0                                # at a ledge it stays: a dead body has no gravity and would hang there
		return
	for pb: PhysicalBone3D in ragdoll.bones:
		var along: float = pb.linear_velocity.dot(dir)
		if near == (along < _fallen_mps):      # brought up to the speed while near; braked with it once clear, so it does not slide on
			pb.linear_velocity += dir * (_fallen_mps - along)


## There is ground under the leading side of the capsule after a step of `step_m` along `dir`.
func _floor_ahead(dir: Vector3, step_m: float) -> bool:
	var from: Vector3 = global_position + dir * (capsule_radius + step_m) + Vector3.UP * 0.3
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (0.3 + space.fallen_floor_drop_m), Layers.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## `camera_gap_m` of a ragdoll, from its capsules (outside the skeleton's update the bone poses still say "standing").
func _ragdoll_gap_m(eye: Vector3) -> float:
	var nearest: float = INF
	for pb: PhysicalBone3D in ragdoll.bones:
		var shape: CollisionShape3D = pb.get_child(0) as CollisionShape3D
		var cap: CapsuleShape3D = shape.shape as CapsuleShape3D
		var half: Vector3 = shape.global_transform.basis.y * maxf(cap.height * 0.5 - cap.radius, 0.0)
		var at: Vector3 = Geometry3D.get_closest_point_to_segment(eye, shape.global_position - half, shape.global_position + half)
		nearest = minf(nearest, at.distance_to(eye) - cap.radius - space.fallen_mesh_m)
	return nearest


## Without a navigation mesh the body only slides along what is in its way; when it has pushed against something for a
## moment it side-steps for a while (alternating sides), which is enough to get round a low wall or a post.
func _steer_around(wished: Vector3, current: Vector3, delta: float) -> Vector3:
	if wished.length() < 0.5:
		_stuck_s = 0.0
		return wished
	if _detour_left_s > 0.0:
		_detour_left_s -= delta
		return wished.rotated(Vector3.UP, deg_to_rad(75.0) * _detour_sign)
	if current.length() < wished.length() * 0.25 and get_slide_collision_count() > 0:
		_stuck_s += delta
		if _stuck_s > 0.3:
			_stuck_s = 0.0
			_detour_left_s = 0.8
			_detour_sign = -_detour_sign
	else:
		_stuck_s = maxf(_stuck_s - delta, 0.0)
	return wished


const HEADING_SWEEP_DEG: Array[float] = [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0, 150.0, -150.0]
const HEADING_LOOK_M: float = 3.0          # how far ahead a heading must be free of walls and have floor under it
const HEADING_DROP_M: float = 1.2          # floor must be within this far below the probe point


## The heading closest to `dir` that has no wall within HEADING_LOOK_M and floor ahead of it (no navmesh: the fleeing and
## wandering bodies must not run into a wall or off an edge). Returns the zero vector when every heading is blocked.
func clear_heading(dir: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.01:
		return Vector3.ZERO
	flat = flat.normalized()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = global_position + Vector3.UP * 0.6
	for deg: float in HEADING_SWEEP_DEG:
		var h: Vector3 = flat.rotated(Vector3.UP, deg_to_rad(deg))
		var ahead: Vector3 = from + h * HEADING_LOOK_M
		var wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, ahead, Layers.WORLD | Layers.PIT)
		if not space.intersect_ray(wall).is_empty():
			continue
		var floor_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3.DOWN * (0.6 + HEADING_DROP_M), Layers.WORLD)
		if space.intersect_ray(floor_q).is_empty():
			continue
		return h
	return Vector3.ZERO


func _separation() -> Vector3:
	var push: Vector3 = Vector3.ZERO
	for other: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		if other == self:
			continue
		var o: CombatActor = other as CombatActor
		if o == null or not o.is_alive():
			continue
		var away: Vector3 = global_position - o.global_position
		away.y = 0.0
		var d: float = away.length()
		if d < 1.1 and d > 0.001:
			push += away / d * (1.1 - d) * 3.0
	return push + CarterMare.push_on(global_position)


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func clip_of(logical: StringName) -> StringName:
	return archetype.clips[logical] if archetype.clips.has(logical) else &""


func play(logical: StringName, time_scale: float = 1.0, restart: bool = false) -> void:
	if animator == null:
		return
	var clip: StringName = archetype.clips[logical] if archetype.clips.has(logical) else logical
	animator.play(clip, time_scale, restart)


const SIDE_FROM_DEG: float = 55.0       # moving this far off the way it faces, it steps sideways...
const SIDE_TO_DEG: float = 45.0         # ...until it is within this again
const BACK_FROM_DEG: float = 135.0      # ...and beyond this it walks backwards
const BACK_TO_DEG: float = 125.0
const GAIT_RATE_MIN: float = 0.75
const STOP_MPS: float = 0.15
const START_MPS: float = 0.35
const GAIT_RATE_MAX: float = 1.3
const CHILD_RUN_RATE_MIN: float = 0.2   # setting off, a small one's first steps are as short as it is slow

var _gait: StringName = &""             # the side or back step in use, or "" (forward)
var _loco_now: StringName = &""         # the moving clip in use...
var _loco_since: int = 0                # ...and the physics tick it began
var _still_ticks: int = 0               # ticks it has wanted to move and not yet got going


## "strafe_l", "strafe_r", "walk_back" or "" for `off_deg`, the angle of the movement off the facing (positive: to the actor's own right),
## with `now` the one in use: each holds a little beyond where it began, so that it does not flicker.
static func gait_for(off_deg: float, now: StringName) -> StringName:
	var a: float = absf(off_deg)
	if a > (BACK_TO_DEG if now == &"walk_back" else BACK_FROM_DEG):
		return &"walk_back"
	if a > (SIDE_TO_DEG if now != &"" else SIDE_FROM_DEG):
		return &"strafe_r" if off_deg > 0.0 else &"strafe_l"
	return &""


## m/s of the logical step `gait` at playback rate 1; 0 when the body has no clip for it.
func _gait_speed(gait: StringName) -> float:
	if gait == &"" or not archetype.clips.has(gait) or (gait == &"advance" and _empty_handed()):
		return 0.0                  # the step forward of a stance holds a weapon: with none in hand it walks
	var own: float = archetype.gait_speeds.get(gait, archetype.gait_speeds.get(archetype.clips[gait], 0.0))
	return own * legs


## `speed`, held to what the clip of the side or back step can carry without the feet sliding; unchanged when the body has no such clip.
func step_speed(gait: StringName, speed: float) -> float:
	var own: float = _gait_speed(gait)
	return minf(speed, own * GAIT_RATE_MAX) if own > 0.0 else speed


## Alerted to a target near enough, and not running from it: the body stands and walks in its stance (if it has the clips).
func is_fighting() -> bool:
	if brain == null or brain.fled or brain.state in [Brain.S.IDLE, Brain.S.FLEE, Brain.S.COWER, Brain.S.DEAD]:
		return false
	return distance_to_target() <= archetype.guard_from_m


## Nothing in hand (knocked out of it, or never held): the stance would close the hands round nothing.
func _empty_handed() -> bool:
	return disarmed or weapon_def == null


## The logical clip of standing still: `guard` in a fight with a weapon in hand, else `idle`.
func standing_clip() -> StringName:
	return &"guard" if archetype.clips.has(&"guard") and is_fighting() and not _empty_handed() else &"idle"


## The clip of the moving gait `logical` carries `s` m/s without the feet sliding.
func _carries(logical: StringName, s: float) -> bool:
	if logical == &"walk":
		return s >= archetype.walk_speed * legs * 0.7 and s <= archetype.walk_speed * legs * 1.4
	if logical == &"run":
		return s >= archetype.run_speed * stride * legs * 0.8 and s <= archetype.run_speed * stride * legs * 1.3
	var own: float = _gait_speed(logical)
	return s >= own * GAIT_RATE_MIN * 0.5 and s <= own * GAIT_RATE_MAX        # a step may creep a little


## Idle, walk or run by the speed the body actually has; a side or back step when it moves so against the way it faces.
func play_locomotion() -> void:
	var s: float = horizontal_speed()
	# In a fight a body that creeps about the threshold does not flicker between standing and stepping.
	var from_s: float = 0.25 if not is_fighting() else (STOP_MPS if _loco_now != &"" else START_MPS)
	if s < from_s:
		# Just setting off (out of a blow, or turning about): what runs goes on for a moment, not a stance for two ticks.
		if is_fighting() and _wish.length_squared() > 0.25 and _still_ticks < roundi(FightMotionTuning.load_default().gait_dwell_s * float(Engine.physics_ticks_per_second)):
			_still_ticks += 1
			return
		_loco_now = &""
		play(standing_clip())
		return
	_still_ticks = 0
	var local: Vector3 = global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	_gait = gait_for(rad_to_deg(atan2(local.x, -local.z)), _gait)
	var logical: StringName = _gait
	var calm_child: bool = is_child() and not is_fighting()
	var pick_mps: float = s
	if calm_child and _wish.length_squared() > 0.0625:      # a child held up jerks about: walk or run is picked by what it is after
		pick_mps = _wish.length()
	elif calm_child and (_loco_now == &"walk" or _loco_now == &"run"):
		pick_mps = 0.0 if _loco_now == &"walk" else INF       # coming to a stop it ends in the gait it has, not in a step or two of the other
	if _gait_speed(logical) <= 0.0:
		var runs: bool = pick_mps >= (archetype.walk_speed + archetype.run_speed) * 0.55
		if calm_child:                   # between the fastest its walk clip carries and the slowest its run does
			var alike: float = (archetype.walk_speed * walk_rate_max + archetype.run_speed * stride * 0.8) * 0.5
			runs = pick_mps > alike + (-CHILD_GAIT_BAND if _loco_now == &"run" else CHILD_GAIT_BAND)
		if runs:
			logical = &"run"
		elif _gait_speed(&"advance") > 0.0 and is_fighting():
			logical = &"advance"
		else:
			logical = &"walk"
	# A gait is kept for a moment, unless something else (a blow, an attack, standing) has played since.
	var now: int = Engine.get_physics_frames()
	if logical != _loco_now:
		var held: bool = _loco_now != &"" and animator != null and animator.current == clip_of(_loco_now) and is_fighting() and _carries(_loco_now, s) \
				and now - _loco_since < roundi(FightMotionTuning.load_default().gait_dwell_s * float(Engine.physics_ticks_per_second))
		if held:
			logical = _loco_now
		else:
			_loco_now = logical
			_loco_since = now
	if logical == &"walk":
		play(logical, clampf(s / maxf(archetype.walk_speed * legs, 0.1), 0.7, walk_rate_max))
	elif logical == &"run":
		var pace: float = s
		if calm_child:                   # as fast as it goes at the end of this tick: a small one is up to its run, or out of it, within four
			pace = Vector2(velocity.x, velocity.z).move_toward(Vector2(_wish.x, _wish.z), archetype.accel * get_physics_process_delta_time()).length()
		play(logical, clampf(pace / maxf(archetype.run_speed * stride * legs, 0.1), CHILD_RUN_RATE_MIN if calm_child else 0.8, 1.3))
	else:
		play(logical, clampf(s / maxf(_gait_speed(logical), 0.1), GAIT_RATE_MIN, GAIT_RATE_MAX))


# --- being hit: the receiver contract of combat ----------------------------------------------------------------

func defender_state() -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.is_player = false
	d.age_group = actor_def.age_group
	d.health = health
	d.health_max = health_max
	d.armour = actor_def.armour
	d.poise = poise
	d.part_damage = part_damage.duplicate()
	d.blocking = blocking and body == Body.LIVE
	d.block_age_s = block_age_s
	d.parry_window_s = archetype.parry_window_s
	d.guard = guard if guard_broken_left_s <= 0.0 else 0.0
	d.resist_tags = actor_def.resist_tags
	d.weak_tags = actor_def.weak_tags
	return d


## The blow came from behind and nothing here is alerted to its attacker.
func is_behind(from: Vector3) -> bool:
	if perception.is_alerted():
		return false
	var to: Vector3 = from - global_position
	to.y = 0.0
	return to.length() > 0.01 and forward().dot(to.normalized()) < -0.2


## True while a blow on this body does nothing (the Three Sisters out of order): no knock-back, flinch or fall, and the swing goes on to the next body.
func is_warded() -> bool:
	return hit_ward.is_valid() and hit_ward.call() == true


func apply_hit(info: HitInfo, result: HitResult) -> void:
	_stir()
	ended_by_head_blow = false
	if body == Body.DEAD or is_protected():
		return
	if hit_gate.is_valid():
		var allowed: bool = hit_gate.call(info)
		if not allowed:
			reacted.emit(&"warded")
			return
	last_info = info
	last_result = result
	hits_taken += 1
	last_hit_age_s = 0.0
	var t: Node3D = target()
	if info.attacker_id == &"player" and t != null:
		perception.alert_to(t.global_position)
		_call_for_help()
	match result.outcome:
		Enums.HitOutcome.EVADED:
			return
		Enums.HitOutcome.PARRIED:
			Audio.play_cue(&"parry_ring", global_position + Vector3.UP * 1.2)
			if t != null and t.has_method(&"on_parried"):
				t.call(&"on_parried", self, result.stagger_s)
			reacted.emit(&"parried")
			return
		Enums.HitOutcome.BLOCKED:
			Audio.play_cue(&"hit_shield_wood" if guard > 0.0 else &"block", info.point if info.point != Vector3.ZERO else chest())
			if brain != null:
				brain.on_blocked(info, result)
			if blocking and body == Body.LIVE and archetype.clips.has(&"block_hit"):      # it still stands: the raised weapon gives way and comes up again
				play(&"block_hit", 1.0, true)
			if result.guard_damage > 0.0:
				guard = maxf(guard - result.guard_damage, 0.0)
			if result.reaction == Enums.Reaction.GUARD_BREAK:
				_shield_break()
			_forward_dismemberment(info, result)
			damaged.emit(info, result)
			return
	# A blow that lands.
	health -= result.damage_dealt
	if result.damage_dealt > 0.0:
		var before: float = part_damage[result.part] if part_damage.has(result.part) else 0.0
		part_damage[result.part] = before + result.damage_dealt
	poise = CombatRules.poise_after(poise, info.stagger)
	if result.part_disabled and _is_leg(result.part):
		slowed = true
	var exact: bool = _exact_hit(info, result)
	_blood(info, result, exact)
	Bus.actor_damaged.emit(actor_id, result)
	Log.info(&"combat", &"actor_hit", {"actor": actor_id, "move": info.move_id, "part": Enums.BodyPart.keys()[result.part],
			"damage": result.damage_dealt, "health": maxf(health, 0.0), "reaction": Enums.Reaction.keys()[result.reaction]})
	var cut_exactly: bool = exact and (get_node(ExactBody.NAME) as ExactBody).booked_cut
	if not cut_exactly:                              # an exact cut takes the place of the joint cut; else that rule still holds
		_forward_dismemberment(info, result)
	if result.wants_sever:
		_on_sever(result.part)
	if result.killed:
		die(info, result)
		damaged.emit(info, result)
		return
	if result.stagger_s > 0.0 or result.reaction == Enums.Reaction.STAGGER:
		apply_stagger(maxf(result.stagger_s, rules.stagger_duration_s), result.part == Enums.BodyPart.HEAD)
		poise = poise_max
	match result.reaction:
		Enums.Reaction.KNOCKDOWN:
			knock_down(info.direction)
		Enums.Reaction.DISARM:
			disarm(info.direction)
		Enums.Reaction.GUARD_BREAK:
			_shield_break()
	if (info.tags & Enums.TAG_HEMLOCK) != 0 and result.damage_dealt > 0.0:
		_take_hemlock(info.direction)
	if result.damage_dealt >= MIN_FLINCH_DAMAGE:
		_react_to_blow(info, result)
	if body == Body.LIVE and result.damage_dealt >= MIN_FLINCH_DAMAGE:
		_pain_cue()
		brain.on_flinch(info, result)
	damaged.emit(info, result)


## Hemlock in a living body (studio/craft/plan.md): slow as with a hurt leg, later down for a while, once each.
func _take_hemlock(push_dir: Vector3) -> void:
	if archetype.not_flesh or body == Body.DEAD:
		return
	poisoned_hits += 1
	var t: CraftTuning = Craft.tuning()
	if poisoned_hits == t.hemlock_slow_hits:
		slowed = true
	if poisoned_hits == t.hemlock_down_hits:
		knock_down(push_dir)
		if body == Body.KNOCKDOWN:
			body_left_s = maxf(body_left_s, t.hemlock_down_s)


## The body takes the blow (AN-5, art-direction.md 5.6): it leans away from it, by its weight and the part hit (the lean also rides on a
## stagger or a knock-down). A flinch (the additive upper-body layer) only plays on a body that is up: whatever it is doing, an attack in
## progress included, goes on underneath. Full-body clips are for the poise breaks (apply_stagger, knock_down).
func _react_to_blow(info: HitInfo, result: HitResult) -> void:
	if animator == null or body == Body.DEAD:
		return
	var hr: HitReactionRules = HitReactionRules.load_default()
	var strength: float = hr.strength_of(result.damage_dealt if result.damage_dealt > 0.0 else info.damage, info.stagger, info.kind)
	var dir: Vector3 = info.direction
	if dir.length() < 0.01 and info.attacker_id == &"player" and target() != null:
		dir = global_position - target().global_position
	animator.hit(dir, strength, result.part, body == Body.LIVE)


func _call_for_help() -> void:
	for other: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var o: CombatActor = other as CombatActor
		if o != null and o != self and o.is_alive() and o.global_position.distance_to(global_position) < archetype.call_for_help_m:
			o.perception.alert_to(target().global_position)


func _is_leg(part: Enums.BodyPart) -> bool:
	return part == Enums.BodyPart.LEG_L or part == Enums.BodyPart.LEG_R


## Trial "exact cuts": the player's blow on an adult human enemy: its wound lies where it struck, and the sword's cut follows
## the drawn blade. False: today's way.
func _exact_hit(info: HitInfo, result: HitResult) -> bool:
	var blow: BladePlane.Blow = exact_blow
	exact_blow = null
	if blow == null or info.attacker_id != &"player" or not _cuts_exactly():
		return false
	var body_cuts: ExactBody = ExactBody.of(self)
	return body_cuts != null and body_cuts.on_hit(blow, info, result)


func _cuts_exactly() -> bool:
	return ExactCuts.enabled and not is_child() and actor_def.age_group == Enums.AgeGroup.ADULT and ExactCuts.tuning().actor_ids.has(actor_def.id)


## Makes what the first exact wound needs before a blow lands; true when there was something to make.
func ready_exact() -> bool:
	return _cuts_exactly() and not has_node(NodePath(String(ExactBody.NAME))) and ExactBody.of(self) != null


## Trial "exact cuts": a club's or a fork's blow that was taken to leave its own wound found no place for it: the usual blood.
func blood_without_wound(info: HitInfo, result: HitResult) -> void:
	_blood(info, result)


func _blood(info: HitInfo, result: HitResult, exact: bool = false) -> void:
	var kind: BloodFx.Kind = BloodFx.Kind.SLASH
	if (info.tags & Enums.TAG_BLUNT) != 0:
		kind = BloodFx.Kind.BLUNT
	elif (info.tags & Enums.TAG_PIERCE) != 0:
		kind = BloodFx.Kind.PIERCE
	var at: Vector3 = info.point if info.point != Vector3.ZERO else chest()
	var normal: Vector3 = info.direction + Vector3.UP * 0.25
	var sev: float = clampf(result.damage_dealt / maxf(health_max * 0.5, 1.0), 0.2, 1.0)
	var child: bool = actor_def.age_group == Enums.AgeGroup.CHILD
	if exact:
		return                                       # ExactBody bursts at the true skin point and draws the wound itself
	var light: bool = info.kind == Enums.MoveKind.LIGHT and not result.killed
	var skin: PackedVector3Array = PackedVector3Array() if child else BloodFx.burst_point(model_root, at, info.direction)
	BloodFx.spawn_hit(at if skin.is_empty() else skin[0], normal if skin.is_empty() else skin[1], sev, kind, child, light, normal)   # what lands on the ground still flies as the blow went
	if not child:
		BloodFx.stain_at(model_root, at, sev, info.direction, info.kind == Enums.MoveKind.HEAVY or result.killed)       # GD 12.3: none on a child


func _pain_cue() -> void:
	if _pain_left_s > 0.0 or archetype.cue_pain == &"":
		return
	_pain_left_s = PAIN_COOLDOWN_S
	Audio.play_cue(archetype.cue_pain, global_position + Vector3.UP * 1.0)


func _forward_dismemberment(info: HitInfo, result: HitResult) -> void:
	var d: Node = get_node_or_null("Dismemberment")
	if d != null and d.has_method(&"on_hit"):
		d.call(&"on_hit", info, result)


## Hook: CombatRules asked for a sever (Ire, limb total over the threshold). The Dismemberment node decides (DismemberGuard)
## and does the cutting in its `on_hit`; this is only the notification for anything that wants to react (barks, morale).
func _on_sever(part: Enums.BodyPart) -> void:
	reacted.emit(&"sever")
	var d: Node = get_node_or_null("Dismemberment")
	if d != null and d.has_method(&"on_sever"):                 # an optional listener on the node (the real one reports by `severed`)
		d.call(&"on_sever", part)


## Bones whose hit zones go with a severed segment (humanoid rig; the wolf is not cut).
const SEVER_BONES: Dictionary[int, Array] = {
	DismemberRules.ARM_UP_L: ["upperarm_l", "lowerarm_l"], DismemberRules.ARM_LO_L: ["lowerarm_l"],
	DismemberRules.ARM_UP_R: ["upperarm_r", "lowerarm_r"], DismemberRules.ARM_LO_R: ["lowerarm_r"],
	DismemberRules.LEG_UP_L: ["thigh_l", "calf_l"], DismemberRules.LEG_LO_L: ["calf_l"],
	DismemberRules.LEG_UP_R: ["thigh_r", "calf_r"], DismemberRules.LEG_LO_R: ["calf_r"],
	DismemberRules.HEAD: ["Head", "neck_01"],
}


## Dismemberment cut `segment` (and what hangs below it): its hit zones go dead, a lost weapon arm drops the weapon, a lost
## leg puts the body on the ground for good: it crawls at the slowed speed, and with both legs gone it bleeds out.
func _on_severed(segment: int) -> void:
	if _torch_hand_cut():
		drop_torch()                                  # on a dead body too
	if body == Body.DEAD:
		return
	var bones: Array = SEVER_BONES[segment] if SEVER_BONES.has(segment) else []
	for z: HitZone in zones:
		var attach: BoneAttachment3D = z.get_parent() as BoneAttachment3D
		if is_instance_valid(z) and attach != null and bones.has(String(attach.bone_name)):
			z.collision_layer = 0
	var leg: bool = segment == DismemberRules.LEG_UP_L or segment == DismemberRules.LEG_UP_R \
			or segment == DismemberRules.LEG_LO_L or segment == DismemberRules.LEG_LO_R
	var right: bool = segment == DismemberRules.ARM_UP_R or segment == DismemberRules.ARM_LO_R or segment == DismemberRules.HAND_R
	var arm: bool = right or segment == DismemberRules.ARM_UP_L or segment == DismemberRules.ARM_LO_L \
			or segment == DismemberRules.HAND_L
	if not ExactCuts.enabled:                            # (a severed hand counting as an arm comes with the exact cuts)
		right = segment == DismemberRules.ARM_UP_R or segment == DismemberRules.ARM_LO_R
		arm = arm and segment != DismemberRules.HAND_L and segment != DismemberRules.HAND_R
	if leg:
		var left: bool = segment == DismemberRules.LEG_UP_L or segment == DismemberRules.LEG_LO_L
		if not _legs_cut.has(left):                      # the lower leg after the upper one is the same leg
			_legs_cut[left] = true
			legs_lost = _legs_cut.size()
		slowed = true
		if legs_lost >= 2:
			die(last_info)
			return
		if not (ExactCuts.enabled and health <= 0.0):    # the blow that cut it kills: it falls dead, not down first
			knock_down(last_info.direction if last_info != null else Vector3.ZERO)
	elif arm:
		_arms_cut[right] = true
		arms_lost = _arms_cut.size() if ExactCuts.enabled else arms_lost + 1
		if right == String(archetype.hand_bone).ends_with("_r"):
			disarm(last_info.direction if last_info != null else Vector3.ZERO)
	reacted.emit(&"sever")


# --- reactions of the body -------------------------------------------------------------------------------------

func apply_stagger(seconds: float, head: bool = false) -> void:
	_stir()
	if body == Body.DEAD or body == Body.KNOCKDOWN or body == Body.RISING or body == Body.DOWNED or is_protected():
		return
	body = Body.STAGGER
	body_left_s = maxf(body_left_s, seconds)
	blocking = false
	brain.on_disabled()
	var blow: Vector3 = _fresh_blow_way()
	if animator != null:
		var logical: StringName = &"stagger_head" if head and archetype.clips.has(&"stagger_head") else &"stagger"
		var rate: float = 1.0
		var side: float = (global_transform.basis.inverse() * blow).x
		var thrown: StringName = &"stagger_r" if side > 0.0 else &"stagger_l"
		if absf(side) >= STAGGER_SIDE_MIN and archetype.clips.has(thrown):
			logical = thrown
			rate = clampf(animator.length_of(archetype.clips[thrown]) / maxf(body_left_s, 0.01), STAGGER_RATE_MIN, STAGGER_RATE_MAX)
		animator.play_then(clip_of(logical), clip_of(standing_clip()), rate)
	_reel_m = _reel_room_m()
	if _reel_m > 0.01 and blow != Vector3.ZERO:
		_reel_dir = blow
		_reel_t = 0.0
	reacted.emit(&"stagger")


## How far a stagger drives it back: stagger_step_m, but never out of the reach of the weapon that struck (the next blow of a knife must land too).
func _reel_room_m() -> float:
	var p: Player = target() as Player
	var held: WeaponDef = p.combat.drawn_weapon() if p != null else null
	if held == null or held.reach <= 0.0:
		return archetype.stagger_step_m
	return clampf(held.reach + space.step_back_past_reach_m - distance_to_target(), 0.0, archetype.stagger_step_m)


## The flat way of the blow that has just landed (a broken block budget comes with one), or zero when none has (a parry).
func _fresh_blow_way() -> Vector3:
	if last_info == null or last_hit_age_s > FRESH_BLOW_S:
		return Vector3.ZERO
	return Vector3(last_info.direction.x, 0.0, last_info.direction.z).normalized()


func knock_down(push_dir: Vector3) -> void:
	_stir()
	if body == Body.DEAD or body == Body.RISING or body == Body.DOWNED or is_protected():
		return
	var lying_s: float = body_left_s if body == Body.KNOCKDOWN else 0.0    # hemlock holds longer than a blow does
	body = Body.KNOCKDOWN
	_reel_t = -1.0
	body_left_s = maxf(archetype.knockdown_s, lying_s)
	blocking = false
	var poisoned: bool = poisoned_hits >= Craft.tuning().hemlock_slow_hits
	if legs_lost == 0 and not poisoned and part_damage.get(Enums.BodyPart.LEG_L, 0.0) + part_damage.get(Enums.BodyPart.LEG_R, 0.0) < rules.leg_knockdown_damage:
		slowed = false
	var flat: Vector3 = Vector3(push_dir.x, 0.0, push_dir.z)
	if flat.length() > 0.01:
		velocity += flat.normalized() * 2.5
	brain.on_disabled()
	play(&"knockdown", 1.0, true)
	Audio.play_cue(&"body_fall", global_position)
	reacted.emit(&"knockdown")


## Its wave has dissolved: it breaks off and walks away from the player (the director frees it out of sight). No more blows, no tokens.
func leave_fight() -> void:
	if body == Body.DEAD:
		return
	_stir()
	blocking = false
	brain.on_disabled()                  # the token and the booked blow go back
	brain = LeaveBrain.new()
	brain.setup(self)
	remove_from_group(GroupNames.HOSTILE)


## Cowed, it breaks and runs (a HumanoidBrain): the token and the booked blow go back and nobody counts it a foe any more.
func run_off() -> void:
	var b: HumanoidBrain = brain as HumanoidBrain
	if body == Body.DEAD or b == null:
		return
	_stir()
	blocking = false
	b.flee_now()
	remove_from_group(GroupNames.HOSTILE)


## A risen one whose wave has dissolved goes back into the earth over `seconds`, for good, and is freed.
func sink_for_good(seconds: float) -> void:
	if body == Body.DEAD or _gone_mps > 0.0:
		return
	_stir()
	brain.on_disabled()
	var lying: bool = body == Body.DOWNED
	body = Body.DOWNED
	body_left_s = maxf(seconds, 0.1)
	_rise_depth_m = _ambush_tuning().rise_depth_m
	_gone_mps = _rise_depth_m / body_left_s
	blocking = false
	collision_layer = 0
	ActorZones.set_enabled(zones, false)
	remove_from_group(GroupNames.HOSTILE)
	if not lying:
		play(&"idle", 1.0, true)
	if not _sunk:
		GraveBurst.make(get_parent(), global_position + Vector3(0.0, -0.04, 0.0), _ambush_tuning().grave_burst_keep, get_instance_id())
		Audio.play_cue(&"ambush_dig", global_position)


func _body_free() -> void:
	if _gone_mps > 0.0 and body == Body.DOWNED:
		queue_free()
		return
	if body == Body.RISING:
		_finish_rise()
		return
	if body == Body.DOWNED:
		_get_up_again()
		return
	var was_down: bool = body == Body.KNOCKDOWN
	body = Body.LIVE
	poise = poise_max
	if was_down:
		part_damage.erase(Enums.BodyPart.LEG_L)
		part_damage.erase(Enums.BodyPart.LEG_R)
		got_up.emit()
	brain.on_recovered()


func disarm(push_dir: Vector3) -> void:
	if disarmed or weapon_def == null:
		return
	disarmed = true
	var where: Transform3D = weapon_node.global_transform if weapon_node != null else Transform3D(Basis.IDENTITY, chest())
	if weapon_node != null:
		weapon_node.queue_free()
		weapon_node = null
	if weapon_grip != null:
		weapon_grip.let_go()
	var flat: Vector3 = Vector3(push_dir.x, 0.0, push_dir.z)
	var push: Vector3 = (flat.normalized() * 1.5 if flat.length() > 0.01 else Vector3.ZERO) + Vector3.UP * 1.2
	DroppedWeapon.spawn(get_parent(), weapon_def, where, push)
	reacted.emit(&"disarm")
	brain.on_disarmed()


## Hook (M2-08 "shield break"): a shield or the weapon guard was broken by a heavy swing.
func _shield_break() -> void:
	guard = 0.0
	guard_broken_left_s = rules.guard_broken_s
	blocking = false
	reacted.emit(&"guard_break")
	apply_stagger(rules.stagger_duration_s * 0.75)
	Audio.play_cue(&"hit_shield_wood", chest())


## `info` is the killing blow; null for a death with no blow (bleeding, fire): the killer is then `by`, who caused it, else
## `&"fire"`. Witnesses are those who see the death. `result` says what part a blow hit.
func die(info: HitInfo, result: HitResult = null, by: StringName = KILLER_FIRE) -> void:
	_stir()
	if body == Body.DEAD or is_protected():
		return
	if archetype.immortal:
		health = health_max
		part_damage.clear()
		return
	if archetype.revives and result != null:
		ended_by_head_blow = is_final_head_blow(info, result.part, body, _ambush_tuning().revive_head_blow_damage)
	if archetype.revives and not ended_by_head_blow and _wants_to_get_up(info):
		_go_down()
		return
	var was_downed: bool = body == Body.DOWNED      # it lies already, in the death clip: that is not played again from standing
	body = Body.DEAD
	if torch_grip != null and not (archetype.ragdoll and skeleton != null):
		torch_grip.holding = false                 # a ragdoll takes the arm at the hand-over (_hand_to_ragdoll), as it is seen until then
	blocking = false
	health = 0.0
	set_eyes_open(false)
	brain.on_death()
	ActorZones.set_enabled(zones, false)
	collision_layer = 0
	if archetype.cue_death != &"":
		Audio.play_cue(archetype.cue_death, global_position + Vector3.UP * 0.8)
	Audio.play_cue(&"body_fall", global_position)
	var killer: StringName = info.attacker_id if info != null else by
	Game.kill_npc(actor_id, killer, WitnessService.count_kill(self, killer), of_ambush == &"")   # books the death and emits Bus.actor_died (architecture.md 5.2)
	died.emit(self, info)
	if archetype.ragdoll and skeleton != null and not lies_in_hole:
		if model_root != null:
			model_root.position.y = _rest_y             # one that was sinking: the physics bones start on the ground, not under it
		_start_ragdoll(info)
	else:
		play(&"death", 1.0, not was_downed)
	_settle_skirt(false)
	BloodFx.pool(global_position + Vector3.UP * 0.1, 0.5, actor_def.age_group == Enums.AgeGroup.CHILD)
	_register_corpse()


## True when a killing blow `info` on `part` really ends it: not one that only goes down (the Revived) or cannot die.
## Asked before `die`, in the posture the blow found.
func dies_of(info: HitInfo, part: Enums.BodyPart) -> bool:
	if archetype.immortal:
		return false
	return not archetype.revives or is_final_head_blow(info, part, body, strong_blow_damage()) or not _wants_to_get_up(info)


## The damage from which any melee blow counts as strong (is_strong_blow).
func strong_blow_damage() -> float:
	return _ambush_tuning().revive_head_blow_damage


# --- the Revived (8.8): up out of the ground, down, up again unless beheaded, burned or head-struck ------------------

## Comes up out of the ground over `seconds` (after `delay_s` under it): the earth bursts, the model climbs from `rise_depth_m` under the
## floor (hands first, then head and torso, then it stands), nothing hits it and it hits nothing, and the brain does not act until it is up.
func begin_rise(seconds: float, from_ground: bool = true, delay_s: float = 0.0) -> void:
	if body == Body.DEAD or model_root == null:
		return
	var tun: AmbushTuning = _ambush_tuning()
	body = Body.RISING
	_rise_total_s = maxf(seconds, 0.1)
	_rise_sinks = from_ground
	_rise_depth_m = tun.rise_depth_m
	body_left_s = _rise_total_s + maxf(delay_s, 0.0)
	blocking = false
	rises_made += 1
	ActorZones.set_enabled(zones, false)
	collision_layer = 0
	brain.on_disabled()
	if from_ground:
		model_root.position.y = _rest_y - _rise_depth_m
	_rise_started = delay_s <= 0.0
	if _rise_started:
		_start_rise_show()
	else:
		play(&"idle", 1.0, true)


## The earth breaks, the clip starts, the cue sounds.
func _start_rise_show() -> void:
	_rise_started = true
	var tun: AmbushTuning = _ambush_tuning()
	var ground: Vector3 = global_position + Vector3(0.0, -0.04, 0.0)
	if _rise_sinks and is_inside_tree():
		GraveBurst.make(get_parent(), ground, tun.grave_burst_keep, get_instance_id())
		Audio.play_cue(&"ambush_dig", global_position)
	var clip: StringName = archetype.clips[&"rise"] if archetype.clips.has(&"rise") else &"rise"
	var len_s: float = animator.length_of(clip) if animator != null else 0.0
	play(&"rise", len_s / _rise_total_s if len_s > 0.0 else 1.0, true)
	Audio.play_cue(&"ambush_rise", global_position)
	reacted.emit(&"rise")


func _ambush_tuning() -> AmbushTuning:
	if _tuning_ambush == null:
		_tuning_ambush = AmbushTuning.load_default()
	return _tuning_ambush


## True while it is coming up out of the earth (or waiting under it): it cannot attack or be hit.
func is_rising() -> bool:
	return body == Body.RISING


## Progress of the climb 0..1 (0 while it waits under the ground).
func rise_progress() -> float:
	if body != Body.RISING or not _rise_started:
		return 0.0 if body == Body.RISING else 1.0
	return clampf(1.0 - body_left_s / maxf(_rise_total_s, 0.01), 0.0, 1.0)


func _tick_rise() -> void:
	if model_root == null:
		return
	if body == Body.DOWNED:
		_tick_sink()
		return
	if body != Body.RISING:
		return
	if not _rise_started:
		if body_left_s > _rise_total_s:
			return
		_start_rise_show()
	if not _rise_sinks:
		return
	var p: float = rise_progress()
	model_root.position.y = _rest_y - _rise_depth_m * (1.0 - smoothstep(0.08, 0.82, p))


## A downed Revived is taken by the earth over the last `rise_sink_s` of its lying, to come up again out of it.
func _tick_sink() -> void:
	if _gone_mps > 0.0:
		model_root.position.y = move_toward(model_root.position.y, _rest_y - _rise_depth_m, _gone_mps * get_physics_process_delta_time())
		return
	var sink_s: float = _ambush_tuning().rise_sink_s
	_rise_depth_m = _ambush_tuning().rise_depth_m
	if body_left_s > sink_s:
		return
	if not _sunk:
		_sunk = true
		GraveBurst.make(get_parent(), global_position + Vector3(0.0, -0.04, 0.0), _ambush_tuning().grave_burst_keep, get_instance_id())
		Audio.play_cue(&"ambush_dig", global_position)
	model_root.position.y = _rest_y - _rise_depth_m * smoothstep(0.0, 1.0, 1.0 - body_left_s / maxf(sink_s, 0.01))


func _finish_rise() -> void:
	body = Body.LIVE
	_sunk = false
	poise = poise_max
	if model_root != null:
		model_root.position.y = _rest_y
	ActorZones.set_enabled(zones, true)
	collision_layer = Layers.BODY
	play(&"idle", 1.0, true)
	brain.on_recovered()


func is_beheaded() -> bool:
	var cutter: Dismemberment = get_node_or_null("Dismemberment") as Dismemberment
	return cutter != null and (cutter.severed_mask & DismemberRules.bit(DismemberRules.HEAD)) != 0


func is_burned() -> bool:
	return _burned


## A strong melee blow to the head of one still in the fight (staggered or knocked down too) ends a Revived for good: heavy, a
## riposte, or `min_damage` and more. The head stays on. One that is down to rise again (DOWNED) is not ended by it.
static func is_final_head_blow(info: HitInfo, part: Enums.BodyPart, posture: Body, min_damage: float) -> bool:
	if info == null or part != Enums.BodyPart.HEAD or (posture != Body.LIVE and posture != Body.STAGGER and posture != Body.KNOCKDOWN):
		return false
	return is_strong_blow(info, min_damage)


## A strong melee blow: heavy, a riposte, or `min_damage` and more.
static func is_strong_blow(info: HitInfo, min_damage: float) -> bool:
	return info != null and DismemberRules.is_melee(info.kind) \
			and (info.kind == Enums.MoveKind.HEAVY or info.kind == Enums.MoveKind.RIPOSTE or info.damage >= min_damage)


func _wants_to_get_up(info: HitInfo) -> bool:
	if _burned or legs_lost >= 2 or info == null or (info.tags & Enums.TAG_FIRE) != 0 or is_beheaded():
		return false
	if body == Body.DOWNED:
		return true                                     # a blow on one that lies keeps it down, and does not end it
	if _tuning_ambush == null:
		_tuning_ambush = AmbushTuning.load_default()
	return revives_used < _tuning_ambush.revive_max


func _go_down() -> void:
	if body == Body.DOWNED:
		return
	if _tuning_ambush == null:
		_tuning_ambush = AmbushTuning.load_default()
	revives_used += 1
	body = Body.DOWNED
	body_left_s = _tuning_ambush.revive_s
	blocking = false
	health = 0.0
	collision_layer = 0
	brain.on_disabled()
	play(&"death", 1.0, true)
	if archetype.cue_death != &"":
		Audio.play_cue(archetype.cue_death, global_position + Vector3.UP * 0.8)
	Audio.play_cue(&"body_fall", global_position)
	reacted.emit(&"down")


func _get_up_again() -> void:
	if _tuning_ambush == null:
		_tuning_ambush = AmbushTuning.load_default()
	health = health_max * _tuning_ambush.revive_health_frac
	part_damage.clear()
	begin_rise(_tuning_ambush.rise_s, true)


func _start_ragdoll(info: HitInfo) -> void:
	ragdoll = ActorRagdoll.new()
	var tun: RagdollTuning = RagdollTuning.load_default()
	var part: Enums.BodyPart = Enums.BodyPart.TORSO
	if info != null:
		part = info.part
	var kind: StringName = tun.kind_of(info, part)
	var from: Vector3 = global_position              # no line to an attacker: the blow's own direction leads
	var t: Node3D = target()
	if t != null and (info == null or info.attacker_id == &"player"):
		from = t.global_position
	var blow: RagdollBlow = RagdollBlow.make(info, kind, part, from, global_position, forward())
	var wait: float = -1.0
	if animator == null:
		wait = 0.0
	elif kind == RagdollTuning.NONE:
		wait = ActorAnimator.rules().fade_ragdoll_s
	else:
		_react_to_killing_blow(info, blow, tun.fall_of(kind))
	var history: Array[ActorRagdoll.Sample] = []
	if _poses != null:
		history = _poses.history()
	if ExactCuts.enabled:                               # trial "exact cuts"
		ragdoll.breaks = _broken_limbs()                # a broken limb hangs and bends at its break
		ragdoll.on_simulating = _join_pile.bind(ragdoll)    # bodies rest on one another
	ragdoll.start(skeleton, blow, history, wait, _hand_to_ragdoll)


## A dead body in a long skirt: the cloth sags (SkirtSettle). `at_once`: a corpse laid out again has settled long ago.
func _settle_skirt(at_once: bool) -> void:
	if skeleton != null and not has_node(NodePath(SkirtSettle.NODE_NAME)):
		SkirtSettle.attach(self, skeleton, ragdoll, at_once)


## The limbs a club has broken (ExactBody), as the fall needs them.
func _broken_limbs() -> Array[ExactBrokenLimb]:
	var out: Array[ExactBrokenLimb] = []
	var held: Dictionary = get_meta(ExactBody.BROKEN_META, {})
	for limb: ExactBrokenLimb in held.values():
		if is_instance_valid(limb):
			out.append(limb)
	return out


func _join_pile(rag: ActorRagdoll) -> void:
	ExactPile.of(self).add_ragdoll(rag)


## The hit reaction of a living body, larger: it is what shows the blow before the body falls.
func _react_to_killing_blow(info: HitInfo, blow: RagdollBlow, how: RagdollFall) -> void:
	var hr: HitReactionRules = HitReactionRules.load_default()
	var strength: float = hr.strength_of(info.damage, info.stagger, info.kind)
	animator.hit(forward() if how.lean_forward else blow.flat, strength * how.lean_mult, blow.part, true)


## The bodies take over: the lean that is seen is written onto the bones they start from, and the animation stops.
func _hand_to_ragdoll() -> void:
	if torch_grip != null and is_instance_valid(torch_grip):
		torch_grip.hand_over()                    # an arm raised with a torch falls from where it is, not from where the clip had it
	if animator == null:
		return
	if animator.inertia != null:
		animator.inertia.stop()
	if animator.lean != null:
		animator.lean.apply_lean()
		animator.lean.lean_vec = Vector3.ZERO
		animator.lean.buckle = 0.0
	animator.stop()


## The last two poses of a body that would fall as a ragdoll: its motion goes on into the fall.
func _keep_pose() -> void:
	if not archetype.ragdoll or skeleton == null:
		return
	if _poses == null:
		_poses = ActorRagdoll.Recorder.new(skeleton)
	_poses.record()


func _register_corpse() -> void:
	_corpses.append(self)
	var loose: Array[CombatActor] = []
	for c: CombatActor in _corpses:
		if is_instance_valid(c) and not c.is_in_group(KEPT_CORPSE_GROUP):
			loose.append(c)
	for i: int in range(loose.size() - CORPSE_LIMIT):
		_corpses.erase(loose[i])
		loose[i].queue_free()


## A corpse laid out again in a rebuilt valley: dead already, so nothing is booked, and no blood or cry.
func lie_dead() -> void:
	body = Body.DEAD
	health = 0.0
	blocking = false
	set_eyes_open(false)
	brain.on_death()
	ActorZones.set_enabled(zones, false)
	collision_layer = 0
	play(&"death", 1.0, true)
	if animator != null:
		animator.tick(animator.length_of(clip_of(&"death")))     # the fade over
		animator.tree.advance(0.0)                              # the clip begun...
		animator.tree.advance(animator.length_of(clip_of(&"death")))   # ...and at its end
	_settle_skirt(true)
	_register_corpse()


func _tick_corpse(delta: float) -> void:
	_dead_timer_s += delta
	if is_on_floor() or _dead_timer_s > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)


func _on_actor_died(who: StringName, _killer: StringName, _witnesses: int) -> void:
	if who == actor_id or body == Body.DEAD or brain == null:
		return
	for other: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var o: CombatActor = other as CombatActor
		if o != null and o.actor_id == who:
			if o.global_position.distance_to(global_position) < archetype.ally_death_hear_m:
				brain.on_ally_died(o)
			return


# --- striking ---------------------------------------------------------------------------------------------------

## The part of the player an enemy blow aims at, from a roll in 0..1 (shares in the ArchetypeDef).
func _strike_part(roll: float) -> Enums.BodyPart:
	var edge: float = archetype.strike_torso_frac
	if roll < edge:
		return Enums.BodyPart.TORSO
	edge += archetype.strike_arm_frac
	if roll < edge:
		return Enums.BodyPart.ARM_L
	edge += archetype.strike_leg_frac
	if roll < edge:
		return Enums.BodyPart.LEG_L
	return Enums.BodyPart.HEAD


## A wall, a door or a crate between this body's chest and `t`'s (the world layers; bodies do not count).
func _wall_between(t: Node3D) -> bool:
	if not is_inside_tree():
		return false
	var from: Vector3 = global_position + Vector3.UP * 1.0
	var to: Vector3 = t.global_position + Vector3.UP * 1.0
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DOOR)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## One blow of `atk` against the target, if it is in reach and in front. Returns the HitResult, or null for a miss.
func strike(atk: AttackDef) -> HitResult:
	var t: Node3D = target()
	if t == null:
		return null
	var to: Vector3 = t.global_position - global_position
	var dy: float = to.y
	to.y = 0.0
	var dist: float = to.length()
	if dist > blow_reach_m(atk) or absf(dy) > 1.4:
		return null
	if dist > 0.05 and forward().dot(to.normalized()) < cos(deg_to_rad(atk.arc_deg * 0.5)):
		return null
	if _wall_between(t):
		return null                                      # a blow does not go through a wall (a nook, a crate, the platform)
	var armed: WeaponDef = null if disarmed else weapon_def
	var info: HitInfo = EnemyHit.build(actor_id, actor_def.faction, atk, armed, actor_def.severity)
	var roll: float = _rng.randf()
	info.part = _strike_part(roll)
	info.damage *= damage_mult
	info.point = t.global_position + Vector3.UP * 1.1
	info.direction = to.normalized() if dist > 0.01 else forward()
	var result: HitResult = EnemyHit.land(info, t, self, rules, in_wave)
	attacks_landed += 1
	if result != null:
		var cue: StringName = atk.hit_cue if atk.hit_cue != &"" else archetype.hit_flesh_cue
		if result.outcome == Enums.HitOutcome.HIT:       # a block or a parry is rung by the one who turned it aside
			Audio.play_cue(cue, info.point)
		Bus.noise_made.emit(global_position, detection.hearing_combat_m, actor_id)
		Audio.combat_ping()
	return result
