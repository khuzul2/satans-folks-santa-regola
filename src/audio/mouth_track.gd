class_name MouthTrack
extends RefCounted
## How the lips move to one recording: which mouth is seen from when on. Read from content/audio/mouths/<voice>.json, made by
## tools/audio/make_mouths.py, which explains the letters.

const DIR: String = "res://content/audio/mouths"
## How far open, how wide and how round each mouth is (the blend shapes say_open, say_wide and say_round).
const MOUTHS: Dictionary[String, Vector3] = {"X": Vector3.ZERO, "A": Vector3.ZERO, "B": Vector3(0.08, 0.5, 0.0), "C": Vector3(0.38, 0.25, 0.0),
		"D": Vector3(0.72, 0.1, 0.0), "E": Vector3(0.4, 0.0, 0.45), "F": Vector3(0.06, 0.0, 0.9), "G": Vector3(0.04, 0.3, 0.0), "H": Vector3(0.28, 0.2, 0.0)}
const LETTERS: int = 3                       # a letter and two figures, hundredths of a second
const PASSES_S: float = 0.09                 # in this time one mouth becomes the next
const UNEVEN: float = 0.18                   # no two of the same are opened alike

static var _voices: Dictionary[String, Dictionary] = {}

var _ends: PackedFloat32Array = []
var _mouths: PackedVector3Array = []


## Null where nothing is known of the recording.
static func of(stream: AudioStream) -> MouthTrack:
	if stream == null:
		return null
	var path: String = stream.resource_path
	var voice: String = path.get_base_dir().get_file()
	if not _voices.has(voice):
		var file: String = "%s/%s.json" % [DIR, voice]
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else {}
		var tracks: Dictionary = read if read is Dictionary else {}
		_voices[voice] = tracks
	var track: String = _voices[voice].get(path.get_file().get_basename(), "")
	return from_text(track) if track != "" else null


static func from_text(track: String) -> MouthTrack:
	var out: MouthTrack = MouthTrack.new()
	var end: float = 0.0
	for i: int in range(0, track.length() - LETTERS + 1, LETTERS):
		end += track.substr(i + 1, LETTERS - 1).to_float() * 0.01
		var n: int = out._mouths.size()
		out._ends.append(end)
		var mouth: Vector3 = MOUTHS.get(track[i], Vector3.ZERO)
		out._mouths.append(mouth * (1.0 - UNEVEN * (0.5 + 0.5 * sin(float(n) * 12.9898))))
	return out


func seconds() -> float:
	return _ends[-1] if not _ends.is_empty() else 0.0


## The mouth `t` seconds into the recording: the mean over PASSES_S, so that each sound is shaped by its neighbours.
func at(t: float) -> Vector3:
	var from: float = t - PASSES_S * 0.5
	var to: float = t + PASSES_S * 0.5
	var out: Vector3 = Vector3.ZERO
	for i: int in range(_ends.bsearch(from), _ends.size()):
		var start: float = _ends[i - 1] if i > 0 else 0.0
		if start >= to:
			break
		out += _mouths[i] * (minf(_ends[i], to) - maxf(start, from))
	return out / PASSES_S
