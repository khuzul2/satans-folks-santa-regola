class_name VillageGuilt
extends RefCounted
## Reads the facts of game-design.md 7's guilt table from the world for one observer who is not hostile; DetectionRules decides.

const HOOD: String = "hood"


## The DetectionRules.G_* flags true now. `church`: the observer is of the church or the Inquisition.
static func flags(player: Player, distance: float, light: float, church: bool, detection: DetectionTuning, village: VillageTuning) -> int:
	var out: int = 0
	var phase: Enums.Phase = Clock.phase()
	var after_dusk: bool = phase == Enums.Phase.NIGHT or phase == Enums.Phase.DUSK
	var indoors: bool = IndoorZone.player_is_indoors()
	if church:
		out |= DetectionRules.G_CHURCH_PRESENT
	if Soul.status() <= -2 and after_dusk:
		out |= DetectionRules.G_HUNTED
	if after_dusk and player.combat != null and player.combat.has_weapon():
		out |= DetectionRules.G_DRAWN_WEAPON_NIGHT
	if Game.state.player.blood > 0.0:
		out |= DetectionRules.G_BLOODY
	if trespassed(player.global_position, village) != &"":
		out |= DetectionRules.G_TRESPASSING
	if exposed_marks(distance, light, detection) > 0:
		out |= DetectionRules.G_TRAIT_EXPOSED
	var hour: float = Clock.now_hours()
	if Soul.shadow() >= 4 and not indoors and (hour >= Clock.tuning.bell_hours[Enums.Bell.COMPLINE] or hour < Clock.tuning.bell_hours[Enums.Bell.PRIME]):
		out |= DetectionRules.G_CURFEW_OUTDOORS
	if _consecrated(player):
		out |= DetectionRules.G_CONSECRATED
	if Soul.is_effect_active(CedeRules.PRIDE_NOTICE):
		out |= DetectionRules.G_PRIDE_RECENT
	var head: StringName = Game.state.player.equipped[&"head"] if Game.state.player.equipped.has(&"head") else &""
	if indoors and String(head).contains(HOOD):
		out |= DetectionRules.G_HOOD_INDOORS
	return out


## Vector3(guilt, zeal, cone) for Perception.guilt_source.
static func judge(player: Player, distance: float, light: float, church: bool, detection: DetectionTuning, village: VillageTuning) -> Vector3:
	var f: int = flags(player, distance, light, church, detection, village)
	var sin: int = Soul.total_sin()
	var applies: bool = (f & (DetectionRules.G_CHURCH_PRESENT | DetectionRules.G_CONSECRATED)) != 0
	return Vector3(DetectionRules.guilt(f, sin, detection),
			DetectionRules.zeal(applies, sin, exposed_marks(distance, light, detection), (f & DetectionRules.G_PRIDE_RECENT) != 0, detection),
			DetectionRules.cone_deg(applies, sin, detection))


static func exposed_marks(distance: float, light: float, detection: DetectionTuning) -> int:
	var n: int = 0
	var marks: Dictionary[StringName, int] = Soul.marks()
	for id: StringName in marks:
		var def: MarkDef = Content.get_def(id) as MarkDef
		if def == null or marks[id] <= 0:
			continue
		var hidden: bool = def.hidden_by_slot != &"" and Game.state.player.equipped.has(def.hidden_by_slot)
		if DetectionRules.trait_exposed(distance, def.exposure_distance, true, light, hidden, detection):
			n += 1
	return n


## The id of the place the player has no business in at this hour, or &"".
static func trespassed(position: Vector3, village: VillageTuning) -> StringName:
	var hour: float = Clock.now_hours()
	for res: Resource in Content.all_of(PlaceDef):
		var p: PlaceDef = res as PlaceDef
		if p.trespass_from < 0.0 or absf(position.y - p.position.y) > 2.5:
			continue
		var on: bool = hour >= p.trespass_from and hour < p.trespass_to if p.trespass_from <= p.trespass_to \
				else hour >= p.trespass_from or hour < p.trespass_to
		if on and Vector2(position.x - p.position.x, position.z - p.position.z).length() <= village.trespass_m:
			return p.id
	return &""


static func _consecrated(player: Player) -> bool:
	for n: Node in player.get_tree().get_nodes_in_group(GroupNames.CONSECRATED):
		var area: Area3D = n as Area3D
		if area != null and area.overlaps_body(player):
			return true
	return false
