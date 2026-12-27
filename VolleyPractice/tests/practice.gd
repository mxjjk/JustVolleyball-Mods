extends Node

class NetworkStub extends Node:
	var in_match := true

var report: FileAccess
var failed := false

func check(ok, title):
	report.store_line(("PASS " if ok else "FAIL ") + title)
	report.flush()
	if not ok: failed = true

func key(code):
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)

func _ready():
	report = FileAccess.open(OS.get_executable_path().get_base_dir() + "/report.txt", FileAccess.WRITE)
	call_deferred("start")

func hover(btn):
	var pos = btn.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	get_viewport().push_input(motion, true)
	return get_viewport().gui_get_hovered_control()

func click(btn):
	var pos = btn.get_global_rect().get_center()
	hover(btn)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.pressed = down
		e.button_index = MOUSE_BUTTON_LEFT
		get_viewport().push_input(e, true)

func page_label(page: Control, caption: String) -> Label:
	for item in page.find_children("*", "Label", true, false):
		if item.text == caption: return item
	return null

func photo(label, settle := 3):
	if DisplayServer.get_name()=="headless": return
	for i in settle: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	frame.resize(1280, roundi(1280.0 * frame.get_height()/frame.get_width()), Image.INTERPOLATE_LANCZOS)
	frame.save_png(OS.get_executable_path().get_base_dir() + "/" + label + ".png")

