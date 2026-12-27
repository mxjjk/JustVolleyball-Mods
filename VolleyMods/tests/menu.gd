extends Node
# Only the generated sandbox is allowed to exercise persistent switches.
var root: String
var result: FileAccess
var test: String
var failed := false
var ui
var m
# The real UI and native boot are checked separately. A small home/away
# container lets the headless test exercise real autoloads and GUI events
# without constructing another game menu on top of the game's splash scene.
class HomeFixture extends Control:
	var _home := Control.new()
	var _local_choose := Control.new()
	var _card_local := Button.new()
	var _top_bar := Control.new()
	func _ready():
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_top_bar)
		_top_bar.size = Vector2(640,100)
		add_child(_home)
		add_child(_local_choose)
		_home.add_child(_card_local)
		_card_local.position = Vector2(90,210)
		_card_local.size = Vector2(140,50)
		_card_local.pressed.connect(_show_page.bind(_local_choose))
		_show_page(_home)
	func _show_page(page):
		_home.visible = page == _home
		_local_choose.visible = page == _local_choose
	func _visible_page():
		return _home if _home.visible else _local_choose
const IDS := ["FixedSetter","VolleyPractice"]
const STEPS := {
	"tactics":["11","10"], "neither":["10","00"], "practice":["00","01"],
	"both":["01","11"], "undo":["11","00"], "confirm":["11","11"],
	"single":["1-","0-"], "restore":["0-","1-"], "empty":["--","--"]
}

func _ready():
	if DisplayServer.get_name() != "headless" or ProjectSettings.get_setting("application/config/name") != "JVModMenuLab": return
	if "--test-modmenu" not in OS.get_cmdline_user_args(): return
	root = OS.get_executable_path().get_base_dir()
	if not FileAccess.file_exists(root.path_join("test-only.flag")): return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="): test = arg.trim_prefix("--case=")
	if not STEPS.has(test): return
	result = FileAccess.open(root.path_join(test+".txt"),FileAccess.WRITE)
	call_deferred("exercise")

func check(ok: bool, what: String):
	result.store_line(("PASS " if ok else "FAIL ")+what)
	result.flush()
	if not ok: failed = true

func raw() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(root.path_join("override.cfg"))

func click(b: Control) -> void:
	var point := b.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		get_viewport().push_input(event,true)

func escape() -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = down
		get_viewport().push_input(key,true)

func settle(n: int = 3):
	for i in n: await get_tree().process_frame

func inspect(current: String, saved: String):
	var manager = ui._form.find_child("ManagerVersion",true,false)
	check(manager != null and manager.text == "VolleyMods  v"+ui.VERSION,"manager version in title")
	for i in 2:
		var id = IDS[i]
		var data: Dictionary = ui.registry.rows[id]
		var opt: Button = ui.options[id]
		var label = opt.get_node("PackageVersion")
		var pkg: String = "VolleyTactics" if i==0 else "VolleyPractice"
		var suffix: String = "" if current[i]=="-" else "  v"+str(data.version)
		check(label.text == pkg+suffix and label.is_visible_in_tree(), id+" package name and version")
		check((get_node_or_null("/root/JV"+id) != null) == (current[i] == "1"), id+" actual autoload")
		check(data.loaded == (current[i]=="1") and opt.disabled == (current[i]=="-"), id+" status")
		check(opt.button_pressed == (saved[i]=="1"), id+" saved switch")
	check(ui.save_button.disabled, "no changes to save")
	check(ui._badge.visible == (current != saved), "pending restart indicator")
	check(ui._form.get_global_rect().get_center().distance_to(get_viewport().get_visible_rect().get_center()) < 2, "dialog centered")

func choose(next: String):
	for i in 2:
		var opt: Button = ui.options[IDS[i]]
		if opt.button_pressed != (next[i]=="1"): click(opt)
		check(opt.button_pressed == (next[i]=="1"),"click "+IDS[i])

