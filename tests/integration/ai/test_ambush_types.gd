extends AiTestBase
## P2-D: the four night ambushes (game-design.md 8.8) and the mist before them. Each wave has its tell (a sound, its visual twin, a
## subtitle line), a mist that closes in over the last 10 s and thins over 15 s after, its own bodies, and its perk: the shades never
## enter a light and blink away from a light turned on them, the brigands flee at half and break as a band, the Revived rise out of
## the ground and get up again unless beheaded, burned or head-struck.

const ALL_TYPES: Array[StringName] = [WaveDirector.TYPE_STRUCK, WaveDirector.TYPE_RED_EYES, WaveDirector.TYPE_BRIGANDS, WaveDirector.TYPE_REVIVED]


func _start(type_id: StringName, tell_scale: float = 0.25) -> WaveDirector:
	player.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position
	return WaveDirector.start(arena, player, tell_scale, type_id)


func _lantern_on() -> void:
	YardFights.arm_off_hand(player, OffHand.Kind.LANTERN)
	player.set_lantern_lit(true)


func _dark_lamps() -> void:
	for node: Node in tree.get_nodes_in_group(GroupNames.LAMP):
		(node as Light3D).visible = false


# --- every type: the tell, the mist, the count, the bodies ---------------------------------------------------------

func test_every_type_tells_thickens_the_mist_and_comes_with_its_own_bodies() -> void:
	for type_id: StringName in ALL_TYPES:
		await make_world(51)
		var d: WaveDirector = _start(type_id)
		var t: AmbushType = d.type
		assert_eq(t.id, type_id)
		assert_eq(d.phase, WaveDirector.Phase.TELL, "%s: the tell opens" % type_id)
		var first_line: StringName = t.pre_stages[0].subtitle if not t.pre_stages.is_empty() else t.subtitle_open
		assert_true(d.subtitle_log.has(first_line), "%s: the first subtitle line" % type_id)
		assert_eq(d.actors.size(), 0, "%s: nobody yet" % type_id)
		var mist: AmbushMist = d.mist
		assert_not_null(mist)
		assert_almost(mist.strength, 0.0, 0.01, "%s: the mist starts clear" % type_id)
		var half: int = int(d.tell_total_s() * 0.35 * 60.0)
		await frames(half)
		assert_true(mist.strength < 0.2, "%s: no mist yet in the first third of the tell (%.2f)" % [type_id, mist.strength])
		var last: float = mist.strength
		var rose: bool = false
		while d.phase == WaveDirector.Phase.TELL:
			await frames(6)
			assert_true(mist.strength >= last - 0.0001, "%s: the mist only thickens" % type_id)
			rose = rose or mist.strength > last
			last = mist.strength
		assert_true(rose, "%s: it thickened during the tell" % type_id)
		assert_true(mist.is_thick(), "%s: thick when the wave comes (%.2f)" % [type_id, mist.strength])
		assert_true(mist.visibility_m() <= d.tuning.mist_visibility_m + 0.5, "%s: a few metres of sight" % type_id)
		assert_true(player.lantern.range_scale < 0.7, "%s: the held light is shorter in the mist" % type_id)
		assert_true(d.sound_log.size() >= 2, "%s: the tell made sounds (%s)" % [type_id, str(d.sound_log)])
		assert_true(d.sound_log.has(t.tell_cue), "%s: the tell's own cue %s" % [type_id, t.tell_cue])
		assert_true(d.subtitle_log.has(t.subtitle_close), "%s: the second subtitle line" % type_id)
		var cap_before: int = d.tuning.alive_max
		var type_cap_before: int = d.type.alive_max
		d.tuning.alive_max = 30
		d.type.alive_max = 30
		var done: int = await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 30)
		assert_true(done >= 0, "%s: every burst came in" % type_id)
		var lo: int = d._i(t.fodder_min, d.tuning.fodder_min)
		var hi: int = d._i(t.fodder_max, d.tuning.fodder_max)
		assert_true(d.spawned_fodder >= lo and d.spawned_fodder <= hi, "%s: %d bodies (%d to %d)" % [type_id, d.spawned_fodder, lo, hi])
		assert_eq(d.spawned_fodder, d.fodder_planned)
		assert_eq(d.spawned_elites, d.elites_planned)
		for a: CombatActor in d.actors:
			var wanted: StringName = t.elite_actor if a.actor_def.id == t.elite_actor else t.fodder_actor
			assert_eq(a.actor_def.id, wanted, "%s: a body of the type" % type_id)
		match type_id:
			WaveDirector.TYPE_RED_EYES:
				assert_eq(d.elites_planned, 1, "one demon")
				assert_true(d.fodder_planned >= 6 and d.fodder_planned <= 10, "6 to 10 shades")
			WaveDirector.TYPE_BRIGANDS:
				assert_true(d.fodder_planned >= 4 and d.fodder_planned <= 6, "4 to 6 brigands")
			WaveDirector.TYPE_REVIVED:
				assert_true(d.fodder_planned >= 6 and d.fodder_planned <= 10, "6 to 10 of the Revived")
		for a: CombatActor in d.actors:
			if is_instance_valid(a) and a.is_alive():
				a.die(null)
		await frames(3)
		d.tuning.alive_max = cap_before
		d.type.alive_max = type_cap_before
		assert_true(d.is_done(), "%s: over when the last is down" % type_id)
		# the mist thins over mist_out_s, then it is gone
		var thick: float = mist.strength
		await frames(int(d.tuning.mist_out_s * 0.5 * 60.0))
		assert_true(mist.strength < thick * 0.65 and mist.strength > 0.1, "%s: half-way thinned (%.2f)" % [type_id, mist.strength])
		await frames(int(d.tuning.mist_out_s * 0.6 * 60.0))
		assert_false(is_instance_valid(mist) and mist.is_inside_tree(), "%s: the mist is gone after %.0f s" % [type_id, d.tuning.mist_out_s])
		assert_almost(player.lantern.range_scale, 1.0, 0.001, "%s: the light has its reach back" % type_id)
		root.queue_free()
		root = null
		await frames(2)


