class_name JournalReader
extends Node
## Reading the journal in the world (game-design.md 14, M3-17): the held book, what stands on its pages and the hands it takes.
## A child of GameMain. The player's `read` state (StateRead) opens, drives and leaves it; nothing pauses and nothing is dimmed.
## The four pictures the pages are written on exist only while the book is out. Hands are given back exactly as they were, however
## the reading ends.

signal opened
signal shut                                      ## the book is away and the hands are back

const SPREAD_FLAG: StringName = &"journal_spread"        # where it was last left: (kind number + 1) * 1000 + spread within the kind
const READ_FLAG: String = "journal_read_%d"
const INKED_FLAG: String = "journal_inked_%s"
const PONTIROL_INKED: StringName = &"journal_pontirol_inked"   # the place of Pontirol that stands on the map, plus one
## Read once and held, so that no opening waits for the disk: the hand's writing, the little pictures, the map.
const KEPT: Array[String] = [HeldBook.SCENE, JournalSheet.TITLE_FONT, QuillHand.FONT_PATH, JournalPageView.HAND_SHADER, JournalMap.LAND_SHADER,
		JournalMap.MARKS_SHADER, JournalMap.INK_PATH, JournalMap.REVEAL_PATH, JournalMap.PLACES_PATH]
const MARKS: Array[StringName] = [&"cave", &"divider", &"cross", &"folded_page", &"chain", &"jug", &"bird_foot", &"open_mouth",
		&"sun_1", &"sun_2", &"sun_3", &"sun_4", &"sun_5", &"sun_6"]
## The opening's work, one part a tick while the hands move (0.9 s): the pictures, the pages, the left one, the right one.
enum Stage { READY, PORTS, LAYOUT, LEFT, RIGHT }
## The number a save keeps of the open spread is a kind's place here: a new one goes at the end. The book's order is Journal.pages().
const KINDS: Array[StringName] = [Journal.FIRST, Journal.TRUTHS, Journal.STORIES, Journal.NOTES, Journal.PEOPLE, Journal.PLACES, Journal.DAYS, Journal.FORMULAS]
const YEAR_KEY: StringName = &"year"
## The map's rectangle on a page, as shares of it: nearly the whole page, the fold and the thumbs left some room.
const MAP_OUTER: float = 0.045
const MAP_INNER: float = 0.035
const MAP_TOP: float = 0.035
const WARM_HEIGHT: float = 100.0                 # prewarm's book hangs this far over the eye, out of the game's view

static var _current: JournalReader = null

var main: GameMain                               # null in tests that read without the game
var book: HeldBook
var sheet: JournalSheet
var spread: int = 0
var wanted_map: bool = false                     # the key that asks for the book was the map's
var notice: JournalNotice

var _player: Player
var _ports: Array[SubViewport] = []              # 0, 1: the spread that lies open; 2, 3: the one the next turn brings
var _front: int = 0
var _maps: Array[JournalMap] = [null, null, null, null]
var _fresh: Dictionary[int, bool] = {}
var _target: int = -1                            # the spread the leaf in the air brings
var _queued: int = 0                             # a turn asked for while the book was not yet still
var _out: bool = false                           # the book has the hands
var _closing: bool = false
var _stale: bool = true                          # something may have been written since `sheet` was set
var _next_sheet: JournalSheet                    # being set, a kind of page a tick; `sheet` stays as it is meanwhile
var _sheet_key: int = 0                          # of the words `sheet` was set from
var _next_key: int = 0
var _stage: Stage = Stage.READY
var _kept: Array[Resource] = []
var _map_on_open: bool = false


static func current() -> JournalReader:
	return _current if is_instance_valid(_current) else null


