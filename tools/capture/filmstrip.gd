extends CaptureRunner
## Filmstrip. Args: --scene=res://x.tscn (default: built-in animated primitive), --anim=name (default: first),
## --frames=12, --tile=480 (tile width in px), --player=<node name> (default: first AnimationPlayer).
## Writes filmstrip.png (all frames side by side). Camera: from +X (a side view), framed on all poses.
## AN-4 tip onion-skin (art-direction 5.6): --tip=<bone name or node path under the subject> (default: the far end of the weapon an actor holds, else its
## right hand bone) is sampled at 60 Hz of GAME time; the last tile is a summary (the frame at the end of the blow) with one dot per sample (sky blue =
## windup, orange = active, purple = recover; a white ring every 100 ms) and the frame tiles carry the samples already played. Phases: --windup=<s>
## --active=<s> (game seconds), or from an actor's AttackDef. --onion=0 switches it off. A bar under every tile shows the phase.
## Actor mode: --actor=en_brigand --attack=Brigand_Overhead or --attack_id=<AttackDef id> (alone, or with --attack when several AttackDefs share the clip) (the AttackDef of the archetype gives windup_s and the hit window; the clip plays at the
## speed that lands hit_start on windup_s, as in game). The clip library is the archetype's, over the humanoid base.


func _ready() -> void:
	size = Vector2i(640, 720)
	super._ready()


var _player: AnimationPlayer
var _anim_name: String = ""
var _subject: Node3D
var _onion: bool = true
var _time_scale: float = 1.0           # clip seconds per game second
var _profile: WindupProfile            # AN-6: the windup as the brain plays it (ease, hold, strike); --profile=0 = one constant speed
var _windup_s: float = 0.0             # game seconds; 0 = no phases
var _active_s: float = 0.0
var _window_guessed: bool = false      # the active window is not data (no clip_hit_* and no marker): drawn grey
var _tip_bone: String = ""
var _tip_node: Node3D
var _tip_local: Vector3 = Vector3.ZERO
var _skeleton: Skeleton3D
var _tip_mounted: bool = false         # the tip is a point of the weapon node, which hangs on the bone (its attachment lags the pose until the next frame)
const BASE_LIB: String = "res://assets/forged/characters/humanoid_animations.res"


func _build_scene() -> void:
	use_fog = arg("fog", "0") != "0"
	apply_hour(hour)
	CaptureDemo.ground(world_root, 60.0)
	var scene_path: String = arg("scene", "")
	if arg("actor", "") != "":
		_subject = instance_subject("res://scenes/actors/%s.tscn" % arg("actor", ""))
		if _subject == null:
			return
		_setup_actor()
		return
	if scene_path != "":
		_subject = instance_subject(scene_path)
		if _subject == null:
			return
	else:
		_subject = CaptureDemo.animated()
		world_root.add_child(_subject)
	_player = _find_player(_subject, arg("player", ""))
	if _player == null:
		fail("no AnimationPlayer found")
		return
	_anim_name = arg("anim", "")
	if _anim_name == "":
		var list: PackedStringArray = _player.get_animation_list()
		if list.is_empty():
			fail("AnimationPlayer has no animations")
			return
		_anim_name = list[0]
	if not _player.has_animation(_anim_name):
		fail("animation not found: " + _anim_name)


func _find_player(root: Node, wanted: String) -> AnimationPlayer:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		var player: AnimationPlayer = current as AnimationPlayer
		if player != null and (wanted == "" or String(player.name) == wanted):
			return player
		for child: Node in current.get_children():
			todo.append(child)
	return null


## Clip seconds reached `game_t` game seconds after the attack began: the brain's windup profile up to windup_s, then the clip at its own speed.
func _clip_t(game_t: float) -> float:
	if _profile == null:
		return game_t * _time_scale
	if game_t < _windup_s:
		return _profile.clip_time(game_t)
	return _profile.hit_s + (game_t - _windup_s)


func _seek(t: float) -> void:
	if _player.current_animation != String(_anim_name):
		_player.play(_anim_name)
	_player.seek(t, true)
	_player.pause()


