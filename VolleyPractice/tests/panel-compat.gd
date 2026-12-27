extends Node

var report: FileAccess
var args := OS.get_cmdline_user_args()

# Only the host is synthetic. Both mod autoloads and their actual controls
# come from disk. The full menu and court are exercised in practice.gd.
class Home extends Control:
	var _home := Control.new()
	var _top_bar := Control.new()
	func _ready():
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_home)
		add_child(_top_bar)
	func _visible_page():
		return _home

func _ready() -> void:
	var base := OS.get_executable_path().get_base_dir()
	if DisplayServer.get_name() != "headless" or not base.get_file().begins_with("panel-compat-"): return
	if args.size() < 2 or args[0] not in ["disable", "enable", "verify"]: return
	report = FileAccess.open(base.path_join(args[0] + ".txt"), FileAccess.WRITE)
	if not check(OS.get_user_data_dir().begins_with(base + "/APPDATA/"), "private user directory"): return
	run.call_deferred()

func check(ok: bool, title: String) -> bool:
	report.store_line(("PASS " if ok else "FAIL ") + title)
	report.flush()
	if not ok: get_tree().quit(1)
	return ok

func key(code: int) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)

func click(button: Control) -> void:
	var pos := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	get_viewport().push_input(motion, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		get_viewport().push_input(e, true)
	for i in 4: await get_tree().process_frame

func run() -> void:
	var manager = get_node_or_null("/root/JVVolleyMods")
	var practice = get_node_or_null("/root/JVVolleyPractice")
	var active := args[0] != "enable"
	if not check(manager != null and manager.registry != null, "manager startup"): return
	var menu := Home.new()
	get_tree().root.add_child(menu)
	menu.z_index = 50
	manager.menu = menu
	menu.tree_exiting.connect(manager._leave.bind(menu), CONNECT_ONE_SHOT)
	manager.set_process(true)
	for i in 5: await get_tree().process_frame
	if not check(is_instance_valid(manager.entry) and manager.entry.is_visible_in_tree(), "home entry"): return
	var reg = manager.registry
	reg.scan(get_tree().root)
	var row = reg.rows.VolleyPractice
	if not check(row.editable and row.version == args[1] and row.enabled == active and row.loaded == active
			and row.present == active and (practice != null) == active and not reg.pending(), args[0] + " scan"): return
	if "--both" in args:
		var tactics = reg.rows.FixedSetter
		if not check(tactics.editable and tactics.enabled and tactics.loaded, "tactics loaded and enabled"): return
	await click(manager.entry)
	if not check(is_instance_valid(manager.overlay) and not menu.can_process(), "open manager with mouse"): return
	var option = manager.options.VolleyPractice
	if not check(not option.disabled and option.button_pressed == active, "practice checkbox"): return
	if args[0] == "verify":
		key(KEY_ESCAPE)
	else:
		await click(option)
		if not check(not manager.save_button.disabled and option.button_pressed != active, "change next startup"): return
		await click(manager.save_button)
		var saved = reg.rows.VolleyPractice
		if not check(reg.pending() and saved.enabled != active and saved.loaded == active and saved.present == active,
				"pending restart with current session unchanged"): return
		if "--both" in args and not check(reg.rows.FixedSetter.enabled, "tactics still enabled"): return
		key(KEY_ESCAPE)
	for i in 5: await get_tree().process_frame
	if not check(menu.can_process() and not is_instance_valid(manager.overlay), "restore home input"): return
	if args[0] == "verify":
		if not check(not practice.visible and not practice.running, "idle outside practice"): return
		var panel = practice.panel
		panel.open(practice.settings)
		if not check(panel.opened and panel.choices.mode.size() >= 2, "practice controls rebuilt after restart"): return
		panel.close()
	menu.queue_free()
	for i in 8: await get_tree().process_frame
	report.store_line("TEST OK " + args[0])
	report.close()
	get_tree().quit()
