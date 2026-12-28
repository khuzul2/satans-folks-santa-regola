class_name OffHand
extends RefCounted
## The left hand (game-design.md 8.4): it holds ONE thing, a lantern or a torch, a ward (relic) or a shield. A two-handed
## weapon needs both hands, so the light is dropped and burns on the ground (DroppedLight) until it is picked up, drowned
## or trampled. Shield and ward are stowed, and come back with the next one-handed weapon.
## Player owns one; PlayerCombat tells it about weapon changes; FpRig puts the hand on the held item.

signal changed(kind: Kind)
signal light_dropped(light: DroppedLight)
signal light_picked_up(kind: StringName)
signal shield_broken()

enum Kind { NONE, LANTERN, TORCH, WARD, SHIELD }

const ACTION_CYCLE: StringName = &"offhand_cycle"
const BANDAGE_SCENE: String = "res://scenes/props/held/bandage_roll.tscn"
const GRIP_BANDAGE: Vector3 = Vector3(0.0, 0.0, 0.03)
const WARD_SCENE: String = "res://scenes/props/held/relic.tscn"
const WARD_MATERIALS: Dictionary[String, String] = {"held_pewter": "mat_brass.tres", "held_rust": "mat_rust.tres"}
const SHIELD_PATH: StringName = &"shd_buckler"
const GRIP_WARD: Vector3 = Vector3(0.0, 0.07, 0.0)
const GRIP_SHIELD: Vector3 = Vector3(0.0, 0.02, 0.05)
## P3-V: the raised buckler faces the threat (its face is -Z): pitch and yaw as before, and the roll about its own face that leaves the authored fist the
## easiest wrist at the guard position.
const GUARD_PITCH_DEG: float = -4.0
const GUARD_YAW_DEG: float = 6.0
const GUARD_ROLL_DEG: float = 0.0

var player: Player
var kind: Kind = Kind.LANTERN
var owned: Array[Kind] = [Kind.LANTERN]
var torch: PlayerLantern
var ward_node: Node3D
var shield_node: Node3D
var bandage_node: Node3D
var _bandage_on: bool = false
var shield: WeaponDef
var shield_guard: float = 0.0
var shield_broken_left: float = 0.0
var since_hit_s: float = 99.0
var guard_t: float = 0.0              # 0 carried, 1 raised in a block
var dropped: Array[DroppedLight] = []
var _open: bool = false                 # the player is dead and holds nothing any more
var candle: Node3D                      # the dream village's candle: while it is here it is all the hand holds
var put_by: bool = false              # the hands are empty for now (put_aside)
var _rig: FpRig
var _stashed: Kind = Kind.NONE
var _tuning: PlayerTuning
var _rules: CombatTuning
var _time: float = 0.0


func _init(owner_player: Player) -> void:
	player = owner_player
	_tuning = player.tuning
	_rules = load("res://content/rules/combat.tres") as CombatTuning


func bind_rig(r: FpRig) -> void:
	_rig = r
	_refresh_rig()


# --- what is held -------------------------------------------------------------------------------------------------

func holds_shield() -> bool:
	return kind == Kind.SHIELD and shield_broken_left <= 0.0


func shield_def() -> WeaponDef:
	return shield if kind == Kind.SHIELD else null


func held_light() -> PlayerLantern:
	if kind == Kind.LANTERN:
		return player.lantern
	if kind == Kind.TORCH:
		return torch
	return null


func carries_lit_light() -> bool:
	var l: PlayerLantern = held_light()
	return l != null and l.lit


func is_two_handed_weapon() -> bool:
	return player.combat != null and player.combat.weapon != null and player.combat.weapon.hands >= 2


## Gives the player an item of the off hand (an inventory pick-up, an arena, a test).
func grant(k: Kind) -> void:
	if owned.has(k) or k == Kind.NONE:
		return
	owned.append(k)
	match k:
		Kind.TORCH:
			if torch == null:
				torch = PlayerLantern.new()
				torch.name = "HandTorch"
				player.camera.add_child(torch)
				torch.setup(player, true, PlayerLantern.KIND_TORCH)
				torch.held = false
		Kind.WARD:
			_make_ward()
		Kind.SHIELD:
			_make_shield()


func _make_ward() -> void:
	if ward_node != null:
		return
	var src: Node = (load(WARD_SCENE) as PackedScene).instantiate()
	var mesh: Node3D = src.get_node("Mesh") as Node3D
	src.remove_child(mesh)
	src.free()
	ward_node = Node3D.new()
	ward_node.name = "Ward"
	ward_node.add_child(mesh)
	_dress(ward_node, WARD_MATERIALS)
	player.camera.add_child(ward_node)
	ward_node.visible = false