func start():
	# Use the stock startup path so the arena has finished loading before
	# opening the embedded practice court. Never touch the user's profile.
	var m
	var continued := false
	for i in 7200:
		await get_tree().process_frame
		var n = get_tree().current_scene
		if not n: continue
		if n.name in ["BootIntro","Title"] and i % 18 == 0: key(KEY_SPACE)
		if n.name == "GpuNotice" and not continued:
			for btn in n.find_children("*","Button",true,false):
				if btn.text=="continue" and btn.is_visible_in_tree() and not btn.disabled:
					btn.pressed.emit()
					continued = true
					break
		if n.get_script() and n.get_script().resource_path == "res://game/ui/menu.gd":
			m=n
			break
	if not m:
		await photo("set-startup")
		check(false, "stock menu startup " + str(get_tree().current_scene))
		get_tree().quit()
		return
	var local = page_label(m._home, "local")
	for i in 4200:
		await get_tree().process_frame
		if i % 10 != 0: continue
		var hovered = hover(local) if local else null
		if i>90 and m.can_process() and hovered and m.is_ancestor_of(hovered): break
		if i==4190:
			check(false, "loading overlay did not leave")
			get_tree().quit()
			return
	for i in 15: await get_tree().process_frame
	if local:
		var top = hover(local)
		if top is ColorRect and m.is_ancestor_of(top):
			var titles = top.get_parent().find_children("*","Label",true,false)
			if titles.any(func(l): return l.text == "welcome to just volleyball!"):
				click(local)
				for i in 7: await get_tree().process_frame
	var d = get_node_or_null("/root/JVVolleyPractice")
	var tactics = get_node_or_null("/root/JVFixedSetter")
	var baseline = "--baseline" in OS.get_cmdline_user_args()
	if baseline or "--tactics-only" in OS.get_cmdline_user_args():
		m._start_solo_practice(true)
		for i in 80: await get_tree().process_frame
		key(KEY_F5)
		key(KEY_F8)
		check(not d and (not tactics if baseline else (tactics and not tactics.selector.get("drill") and not tactics.active)), "practice absent in control")
		await finish(m)
		return
	check((tactics != null) == ("--both" in OS.get_cmdline_user_args()), "expected independent autoloads")
	var manager = get_node_or_null("/root/JVVolleyMods")
	if "--check-manager" in OS.get_cmdline_user_args():
		if not manager or not is_instance_valid(manager.entry) or not manager.entry.is_visible_in_tree():
			check(false, "Mod settings entry on home")
			get_tree().quit()
			return
		click(manager.entry)
		for i in 6: await get_tree().process_frame
		if not is_instance_valid(manager.overlay):
			await photo("set-home")
			check(false, "click manager entry")
			get_tree().quit()
			return
		var row = manager.registry.rows.VolleyPractice
		check(row.loaded and row.enabled and row.editable and row.version == d.VERSION, "practice registration on native home")
		check(not tactics or manager.registry.rows.FixedSetter.loaded, "tactics registration on native home")
		await photo("set-manager")
		key(KEY_ESCAPE)
		for i in 6: await get_tree().process_frame
		check(not is_instance_valid(manager.overlay) and m.can_process(), "dismiss manager before practice")
	if tactics: tactics.select_mode(true)
	key(KEY_F5)
	check(not d.running, "no single feed on home")
	key(KEY_F8)
	check(not d.visible and not d.running, "no practice shortcut on home")
	m._start_solo_practice(true)
	for i in 10: await get_tree().process_frame
	var a = m._practice_court.main
	var b = a.ball
	check(d.visible and not d.running and d.feeds == 0, "opt-in on solo court")
	if manager: check(not manager.entry.visible, "manager stays on home")
	var ui = d.panel
	check(not tactics or tactics._brains.is_empty(), "no 6v6 brains in practice")
	var mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 2: await get_tree().process_frame
	click(ui.entry)
	for i in 4: await get_tree().process_frame
	check(ui.opened and m.process_mode == Node.PROCESS_MODE_DISABLED, "mouse opens practice panel")
	if not ui.opened: key(KEY_F6)
	await photo("set-wing")
	var rect = ui.card.get_global_rect()
	check(get_viewport().get_visible_rect().encloses(rect), "settings fit viewport")
	check(not ui.rows.has("role") and not ui.choices.has("role") and not d.settings.has("role"), "no role row or hidden selection")
	var jumps = a.player.jumped.get_connections().size()
	var touches = a.player.touched.get_connections().size()
	check(ui.choices.mode.size() == 2 and not ui.rows.has("feedback") and not ui.rows.has("ghost") and not ui.rows.has("goal"), "only spike and receive, no results panel")
	var expected := [
		["高球", "半高球", "平拉开"],
		["高球", "半高球", "近体快", "短平快", "背快", "背飞"],
		["背高球", "背半高", "背平快"],
		["高球", "平快球"],
		["高球", "平快球"]
	]
	for lane in [0, 2, 3, 4, 1]:
		click(ui.choices.lane[lane])
		for i in 4: await get_tree().process_frame
		var labels := []
		for btn in ui.choices.tempo:
			if btn.is_visible_in_tree(): labels.append(btn.text)
		check(labels == expected[lane] and ui.draft.tempo == 0, "route choices " + str(lane))
		check(ui.rows.width.visible == (lane in [0, 2]) and ui.rows.depth.visible == (lane < 3) and ui.card.get_global_rect().encloses(ui.mark.get_global_rect()), "relevant controls " + str(lane))
		click(ui.choices.tempo[labels.size()-1])
		check(ui.draft.tempo == labels.size()-1, "click last route " + str(lane))
		if lane == 4: await photo("set-back")
	click(ui.choices.tempo[4])
	check(ui.draft.tempo == 4 and d.settings.tempo == 0, "preview back quick without applying")
	await photo("set-middle")
	click(ui.manual)
	for i in 30: await get_tree().physics_frame
	var roster = a._rally.players.duplicate()
	var camera = a.get_viewport().get_camera_3d()
	var marker = d.attack.marker
	check(d.manual and d.feeds == 0 and d.wait_ticks < 0 and aligned(d) and d.attack.marker.position.x > d.next_set.origin.x and ui.info.text.contains("背快"), "back quick shown before F5")
	check(d.partner.actor.team_side == a.player.team_side and d.partner.actor.visible and not d.partner.toss.visible and not roster.has(d.partner.actor), "setter in position without a roster slot")
	await photo("set-mark")
	key(KEY_F6)
	for i in 3: await get_tree().process_frame
	click(ui.mark)
	key(KEY_ESCAPE)
	check(not ui.opened and d.settings.mark and marker.visible and m.process_mode != Node.PROCESS_MODE_DISABLED and m._practice_on, "escape cancels without leaving")
	await get_tree().physics_frame
	key(KEY_F5)
	for i in 20: await get_tree().physics_frame
	check(d.wait_ticks == 70 and not b.visible and b.frozen and aligned(d) and d.attack.pointer.visible, "manual lead-in")
	key(KEY_F6)
	var t = d.wait_ticks
	var inbound = d.partner.toss.position
	for i in 8: await get_tree().physics_frame
	check(ui.opened and d.wait_ticks == t and not marker.visible and d.partner.toss.position == inbound, "pause hides mark and pauses both balls")
	key(KEY_ESCAPE)
	for i in 34: await get_tree().physics_frame
	check(d.partner.active and d.partner.toss.visible and d.partner.toss.position.y > 3 and not b.visible, "incoming ball before jump set")
	await photo("set-pass", 0)
	for i in 50:
		await get_tree().physics_frame
		if d.wait_ticks <= 5: break
	await photo("set-setter", 0)
	for i in 90:
		await get_tree().physics_frame
		if d.feeds: break
	check(d.feeds == 1 and b.visible and not b.frozen and marker.visible and not d.attack.pointer.visible, "resume, one release")
	check(d.partner.toss.hit_by == d.partner.actor and d.partner.toss.last_hit_kind == Player.TouchKind.SET and not d.partner.toss.visible, "setter contacts the pass")
	await photo("set-release", 0)
	# A capture resumes after drawing, between physics ticks.
	for i in 110:
		await get_tree().physics_frame
		if d._flight <= 13: break
	check(b.position.distance_to(d.last_set.contact) < 0.01 and b.vel.y < 0, "actual back quick reaches mark")
	check(a._rally.players == roster and camera == a.get_viewport().get_camera_3d() and a._practice._local_bodies().size() == 1, "original roster and camera")
	key(KEY_F10)
	check(d.settings.tempo == 5 and aligned(d) and d.attack.marker.position.x > 4.0, "slide farther right")
	key(KEY_F10)
	check(d.settings.tempo == 0 and aligned(d) and is_zero_approx(d.attack.marker.position.x), "middle wrap")
	key(KEY_F10)
	key(KEY_F10)
	check(d.settings.tempo == 2 and aligned(d) and d.attack.marker.position.x < d.next_set.origin.x, "front quick left of setter")
	await photo("set-front")
	key(KEY_F5)
	key(KEY_F9)
	check(d.settings.lane == 2 and d.settings.tempo == 0 and d.wait_ticks < 0 and b.visible and aligned(d), "switch lane cancels countdown")
	key(KEY_F9)
	key(KEY_F10)
	key(KEY_F10)
	check(d.settings.lane == 3 and d.settings.tempo == 0 and d.attack.marker.position.z > b.court_half_l / 3.0, "rear wraps in two")
	key(KEY_F5)
	key(KEY_F8)
	# The stock give_ball() finishes the handoff on the next physics tick.
	for i in 3: await get_tree().physics_frame
	check(not d.running and b.visible and b.serve_held and not d.attack.marker and a.player.serving and not d.partner.actor and not d.partner.toss, "stop restores held ball")
	Input.mouse_mode = mouse
	key(KEY_F6)
	for i in 4: await get_tree().process_frame
	check(ui.opened and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "F6 releases mouse")
	click(ui.choices.lane[0])
	for i in 4: await get_tree().process_frame
	await get_tree().physics_frame
	click(ui.continuous)
	check(not ui.opened and d.running and not d.manual and d.wait_ticks == 180 and Input.mouse_mode == mouse and aligned(d), "auto preview from confirmation")
	check(a.player.jumped.get_connections().size() == jumps and a.player.touched.get_connections().size() == touches, "no jump or touch observers")
	a.player.position = Vector3(-9.34258, 0, 9.11718)
	a.player.velocity = Vector3.ZERO
	for i in 180: await get_tree().physics_frame
	check(d.feeds == 1 and b.visible and not b.frozen and d.wait_ticks == 300, "automatic release after 3 s")
	await swing(a)
	for i in 25: await get_tree().physics_frame
	check(b.position.z < 0 and aligned(d), "native spike crosses net, next preview")
	for i in 220:
		await get_tree().physics_frame
		if d.feeds == 2: break
	check(d.feeds == 2 and d.wait_ticks == 300, "second automatic release")
	key(KEY_F5)
	check(d.manual and d.wait_ticks == 90, "single feed cancels automatic timer")
	var held := InputEventKey.new()
	held.keycode = KEY_F5
	held.pressed = true
	held.echo = true
	for i in 4: await get_tree().physics_frame
	get_viewport().push_input(held, true)
	check(d.wait_ticks == 86, "ignore key echo")
	key(KEY_F10)
	for i in 330: await get_tree().physics_frame
	check(d.feeds == 0 and d.wait_ticks < 0 and b.visible, "no stray ball")
	key(KEY_F6)
	for i in 4: await get_tree().process_frame
	click(ui.choices.lane[4])
	for i in 4: await get_tree().process_frame
	click(ui.choices.spread[2])
	ui._adjust(-99)
	check(ui.draft.interval == 3,"interval lower bound")
	ui._adjust(99)
	check(ui.draft.interval == 15,"interval upper bound")
	ui._default_interval()
	click(ui.manual)
	var first = d.next_set
	await get_tree().physics_frame
	key(KEY_F5)
	for i in 90: await get_tree().physics_frame
	var initial = b.vel
	check(d.last_set == first and b.vel.z > 1 and b.vel.x > 0, "random rear set matches preview")
	for i in 100: await get_tree().physics_frame
	check(aligned(d) and d.next_set != first, "new sample ready before next F5")
	key(KEY_F4)
	check(d.next_set == first and aligned(d), "repeat restores previous mark")
	for i in 90: await get_tree().physics_frame
	check(d.feeds == 2 and b.vel == initial, "repeat variable rear-right set")
	key(KEY_F6)
	for i in 4: await get_tree().process_frame
	click(ui.mark)
	click(ui.manual)
	await get_tree().physics_frame
	key(KEY_F5)
	for i in 90: await get_tree().physics_frame
	check(not d.settings.mark and not d.attack.marker and d.feeds == 1, "marker disabled, play unaffected")
	key(KEY_F6)
	for i in 4: await get_tree().process_frame
	click(ui.mark)
	click(ui.choices.mode[1])
	for i in 4: await get_tree().process_frame
	click(ui.choices.style[1])
	click(ui.choices.zone[4])
	click(ui.choices.serve_depth[1])
	click(ui.choices.spread[2])
	check(ui.draft.zone == 4 and ui.draft.serve_depth == 1 and not ui.rows.tempo.visible and not ui.mark.visible and get_viewport().get_visible_rect().encloses(ui.card.get_global_rect()), "receive seam and depth controls")
	await photo("set-serve")
	click(ui.manual)
	check(d.running and d.manual and d.settings.mode == 1 and a.player.touched.get_connections().size() == touches, "receive uses native player")
	# Observe from the back court, not from the finish of the attack drill.
	a.player.position = Vector3(0, 0, 10.2)
	a.player.velocity = Vector3.ZERO
	for i in 50: await get_tree().physics_frame
	await get_tree().physics_frame
	key(KEY_F5)
	var s = d.partner
	check(s.lane == 4 and s.band == 1 and s.kind == 1 and s.active and d.feeds == 0, "short seam float from menu")
	var server = s.actor
	var cadence = [s.frame, s.impact, s.origin, s.target]
	check(server.is_visible_in_tree() and server.serving and server.team_side == -a.player.team_side and not b.visible and s.toss.visible and s.toss.serve_held, "opponent cradles toss")
	check(a._rally.players == roster and a._practice._local_bodies().size() == 1 and a.get_viewport().get_camera_3d() == camera, "server outside roster, same camera")
	for i in 15: await get_tree().physics_frame
	await photo("set-server", 0)
	key(KEY_F6)
	var paused = s.frame
	for i in 8: await get_tree().physics_frame
	check(s.frame == paused, "settings pause preparation")
	key(KEY_ESCAPE)
	for i in 200:
		await get_tree().physics_frame
		if s.frame >= 30: break
	check(s.toss.position.y > 3 and not b.visible and s.toss.visible and not s.toss.serve_held and b.position.z < 0, "visible native toss")
	check(ui.strip.position.x <= 13, "status away from the toss")
	await photo("set-toss", 0)
	for i in 120:
		await get_tree().physics_frame
		if s.frame >= s.impact - 9: break
	check(server.position.y > 1 and s.actor.position.z < -b.court_half_l, "server jumps from behind line")
	await photo("set-jump", 0)
	for i in 30:
		await get_tree().physics_frame
		if d.feeds: break
	check(d.feeds == 1 and not s.active and not s.toss.visible and s.toss.hit_by == server and s.toss.float_serve and b.float_serve and b.visible, "float reaches native court after actual swing")
	initial = b.vel
	for i in 24: await get_tree().physics_frame
	var after24 = b.position
	key(KEY_F4)
	check([s.frame, s.impact, s.origin, s.target] == cadence, "repeat full serve preparation")
	for i in 230:
		await get_tree().physics_frame
		if d.feeds == 2: break
	check(d.feeds == 2 and b.vel == initial and b.float_serve, "repeat receive launch")
	for i in 24: await get_tree().physics_frame
	check(after24.distance_to(b.position) < 0.01, "repeat float trajectory")
	for i in 75: await get_tree().physics_frame
	check(server.grounded() and server.position.y < 0.1, "server lands and stays on court")
	key(KEY_F8)
	key(KEY_F5)
	check(d.manual and d.feeds == 0 and s.active, "single receive from idle")
	key(KEY_F8)
	for i in 5: await get_tree().physics_frame
	check(not s.actor and not s.toss and b.visible and b.serve_held, "abort restores one held ball")
	key(KEY_F6)
	for i in 4: await get_tree().process_frame
	click(ui.choices.style[3])
	for i in 4: await get_tree().process_frame
	check(not ui.rows.zone.visible and not ui.rows.serve_depth.visible and not ui.rows.spread.visible, "one-click mixed mode")
	await photo("set-mixed")
	click(ui.continuous)
	var mixed_first = [s.frame, s.impact, s.origin, s.target]
	check(s.active and d.running and not d.manual and ui.info.text.contains("实战随机") and not ui.info.text.contains("跳") and not ui.info.text.contains("秒"), "no spoilers on mixed serves")
	for i in 600:
		await get_tree().physics_frame
		if d.feeds == 1 and s.active: break
	check(d.feeds == 1 and s.active and [s.frame, s.impact, s.origin, s.target] != mixed_first, "mixed automatic follow-up")
	key(KEY_F4)
	check(d.manual and [s.frame, s.impact, s.origin, s.target] == mixed_first, "F4 restores previous serve during next preparation")
	key(KEY_F6)
	for i in 4: await get_tree().process_frame
	click(ui.choices.mode[0])
	for i in 4: await get_tree().process_frame
	click(ui.continuous)
	check(d.running and not d.manual and aligned(d), "restart automatic feeds")
	var net = d._net
	d._net = NetworkStub.new()
	for i in 3: await get_tree().physics_frame
	check(not d.running and not d.visible and not d.attack.marker, "network flag disables drill and removes mark")
	d._net.free()
	d._net = net
	for i in 3: await get_tree().physics_frame
	key(KEY_F8)
	check(d.running, "solo can restart")
	if "--sweep" in OS.get_cmdline_user_args():
		d.stop()
		d.settings.spread = 0
		d.settings.interval = 3
		d._start(false)
		for lane in 5:
			d.settings.lane = lane
			for tempo in expected[lane].size():
				d.settings.tempo = tempo
				d._reset_feed()
				key(KEY_F5)
				var plan = d.next_set
				var visible_before = aligned(d)
				for i in 89 + plan.ticks: await get_tree().physics_frame
				check(visible_before and b.position.distance_to(plan.contact) < 0.01 and b.vel.y < 0 and a.player.contact_enabled, "native trajectory %d %s" % [lane, expected[lane][tempo]])
	await finish(m)