## Reads the book and its moves beside the loading and draws it and its ink once, so that the first opening does not
## stutter: nothing is left to compile. No picture is kept.
static func prewarm(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var scene: PackedScene = load(HeldBook.SCENE) as PackedScene      # about 20 ms behind the loading screen; not on the engine's pool (test_reads_at_once)
	var reader: JournalReader = current()
	if reader != null:
		reader._keep()
	HeldBook.move_length(&"open")
	var port: SubViewport = SubViewport.new()
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, host.get_tree().root)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# In the game's own world, under its sky and sun: in a bare one the book's last two pipelines are left for the first opening.
	var eye: Camera3D = host.get_viewport().get_camera_3d()
	var at: Vector3 = Vector3.ZERO
	if eye != null:
		port.world_3d = host.get_viewport().find_world_3d()
		at = eye.global_position + Vector3(0.0, WARM_HEIGHT, 0.0)
	else:
		port.own_world_3d = true
	host.add_child(port)
	var camera: Camera3D = Camera3D.new()
	port.add_child(camera)
	camera.global_position = at + Vector3(0.0, 0.25, 0.45)
	camera.rotation.x = -0.45
	camera.current = true
	if eye == null:
		port.add_child(DirectionalLight3D.new())
	var sample: HeldBook = scene.instantiate() as HeldBook
	port.add_child(sample)
	sample.global_position = at
	sample.visible = true
	sample.set_lamp(true)
	var ink: SubViewport = _warm_ink(port)
	sample.set_page_textures(ink.get_texture(), ink.get_texture())
	for i: int in range(3):
		await host.get_tree().process_frame
	port.queue_free()


## A page of writing with a little picture, and the map with all it can show, on a picture made like the book's own
## (_make_ports): so the hand's and the map's shaders are compiled too. It goes with `parent`.
static func _warm_ink(parent: Node) -> SubViewport:
	var ink: SubViewport = _ink_port()
	ink.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var page: JournalSheet.Page = JournalSheet.Page.new()
	page.items.append({"text": "Santa Regola", "x": 0.0, "y": 0.0, "fs": 48, "font": &"body"})
	page.items.append({"mark": MARKS[0], "x": 0.0, "y": 90.0, "size": Vector2(240.0, 120.0)})
	ink.add_child(JournalPageView.new(JournalSheet.new(), page))
	var map: JournalMap = JournalMap.new()
	map.size = Vector2(HeldBook.INK_SIZE)
	var places: Array[StringName] = []
	for spot: JournalMap.Spot in JournalMap.spots():
		places.append(spot.id)
	map.seen = places
	map.told = places
	ink.add_child(map)
	parent.add_child(ink)
	return ink


static func _ink_port() -> SubViewport:
	var port: SubViewport = SubViewport.new()
	port.size = HeldBook.INK_SIZE
	port.transparent_bg = true
	port.disable_3d = true
	return port


## Loads what every opening needs and holds it, and has the pages set before they are asked for.
func _keep() -> void:
	if not _kept.is_empty():
		return
	for path: String in KEPT:
		_kept.append(load(path))
	for mark: StringName in MARKS:
		_kept.append(load(JournalSheet.MARKS_DIR + "mark_%s.png" % mark))
	JournalMap.spots()
	_stale = true
	set_process(true)


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


func _ready() -> void:
	set_process(false)
	var journal: Journal = Journal.current()
	if journal != null:
		journal.changed.connect(_on_journal_changed)
	var hud: Node = main.get_node_or_null(^"Hud") if main != null else null
	if hud != null:
		notice = JournalNotice.new()
		notice.name = "JournalNotice"
		notice.reader = self
		hud.add_child(notice)


func player() -> Player:
	if main != null:
		return main.player
	return get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player


## The book has the player's hands (from the first frame of taking it out to the last of putting it away).
func is_out() -> bool:
	return _out


func is_closing() -> bool:
	return _closing


## Whether the spread that lies open (or is being turned to) is the map.
func shows_map() -> bool:
	return sheet != null and _stage == Stage.READY and _page(_target if _target >= 0 else spread, 0) != null \
			and _page(_target if _target >= 0 else spread, 0).map != JournalSheet.Map.NONE


