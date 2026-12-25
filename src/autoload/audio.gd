extends Node
## Autoload Audio (architecture.md 5). Thin: builds the pool, the ambience director, the bell tower and the
## footstep player from src/audio/ and routes the public API to them. Every Player that enters the tree
## gets its footsteps played.

var last_cue: StringName = &""       # for tests
var last_bark: StringName = &""
var tuning: AudioTuning
var pool: AudioPool
var ambience: AmbienceDirector
var bells: BellTower
var footsteps: FootstepPlayer
var combat: CombatAudio
var music: MusicDirector


func _ready() -> void:
	tuning = load(AudioTuning.PATH) as AudioTuning
	pool = AudioPool.new()
	pool.name = "Pool"
	add_child(pool)
	pool.setup(tuning)
	ambience = AmbienceDirector.new()
	ambience.name = "Ambience"
	ambience.setup(tuning, pool)
	add_child(ambience)
	bells = BellTower.new()
	bells.name = "Bells"
	bells.setup(pool, tuning)
	add_child(bells)
	footsteps = FootstepPlayer.new()
	footsteps.name = "Footsteps"
	footsteps.setup(pool, tuning)
	add_child(footsteps)
	combat = CombatAudio.new()
	combat.name = "Combat"
	combat.setup(tuning, pool)
	add_child(combat)
	music = MusicDirector.new()
	music.name = "Music"
	music.setup(null, null, ambience)
	add_child(music)
	get_tree().node_added.connect(_on_node_added)


func play_at(cue_id: StringName, position: Vector3) -> void:
	last_cue = cue_id
	Log.info(&"audio", &"play_at", {"cue": cue_id, "pos": position})
	if not Content.has_def(cue_id):
		Log.warn(&"audio", &"missing_cue", {"cue": cue_id})
		return
	var cue: AudioCue = Content.get_def(cue_id) as AudioCue
	if cue != null:
		pool.play(cue, position)


## A combat cue (id with or without `cue_`, list in content/audio/COMBAT_CUES.md). No position = flat (not 3D).
func play_cue(cue_id: StringName, position: Vector3 = Vector3.INF) -> void:
	last_cue = AudioRules.cue_id(cue_id)
	combat.play(cue_id, position)


## "In combat" on or off (off = the mix recovers). combat_ping() = "in combat" for the next 8 s.
func set_combat(value: bool) -> void:
	combat.set_combat(value)


func combat_ping() -> void:
	combat.combat_ping()


func set_heartbeat(value: bool) -> void:
	combat.set_heartbeat(value)


func bark(actor_id: StringName, bark_id: StringName) -> void:
	last_bark = bark_id
	Log.info(&"audio", &"bark", {"actor": actor_id, "bark": bark_id})   # M1-14c (barks)


## The listener is under a roof (interiors call this): rain on the roof instead of on the ground, muffled beds.
func set_indoors(value: bool) -> void:
	ambience.set_indoors(value)


func _on_node_added(node: Node) -> void:
	var p: Player = node as Player
	if p != null:
		footsteps.connect_player(p)
		if DisplayServer.get_name() != "headless":          # (nobody hears a headless run)
			unpack_sounds()


## The short sounds of the game are unpacked by a worker, so that a blow does not stop for them (ReadySounds).
func unpack_sounds() -> void:
	var cues: Array[AudioCue] = []
	for cue: Resource in Content.all_of(AudioCue):
		cues.append(cue as AudioCue)
	ReadySounds.start(cues)


func _exit_tree() -> void:
	ReadySounds.finish(false)