func test_the_mist_is_a_soft_fog_volume_that_follows_the_player() -> void:
	await make_world(52)
	var d: WaveDirector = _start(WaveDirector.TYPE_STRUCK, 0.05)
	var vol: FogVolume = d.mist.get_node("Fog") as FogVolume
	assert_not_null(vol)
	assert_eq(vol.shape, RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID)
	var mat: FogMaterial = vol.material as FogMaterial
	assert_true(mat.edge_fade >= 0.2, "no hard edge")
	await wait_for(func() -> bool: return d.phase != WaveDirector.Phase.TELL, 60 * 5)
	assert_true(mat.density >= d.tuning.mist_density * 0.9 * d.mist.density_scale, "thick at the end of the tell: %.2f" % mat.density)
	player.global_position = Vector3(4.0, 0.05, 6.0)
	await frames(3)
	assert_true(d.mist.global_position.distance_to(player.global_position + Vector3.UP * d.tuning.mist_height_m * 0.4) < 0.2, "it follows")


func test_the_mist_is_thick_with_a_ground_layer_and_every_burst_stands_inside_it() -> void:
	for type_id: StringName in WaveDirector.TYPES:
		await make_world(54)
		var d: WaveDirector = _start(type_id, 0.05)
		var t: AmbushTuning = d.tuning
		assert_true(t.mist_noise_floor >= 0.5 and t.mist_radius_m >= 24.0, "the mist is thick")
		d.mist.set_strength(1.0)
		assert_true(d.mist.is_thick(), "%s: thick at full strength" % type_id)
		assert_true(d.mist.visibility_m() >= t.mist_thick_min_m and d.mist.visibility_m() <= t.mist_thick_max_m, "%s: the player sees %.1f m (6 to 8)" % [type_id, d.mist.visibility_m()])
		d.mist.set_strength(0.5)
		assert_false(d.mist.is_thick(), "half-way is not thick")
		assert_true(d.mist.visibility_m() > t.mist_thick_max_m, "half-way sees farther (%.1f m)" % d.mist.visibility_m())
		d.mist.set_strength(0.0)
		assert_almost(d.mist.visibility_m(), 45.0, 0.01, "clear")
		d.mist.set_strength(1.0)
		var ground: FogVolume = d.mist.get_node("GroundFog") as FogVolume
		assert_not_null(ground, "%s: a ground layer" % type_id)
		assert_eq(ground.shape, RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID)
		assert_true(ground.size.y <= t.mist_ground_height_m * 2.0 + 0.01, "%s: the layer is shallow" % type_id)
		assert_almost((ground.material as FogMaterial).density, t.mist_density * d.mist.density_scale * t.mist_ground_density_x * d.mist.strength, 0.001, "%s: the ground layer is denser" % type_id)
		var spawn: Array[Vector3] = d.spawn_gates()
		assert_eq(spawn.size(), d.gates().size(), "%s: a spawn spot for each gate" % type_id)
		for gi: int in range(spawn.size()):
			var g: Vector3 = spawn[gi]
			var far: float = Vector2(g.x - player.global_position.x, g.z - player.global_position.z).length()
			var lo: float = d.type.spawn_min_m if d.type.spawn_min_m > 0.0 else t.ring_min_m
			var hi: float = d.type.spawn_max_m if d.type.spawn_max_m > 0.0 else t.ring_max_m
			if d.type.rises and gi == 0:
				lo = t.rise_first_min_m          # P3-P: the first grave is dug 4 to 6 m ahead
				hi = t.rise_first_max_m
			assert_true(far >= lo - 0.5 and far <= hi + 0.5, "%s: bursts stand %.1f m out (%.0f to %.0f), in the mist" % [type_id, far, lo, hi])
		root.queue_free()
		root = null
		await frames(2)


