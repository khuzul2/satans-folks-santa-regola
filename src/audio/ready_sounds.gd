class_name ReadySounds
extends RefCounted
## Short sounds unpacked before they are needed. Starting an Ogg Vorbis sound sets its decoder up first: about 0.6 ms each time, on
## the main thread, and a blow that kills starts five in one tick. The same sound as plain samples starts in 0.01 ms. A worker unpacks
## the short sounds of the fight and the world once, when the first player enters the tree; until one is ready it plays as it is.

const LONGEST_S: float = 4.0                                 # longer ones stay packed: they are few, and samples take 172 kB a second
const BUSES: Array[StringName] = [&"Combat", &"World"]

static var _ready: Dictionary[AudioStream, AudioStreamWAV] = {}
static var _task: int = -1
static var _stop: bool = false
static var _lock: Mutex = Mutex.new()


## `stream` as plain samples when it has been unpacked, else itself.
static func of(stream: AudioStream) -> AudioStream:
	if _task < 0:
		return stream
	_lock.lock()
	var out: AudioStream = _ready[stream] if _ready.has(stream) else stream
	_lock.unlock()
	return out


## Sets a worker to unpack the sounds of `cues`. Once: later calls do nothing.
static func start(cues: Array[AudioCue]) -> void:
	if _task >= 0:
		return
	var streams: Array[AudioStreamOggVorbis] = []
	for cue: AudioCue in cues:
		if not BUSES.has(cue.bus):
			continue
		for stream: AudioStream in cue.streams:
			var packed: AudioStreamOggVorbis = stream as AudioStreamOggVorbis
			if packed != null and not packed.loop and packed.get_length() <= LONGEST_S and not streams.has(packed):
				streams.append(packed)
	_stop = false
	_task = WorkerThreadPool.add_task(_unpack_all.bind(streams, AudioServer.get_mix_rate()), false, "unpack short sounds")


## Waits for the worker; `all` false tells it to stop after the sound it is at (the game closes).
static func finish(all: bool) -> void:
	if _task < 0:
		return
	_stop = not all
	WorkerThreadPool.wait_for_task_completion(_task)
	if not all:
		_task = -1
		_ready.clear()


static func count() -> int:
	return _ready.size()


static func _unpack_all(streams: Array[AudioStreamOggVorbis], rate: float) -> void:
	for stream: AudioStreamOggVorbis in streams:
		if _stop:
			return
		var plain: AudioStreamWAV = unpacked(stream, rate)
		if plain != null:
			_lock.lock()
			_ready[stream] = plain
			_lock.unlock()


## The whole of `stream` as 16-bit samples at `rate` (one channel when both are the same); null when it gives none.
static func unpacked(stream: AudioStream, rate: float) -> AudioStreamWAV:
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	if playback == null:
		return null
	playback.start(0.0)
	var frames: PackedVector2Array = playback.mix_audio(1.0, ceili(stream.get_length() * rate))
	playback.stop()
	if frames.is_empty():
		return null
	var mono: bool = true
	for f: Vector2 in frames:
		if f.x != f.y:
			mono = false
			break
	var wide: int = 2 if mono else 4
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(frames.size() * wide)
	for i: int in range(frames.size()):
		bytes.encode_s16(i * wide, roundi(clampf(frames[i].x, -1.0, 1.0) * 32767.0))
		if not mono:
			bytes.encode_s16(i * wide + 2, roundi(clampf(frames[i].y, -1.0, 1.0) * 32767.0))
	var out: AudioStreamWAV = AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = roundi(rate)
	out.stereo = not mono
	out.data = bytes
	return out
