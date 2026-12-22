extends TestCase
## P3-V: the drawn swing tracks are read from the artist's file and played back by their own times.


func test_a_track_is_read_and_sampled_between_its_rows() -> void:
	var text: String = '{"version":1,"moves":{"sword_heavy":{"forward":{"reverse_hit_path":true,"track":{"u":[0.0,0.5,1.0],' \
		+ '"origin":[[0,0,0],[1,0,0],[1,2,0]],"rotation":[[0,0,0,1],[0,0,0,1],[0,0,0,1]],"pole_camera":[[1,0,0],[0,1,0],[0,1,0]],"shoulder_offset":[[0,0,0],[0,0,0.1],[0,0,0]]}}}}}'
	var got: Dictionary[String, SwingTrack] = SwingTrack.parse(text)
	assert_eq(got.size(), 1, "one move in one direction")
	var track: SwingTrack = got["sword_heavy|forward"]
	var at: SwingTrack.Sample = track.sample(0.25)
	assert_almost(at.frame.origin.x, 0.5, 0.0001)
	assert_almost(at.pole.x, 0.5, 0.0001)
	assert_almost(at.shoulder_offset.z, 0.05, 0.0001)
	assert_almost(track.sample(0.75).frame.origin.y, 1.0, 0.0001)
	assert_almost(track.sample(2.0).frame.origin.y, 2.0, 0.0001, "the last row holds past the end")
	assert_almost(track.sample(-1.0).frame.origin.x, 0.0, 0.0001)


func test_a_move_without_keys_has_no_track() -> void:
	assert_null(SwingTrack.find(&"mv_no_such_move", "forward"))


func test_an_entry_with_uneven_arrays_is_left_out() -> void:
	var data: Dictionary = {"moves": {"sword_heavy": {"forward": {"track": {"u": [0.0, 1.0], "origin": [[0, 0, 0]], "rotation": [[0, 0, 0, 1], [0, 0, 0, 1]],
		"pole_camera": [[1, 0, 0], [1, 0, 0]], "shoulder_offset": [[0, 0, 0], [0, 0, 0]]}}}}}
	assert_eq(SwingTrack.from_data(data).size(), 0)