func test_the_revived_graves_are_in_view_and_the_eyes_stand_far() -> void:
	await make_world(55)
	player.set_look(0.0, 0.0)
	var d: WaveDirector = _start(WaveDirector.TYPE_REVIVED, 0.05)
	var facing: Vector3 = -player.camera.global_transform.basis.z
	var to: Vector3 = d.spawn_gates()[0] - player.global_position
	to.y = 0.0
	assert_true(to.normalized().dot(Vector3(facing.x, 0.0, facing.z).normalized()) > 0.6, "the first grave is where the player looks")
	assert_true(to.length() >= 3.9 and to.length() <= 6.1, "P3-P: the first grave is 4 to 6 m ahead, inside the mist's sight: %.1f" % to.length())
	root.queue_free()
	root = null
	await frames(2)
	await make_world(56)
	var e: WaveDirector = _start(WaveDirector.TYPE_RED_EYES, 0.05)
	for m: Vector3 in e.mark_spots(e.type.tell_visuals):
		assert_true(Vector2(m.x - player.global_position.x, m.z - player.global_position.z).length() >= e.type.tell_mark_min_m - 0.1, "an eye pair stands 20 m out at the least")


func test_a_rising_grave_thins_the_mist_round_it_and_glows() -> void:
	await make_world(57)
	AmbushReveal.mark_all_seen()                  # LOOK-8: the wave itself, not its first-meeting reveal (test_ambush_reveal)
	var d: WaveDirector = _start(WaveDirector.TYPE_REVIVED, 0.05)
	d.mist.set_strength(1.0)
	var at: Vector3 = d.spawn_gates()[0]
	d.mist.add_clearing(at, d.tuning.rise_clear_radius_m, 2.0)
	await frames(60)
	var vol: FogVolume = null
	var lamp: OmniLight3D = null
	for n: Node in d.mist.get_parent().get_children():
		if n.name == &"Clearing":
			vol = n as FogVolume
		if n.name == &"GraveGlow":
			lamp = n as OmniLight3D
	assert_not_null(vol, "a clearing")
	assert_not_null(lamp, "a glow")
	assert_true((vol.material as FogMaterial).density < -0.1, "it takes density off the mist (%.2f)" % (vol.material as FogMaterial).density)
	assert_true(lamp.light_energy > 0.5 and lamp.light_volumetric_fog_energy == 0.0, "the glow lights the body, not the air")
	await frames(240)
	assert_false(is_instance_valid(vol) and not vol.is_queued_for_deletion(), "it closes again after the rise")