func _run_shots() -> void:
	_onion = arg("onion", "1") != "0"
	if arg("windup", "") != "":
		_windup_s = arg("windup", "0").to_float()
		_active_s = arg("active", "0.2").to_float()
	var count: int = maxi(arg("frames", "12").to_int(), 2)
	var anim: Animation = _player.get_animation(_anim_name)
	var looping: bool = anim.loop_mode != Animation.LOOP_NONE
	var clip_len: float = anim.length
	var game_len: float = (_windup_s + clip_len - _profile.hit_s) if _profile != null else clip_len / _time_scale
	var step: float = game_len / float(count if looping else count - 1)
	_find_tip()
	var points: Array[Vector3] = []
	var box: AABB = AABB()
	var first: bool = true
	if _onion:
		points = _sample_tip(game_len)
	for i: int in range(count):
		_seek(minf(_clip_t(step * float(i)), clip_len))
		var pose: AABB = subject_aabb(_subject)
		if arg("actor", "") != "":
			pose = AABB(_subject.global_position + Vector3(-0.8, 0.0, -0.8), Vector3(1.6, 2.1, 1.6))
		box = pose if first else box.merge(pose)
		first = false
	for p: Vector3 in points:
		box = box.expand(p)
	frame_box(box, Vector3(1.0, 0.1, 0.0), 0.8)
	var tile_w: int = maxi(arg("tile", "480").to_int(), 16)
	var tile_h: int = int(roundf(float(tile_w) * float(size.y) / float(size.x)))
	var kk: float = float(tile_w) / float(size.x)
	var columns: int = count + (1 if _onion else 0)
	var strip: Image = Image.create(tile_w * columns, tile_h, false, Image.FORMAT_RGBA8)
	for i: int in range(count):
		var t: float = step * float(i)
		_seek(minf(_clip_t(t), clip_len))
		var frame: Image = await capture_image("frame_%02d" % i, 3, false)
		frame.convert(Image.FORMAT_RGBA8)
		frame.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		if _onion:
			_draw_samples(frame, points, roundi(t * 60.0), false, kk)
		_phase_bar(frame, t)
		strip.blit_rect(frame, Rect2i(0, 0, tile_w, tile_h), Vector2i(i * tile_w, 0))
	if _onion:
		var end_t: float = _windup_s + _active_s if _windup_s > 0.0 else game_len * 0.5
		_seek(minf(_clip_t(end_t), clip_len))
		var sum_img: Image = await capture_image("summary", 3, false)
		sum_img.convert(Image.FORMAT_RGBA8)
		sum_img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		_draw_samples(sum_img, points, points.size(), true, kk)
		strip.blit_rect(sum_img, Rect2i(0, 0, tile_w, tile_h), Vector2i(count * tile_w, 0))
		_speed_report(points, game_len)
	var err: Error = strip.save_png(out_dir.path_join(arg("name", "filmstrip") + ".png"))
	if err != OK:
		fail("could not save filmstrip.png")
	else:
		outputs.append(arg("name", "filmstrip") + ".png")


# ---- AN-4 ------------------------------------------------------------------------------------------------------------------------