func can_open() -> bool:
	var p: Player = player()
	if p == null or _out or p.wounds.dead or p.dreaming or p.boxed or p.is_mantling() or p.wounds.bandaging or Soul.is_in_ire():
		return false
	if p.combat.phase != PlayerCombat.Phase.NONE or p.combat.scripted_pose_on or (p.ranged != null and p.ranged.locks_switch()):
		return false
	if p.time_since_grounded > Journal.tuning().read_fall_s:
		return false
	return _world_allows()


func _world_allows() -> bool:
	var talks: TalkService = TalkService.current()
	if talks != null and talks.talk != null:
		return false
	if Game.state.run.ending >= 0 or Game.state.run.flags.has(NextRun.RUN_OVER):
		return false
	if main == null:
		return true
	if not main.is_ready_to_play or main.in_yard or main.curtain != null or (main.visit != null and main.visit.is_active()):
		return false
	if main.opening != null and main.opening.stage != OpeningDirector.Stage.DONE:
		return false
	var dream: DreamWorld = DreamWorld.active(get_tree())
	return dream == null or not dream.inside


# --- taking it out and putting it away ----------------------------------------------------------------------------------------

## StateRead: the player takes the book out.
func open() -> void:
	_player = player()
	_player.combat.hold_book(true)
	_player.off_hand.put_aside(true)
	_attach_book()
	_out = true
	_closing = false
	_target = -1
	_queued = 0
	_map_on_open = wanted_map
	_keep()
	_stale = true                        # asked again: a loaded save or a new text size says nothing
	_next_sheet = null
	_stage = Stage.PORTS
	_fresh.clear()
	book.set_lamp(_player.carries_lit_light())
	book.open()
	set_process(true)


## Puts the book away; `quick`: something happened to the player.
func close(quick: bool = false) -> void:
	if not _out or (_closing and not quick):
		return
	_closing = true
	_queued = 0
	_finish_maps()
	_remember_place()
	book.close(quick)


## The book is gone at once and the hands are back: death, the yard, a dream, the box.
func abort() -> void:
	if not _out:
		return
	_finish_maps()
	_remember_place()
	if is_instance_valid(book):
		book.drop()                       # emits `closed`, which gives the hands back
	if _out:
		_give_back(false)


## StateRead is left. A death and the confessional take the hands at once; everything else lets the book drop out of sight.
func state_left(to_id: int) -> void:
	if not _out:
		return
	if to_id == PlayerFsm.Id.CONFESS or (to_id == PlayerFsm.Id.DOWN and not _player.wounds.knock_down):
		abort()
	else:
		close(true)


func _attach_book() -> void:
	var rig: FpRig = _player.combat.rig
	if is_instance_valid(book) and book.get_parent() == rig:
		return
	if is_instance_valid(book):
		book.queue_free()
	book = (load(HeldBook.SCENE) as PackedScene).instantiate() as HeldBook
	book.attach(rig)
	book.closed.connect(_on_closed)
	book.opened.connect(_on_opened)
	book.turned.connect(_on_turned)


func _on_closed() -> void:
	_give_back(true)


func _give_back(animate: bool) -> void:
	if not _out:
		return
	_out = false
	_closing = false
	_target = -1
	if _stage == Stage.READY:
		_drop_old_read_flags()
	_stage = Stage.READY
	set_process(_stale or _next_sheet != null)
	_free_ports()
	if is_instance_valid(_player):
		if not _player.boxed:
			_player.off_hand.put_aside(false)
		_player.combat.hold_book(false, animate)
	shut.emit()


func _on_opened() -> void:
	while _stage != Stage.READY:
		_opening_step()
	opened.emit()
	_shown()
	if _map_on_open:
		_map_on_open = false
		wanted_map = false


# --- leafing ------------------------------------------------------------------------------------------------------------------