func test_the_moan_is_loud_wide_and_not_pitched_down() -> void:
	await make_world(53)
	var d: WaveDirector = _start(WaveDirector.TYPE_STRUCK, 0.05)
	var cue: AudioCue = Content.get_def(&"cue_ambush_moan") as AudioCue
	assert_not_null(cue)
	assert_true(cue.max_distance >= 60.0, "it carries over the yard")
	assert_eq(cue.bus, &"Combat")
	var p: AudioStreamPlayer3D = d.play_tell(&"ambush_moan", player.global_position + Vector3(0.0, 0.0, -38.0), 0.0, d.type.tell_unit_m)
	assert_not_null(p)
	assert_true(p.playing)
	assert_true(p.unit_size >= 25.0, "unit size %.1f: the 38 m start is not three quarters lost" % p.unit_size)
	assert_true(p.max_distance >= 38.0 + 10.0, "inside its max distance at 38 m")
	assert_true(p.pitch_scale > 0.9, "not pitched down into the drone (%.2f)" % p.pitch_scale)
	assert_true(p.volume_db >= -3.0)
	var old: AudioCue = Content.get_def(&"cue_villager_death") as AudioCue
	var old_unit: float = old.max_distance * 0.25
	assert_true(p.unit_size > old_unit * 2.0, "much wider than the villager cry it replaced (%.1f against %.1f)" % [p.unit_size, old_unit])


# --- Red Eyes: the shades and the light -----------------------------------------------------------------------------

func test_the_tell_of_red_eyes_shows_more_pairs_and_the_flame_gutters_blue() -> void:
	await make_world(54)
	_lantern_on()
	var flame: HeldFlame = player.lantern.flame
	var before: Color = flame.base_color
	var d: WaveDirector = _start(WaveDirector.TYPE_RED_EYES, 0.5)
	var seen: Array[int] = []
	while d.phase == WaveDirector.Phase.TELL:
		await frames(20)
		seen.append(d.tell.visible_marks())
	seen.pop_back()                             # the last sample is after the tell: the standing pairs have gone (the shades wear theirs)
	assert_true(seen.size() >= 3)
	for i: int in range(1, seen.size()):
		assert_true(seen[i] >= seen[i - 1], "more pairs, never fewer")
	assert_true(seen[0] < seen[seen.size() - 1], "a few more every few seconds (%s)" % str(seen))
	assert_true(flame.light_color.b > flame.light_color.r, "the flame is blue")
	assert_ne(flame.light_color, before)
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 20)
	for a: CombatActor in d.actors:
		if is_instance_valid(a):
			a.die(null)
	await frames(3)
	assert_eq(flame.base_color, before, "the flame is itself again")
	assert_almost(flame.override_color.a, 0.0, 0.0001, "nothing holds it")
	assert_true(flame.light_color.is_equal_approx(flame.own_color()), "and burns in its own colour")