func _setup_actor() -> void:
	var actor: CombatActor = _subject as CombatActor
	if actor == null or actor.archetype == null:
		fail("actor scene is not a CombatActor with an archetype")
		return
	actor.set_physics_process(false)    # the actor's own brain and gravity would move it (there is no floor body here)
	actor.set_process(false)
	var todo: Array[Node] = [actor]
	while not todo.is_empty():    # the actor's own animation mixers would pose the skeleton over ours
		var cur: Node = todo.pop_back()
		for c: Node in cur.get_children():
			todo.append(c)
		var mixer: AnimationMixer = cur as AnimationMixer
		if mixer != null:
			mixer.active = false
	var lib: AnimationLibrary = AnimationLibrary.new()
	var base: AnimationLibrary = load(BASE_LIB) as AnimationLibrary
	for c: StringName in base.get_animation_list():
		lib.add_animation(c, base.get_animation(c))
	var extra_path: String = actor.archetype.clip_library
	if extra_path != "" and ResourceLoader.exists(extra_path):
		var extra: AnimationLibrary = load(extra_path) as AnimationLibrary
		for c2: StringName in extra.get_animation_list():
			lib.add_animation(c2, extra.get_animation(c2))
	_anim_name = arg("attack", "")
	if _anim_name == "" and arg("attack_id", "") != "":      # --attack_id alone: the clip of that AttackDef
		var all_defs: Array[AttackDef] = actor.archetype.attacks.duplicate()
		if actor.archetype.unarmed_attack != null:
			all_defs.append(actor.archetype.unarmed_attack)
		for ad: AttackDef in all_defs:
			if String(ad.id) == arg("attack_id", ""):
				_anim_name = String(ad.clip)
	if _anim_name == "" or not lib.has_animation(_anim_name):
		fail("clip not found: " + _anim_name)
		return
	var one: AnimationLibrary = AnimationLibrary.new()    # only the clip: a library of every clip makes each seek rebuild the track cache
	one.add_animation(_anim_name, lib.get_animation(_anim_name))
	_player = AnimationPlayer.new()
	_subject.add_child(_player)
	_skeleton = actor.skeleton
	var arm: Node = _skeleton.get_parent()    # the clips address 'Armature/Skeleton3D:bone' from the model's root
	_player.root_node = _player.get_path_to(arm.get_parent() if arm != null and arm.get_parent() != null else _subject)
	_player.add_animation_library(&"", one)
	_player.active = true
	var defs: Array[AttackDef] = []
	defs.append_array(actor.archetype.attacks)
	if actor.archetype.unarmed_attack != null:
		defs.append(actor.archetype.unarmed_attack)
	for d: AttackDef in defs:
		if d.clip == StringName(_anim_name) and (arg("attack_id", "") == "" or String(d.id) == arg("attack_id", "")):
			var hit_start: float = d.clip_hit_start_s
			var hit_end: float = d.clip_hit_end_s
			var clip_anim: Animation = one.get_animation(_anim_name)
			if hit_start <= 0.0 and clip_anim.has_marker(&"hit_start"):
				hit_start = clip_anim.get_marker_time(&"hit_start")    # the clip's own marker is data
				hit_end = clip_anim.get_marker_time(&"hit_end") if clip_anim.has_marker(&"hit_end") else 0.0
			_window_guessed = hit_start <= 0.0
			if _window_guessed:
				print("[WARN] %s: clip_hit_* unset and no hit_start marker in %s: the active window is a GUESS (active_min_s at windup_s), drawn grey; the real blow may be elsewhere" % [d.id, _anim_name])
			_windup_s = d.windup_s
			if hit_start > 0.0 and d.windup_s > 0.0:
				_time_scale = hit_start / d.windup_s    # played so that hit_start lands on windup_s
			if hit_start > 0.0 and d.windup_s > 0.0 and arg("profile", "1") != "0":
				var he: float = hit_end if hit_end > hit_start else hit_start + 0.15
				var apex: float = WindupProfile.measure(actor.archetype.id, _anim_name, actor.skeleton, actor.archetype.hand_bone, WeaponTip.of(actor.archetype), clip_anim, hit_start, he).x
				_profile = WindupProfile.build(d.windup_s, hit_start, apex, null, actor.archetype.hold_drift)
				print("[FILM] profile apex=%.2f ease=%.2f@%.1fx hold=%.2f strike=%.2f@%.1fx" % [apex, _profile.ease_s, _profile.ease_mean_speed(), _profile.hold_s, _profile.strike_s, _profile.strike_speed()])
				_time_scale = 1.0
			var window: float = (hit_end - hit_start) if hit_end > hit_start else d.active_min_s * _time_scale
			_active_s = maxf(window / _time_scale, d.active_min_s)
			print("[FILM] AttackDef %s windup_s=%.2f clip_hit=[%.2f,%.2f] time_scale=%.2f active_s=%.2f" % [d.id, d.windup_s, hit_start, hit_end, _time_scale, _active_s])
	_skeleton = actor.skeleton


func _find_tip() -> void:
	_tip_bone = ""
	_tip_node = null
	_tip_mounted = false
	var wanted: String = arg("tip", "")
	if _skeleton == null:
		_skeleton = _find_skeleton(_subject)
	if wanted != "":
		if _skeleton != null and _skeleton.find_bone(wanted) >= 0:
			_tip_bone = wanted
			return
		_tip_node = _subject.get_node_or_null(wanted) as Node3D
		if _tip_node != null:
			return
		push_warning("tip not found: " + wanted)
	var actor: CombatActor = _subject as CombatActor
	if actor != null and actor.weapon_node != null:
		_tip_node = actor.weapon_node
		_tip_bone = String(actor.archetype.hand_bone)
		_tip_mounted = true
		var box: AABB = _local_bounds(actor.weapon_node)
		var best: Vector3 = Vector3.ZERO
		for i: int in range(8):
			var corner: Vector3 = box.get_endpoint(i)
			if corner.length() > best.length():
				best = corner
		_tip_local = best
		return
	if _skeleton != null:
		var bone: StringName = actor.archetype.hand_bone if actor != null else &"hand_r"
		if _skeleton.find_bone(bone) >= 0:
			_tip_bone = String(bone)


func _find_skeleton(root: Node) -> Skeleton3D:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var cur: Node = todo.pop_front()
		if cur is Skeleton3D:
			return cur as Skeleton3D
		for c: Node in cur.get_children():
			todo.append(c)
	return null


## Mesh bounds below `root`, in root's own frame.
func _local_bounds(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var found: bool = false
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var cur: Node = todo.pop_back()
		for c: Node in cur.get_children():
			todo.append(c)
		var mi: MeshInstance3D = cur as MeshInstance3D
		if mi != null and mi.mesh != null:
			var rel: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
			var b: AABB = rel * mi.mesh.get_aabb()
			box = b if not found else box.merge(b)
			found = true
	return box


func _tip_world() -> Vector3:
	if _tip_mounted:
		var bone_world: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(_tip_bone))
		return bone_world * _tip_node.transform * _tip_local
	if _tip_bone != "":
		return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(_tip_bone)).origin
	if _tip_node != null:
		return _tip_node.global_transform * _tip_local
	return _subject.global_position


