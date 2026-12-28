extends TestCase
## MouthTrack: the mouth at a moment of a recording, and the tracks in content/audio/mouths.

const EPS: float = 0.0001


func _same(a: Vector3, b: Vector3, msg: String) -> void:
	assert_true(a.distance_to(b) < EPS, "%s: %s vs %s" % [msg, a, b])


## A track's mouth is the letter's, opened between (1 - UNEVEN) and wholly.
func _is_mouth(got: Vector3, letter: String) -> void:
	var full: Vector3 = MouthTrack.MOUTHS[letter]
	var share: float = got.length() / full.length()
	assert_true(share >= 1.0 - MouthTrack.UNEVEN - EPS and share <= 1.0 + EPS, "%s opened %.3f" % [letter, share])
	_same(got, full * share, "the shape of " + letter)


func test_the_mouth_at_a_time() -> void:
	var track: MouthTrack = MouthTrack.from_text("X10D20F20X10")     # shut to 0.1, D to 0.3, F to 0.5, shut to 0.6
	assert_almost(track.seconds(), 0.6, EPS)
	_same(track.at(-1.0), Vector3.ZERO, "before the start")
	_same(track.at(0.02), Vector3.ZERO, "the silence at the start")
	var d: Vector3 = track.at(0.2)
	var f: Vector3 = track.at(0.4)
	_is_mouth(d, "D")
	_is_mouth(f, "F")
	_same(track.at(0.1), d * 0.5, "half way from shut to D")
	_same(track.at(0.3), (d + f) * 0.5, "half way from D to F")
	_same(track.at(0.58), Vector3.ZERO, "the silence at the end")
	_same(track.at(5.0), Vector3.ZERO, "after the end")


func test_an_empty_track_is_a_shut_mouth() -> void:
	var track: MouthTrack = MouthTrack.from_text("")
	assert_eq(track.seconds(), 0.0)
	_same(track.at(0.0), Vector3.ZERO, "at the start")


func _stream(path: String) -> AudioStreamWAV:
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.resource_path = path
	return stream


## Null is a shut mouth (FaceMoves._speak).
func test_nothing_is_known_of_a_voice_or_a_line_without_a_track() -> void:
	assert_null(MouthTrack.of(null))
	assert_null(MouthTrack.of(_stream("res://nowhere/no_such_voice/line.wav")), "no file for the voice")
	var voice: String = _files()[0].get_basename()
	assert_null(MouthTrack.of(_stream("res://nowhere/%s/no_such_line.wav" % voice)), "no track for the line")


func _files() -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at(MouthTrack.DIR):
		if f.ends_with(".json"):
			out.append(f)
	return out


func test_every_file_of_tracks_reads_and_its_times_go_forward() -> void:
	var files: Array[String] = _files()
	assert_true(not files.is_empty(), "there are tracks")
	for f: String in files:
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [MouthTrack.DIR, f]))
		if not read is Dictionary:
			fail(f + " does not parse")
			continue
		var tracks: Dictionary = read
		for line: String in tracks:
			var track: String = str(tracks[line])
			var bad: bool = track.is_empty() or track.length() % MouthTrack.LETTERS != 0
			for i: int in range(0, track.length() - MouthTrack.LETTERS + 1, MouthTrack.LETTERS):
				var held: String = track.substr(i + 1, MouthTrack.LETTERS - 1)
				# two digits above nought: each cue ends later than the one before, the first after the start
				bad = bad or not MouthTrack.MOUTHS.has(track[i]) or not (held.is_valid_int() and not held.begins_with("-") and not held.begins_with("+")) \
						or held.to_int() <= 0
			if bad:
				fail("%s %s: %s" % [f, line, track.left(60)])
				break
