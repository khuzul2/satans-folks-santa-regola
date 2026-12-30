extends TestCase
## A face that moves: it blinks by itself, a scream takes the place of pain, a face far from the camera is still, and a wounded body keeps it.

const DT: float = 1.0 / 60.0
const PARTIAL: Array[StringName] = [&"pain", &"scream", &"snarl"]      # a dead body: no fear, no blink


## A CombatActor that is nothing but its brain and its life: no body is built, nothing moves it.
class Still extends CombatActor:
	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass


var _hosts: Array[Node3D] = []


func after_each() -> void:
	for host: Node3D in _hosts:
		host.free()
	_hosts.clear()


func _mesh(names: Array[StringName]) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for n: StringName in names:
		mesh.add_blend_shape(n)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var shapes: Array[Array] = []
	for i: int in range(names.size()):
		var shape: Array = []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP * float(i + 2)])
		shape[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
	return mesh


func _host(names: Array[StringName], host: Node3D = null) -> Node3D:
	if host == null:
		host = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	_hosts.append(host)
	var skeleton: Skeleton3D = Skeleton3D.new()
	skeleton.add_bone("Head")
	skeleton.name = "Skeleton3D"
	host.add_child(skeleton)
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _mesh(names)
	body.skin = skeleton.create_skin_from_rest_transforms()
	skeleton.add_child(body)
	return host


func _body(host: Node3D) -> MeshInstance3D:
	return host.get_node("Skeleton3D/Body") as MeshInstance3D


func _run(face: FaceMoves, seconds: float) -> float:
	var top: float = 0.0
	for i: int in range(roundi(seconds / DT)):
		face._process(DT)
		top = maxf(top, face.weight(FaceMoves.Move.BLINK))
	return top


func test_a_body_without_the_shapes_gets_no_face() -> void:
	var host: Node3D = _host([&"walk_1"])
	assert_true(FaceMoves.mount(host, host) == null, "nothing is mounted")


func test_it_blinks_by_itself_and_opens_again() -> void:
	var host: Node3D = _host(FaceMoves.NAMES)
	var face: FaceMoves = FaceMoves.mount(host, host)
	assert_true(_run(face, face.tuning.blink_every_max_s + 0.5) > 0.7, "one blink within the longest pause")
	var open: bool = false
	for i: int in range(60):
		face._process(DT)
		open = open or _body(host).get_blend_shape_value(FaceMoves.Move.BLINK) == 0.0
	assert_true(open, "the eyes are open again")


func test_eyes_that_are_held_open_do_not_blink() -> void:
	var host: Node3D = _host(FaceMoves.NAMES)
	var face: FaceMoves = FaceMoves.mount(host, host)
	assert_eq(FaceMoves.of(host), face)
	face.act(FaceMoves.Move.BLINK, 0.2)
	_run(face, 0.2)
	face.keep_open(12.0)
	_run(face, 0.3)
	assert_eq(face.weight(FaceMoves.Move.BLINK), 0.0, "shut lids open at once")
	var most: float = 0.0
	for i: int in range(roundi(11.0 / DT)):
		face._process(DT)
		most = maxf(most, face.weight(FaceMoves.Move.BLINK))
	assert_eq(most, 0.0, "and stay open")
	for i: int in range(roundi(8.0 / DT)):
		face._process(DT)
		most = maxf(most, face.weight(FaceMoves.Move.BLINK))
	assert_true(most > 0.5, "then it blinks as before")


func test_a_scream_takes_the_place_of_pain() -> void:
	var host: Node3D = _host(FaceMoves.NAMES)
	var face: FaceMoves = FaceMoves.mount(host, host)
	face.act(FaceMoves.Move.PAIN, 3.0)
	_run(face, 0.5)
	assert_true(_body(host).get_blend_shape_value(FaceMoves.Move.PAIN) > 0.95, "pain shows")
	face.act(FaceMoves.Move.SCREAM, 1.0)
	_run(face, 0.9)
	assert_true(face.weight(FaceMoves.Move.SCREAM) > 0.95 and face.weight(FaceMoves.Move.PAIN) < 0.1, "only the scream shows")
	_run(face, 4.0)
	assert_true(face.weight(FaceMoves.Move.SCREAM) < 0.01 and face.weight(FaceMoves.Move.PAIN) < 0.01, "the face calms down")


func test_moves_that_change_places_never_add_up_to_more_than_one_face() -> void:
	var host: Node3D = _host(FaceMoves.NAMES)
	var face: FaceMoves = FaceMoves.mount(host, host)
	face.act(FaceMoves.Move.FEAR, 10.0)
	face.act(FaceMoves.Move.SCREAM, 0.6)
	var most: float = 0.0
	for i: int in range(120):
		face._process(DT)
		var sum: float = 0.0
		for m: int in [FaceMoves.Move.FEAR, FaceMoves.Move.PAIN, FaceMoves.Move.SCREAM, FaceMoves.Move.SNARL]:
			sum += _body(host).get_blend_shape_value(m)
		most = maxf(most, sum)
	assert_true(most > 0.9 and most < 1.02, "at most one whole face: %.2f" % most)


func test_a_far_face_is_still() -> void:
	var host: Node3D = _host(FaceMoves.NAMES)
	var camera: Camera3D = Camera3D.new()
	host.add_child(camera)
	camera.make_current()
	var face: FaceMoves = FaceMoves.mount(host, host)
	face.act(FaceMoves.Move.FEAR, 60.0)
	_run(face, 0.5)
	assert_true(_body(host).get_blend_shape_value(FaceMoves.Move.FEAR) > 0.9, "near: afraid")
	camera.position.z = face.tuning.seen_under_m + 1.0
	_run(face, 0.1)
	assert_eq(_body(host).get_blend_shape_value(FaceMoves.Move.FEAR), 0.0, "far: still")


func test_a_wounded_body_keeps_its_face_and_loses_the_skirt_shapes() -> void:
	var names: Array[StringName] = [&"walk_1"]
	names.append_array(FaceMoves.NAMES)
	var mesh: ArrayMesh = _mesh(names)
	var worn: ArrayMesh = MeshSlicer.with_rest(mesh)
	assert_eq(worn.get_blend_shape_count(), FaceMoves.NAMES.size(), "every shape of the face")
	var from: Array[Array] = mesh.surface_get_blend_shape_arrays(0)
	var to: Array[Array] = worn.surface_get_blend_shape_arrays(0)
	for i: int in range(FaceMoves.NAMES.size()):
		assert_eq(worn.get_blend_shape_name(i), FaceMoves.NAMES[i])
		var a: PackedVector3Array = from[i + 1][Mesh.ARRAY_VERTEX]
		var b: PackedVector3Array = to[i][Mesh.ARRAY_VERTEX]
		assert_true(a[2].distance_to(b[2]) < 0.001, "shape %d moves as before" % i)
	assert_eq(MeshSlicer.with_rest(_mesh([&"walk_1"])).get_blend_shape_count(), 0, "a body without a face carries none")


func test_a_cut_mesh_without_the_shapes_stops_it() -> void:
	var host: Node3D = _host(FaceMoves.NAMES)
	var face: FaceMoves = FaceMoves.mount(host, host)
	_run(face, 0.1)
	_body(host).mesh = _mesh([])
	face._process(DT)
	assert_true(face.is_stopped(), "nothing more is written")


func _value(host: Node3D, name: StringName) -> float:
	var body: MeshInstance3D = _body(host)
	return body.get_blend_shape_value(body.find_blend_shape_by_name(name))


func test_a_face_with_only_pain_scream_and_snarl_mounts_and_moves() -> void:
	var host: Still = Still.new()
	_host(PARTIAL, host)
	var face: FaceMoves = FaceMoves.mount(host, host)
	assert_not_null(face, "the scream is enough")
	for move: FaceMoves.Move in [FaceMoves.Move.FEAR, FaceMoves.Move.BLINK, FaceMoves.Move.PAIN]:
		face.act(move, 1.0)
	_run(face, 0.5)
	assert_true(_value(host, &"pain") > 0.9, "what it has shows")
	host.body = CombatActor.Body.DEAD
	host.died.emit(host, null)
	_run(face, 2.0)
	assert_almost(_value(host, &"scream"), face.tuning.dead_mouth, 0.01, "slack in death")
	assert_true(_value(host, &"pain") < 0.01 and _value(host, &"snarl") < 0.01, "nothing else is left")
	assert_false(face.is_stopped())


func test_a_windup_bares_the_teeth_and_they_are_covered_again() -> void:
	var host: Still = Still.new()
	_host(FaceMoves.NAMES, host)
	host.brain = Brain.new()
	var face: FaceMoves = FaceMoves.mount(host, host)
	_run(face, 0.5)
	assert_eq(_value(host, &"snarl"), 0.0, "idle: no snarl")
	host.brain.state = Brain.S.WINDUP
	_run(face, 0.5)
	assert_true(_value(host, &"snarl") > 0.95, "the blow: %.2f" % _value(host, &"snarl"))
	host.brain.state = Brain.S.IDLE
	_run(face, 3.0)
	assert_true(_value(host, &"snarl") < 0.01, "after it: %.2f" % _value(host, &"snarl"))


func test_a_face_without_a_snarl_shows_a_part_of_the_pain() -> void:
	var host: Node3D = _host([&"fear", &"pain", &"scream", &"blink"])
	var face: FaceMoves = FaceMoves.mount(host, host)
	face._look.clear()
	face.act(FaceMoves.Move.SNARL, 2.0)
	_run(face, 0.5)
	assert_almost(_value(host, &"pain"), face.tuning.snarl_as_pain, 0.01, "pain stands in")
	assert_true(_value(host, &"scream") == 0.0 and _value(host, &"fear") == 0.0, "nothing else")
	_run(face, 5.0)
	assert_eq(_value(host, &"pain"), 0.0, "and goes")


func test_a_wounded_body_keeps_the_shapes_of_a_partial_face() -> void:
	var names: Array[StringName] = [&"walk_1"]
	names.append_array(PARTIAL)
	var mesh: ArrayMesh = _mesh(names)
	var worn: ArrayMesh = MeshSlicer.with_rest(mesh)
	assert_eq(worn.get_blend_shape_count(), PARTIAL.size())
	var from: Array[Array] = mesh.surface_get_blend_shape_arrays(0)
	var to: Array[Array] = worn.surface_get_blend_shape_arrays(0)
	for i: int in range(PARTIAL.size()):
		assert_eq(worn.get_blend_shape_name(i), PARTIAL[i])
		var a: PackedVector3Array = from[i + 1][Mesh.ARRAY_VERTEX]
		var b: PackedVector3Array = to[i][Mesh.ARRAY_VERTEX]
		assert_true(a[2].distance_to(b[2]) < 0.001, "shape %d moves as before" % i)


func test_a_line_without_a_track_shuts_the_mouth() -> void:
	var names: Array[StringName] = FaceMoves.NAMES.duplicate()
	names.append_array(FaceMoves.SPEECH)
	var host: Node3D = _host(names)
	var face: FaceMoves = FaceMoves.mount(host, host)
	var voice: TalkVoice = TalkVoice.new()
	host.add_child(voice)
	var first: TalkVoice.Said = TalkVoice.Said.new(&"nobody", AudioStreamWAV.new())
	first.who = &"nobody"
	first.body = host
	voice.speaking = first
	var placed: AudioStreamPlayer3D = voice._placed
	var wave: AudioStreamWAV = AudioStreamWAV.new()
	var silence: PackedByteArray = PackedByteArray()
	silence.resize(44100)
	wave.data = silence
	placed.stream = wave
	placed.play()
	face._line = first
	face._track = MouthTrack.from_text("D99D99")
	face._process(DT)
	assert_true(_value(host, &"say_open") > 0.3, "the lips move: %.2f" % _value(host, &"say_open"))
	var next: TalkVoice.Said = TalkVoice.Said.new(&"nobody", AudioStreamWAV.new())    # no recording of this one is known
	next.who = &"nobody"
	next.body = host
	voice.speaking = next
	face._process(DT)
	assert_eq(_value(host, &"say_open"), 0.0, "shut")


func _villager() -> FaceMoves:
	var names: Array[StringName] = [&"fear", &"pain", &"scream", &"blink"]
	names.append_array(FaceMoves.SPEECH)
	var host: Node3D = _host(names)
	return FaceMoves.mount(host, host)


func test_a_villager_keeps_a_look_of_their_own() -> void:
	var t: FaceMovesTuning = FaceMovesTuning.load_default()
	assert_true(t.looks.size() >= 4, "enough of them that neighbours differ")
	for id: StringName in t.look_of:
		assert_true(t.looks.has(t.look_of[id]) and Content.actor(id) != null, "%s: %s" % [id, t.look_of[id]])
	for of: StringName in t.looks:
		assert_eq(t.looks[of].size(), FaceMoves.LOOK.size() + FaceMoves.SPEECH.size(), String(of))
	var drawn: Dictionary[StringName, bool] = {}
	for i: int in range(40):
		var id: StringName = StringName("amb_%02d" % (i + 1))
		var face: FaceMoves = _villager()
		face._take_look(id, false)
		var again: FaceMoves = _villager()
		again._take_look(id, false)
		assert_eq(face._look, again._look, "the same on every day")
		for of: StringName in t.looks:
			if t.looks[of] == face._look:
				drawn[of] = true
	assert_eq(drawn.size(), t.looks.size(), "every look is worn")
	var fighter: FaceMoves = FaceMoves.mount(_host(FaceMoves.NAMES), _hosts[_hosts.size() - 1])
	assert_true(fighter._look.is_empty(), "who can snarl has the fight in their face instead")


func test_the_resting_look_gives_way() -> void:
	var face: FaceMoves = _villager()
	face._take_look(&"npc_priest", false)
	var t: FaceMovesTuning = face.tuning
	_run(face, 6.0)
	var share: float = face.look_share()
	assert_true(share >= t.look_ebb.x - 0.01 and share <= t.look_ebb.y + 0.01, "shows: %.2f" % share)
	assert_almost(_value(face._host, &"fear"), face._look[0] * share, 0.01, "in the shapes")
	assert_almost(_value(face._host, &"say_wide"), face._look[4] * share, 0.01, "lips too")
	face.act(FaceMoves.Move.BLINK, 0.3)
	_run(face, 0.25)
	assert_almost(_value(face._host, &"blink"), 1.0, 0.01, "a blink shuts the lids, whatever the look")
	face.act(FaceMoves.Move.SCREAM, 1.0)
	_run(face, 0.8)
	assert_true(face.look_share() < 0.01, "nothing of it under a scream")
	assert_almost(_value(face._host, &"fear"), 0.0, 0.01)
	face._on_died(null, null)
	_run(face, 8.0)
	assert_true(face.look_share() < 0.01, "the dead have none")
	var child: FaceMoves = _villager()
	child._take_look(&"npc_priest", true)
	assert_almost(child._look[0], face._look[0] * t.child_look, 0.0001, "a child's is milder")


func test_the_lips_are_the_words_while_a_villager_speaks() -> void:
	var face: FaceMoves = _villager()
	face._take_look(&"npc_innkeeper", false)
	var voice: TalkVoice = TalkVoice.new()
	face._host.add_child(voice)
	var said: TalkVoice.Said = TalkVoice.Said.new(&"nobody", AudioStreamWAV.new())       # without a recording: only the look moves the lips
	said.who = &"nobody"
	said.body = face._host
	_run(face, 4.0)
	assert_almost(_value(face._host, &"say_wide"), face._look[4] * face.look_share(), 0.01, "silent")
	voice.speaking = said
	var sound: AudioStreamWAV = AudioStreamWAV.new()
	var silence: PackedByteArray = PackedByteArray()
	silence.resize(44100)
	sound.data = silence
	voice._placed.stream = sound
	voice._placed.play()
	_run(face, 1.0)
	assert_almost(_value(face._host, &"say_wide"), face._look[4] * face.look_share() * face.tuning.look_in_talk, 0.01, "speaking")
	assert_almost(_value(face._host, &"fear"), face._look[0] * face.look_share(), 0.01, "the brows keep it")
