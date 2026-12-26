class_name SaveWriter
extends RefCounted
## The one writer thread (architecture.md 9). Texts wait in a queue; a newer text for a file that still waits takes its place.

var _thread: Thread
var _mutex: Mutex = Mutex.new()
var _work: Semaphore = Semaphore.new()
var _queue: Array[Dictionary] = []      # {"path": String, "text": String, "seq": int}
var _results: Array[Dictionary] = []    # {"seq": int, "error": int, "ms": float, "path": String}
var _pushed: int = 0
var _finished: int = 0
var _stop: bool = false


## Returns the number of this write; `finished_seq` reaches it once the file (or a newer text of it) is in place.
func push(path: String, text: String) -> int:
	if _thread == null:
		_stop = false
		_thread = Thread.new()
		_thread.start(_run)
	_mutex.lock()
	_pushed += 1
	var seq: int = _pushed
	var waiting: bool = false
	for item: Dictionary in _queue:
		if item["path"] == path:
			item["text"] = text
			item["seq"] = seq
			waiting = true
	if not waiting:
		_queue.append({"path": path, "text": text, "seq": seq})
	_mutex.unlock()
	if not waiting:
		_work.post()
	return seq


func finished_seq() -> int:
	_mutex.lock()
	var out: int = _finished
	_mutex.unlock()
	return out


## Waits until everything pushed so far is on disk.
func drain() -> void:
	while finished_seq() < _pushed:
		OS.delay_usec(200)


func take_results() -> Array[Dictionary]:
	_mutex.lock()
	var out: Array[Dictionary] = _results
	_results = []
	_mutex.unlock()
	return out


func stop() -> void:
	if _thread == null:
		return
	drain()
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	_work.post()
	_thread.wait_to_finish()
	_thread = null


func _run() -> void:
	while true:
		_work.wait()
		_mutex.lock()
		if _stop and _queue.is_empty():
			_mutex.unlock()
			return
		var item: Dictionary = _queue.pop_front() if not _queue.is_empty() else {}
		_mutex.unlock()
		if item.is_empty():
			continue
		var t0: int = Time.get_ticks_usec()
		var path: String = item["path"]
		var text: String = item["text"]
		var error: Error = SaveStore.write_atomic(path, text)
		_mutex.lock()
		var seq: int = item["seq"]
		_finished = seq
		_results.append({"seq": seq, "error": int(error), "ms": float(Time.get_ticks_usec() - t0) / 1000.0, "path": path})
		_mutex.unlock()