func _make_bandage() -> void:
	if bandage_node != null:
		return
	var src: Node = (load(BANDAGE_SCENE) as PackedScene).instantiate()
	var mesh: Node3D = src.get_node("Mesh") as Node3D
	src.remove_child(mesh)
	src.free()
	bandage_node = Node3D.new()
	bandage_node.name = "BandageRoll"
	bandage_node.add_child(mesh)
	bandage_node.scale = Vector3.ONE * _tuning.bandage_scale
	_dress_linen(bandage_node)
	player.camera.add_child(bandage_node)
	bandage_node.visible = false


## P3-K: while the bandage key is held the off hand puts the lantern aside and winds a roll round the wrist: the roll rides a small ring
## about the forearm and turns, by the progress of the bandaging. Returns the push (camera space) that lowers the light.
func _tick_bandage() -> Vector3:
	var on: bool = player.wounds != null and player.wounds.bandaging
	if on != _bandage_on:
		_bandage_on = on
		_make_bandage()
		bandage_node.visible = on
		if _rig != null:
			if on:
				_rig.off_item = bandage_node
				_rig.off_item_id = &""
				_rig.off_item_grip = GRIP_BANDAGE
			else:
				_refresh_rig()
	if not on:
		if _rig != null and _rig.arms != null:
			_rig.arms.set_bandage_wrap(0.0)
		return Vector3.ZERO
	var r: float = player.wounds.bandage_ratio()
	if _rig != null and _rig.arms != null:
		_rig.arms.set_bandage_wrap(r)
	var a: float = r * TAU * _tuning.bandage_turns
	bandage_node.scale = Vector3.ONE * _tuning.bandage_scale * (1.0 - 0.4 * r)          # the roll shrinks as it unwinds
	bandage_node.position = _tuning.bandage_pos + Vector3(cos(a) * _tuning.bandage_circle_m, sin(a) * _tuning.bandage_circle_m * 0.6, 0.0)
	# the roll lies along the hand's handle axis (camera Y) and turns about its own axis
	bandage_node.basis = Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-25.0)) * Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5) * Basis(Vector3(1.0, 0.0, 0.0), a)
	return Vector3(0.0, -_tuning.bandage_lantern_drop_m * minf(r * 8.0 + 0.5, 1.0), 0.0)


## P3-O: the roll is dull undyed linen with a soot-grey edge, not the pale slab of the forged material.
func _dress_linen(node: Node) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers |= FpRig.WEAPON_LAYER
		mi.material_override = FpArms.linen()
	for c: Node in node.get_children():
		_dress_linen(c)


func _make_shield() -> void:
	if shield_node != null:
		return
	shield = Content.weapon(SHIELD_PATH)
	shield_guard = shield.guard
	shield_node = shield.model.instantiate() as Node3D
	shield_node.name = "Shield"
	shield_node.scale = Vector3.ONE * _tuning.shield_scale
	_dress(shield_node, FpRig.MATERIALS)
	player.camera.add_child(shield_node)
	shield_node.visible = false


func _dress(node: Node, table: Dictionary[String, String]) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers |= FpRig.WEAPON_LAYER
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(s)
				var key: String = src.resource_name if src != null else ""
				if table.has(key):
					mi.set_surface_override_material(s, _kit(table[key]))
	for c: Node in node.get_children():
		_dress(c, table)


func _kit(file: String) -> Material:
	return FpRig.make_kit(file, (load(FpRig.FEEL_PATH) as CombatFeel).held_metallic_mult)


# --- switching ----------------------------------------------------------------------------------------------------

## Puts `k` in the hand (it must be owned and not on the ground). False when a two-handed weapon is drawn.
func select(k: Kind) -> bool:
	if is_two_handed_weapon() or not (owned.has(k) or k == Kind.NONE):
		return false
	if k == kind:
		return true
	kind = k
	_stashed = Kind.NONE
	_apply_visibility()
	changed.emit(kind)
	return true


## The next owned item after the current one (the off-hand key).
func cycle() -> bool:
	if is_two_handed_weapon() or owned.is_empty():
		return false
	var i: int = owned.find(kind)
	return select(owned[(i + 1) % owned.size()])


func _apply_visibility() -> void:
	var own: bool = candle == null and not _open and not put_by
	player.lantern.held = own and kind == Kind.LANTERN
	if torch != null:
		torch.held = own and kind == Kind.TORCH
	if ward_node != null:
		ward_node.visible = own and kind == Kind.WARD
	if shield_node != null:
		shield_node.visible = own and kind == Kind.SHIELD
	_refresh_rig()