func test_shades_never_enter_a_lamps_light() -> void:
	await make_world(55)
	_dark_lamps()
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_energy = 2.0
	lamp.add_to_group(GroupNames.LAMP)
	arena.add_child(lamp)
	lamp.global_position = player.global_position + Vector3(0.0, 1.5, 0.0)
	var shades: Array[CombatActor] = []
	for i: int in range(5):
		shades.append(spawn(&"en_shade", Vector3(cos(float(i) * 1.2) * 12.0, 0.05, sin(float(i) * 1.2) * 12.0), true))
	var nearest: float = INF
	var in_light: int = 0
	var tuning: AmbushTuning = AmbushTuning.load_default()
	for f: int in range(60 * 14):
		player.feed(PlayerCommand.new())
		await frames(1)
		for a: CombatActor in shades:
			nearest = minf(nearest, a.global_position.distance_to(player.global_position))
			if AmbushLight.lit(tree, a.global_position, player, tuning):
				in_light += 1
	assert_eq(in_light, 0, "no shade ever stood in the light")
	assert_true(nearest >= 5.0, "they hold at the edge of the lamp (%.1f m)" % nearest)
	assert_eq(Game.state.player.wound_points, 0, "and so nothing touched the player")
	lamp.queue_free()
	await frames(2)
	var reached: bool = await wait_for(func() -> bool: return shades[0].global_position.distance_to(player.global_position) < 2.5 or shades[1].global_position.distance_to(player.global_position) < 2.5, 60 * 10) >= 0
	assert_true(reached, "with the lamp out they come in")


func test_shades_keep_four_metres_from_a_held_flame_on_its_lit_side_and_strike_from_the_dark_side() -> void:
	await make_world(56)
	_dark_lamps()
	_lantern_on()
	var shades: Array[CombatActor] = []
	for i: int in range(4):
		shades.append(spawn(&"en_shade", Vector3(cos(float(i) * 1.6) * 10.0, 0.05, sin(float(i) * 1.6) * 10.0), true))
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var nearest_lit_side: float = INF
	var struck_at: int = -1
	var braved: bool = false
	for f: int in range(60 * 40):
		player.feed(PlayerCommand.new())
		await frames(1)
		var flame: Vector3 = AmbushLight.flame_position(player)
		var fwd: Vector3 = -player.global_transform.basis.z
		for a: CombatActor in shades:
			var sb: ShadeBrain = a.brain as ShadeBrain
			if sb.brave_left_s > 0.0:
				braved = true                     # a shade that has gathered its nerve is not held by the flame (it is held by a lamp)
				continue
			var off: Vector3 = a.global_position - player.global_position
			if absf(rad_to_deg(Vector2(fwd.x, fwd.z).angle_to(Vector2(off.x, off.z)))) <= tuning.shade_flame_cone_deg - 5.0:
				nearest_lit_side = minf(nearest_lit_side, a.global_position.distance_to(flame))
		if struck_at < 0 and Game.state.player.wound_points > 0:
			struck_at = f
			break
	assert_true(nearest_lit_side >= 3.6, "never inside 4 m of the flame on its lit side until it has braved it (%.2f)" % nearest_lit_side)
	assert_true(struck_at >= 0, "with the lantern held they still strike: from the dark side, behind the player (frame %d)" % struck_at)
	assert_true(struck_at < 60 * 30, "and within about half a minute (%.1f s)" % (float(struck_at) / 60.0))


func test_a_fixed_lamp_still_keeps_shades_out_while_a_lantern_is_held() -> void:
	await make_world(61)
	_dark_lamps()
	_lantern_on()
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_energy = 2.0
	lamp.add_to_group(GroupNames.LAMP)
	arena.add_child(lamp)
	lamp.global_position = player.global_position + Vector3(0.0, 1.5, 0.0)
	var shade: CombatActor = spawn(&"en_shade", Vector3(0.0, 0.05, 11.0), true)
	var nearest: float = INF
	for f: int in range(60 * 10):
		player.feed(PlayerCommand.new())
		await frames(1)
		nearest = minf(nearest, shade.global_position.distance_to(player.global_position))
	assert_true(nearest >= 5.0, "a lamp's light still holds them off (%.1f m)" % nearest)


