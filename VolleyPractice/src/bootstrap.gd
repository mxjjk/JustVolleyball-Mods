extends CanvasLayer
# This autoload is inert outside the offline solo free practice scene.
const VERSION := "1.3.1"
const PCK_SHA := [
	"5427b9905694aeba0b0130c7756696ff00553082b1804aac4c4ec790806de27d", # Build 27415229
	"a41d15091196fe3ca73cdd326afe62b3caffb3fb693f04c6058b82c92442b62e", # Build 27531346
]

var _log := SessionLog.new()

# Only fixed event fields and our own script locations. Never copy engine messages,
# user paths, player names, input or other mods' output into the report.
class SessionLog extends Logger:
	const CURRENT := "user://volleypractice.log"
	const PREVIOUS := "user://volleypractice.previous.log"
	var folder: String
	var stream: FileAccess
	var lock := Mutex.new()
	var errors := {}
	var registered := false

	func start(base: String) -> void:
		folder = base
		_rotate()
		if stream:
			OS.add_logger(self)
			registered = true

	func _rotate() -> void:
		stream = null
		var dir := DirAccess.open("user://")
		if not dir: return
		if dir.file_exists(CURRENT) and dir.rename(CURRENT, PREVIOUS) != OK: return
		stream = FileAccess.open(CURRENT, FileAccess.WRITE)

	func record(event: String) -> void:
		lock.lock()
		if stream and stream.get_position() >= 131072: _rotate()
		if stream:
			stream.store_line(Time.get_datetime_string_from_system(true) + "Z " + event)
			stream.flush()
			if stream.get_error() != OK: stream = null
		lock.unlock()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_notify: bool, kind: int, traces: Array[ScriptBacktrace]) -> void:
		if file.get_base_dir() != folder:
			file = ""
			for trace in traces:
				for i in trace.get_frame_count():
					if trace.get_frame_file(i).get_base_dir() == folder:
						file = trace.get_frame_file(i)
						line = trace.get_frame_line(i)
						break
				if not file.is_empty(): break
		if file.get_file() not in ["bootstrap.gd", "panel.gd", "feedback.gd", "serve.gd"]: return
		var category := "other"
		for token in ["Parse", "Compile", "Invalid", "null", "freed", "index", "load"]:
			if code.containsn(token) or rationale.containsn(token):
				category = token
				break
		var event := "error file=%s line=%d type=%d category=%s" % [file.get_file(), line, kind, category]
		if not lock.try_lock(): return
		if errors.size() < 64 and not errors.has(event):
			errors[event] = true
			record(event)
		lock.unlock()


const MENU := "res://game/ui/menu.gd"
const PREP := 90 # 1.5 seconds before a manual set. Quick attacks start before release.
var settings := {
	"mode": 0, "lane": 0, "tempo": 0, "width": 1, "depth": 1, "mark": 1,
	"spread": 0, "interval": 5, "style": 0, "zone": 1, "serve_depth": 0
}
var _net: Node
var menu: Node
var court: Node
var panel
var attack
var partner
var running := false
var manual := false
var feeds := 0
var wait_ticks := -1
var next_set := {}
var last_set := {}
var _armed := false
var _flight := 0
var _last_seed := -1
var _pending_seed := -1
var _rng := RandomNumberGenerator.new()
var _source := RandomNumberGenerator.new()
var _focus: Control
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _resume_mode := Node.PROCESS_MODE_INHERIT

func _ready() -> void:
	hide()
	layer = 90
	set_physics_process(false)
	set_process_input(false)
	var base: String = get_script().resource_path.get_base_dir()
	_log.start(base)
	var engine := Engine.get_version_info()
	_log.record("start version=%s godot=%d.%d.%d" % [VERSION, engine.major, engine.minor, engine.patch])
	if FileAccess.get_sha256(OS.get_executable_path().get_basename() + ".pck") not in PCK_SHA:
		_log.record("disabled reason=game_build")
		return
	var modules := []
	for name in ["panel", "feedback", "serve"]:
		var module = load(base.path_join(name + ".gd"))
		if not module or not module.can_instantiate():
			_log.record("disabled reason=" + name)
			return
		modules.append(module.new())
	panel = modules[0]
	attack = modules[1]
	partner = modules[2]
	_net = get_node_or_null("/root/Net")
	_source.randomize()
	process_physics_priority = -50
	add_child(panel)
	get_tree().root.child_entered_tree.connect(_scene)
	for child in get_tree().root.get_children(): _scene(child)