## One leaf on (1) or back (-1).
func turn(direction: int) -> void:
	if not _out or _closing:
		return
	if book.state != HeldBook.State.OPEN:
		_queued = direction
		return
	turn_to(spread + direction)


func turn_to(to: int) -> void:
	if not _out or _closing or book.state != HeldBook.State.OPEN:
		return
	to = clampi(to, 0, sheet.spreads() - 1)
	if to == spread:
		return
	_finish_maps()
	_target = to
	var back: int = 2 - _front
	_render(back, to)
	book.set_turn_textures(_ports[back].get_texture(), _ports[back + 1].get_texture())
	book.turn(signi(to - spread))


## The map's key while the book is out: turn to it, or shut the book when it lies open there.
func map_key() -> void:
	if shows_map():
		close()
	else:
		turn_to(_spread_of(Journal.PLACES))


func _on_turned(_direction: int) -> void:
	if _target >= 0:
		spread = _target
		_target = -1
		_front = 2 - _front
		_clear_port(2 - _front)
		_clear_port(3 - _front)
	if not _closing:
		_shown()


## The spread lies before the reader's eyes: its words count as read, its new places are drawn.
func _shown() -> void:
	for side: int in range(2):
		var page: JournalSheet.Page = _page(spread, side)
		if page != null:
			for sig: int in page.sigs:
				Game.state.run.flags[StringName(READ_FLAG % sig)] = 1
	_remember_spread(spread)
	var known: Dictionary = _map_known()
	for side: int in range(2):
		var map: JournalMap = _maps[_front + side]
		if map == null:
			continue
		var new_ones: Array[StringName] = known["new"]
		var pontirol: int = known["pontirol"]
		for id: StringName in new_ones:
			if id == JournalMap.PONTIROL:
				map.pontirol = pontirol
			map.ink_in(id)
		if map.is_inking():
			_ports[_front + side].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if _maps[_front] != null:
		_note_inked(known)