func test_the_eyes_of_a_shade_are_its_own_and_go_out_with_it() -> void:
	await make_world(62)
	_dark_lamps()
	var shade: CombatActor = spawn(&"en_shade", Vector3(0.0, 0.05, -12.0), false)
	assert_null(shade.eyes, "no second pair mounted over the body's own eyes")
	assert_true(shade.eyes_lit(), "its eyes burn")
	shade.set_eyes_open(false)
	assert_false(shade.eyes_lit(), "a blink puts them out")
	shade.set_eyes_open(true)
	shade.die(null)
	assert_false(shade.eyes_lit(), "dead, the eyes are dark")
	var headless: CombatActor = spawn(&"en_shade", Vector3(3.0, 0.05, -12.0), false)
	assert_true(headless.eyes_lit())
	var cutter: Dismemberment = headless.get_node("Dismemberment") as Dismemberment
	assert_true(cutter.sever(DismemberRules.HEAD), "the head comes off")
	assert_false(headless.eyes_lit(), "and the eyes go with the head")
	var demon: CombatActor = spawn(&"en_demon", Vector3(-3.0, 0.05, -12.0), false)
	assert_null(demon.eyes, "the demon too wears only its own")
	assert_true(demon.eyes_lit())
	demon.die(null)
	assert_false(demon.eyes_lit())


func test_a_light_turned_on_a_shade_makes_it_blink_elsewhere() -> void:
	await make_world(57)
	_dark_lamps()
	_lantern_on()
	var shade: CombatActor = spawn(&"en_shade", Vector3(0.0, 0.05, -8.0), false)
	player.set_look(0.0, 0.0)
	var brain: ShadeBrain = shade.brain as ShadeBrain
	var at: Vector3 = shade.global_position
	for f: int in range(60 * 2):
		shade.global_position = Vector3(0.0, 0.05, -8.0) if brain.blinks == 0 else shade.global_position
		player.feed(PlayerCommand.new())
		await frames(1)
		if brain.blinks > 0:
			break
	assert_true(brain.blinks >= 1, "it blinked")
	assert_true(shade.global_position.distance_to(at) > 4.0, "elsewhere (%.1f m)" % shade.global_position.distance_to(at))
	assert_false(AmbushLight.lit(tree, shade.global_position, player, AmbushTuning.load_default()), "and in the dark")
	assert_null(shade.eyes, "one pair of eyes: the body's own, no second pair over it")
	await frames(20)
	assert_true(shade.eyes_lit(), "and they open again after the blink")


func test_the_demon_blinks_of_its_own_accord() -> void:
	await make_world(58)
	_dark_lamps()
	var demon: CombatActor = spawn(&"en_demon", Vector3(0.0, 0.05, -12.0), true)
	var brain: ShadeBrain = demon.brain as ShadeBrain
	await wait_for(func() -> bool: return brain.blinks >= 1, 60 * 12)
	assert_true(brain.blinks >= 1, "erratic blinks")
	assert_false(demon.is_fodder(), "the demon is an elite (the 2 melee tokens)")


# --- the Brigands --------------------------------------------------------------------------------------------------

func test_a_brigand_carries_a_torch_guards_and_flees_when_badly_hurt() -> void:
	await make_world(59)
	_dark_lamps()
	var b: CombatActor = spawn(&"en_brigand", Vector3(0.0, 0.05, -9.0), true)
	assert_not_null(b.torch_light, "a torch in the hand")
	assert_true(b.torch_light.omni_range >= 5.0)
	assert_eq(b.weapon_def.id, &"wpn_club", "a simple weapon")
	assert_true(b.archetype.guard_range_m > 0.0 and b.archetype.block_chance > 0.0, "it guards")
	assert_false(b.is_fodder())
	var h: HitInfo = hit_info(b.actor_def.health * (1.0 - b.archetype.flee_health_frac * 0.5), 10.0, Enums.BodyPart.TORSO)
	blow(b, h)
	await frames(2)
	assert_true(b.health < b.actor_def.health * b.archetype.flee_health_frac, "below its flee line (%.2f of its health)" % b.archetype.flee_health_frac)
	var ran: bool = await wait_for(func() -> bool: return b.brain.fled, 60 * 3) >= 0
	assert_true(ran, "it breaks and runs")
	assert_true(b.is_alive())