## The dream village (DreamVisit): the candle takes the hand. What the hand held is untouched and comes back with `release_candle`.
func hold_candle(node: Node3D) -> void:
	candle = node
	_apply_visibility()


func release_candle() -> void:
	candle = null
	_apply_visibility()


## In the confessional the hands are empty: what the off hand held goes out of sight as it is, lit or not, and comes back.
func put_aside(aside: bool) -> void:
	put_by = aside
	_apply_visibility()


func _refresh_rig() -> void:
	if _rig == null:
		return
	_rig.lantern = held_light()
	_rig.off_item = null
	_rig.off_item_id = &""
	if _open:
		_rig.lantern = null
		return
	if candle != null:
		_rig.lantern = null
		_rig.off_item = candle
		_rig.off_item_grip = Vector3.ZERO
		return
	if kind == Kind.WARD and ward_node != null:
		_rig.off_item = ward_node
		_rig.off_item_grip = GRIP_WARD
	elif kind == Kind.SHIELD and shield_node != null:
		_rig.off_item = shield_node
		_rig.off_item_grip = GRIP_SHIELD
		_rig.off_item_id = SHIELD_PATH


## PlayerCombat: a weapon was drawn. A two-hander needs both hands: the light drops, shield and ward are stowed.
func on_weapon_changed(w: WeaponDef) -> void:
	if w != null and w.hands >= 2:
		if held_light() != null:
			drop_light()
		elif kind != Kind.NONE:
			_stashed = kind
			kind = Kind.NONE
			_apply_visibility()
			changed.emit(kind)
	elif kind == Kind.NONE and _stashed != Kind.NONE and owned.has(_stashed):
		var back: Kind = _stashed
		_stashed = Kind.NONE
		kind = back
		_apply_visibility()
		changed.emit(kind)


# --- dropping and picking up a light ------------------------------------------------------------------------------

## Drops the lantern or torch in the hand where it burns on the ground. Null when the hand holds no light.
func drop_light() -> DroppedLight:
	var light: PlayerLantern = held_light()
	if light == null:
		return null
	var k: Kind = kind
	var d: DroppedLight = DroppedLight.make(light.kind, light.lit, light.burn_left_s, _tuning, _on_picked)
	var scene: Node = player.get_parent()
	scene.add_child(d)
	var cam: Transform3D = player.camera.global_transform
	d.global_position = cam.origin + cam.basis * Vector3(-0.3, -0.5, -_tuning.drop_forward_m)
	d.linear_velocity = -cam.basis.z * _tuning.drop_speed
	dropped.append(d)
	owned.erase(k)
	kind = Kind.NONE
	_apply_visibility()
	light_dropped.emit(d)
	changed.emit(kind)
	return d


## The hand of a dying player opens (DeathFraming): what it held is gone from the view, and a light falls from `from`
## (camera space) and burns on beside the head. Nothing of it is kept: the run is over, so neither `owned` nor `dropped` (a save reads both) knows of it.
func let_fall(from: Vector3, speed: float) -> DroppedLight:
	if candle != null or _open:
		return null
	var light: PlayerLantern = held_light()
	_open = true
	_apply_visibility()
	if light == null or not light.lit:
		return null
	var d: DroppedLight = DroppedLight.make(light.kind, true, light.burn_left_s, _tuning, Callable())
	d.from_foe = true
	d.last = true
	d.remove_child(d.interactable)
	d.interactable.queue_free()
	player.get_parent().add_child(d)
	var cam: Transform3D = player.camera.global_transform
	d.global_position = cam.origin + cam.basis * from
	d.linear_velocity = -cam.basis.z * speed
	return d


## Puts a light on the ground at `at` without it passing through the hand (a loaded save): it is no longer carried.
func lay(k: Kind, lit: bool, burn_left_s: float, at: Vector3) -> DroppedLight:
	var light_kind: StringName = PlayerLantern.KIND_TORCH if k == Kind.TORCH else PlayerLantern.KIND_LANTERN
	var d: DroppedLight = DroppedLight.make(light_kind, lit, burn_left_s, _tuning, _on_picked)
	player.get_parent().add_child(d)
	d.global_position = at
	dropped.append(d)
	owned.erase(k)
	if kind == k:
		kind = Kind.NONE
		_apply_visibility()
		changed.emit(kind)
	return d


## Interactable callback: takes a dropped light back into the hand (a two-hander forbids it). Whatever was in the hand is stowed.
func _on_picked(actor: Node, d: DroppedLight) -> void:
	if actor == player:
		pick_up(d)