func _process(_delta: float) -> void:
	if not _out:
		if _advance_layout() and not _stale:           # written ahead, while the book is away
			set_process(false)
		return
	var p: Player = _player
	if not is_instance_valid(p) or p.wounds.dead or not _world_allows():
		abort()
		return
	book.set_lamp(p.carries_lit_light())
	for i: int in range(_ports.size()):
		if _maps[i] != null and not _maps[i].is_inking() and _ports[i].render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			_ports[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	if _closing:
		return
	if _stage != Stage.READY:
		_opening_step()
		return
	if book.state != HeldBook.State.OPEN:
		return
	if _queued != 0:
		var way: int = _queued
		_queued = 0
		turn(way)
	elif (_stale or _next_sheet != null) and not _inking():
		_take_up_new_writing()


func _opening_step() -> void:
	match _stage:
		Stage.PORTS:
			_make_ports()
			book.set_page_textures(_ports[_front].get_texture(), _ports[_front + 1].get_texture())
			_stage = Stage.LAYOUT
		Stage.LAYOUT:
			if _advance_layout():
				_gather_fresh()
				spread = _spread_of(Journal.PLACES) if _map_on_open else _spread_left_at()
				_stage = Stage.LEFT
		Stage.LEFT:
			_render_side(_front, spread, 0)
			_stage = Stage.RIGHT
		Stage.RIGHT:
			_render_side(_front, spread, 1)
			_stage = Stage.READY


## One part of setting the pages anew; true when `sheet` holds them. Nothing is set where the words are the ones it has.
func _advance_layout() -> bool:
	if _next_sheet == null:
		if not _stale:
			return true
		_stale = false
		var def: JournalDef = Journal.def()
		var year: String = String(TranslationServer.translate(def.head_keys[YEAR_KEY]))
		var source: Array[JournalPage] = Journal.pages()
		var words: Array = [year, UiTheme.user_scale]
		for page: JournalPage in source:
			words.append([page.kind, page.title_key, TranslationServer.translate(page.title_key), page.blocks])
		var key: int = hash(words)
		if sheet != null and key == _sheet_key:
			return true
		_next_sheet = JournalSheet.begin(source, year, UiTheme.user_scale)
		_next_key = key
		return false
	if _next_sheet.step():
		return false
	sheet = _next_sheet
	_sheet_key = _next_key
	_next_sheet = null
	return true


## New writing under the reader's eyes: the pages are set anew and the book stays at the same kind of page, as far into it.
func _take_up_new_writing() -> void:
	var was: JournalSheet = sheet
	_remember_spread(spread)
	if not _advance_layout() or sheet == was:
		return
	_gather_fresh()
	spread = _spread_left_at()
	_render(_front, spread)
	_shown()


func _on_journal_changed(page: StringName) -> void:
	_stale = true
	set_process(true)
	if not _out and notice != null:
		notice.something_new(page)


# --- the pages ----------------------------------------------------------------------------------------------------------------

func _page(of_spread: int, side: int) -> JournalSheet.Page:
	var at: int = of_spread * 2 + side
	return sheet.pages[at] if sheet != null and at >= 0 and at < sheet.pages.size() else null


func _gather_fresh() -> void:
	for page: JournalSheet.Page in sheet.pages:
		for sig: int in page.sigs:
			if not Game.state.run.flags.has(StringName(READ_FLAG % sig)):
				_fresh[sig] = true


func _spread_of(kind: StringName) -> int:
	return maxi(sheet.spread_of(kind), 0)


func _spread_left_at() -> int:
	var at: int = Game.state.run.flags.get(SPREAD_FLAG, 0)
	if at < 1000:
		return 0
	var kind: int = floori(float(at) / 1000.0) - 1
	if kind >= KINDS.size():
		return 0
	var first: int = sheet.spread_of(KINDS[kind])
	if first < 0:
		return 0
	var last: int = first
	for i: int in range(first * 2, sheet.pages.size()):
		if sheet.pages[i].kind == KINDS[kind]:
			last = floori(float(i) * 0.5)
	return mini(first + at % 1000, last)


func _remember_spread(of_spread: int) -> void:
	var page: JournalSheet.Page = _page(of_spread, 0)
	if page == null:
		return
	var kind: StringName = page.kind if page.kind != &"" else _page(of_spread, 1).kind
	var number: int = KINDS.find(kind)
	if number >= 0:
		Game.state.run.flags[SPREAD_FLAG] = (number + 1) * 1000 + of_spread - _spread_of(kind)


## Where the reader is, kept for the next time; nothing while the pages are not yet before them.
func _remember_place() -> void:
	if _stage == Stage.READY:
		_remember_spread(_target if _target >= 0 else spread)


## The marks of what was read and is no longer written anywhere go.
func _drop_old_read_flags() -> void:
	if sheet == null:
		return
	var written: Dictionary[StringName, bool] = {}
	for page: JournalSheet.Page in sheet.pages:
		for sig: int in page.sigs:
			written[StringName(READ_FLAG % sig)] = true
	var prefix: String = READ_FLAG.get_slice("%", 0)
	for flag: StringName in Game.state.run.flags.keys():
		if not written.has(flag) and String(flag).begins_with(prefix):
			Game.state.run.flags.erase(flag)


func _make_ports() -> void:
	_front = 0
	for i: int in range(4):
		var port: SubViewport = _ink_port()
		port.name = "InkPage%d" % i
		port.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(port)
		_ports.append(port)


func _free_ports() -> void:
	if is_instance_valid(book):
		book.set_page_textures(null, null)
		book.set_turn_textures(null, null)
	for port: SubViewport in _ports:
		port.queue_free()
		remove_child(port)
	_ports.clear()
	_maps.fill(null)


func _clear_port(i: int) -> void:
	_maps[i] = null
	for child: Node in _ports[i].get_children():
		_ports[i].remove_child(child)
		child.queue_free()
	_ports[i].render_target_update_mode = SubViewport.UPDATE_DISABLED


## Writes spread `of_spread` on the pictures `at` and `at + 1`.
func _render(at: int, of_spread: int) -> void:
	for side: int in range(2):
		_render_side(at, of_spread, side)


func _render_side(at: int, of_spread: int, side: int) -> void:
	var i: int = at + side
	_clear_port(i)
	var page: JournalSheet.Page = _page(of_spread, side)
	if page != null and page.map != JournalSheet.Map.NONE:
		_maps[i] = _map_view(page.map)
		_ports[i].add_child(_maps[i])
	else:
		_ports[i].add_child(JournalPageView.new(sheet, page, side == 0, _fresh))
	_ports[i].render_target_update_mode = SubViewport.UPDATE_ONCE


## The map as it stood when it was last looked at; what is new since is drawn in once the page lies open.
func _map_view(which: JournalSheet.Map) -> JournalMap:
	var known: Dictionary = _map_known()
	var map: JournalMap = JournalMap.new()
	map.pages = JournalMap.Pages.LEFT if which == JournalSheet.Map.LEFT else JournalMap.Pages.RIGHT
	var ink: Vector2 = Vector2(HeldBook.INK_SIZE)
	var left: bool = which == JournalSheet.Map.LEFT
	map.position = Vector2(ink.x * (MAP_OUTER if left else MAP_INNER), ink.y * MAP_TOP)
	var width: float = ink.x * (1.0 - MAP_OUTER - MAP_INNER)
	var shape: Vector2 = map.shape_cm()
	map.size = Vector2(width, width * shape.y / shape.x)
	var seen: Array[StringName] = known["seen"]
	var new_ones: Array[StringName] = known["new"]
	var old: Array[StringName] = seen.filter(func(id: StringName) -> bool: return not new_ones.has(id))
	map.seen = old
	map.told = known["told"]
	map.pontirol = Game.state.run.flags.get(PONTIROL_INKED, 0) - 1
	return map


## {"seen", "told", "new": Array[StringName], "pontirol": int}: what the map holds now, and what of it has not been drawn before.
func _map_known() -> Dictionary:
	var seen: Array[StringName] = []
	var told: Array[StringName] = []
	for place: Dictionary in Journal.places():
		var id: StringName = place["id"]
		var state: JournalRules.PlaceState = place["state"]
		if state == JournalRules.PlaceState.VISITED:
			seen.append(id)
		elif state == JournalRules.PlaceState.TOLD:
			told.append(id)
	for id: StringName in Journal.stones_seen():
		seen.append(id)
	var pontirol: int = Game.state.run.flags.get(NamedStones.SEEN_FLAG, -1)
	var new_ones: Array[StringName] = []
	for id: StringName in seen:
		if not Game.state.run.flags.has(StringName(INKED_FLAG % id)):
			new_ones.append(id)
	if pontirol >= 0 and Game.state.run.flags.get(PONTIROL_INKED, 0) != pontirol + 1:
		new_ones.append(JournalMap.PONTIROL)
	return {"seen": seen, "told": told, "new": new_ones, "pontirol": pontirol}


func _note_inked(known: Dictionary) -> void:
	var new_ones: Array[StringName] = known["new"]
	var pontirol: int = known["pontirol"]
	for id: StringName in new_ones:
		if id == JournalMap.PONTIROL:
			Game.state.run.flags[PONTIROL_INKED] = pontirol + 1
		else:
			Game.state.run.flags[StringName(INKED_FLAG % id)] = 1


func _inking() -> bool:
	return _maps.any(func(m: JournalMap) -> bool: return m != null and m.is_inking())


## The book is shut or a leaf goes over in the middle of drawing: it stands finished.
func _finish_maps() -> void:
	for i: int in range(_maps.size()):
		if _maps[i] != null and _maps[i].is_inking():
			_maps[i].finish_inking()
			_ports[i].render_target_update_mode = SubViewport.UPDATE_ONCE