func test_the_band_breaks_when_half_of_it_is_down_and_the_wave_ends_with_them_gone() -> void:
	await make_world(60)
	var d: WaveDirector = _start(WaveDirector.TYPE_BRIGANDS, 0.05)
	await wait_for(func() -> bool: return d.phase == WaveDirector.Phase.FIGHT, 60 * 20)
	var band: Array[CombatActor] = d.actors.duplicate()
	assert_true(band.size() >= 4)
	var fall: int = ceili(float(band.size()) * d.tuning.brigand_rout_frac)
	for i: int in range(fall):
		band[i].die(null)
	var broke: bool = await wait_for(func() -> bool:
		var n: int = 0
		for a: CombatActor in band:
			if is_instance_valid(a) and a.is_alive() and a.brain.fled:
				n += 1
		return n >= band.size() - fall, 60 * 4) >= 0
	assert_true(broke, "the rest of the band runs")
	var over: bool = await wait_for(func() -> bool: return d.is_done(), 60 * 30) >= 0
	assert_true(over, "the wave is over though they live")
	assert_true(d.escaped >= 1, "they went into the dark")
	assert_eq(d.alive_count(), 0, "none left standing in the yard")


# --- the Revived ---------------------------------------------------------------------------------------------------

func test_the_revived_come_up_out_of_the_ground() -> void:
	await make_world(61)
	AmbushReveal.mark_all_seen()                  # LOOK-8: the wave itself, not its first-meeting reveal (test_ambush_reveal)
	var d: WaveDirector = _start(WaveDirector.TYPE_REVIVED, 0.05)
	await wait_for(func() -> bool: return d.actors.size() > 0, 60 * 10)
	var a: CombatActor = d.actors[0]
	assert_eq(a.body, CombatActor.Body.RISING, "coming up")
	assert_true(a.model_root.position.y < -0.8, "still under the floor (%.2f)" % a.model_root.position.y)
	assert_eq(a.collision_layer, 0, "nothing hits it yet")
	var mid: float = a.model_root.position.y
	await frames(60)
	assert_true(a.model_root.position.y > mid, "rising")
	await wait_for(func() -> bool: return a.body == CombatActor.Body.LIVE, 60 * 5)
	assert_eq(a.body, CombatActor.Body.LIVE)
	assert_almost(a.model_root.position.y, 0.0, 0.05, "out of the ground")
	assert_eq(a.collision_layer, Layers.BODY)


