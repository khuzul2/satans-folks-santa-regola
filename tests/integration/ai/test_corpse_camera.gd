extends AiTestBase
## P3-W: a dying or dead body never covers the camera: killed where it stands closest (at its standoff, in front of the player), it falls and
## lies without any drawn part coming within its clearance of the eye. It may lie at the player's feet.

const ACTORS: Array[StringName] = [&"en_villager", &"en_revived", &"en_elite_revived", &"en_struck", &"en_elite_struck", &"en_straw_man",
		&"en_penitent", &"en_cross_bearer", &"en_zealot", &"en_thrall", &"en_sister", &"en_brigand", &"en_elite_brigand", &"en_watchman",
		&"en_shade", &"en_demon", &"en_wolf_timber"]
const TOLERANCE_M: float = 0.04
const NEAR_MARGIN_M: float = 0.15
const WATCH_FRAMES: int = 150               # 2.5 s: the fall and the first of the lying

const GRACE_SLIP_M: float = 0.1            # ...and meanwhile comes no nearer than this inside where it stood
# A body starts its fall where it stood, arm out or not, and is never thrown: it is carried off at a speed that ramps up (at most
# fallen_clear_mps after 5 frames), while the death clip still swings a limb forward. Half a second covers both; until then it must only not
# come on (GRACE_SLIP_M).
const GRACE_FRAMES: int = 30

var _worst: float = INF
var _grace_worst: float = INF


func test_no_corpse_covers_the_camera() -> void:
	await make_world()
	var bad: PackedStringArray = PackedStringArray()
	var report: PackedStringArray = PackedStringArray()
	for id: StringName in ACTORS:
		for from_front: bool in [true, false]:
			var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -1.6))
			await frames(5)
			a.set_physics_process(false)          # held still where the standoff would let it come
			a.global_position = Vector3(0.0, a.global_position.y, -a.archetype.standoff_m)
			a.rotation.y = PI
			await frames(3)
			var sk: Skeleton3D = a.skeleton
			_worst = INF
			_grace_worst = INF
			var t0: int = Engine.get_physics_frames()
			var look: Callable = func() -> void:
				var g: float = a.camera_gap_m(player.camera.global_position)
				if Engine.get_physics_frames() - t0 > GRACE_FRAMES:
					_worst = minf(_worst, g)
				else:
					_grace_worst = minf(_grace_worst, g)
			sk.skeleton_updated.connect(look)
			var stand: float = a.camera_gap_m(player.camera.global_position)
			a.set_physics_process(true)
			var info: HitInfo = null                # fire: no blow, no push
			if from_front:
				info = hit_info(9999.0, 60.0, Enums.BodyPart.TORSO, Enums.MoveKind.HEAVY, Enums.TAG_FIRE)
				info.direction = Vector3.FORWARD
			a.health = 0.0
			a.die(info)
			await frames(WATCH_FRAMES)
			var limit: float = maxf(a.archetype.camera_clear_m - TOLERANCE_M, player.camera.near + NEAR_MARGIN_M)
			report.append("%s %s stand %.2f first %.2f after %.2f (limit %.2f)" % [id, "blow" if from_front else "fire", stand, _grace_worst, _worst, limit])
			if _grace_worst < minf(stand, limit) - GRACE_SLIP_M:
				bad.append("%s %s came on to %.2f m in the fall (stood at %.2f)" % [id, "blow" if from_front else "fire", _grace_worst, stand])
			if _worst < limit:
				bad.append("%s %s %.2f m (limit %.2f)" % [id, "blow" if from_front else "fire", _worst, limit])
			a.queue_free()
			await frames(2)
	print("[CLEAR] ", "; ".join(report))
	assert_true(bad.is_empty(), "bodies that come over the camera: %s" % ", ".join(bad))