func _phase_at(game_t: float) -> int:
	if _windup_s <= 0.0:
		return 1
	if game_t < _windup_s:
		return 0
	if game_t < _windup_s + _active_s:
		return 1
	return 2


func _phase_colour(phase: int) -> Color:
	if phase == 1 and _window_guessed:
		return OnionDraw.GUESS
	return [OnionDraw.WINDUP, OnionDraw.ACTIVE, OnionDraw.RECOVER][phase]


## 60 Hz samples of the tip over the whole clip played at game speed: [game_t, world point] pairs.
func _sample_tip(game_len: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n: int = int(ceilf(game_len * 60.0)) + 1
	for i: int in range(n):
		_seek(minf(_clip_t(float(i) / 60.0), _player.get_animation(_anim_name).length))
		out.append(_tip_world())
	return out


func _speed_report(points: Array[Vector3], game_len: float) -> void:
	var peak: float = 0.0
	var peak_i: int = 0
	var jump: float = 0.0
	var jump_i: int = 0
	var prev: float = 0.0
	var flat: int = 0
	var a0: int = roundi(_windup_s * 60.0)
	var a1: int = roundi((_windup_s + _active_s) * 60.0)
	for i: int in range(1, points.size()):
		var v: float = points[i].distance_to(points[i - 1]) * 60.0
		if v > peak:
			peak = v
			peak_i = i
		if i > 1 and absf(v - prev) > jump:
			jump = absf(v - prev)
			jump_i = i
		prev = v
	var a_peak: float = 0.0
	for i: int in range(maxi(a0, 1), mini(a1, points.size() - 1)):
		a_peak = maxf(a_peak, points[i].distance_to(points[i - 1]) * 60.0)
	var run: int = 0
	for i: int in range(maxi(a0, 1), mini(a1, points.size() - 1)):
		if points[i].distance_to(points[i - 1]) * 60.0 < 0.15 * a_peak:
			run += 1
			flat = maxi(flat, run)
		else:
			run = 0
	var bow: float = 0.0
	var chord: float = 0.0
	if a1 > a0 and a1 < points.size():
		chord = points[a0].distance_to(points[a1])
		for i: int in range(a0, a1 + 1):
			var along: float = clampf((points[i] - points[a0]).dot(points[a1] - points[a0]) / maxf(chord * chord, 0.0001), 0.0, 1.0)
			bow = maxf(bow, points[i].distance_to(points[a0].lerp(points[a1], along)))
	print("[ARC] %s clip=%s game_len=%.2f samples=%d windup_s=%.2f active_s=%.2f chord=%.2f bow=%.3f peak=%.2f m/s at t=%.2f (phase %d) longest_flat_active_ms=%.0f active_window=%s max_jump=%.2f m/s at t=%.2f (phase %d)" % [arg("actor", "scene"), _anim_name, game_len, points.size(), _windup_s, _active_s, chord, bow, peak, float(peak_i) / 60.0, _phase_at(float(peak_i) / 60.0), float(flat) * 1000.0 / 60.0, "GUESSED" if _window_guessed else "data", jump, float(jump_i) / 60.0, _phase_at(float(jump_i) / 60.0)])


func _draw_samples(img: Image, points: Array[Vector3], upto: int, full: bool, k: float) -> void:
	var u: float = maxf(k * 2.0, 0.6)
	var last_pos: Vector2 = Vector2(INF, INF)
	for i: int in range(mini(upto + 1, points.size())):
		if camera.is_position_behind(points[i]):
			continue
		var pos: Vector2 = camera.unproject_position(points[i]) * k
		var phase: int = _phase_at(float(i) / 60.0)
		if full:
			OnionDraw.dot(img, pos, _phase_colour(phase), phase == 1, i % 6 == 0, u)
		else:
			OnionDraw.faint(img, pos, _phase_colour(phase), u)
		last_pos = pos
	if not full:
		OnionDraw.ring(img, last_pos, 4.5 * u, Color(1.0, 1.0, 1.0), 0.95)


func _phase_bar(img: Image, game_t: float) -> void:
	if _windup_s <= 0.0:
		return
	var phase: int = _phase_at(game_t)
	var colour: Color = _phase_colour(phase)
	var hatch: bool = phase == 1 and _window_guessed    # a guessed window is hatched grey/black
	for y: int in range(img.get_height() - 8, img.get_height()):
		for x: int in range(img.get_width()):
			img.set_pixel(x, y, Color(0.1, 0.1, 0.1) if hatch and ((x + y) / 4) % 2 == 0 else colour)
