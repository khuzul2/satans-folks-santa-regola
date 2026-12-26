extends TestCase
## Short sounds unpacked by a worker (ReadySounds): the same sound, only ready to start.


func after_each() -> void:
	ReadySounds.finish(false)


func _cue(id: StringName) -> AudioCue:
	return Content.get_def(id) as AudioCue


func test_an_unpacked_sound_is_the_same_sound() -> void:
	var cue: AudioCue = _cue(&"cue_hit_bone")
	var packed: AudioStream = cue.streams[0]
	var rate: float = AudioServer.get_mix_rate()
	var plain: AudioStreamWAV = ReadySounds.unpacked(packed, rate)
	assert_true(plain != null, "it has samples")
	assert_almost(plain.get_length(), packed.get_length(), 0.01, "as long as before")
	var was: AudioStreamPlayback = packed.instantiate_playback()
	was.start(0.0)
	var frames: PackedVector2Array = was.mix_audio(1.0, 2000)
	var wide: int = 4 if plain.stereo else 2
	var worst: float = 0.0
	var loudest: float = 0.0
	for i: int in range(frames.size()):
		worst = maxf(worst, absf(float(plain.data.decode_s16(i * wide)) / 32767.0 - clampf(frames[i].x, -1.0, 1.0)))
		loudest = maxf(loudest, absf(frames[i].x))
	assert_true(loudest > 0.01, "not silence: %.3f" % loudest)
	assert_true(worst < 0.0001, "sample for sample: %.5f" % worst)


func test_the_sounds_of_the_fight_are_ready_and_the_others_play_as_they_are() -> void:
	var fight: AudioCue = _cue(&"cue_hit_bone")
	assert_true(ReadySounds.of(fight.streams[0]) == fight.streams[0], "packed until it is ready")
	var other: AudioCue = AudioCue.new()
	other.bus = &"Bells"
	other.streams = [_cue(&"cue_body_fall").streams[0]]
	ReadySounds.start([fight, other])
	ReadySounds.finish(true)
	for stream: AudioStream in fight.streams:
		assert_true(ReadySounds.of(stream) is AudioStreamWAV, "ready: %s" % stream.resource_path)
	assert_true(ReadySounds.of(other.streams[0]) == other.streams[0], "a bell stays as it is")
	ReadySounds.finish(false)
	assert_true(ReadySounds.of(fight.streams[0]) == fight.streams[0], "and nothing is kept past the end")