func _scene(node: Node) -> void:
	if not node.get_script() or node.get_script().resource_path != MENU: return
	menu = node
	node.tree_exiting.connect(_leave.bind(node), CONNECT_ONE_SHOT)
	set_physics_process(true)

func _leave(node: Node) -> void:
	if node != menu: return
	_clear()
	menu = null
	set_physics_process(false)

func _exit_tree() -> void:
	if _log.registered: OS.remove_logger(_log)
	_log.record("exit")

func _court():
	if not is_instance_valid(menu) or menu.is_queued_for_deletion() or not menu.get("_practice_on") or not menu.get("_practice_solo"): return null
	if not is_instance_valid(_net) or _net.in_match != false or menu.get("_drill_active"): return null
	var peer := multiplayer.multiplayer_peer
	if peer and not peer is OfflineMultiplayerPeer: return null
	# A few old local 1.4.2 builds had a trial drill using these same keys.
	var old := get_node_or_null("/root/JVFixedSetter")
	if old and is_instance_valid(old.get("selector")) and old.selector.get("drill") != null: return null
	var view = menu.get("_practice_court")
	if not is_instance_valid(view) or not view.active or not view.is_visible_in_tree(): return null
	var a = view.main
	if not is_instance_valid(a) or a.is_queued_for_deletion() or a._net_role != 0 or not a.embedded_active: return null
	if not a._practice or not a._practice._solo() or a._practice._local_bodies().size() != 1: return null
	if not is_instance_valid(a.player) or not is_instance_valid(a.ball) or not a._rally: return null
	return a

func _clear() -> void:
	if panel.opened: close_panel(false)
	if running: stop()
	court = null
	hide()
	set_process_input(false)

func _physics_process(_delta: float) -> void:
	var current = _court()
	if current == null:
		if visible: _clear()
		return
	if not visible or current != court:
		if visible: _clear()
		court = current
		show()
		set_process_input(true)
	if panel.opened: return
	if running:
		if settings.mode == 1: _receive_tick()
		else: _spike_tick()
	panel.status()

func _spike_tick() -> void:
	if _flight > 0:
		_flight -= 1
		if _flight == 0: _preview()
	if wait_ticks > 0: wait_ticks -= 1
	if not _armed and wait_ticks == partner.PASS_TICKS: _prepare_ball()
	var contact: bool = partner.set_tick(wait_ticks, next_set)
	if wait_ticks == 0:
		if not contact:
			_log.record("set state=miss")
			stop()
			return
		_release()
		wait_ticks = -1 if manual else settings.interval * 60

func _receive_tick() -> void:
	if wait_ticks > 0:
		wait_ticks -= 1
		if wait_ticks == 0: _serve(false)
	var outcome: int = partner.advance(court.ball)
	if outcome < 0:
		_log.record("serve state=miss")
		stop()
	elif outcome > 0:
		_armed = false
		_last_seed = _pending_seed
		_count_feed()
		# Leave at least two seconds for the pass before the next routine.
		wait_ticks = -1 if manual else (maxi(settings.interval, 5) - 3) * 60

func open_panel() -> void:
	if panel.opened or not is_instance_valid(court) or _court() != court: return
	_focus = get_viewport().gui_get_focus_owner()
	_resume_mode = menu.process_mode
	_mouse_mode = Input.mouse_mode
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(attack.marker): attack.marker.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	panel.open(settings)

func close_panel(restore := true) -> void:
	if not panel.opened: return
	panel.close()
	if is_instance_valid(menu):
		menu.process_mode = _resume_mode
	if is_instance_valid(attack.marker): attack.marker.show()
	if restore:
		Input.mouse_mode = _mouse_mode
		if is_instance_valid(_focus) and _focus.is_visible_in_tree(): _focus.grab_focus()
	_focus = null

func apply(options: Dictionary, automatic: bool) -> void:
	if not panel.opened or not is_instance_valid(court) or _court() != court: return
	close_panel()
	stop()
	settings = options.duplicate()
	_start(automatic)

func _mode() -> String:
	return "receive" if settings.mode == 1 else "spike"

func _start(automatic: bool) -> void:
	if running or not is_instance_valid(court) or _court() != court: return
	running = true
	manual = not automatic
	_reset_feed()
	_log.record("practice state=start mode=%s auto=%s" % [_mode(), not manual])
	panel.status()