func test_the_revived_get_up_again_unless_beheaded_or_burned() -> void:
	await make_world(62)
	var killers: Array[String] = ["slash", "behead", "fire_tag", "fire_area", "die_null"]
	for how: String in killers:
		var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -6.0), false)
		await frames(2)
		var gone: Array[bool] = [false]
		a.died.connect(func(_w: CombatActor, _i: HitInfo) -> void: gone[0] = true)
		var health_max: float = a.actor_def.health
		match how:
			"slash":
				blow(a, hit_info(health_max * 3.0, 10.0, Enums.BodyPart.TORSO))
			"behead":
				var cutter: Dismemberment = a.get_node("Dismemberment") as Dismemberment
				assert_true(cutter.sever(DismemberRules.HEAD), "the head came off")
				blow(a, hit_info(health_max * 3.0, 10.0, Enums.BodyPart.HEAD))
			"fire_tag":
				blow(a, hit_info(health_max * 3.0, 10.0, Enums.BodyPart.TORSO, Enums.MoveKind.LIGHT, Enums.TAG_SLASH | Enums.TAG_FIRE))
			"fire_area":
				a.apply_fire(health_max * 4.0, 1.0)
			"die_null":
				a.die(null)
		await frames(3)
		if how == "slash":
			assert_eq(a.body, CombatActor.Body.DOWNED, "a killing blow lays it down, it does not end it")
			assert_false(gone[0], "no death yet")
			assert_true(a.is_alive())
			blow(a, hit_info(5.0, 10.0, Enums.BodyPart.TORSO))
			await frames(3)
			assert_eq(a.body, CombatActor.Body.DOWNED, "another blow on the body does not finish it")
			var up: bool = await wait_for(func() -> bool: return a.body == CombatActor.Body.RISING, 60 * 8) >= 0
			assert_true(up, "it rises again")
			assert_almost(a.health, health_max * AmbushTuning.load_default().revive_health_frac, 0.01, "with a share of its health")
			await wait_for(func() -> bool: return a.body == CombatActor.Body.LIVE, 60 * 5)
			assert_eq(a.body, CombatActor.Body.LIVE, "on its feet")
			assert_eq(a.revives_used, 1)
			blow(a, hit_info(health_max * 3.0, 10.0, Enums.BodyPart.TORSO))
			await frames(3)
			assert_eq(a.body, CombatActor.Body.DEAD, "the second time it stays down: a wave must end")
			assert_true(gone[0])
		else:
			assert_eq(a.body, CombatActor.Body.DEAD, "%s: it does not get up" % how)
			assert_true(gone[0], "%s: it died" % how)
		a.queue_free()
		await frames(2)


func test_a_downed_one_in_a_fire_does_not_get_up() -> void:
	await make_world(63)
	var a: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -6.0), false)
	await frames(2)
	blow(a, hit_info(a.actor_def.health * 3.0, 10.0, Enums.BodyPart.TORSO))
	await frames(3)
	assert_eq(a.body, CombatActor.Body.DOWNED)
	a.apply_fire(30.0, 1.0)
	await frames(3)
	assert_eq(a.body, CombatActor.Body.DEAD, "burned where it lay")
	assert_true(a.is_burned())


## P2-G: every wave's elite wears its own forged body, bigger than the fodder's, not the watchman of the prototype.
func test_each_waves_elite_is_its_own_body() -> void:
	await make_world(64)
	_dark_lamps()
	var wanted: Dictionary[StringName, String] = {&"struck": "en_elite_struck", &"brigands": "en_elite_brigand", &"revived": "en_elite_revived"}
	var tuning: AmbushTuning = AmbushTuning.load_default()
	var x: float = -6.0
	for type_id: StringName in wanted:
		var t: AmbushType = tuning.type_def(type_id)
		assert_ne(t.elite_actor, &"en_elite_proto", "%s: no prototype elite" % type_id)
		var elite: CombatActor = spawn(t.elite_actor, Vector3(x, 0.05, -12.0), false)
		var fodder: CombatActor = spawn(t.fodder_actor, Vector3(x, 0.05, -15.0), false)
		x += 6.0
		assert_not_null(elite, "%s: the elite spawns" % type_id)
		assert_true(elite.archetype.model_candidates[0].contains(wanted[type_id]), "%s: it wears %s" % [type_id, wanted[type_id]])
		assert_ne(elite.archetype.model_candidates[0], fodder.archetype.model_candidates[0], "%s: not the fodder body" % type_id)
		assert_true(elite.actor_def.health > fodder.actor_def.health * 2.0, "%s: tougher" % type_id)
	assert_true(spawn(&"en_elite_revived", Vector3(0.0, 0.05, -20.0), false).archetype.revives, "the revived elite gets up again")