func exercise():
	var current: String = STEPS[test][0]
	var target: String = STEPS[test][1]
	var initial := raw()
	ui = get_node("/root/JVVolleyMods")
	m = HomeFixture.new()
	get_tree().root.add_child(m)
	m.z_index = 50
	ui.menu = m
	m.tree_exiting.connect(ui._leave.bind(m), CONNECT_ONE_SHOT)
	ui.set_process(true)
	await settle(5)
	var local: Button = m._card_local
	check(is_instance_valid(ui.entry) and ui.entry.is_visible_in_tree(),"home settings visible")
	check(not ui.entry.get_global_rect().intersects(m._top_bar.get_global_rect()),"stock toolbar clear")
	check(get_viewport().get_visible_rect().encloses(ui.entry.get_global_rect()),"entry in viewport")
	click(ui.entry)
	await settle()
	check(is_instance_valid(ui.overlay) and not m.can_process(),"click opens modal")
	if not is_instance_valid(ui.overlay):
		get_tree().quit(1)
		return
	inspect(current,current)
	if test in ["tactics","empty","confirm"]:
		if test == "empty":
			click(ui.options.FixedSetter)
			check(ui.save_button.disabled, "missing packages not interactive")
		else:
			click(ui.options.FixedSetter)
			check(not ui.save_button.disabled, "can edit")
		escape()
		await settle()
		check(not is_instance_valid(ui.overlay) and m.can_process() and raw() == initial,"cancel leaves config unchanged")
		click(local)
		await settle()
		check(m._visible_page() == m._local_choose and not ui.entry.visible, "entry hidden on another page")
		m._show_page(m._home)
		await settle()
		click(ui.entry)
		await settle()
		inspect(current,current)
	if current != target:
		choose(target)
		check(raw() == initial, "draft does not write config")
		click(ui.save_button)
		await settle()
		check(is_instance_valid(ui._dialog) and ui._dialog.visible and ui._badge.visible, "restart prompt after save")
		if not is_instance_valid(ui._dialog):
			check(false,"save message "+ui.status.text)
			get_tree().quit(1)
			return
		check(FileAccess.get_file_as_bytes(ui.registry.BACKUP)==initial,"backup equals original")
		var expect := initial.duplicate()
		for i in 2:
			if current[i] != target[i]:
				var offset: int = ui.registry.rows[IDS[i]].pos
				expect[offset] = 74 if target[i]=="1" else 59
		check(raw()==expect,"only exact managed bytes changed")
		click(ui._dialog.find_child("Dismiss",true,false))
		await settle()
		check(not is_instance_valid(ui.overlay) and ui._badge.visible and m.can_process(),"reminder survives dismissal")
		click(ui.entry)
		await settle()
		inspect(current,target)
		if test == "undo":
			choose(current)
			click(ui.save_button)
			await settle()
			check(raw()==initial and not ui._badge.visible and not is_instance_valid(ui.overlay),"revert without restart")
	if test=="confirm":
		# Never clobber an edit made while the settings dialog was open.
		choose("01")
		var path := root.path_join("override.cfg")
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(initial)
		f.store_string("\n; other application\n")
		f.close()
		var external := raw()
		click(ui.save_button)
		await settle()
		check(raw()==external and ui.status.text == ui.registry.CHANGED, "refuse concurrent edit")
		f = FileAccess.open(path,FileAccess.WRITE)
		f.store_buffer(initial)
		f.close()
	if is_instance_valid(ui.overlay): escape()
	await settle()
	check(is_instance_valid(get_node_or_null("/root/ExtraMod")), "other autoload still loaded")
	m.queue_free()
	await settle(12)
	check(not is_instance_valid(ui.entry) and not is_instance_valid(ui.overlay), "scene cleaned up")
	if not failed: result.store_line("TEST OK "+test)
	result.close()
	get_tree().quit(1 if failed else 0)