func _reset_feed() -> void:
	_cancel()
	feeds = 0
	if settings.mode == 0:
		wait_ticks = -1 if manual else 180
		_preview()
	elif not manual:
		_serve(false)

func _cancel() -> void:
	if _armed and is_instance_valid(court) and is_instance_valid(court.ball):
		court.ball.frozen = false
		court.ball.visible = true
		if _court() == court: court._practice.give_ball(court.player)
	_armed = false
	_flight = 0
	wait_ticks = -1
	_last_seed = -1
	next_set = {}
	last_set = {}
	attack.clear()
	partner.clear()

func stop() -> void:
	if not running: return
	_cancel()
	running = false
	_log.record("practice state=stop mode=%s auto=%s" % [_mode(), not manual])
	feeds = 0
	panel.status()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.get_modifiers_mask(): return
	if not is_instance_valid(court) or _court() != court: return
	var code: int = event.keycode
	if panel.opened:
		if code not in [KEY_F6, KEY_ESCAPE]: return
		close_panel()
	elif code == KEY_F6:
		open_panel()
	elif code in [KEY_F4, KEY_F5]:
		var repeat := code == KEY_F4
		if repeat and last_set.is_empty() and _last_seed < 0: return
		if not running: _start(false)
		manual = true
		wait_ticks = -1
		if settings.mode == 1:
			_serve(repeat)
		else:
			# F4 locks the last *released* set, even if the next one was
			# previewed already. Repeated presses only replace the countdown.
			if repeat: _preview(last_set)
			elif next_set.is_empty() or _armed: _preview()
			wait_ticks = PREP
			_prepare_ball()
	elif code == KEY_F8:
		if running: stop()
		else: _start(true)
	elif running and code in [KEY_F9, KEY_F10]:
		if settings.mode == 1:
			if code == KEY_F9 and settings.style == partner.MIXED: return
			var key := "zone" if code == KEY_F9 else "style"
			settings[key] = (settings[key] + 1) % panel.options[key].size()
		elif code == KEY_F9:
			settings.lane = (settings.lane + 1) % attack.ROUTES.size()
			settings.tempo = 0
		else:
			settings.tempo = (settings.tempo + 1) % attack.ROUTES[settings.lane].size()
		_reset_feed()
	else:
		return
	panel.status()
	get_viewport().set_input_as_handled()

func _arm() -> void:
	var p: Player = court.player
	var b: Ball = court.ball
	court._practice.give_ball(p)
	court._rally.do_toss(8.0)
	court._serve_done = true
	court._rally_live = true
	court._rally.serve_received = true
	court._rally.serve_crossed = true
	p.set_rally_live(true)
	p.serving = false
	p.touch_barred_self = false
	b.serve_held = false
	b.frozen = false
	b.visible = true

func _preview(replay: Dictionary = {}) -> void:
	_flight = 0
	next_set = replay if not replay.is_empty() else attack.plan(court.ball, float(court.player.team_side), settings, _source)
	partner.setter(court, next_set)
	if settings.mark: attack.mark(court, next_set.contact)

func _prepare_ball() -> void:
	if next_set.is_empty(): _preview()
	partner.reset_pass()
	if _armed: return
	_arm()
	var b: Ball = court.ball
	b.toss(next_set.origin, next_set.up, next_set.horizontal)
	b.frozen = true
	b.visible = false
	_armed = true

func _release() -> void:
	# Do not give_ball again here. A quick hitter may already be airborne.
	attack.release()
	var b: Ball = court.ball
	b.frozen = false
	b.visible = true
	b.toss(next_set.origin, next_set.up, next_set.horizontal)
	_armed = false
	last_set = next_set
	next_set = {}
	_flight = last_set.ticks + 12
	_count_feed()

func _serve(repeat: bool) -> void:
	_pending_seed = _last_seed if repeat else _source.randi()
	_rng.seed = _pending_seed
	if not _armed:
		_arm()
		_armed = true
	partner.begin(court, settings, _rng)
	# Keep the hidden rally ball outside the receiver's reach throughout
	# the approach, even if the receiver is already holding a pass input.
	court.ball.toss(partner.origin, 0.0, Vector3.ZERO)
	court.ball.visible = false
	court.ball.frozen = true
	wait_ticks = -1

func _count_feed() -> void:
	feeds += 1
	_log.record("feed mode=%s count=%d lane=%d speed=%d" % [_mode(), feeds,
		partner.lane if settings.mode == 1 else settings.lane, partner.kind if settings.mode == 1 else settings.tempo])