func pick_up(d: DroppedLight) -> bool:
	if is_two_handed_weapon() or not is_instance_valid(d):
		return false
	var k: Kind = _reclaim(d)
	kind = k
	_stashed = Kind.NONE
	_apply_visibility()
	light_picked_up.emit(held_light().kind)
	changed.emit(kind)
	return true


## Every dropped light that is not in `keep` is carried again and goes from the ground (the lights left in the Dream). It
## comes into an empty hand, or with the next bare or one-handed hand while a two-hander is drawn.
func take_back(keep: Array[DroppedLight]) -> void:
	for d: DroppedLight in dropped.duplicate():
		if keep.has(d) or not is_instance_valid(d):
			continue
		var k: Kind = _reclaim(d)
		if kind == Kind.NONE and not select(k):
			_stashed = k


## The light on the ground is the hand's again, lit and burnt down as it lay.
func _reclaim(d: DroppedLight) -> Kind:
	var k: Kind = Kind.TORCH if d.kind == PlayerLantern.KIND_TORCH else Kind.LANTERN
	var light: PlayerLantern = player.lantern
	if k == Kind.TORCH:
		if torch == null:
			grant(Kind.TORCH)
		light = torch
	light.lit = d.lit
	light.burn_left_s = d.burn_left_s
	if k == Kind.LANTERN:
		Game.state.player.lantern_lit = d.lit
	if not owned.has(k):
		owned.append(k)
	dropped.erase(d)
	d.queue_free()
	return k


# --- shield -------------------------------------------------------------------------------------------------------

## Guard to report to CombatRules: 0 without a shield or while it is knocked aside.
func guard_value() -> float:
	return shield_guard if holds_shield() else 0.0


func damage_guard(amount: float) -> void:
	if shield == null or amount <= 0.0:
		return
	shield_guard = maxf(shield_guard - amount, 0.0)
	since_hit_s = 0.0
	if shield_guard <= 0.0 and shield_broken_left <= 0.0:
		shield_broken_left = _rules.guard_broken_s            # knocked aside for 8 s
		shield_broken.emit()


func note_combat() -> void:
	since_hit_s = 0.0


# --- per tick -----------------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	_time += delta
	since_hit_s += delta
	if shield != null:
		shield_broken_left = maxf(shield_broken_left - delta, 0.0)
		if shield_broken_left <= 0.0 and shield_guard <= 0.0 and since_hit_s > _rules.in_combat_window_s:
			shield_guard = shield.guard * 0.25                    # a knocked-aside shield comes back with a little guard
		if since_hit_s > _rules.in_combat_window_s and shield_broken_left <= 0.0:
			shield_guard = minf(shield_guard + _tuning.shield_guard_regen_per_s * delta, shield.guard)
	var raise: float = 1.0 if (player.combat != null and player.combat.guarding) else 0.0
	guard_t = move_toward(guard_t, raise, delta / maxf(player.combat.feel.guard_raise_s, 0.01) if player.combat != null else 1.0)
	var push: Vector3 = Vector3.ZERO
	if player.combat != null:
		var amount: float = player.combat.shove_amount()
		push = player.combat.feel.shove_hand_travel * amount
	push += _tick_bandage()
	if _rig != null:
		push += _rig.off_dip
	if player.lantern != null:
		player.lantern.hand_offset = push
	if torch != null:
		torch.hand_offset = push
	if ward_node != null and ward_node.visible:
		var bob: float = sin(_time * 1.4) * 0.002
		ward_node.position = _tuning.ward_pos + Vector3(0.0, bob, 0.0) + push
		ward_node.rotation = Vector3(deg_to_rad(-10.0), deg_to_rad(20.0), 0.0)
	if shield_node != null and shield_node.visible:
		var broken: float = 1.0 if shield_broken_left > 0.0 else 0.0
		var authored: FpPoseTable.CarriedData = FpPoseTable.carried(SHIELD_PATH)
		var rest: Transform3D = PlayerRanged.transform_of(authored.idle_pose)          # P3-V: carried where the arm was authored
		var raised: float = guard_t * (1.0 - broken)
		var up: Quaternion = Quaternion.from_euler(Vector3(deg_to_rad(GUARD_PITCH_DEG), deg_to_rad(GUARD_YAW_DEG), deg_to_rad(GUARD_ROLL_DEG)))
		var carried: Vector3 = rest.origin + Vector3(0.0, -0.18 * broken, 0.0)
		shield_node.position = carried.lerp(_tuning.shield_guard_pos, raised) + push
		shield_node.basis = Basis(rest.basis.get_rotation_quaternion().slerp(up, raised)) * Basis.from_scale(Vector3.ONE * _tuning.shield_scale)