func aligned(d):
	if not d.attack.marker or not d.attack.marker.is_visible_in_tree() or d.next_set.is_empty(): return false
	var c = d.next_set.contact
	return d.attack.marker.position.distance_to(Vector3(c.x, 0.045, c.z)) < 0.001

func finish(m):
	var d = get_node_or_null("/root/JVVolleyPractice")
	m._leave_practice()
	for i in 60: await get_tree().process_frame
	check(not d or (not d.visible and not d.running), "leaving stops feeds")

	if not failed: report.store_line("TEST OK practice")
	report.flush()
	get_tree().quit()

# This probe sees the launch *after* tick 0. The stock controller has already
# armed the ball. Simulate each remaining input on its own 60 Hz physics step.
func swing(a) -> float:
	var p: Player = a.player
	var b: Ball = a.ball
	var start = p.position
	var first = b.position
	a.set_physics_process(false)
	for f in range(1, 88):
		var j := PlayerInput.new()
		j.aim = Vector3(4.6, 0, -11)
		j.jump_held = f < 45
		if f >= 21 and f <= 45:
			j.move = Vector2(0.55, -0.835).normalized()
			j.sprint_held = true
		j.jump_released = f == 45
		j.contact_pressed = f > 45 and f < 87
		j.contact_released = f == 87
		if f == 87:
			report.store_line(str(["sprint", start, first, p.position, b.position, p.velocity, p.contact_enabled]))
			check(b.position.distance_to(Vector3(-4.64405, 4.59213, 1.63766)) < 0.01 and p.contact_enabled, "attack window 1")
		p.simulate(j, 1.0 / 60)
		if f < 87: await get_tree().physics_frame
	a.set_physics_process(true)
	report.store_line(str(["impact", p.position, b.position, b.vel, b.last_hit_kind, p.last_touch_charge, p.last_perfect]))
	check(b.hit_by == p and b.last_hit_kind == Player.TouchKind.SPIKE and p.last_perfect and p.last_touch_charge > 0.99, "native spike")
	return b.vel.length()
