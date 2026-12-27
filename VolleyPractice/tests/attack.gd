extends Node
# Isolated solo court only. Place the test player before F5, then supply
# ordinary inputs. Both the live ball and the player use native physics.
var report: FileAccess
var failed := false
var ctl
var court
var driver := {}

func check(ok: bool, label: String) -> void:
	report.store_line(("PASS " if ok else "FAIL ") + label)
	report.flush()
	if not ok: failed = true

func _ready() -> void:
	report = FileAccess.open(OS.get_executable_path().get_base_dir() + "/report.txt", FileAccess.WRITE)
	process_physics_priority = -10 # After the set controller, before Ball.
	call_deferred("start")

func start() -> void:
	var scene = load("res://game/main/main.tscn")
	var menu = load("res://game/ui/menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	for i in 20: await get_tree().process_frame
	menu._start_solo_practice(true)
	for i in 10: await get_tree().process_frame
	court = menu._practice_court.main
	ctl = get_node("/root/JVVolleyPractice")
	ctl._source.seed = 91
	ctl._start(false)
	var routes: Array = ctl.attack.ROUTES
	check(routes.map(func(row): return row.size()) == [3, 6, 3, 2, 2], "attack menu by position")
	for lane in routes.size():
		for tempo in routes[lane].size():
			await swing(lane, tempo)
	ctl.stop()
	await close_approach()
	ctl.stop()
	check(not ctl.attack.marker and not ctl.partner.actor and not ctl.partner.toss and not court.ball.frozen, "clean court after stopping")
	menu._leave_practice()
	for i in 15: await get_tree().process_frame
	menu.queue_free()
	for i in 10: await get_tree().process_frame
	if not failed: report.store_line("TEST OK practice")
	report.flush()
	get_tree().quit()

func close_approach() -> void:
	# Rehearse the shortest interval even with the receiver in the setter's space.
	ctl.settings.merge({"lane":1, "tempo":4, "interval":3, "spread":2}, true)
	ctl._start(true)
	var p: Player = court.player
	var start: Vector3 = ctl.partner.actor.position
	p.position = start
	p.velocity = Vector3.ZERO
	for i in 6:
		if i in [2, 4]:
			ctl.settings.lane = 1 if i == 2 else 0
			ctl.settings.tempo = 2 if i == 2 else 0
			ctl._reset_feed()
		var count: int = ctl.feeds
		for f in 190:
			await get_tree().physics_frame
			if ctl.feeds != count or not ctl.running: break
		check(ctl.running and ctl.feeds == count + 1 and ctl.partner.toss.hit_by == ctl.partner.actor, "automatic SET in traffic " + str(i))
		if not ctl.running: return
		check(p.position.distance_to(start) < 0.05, "no body displacement " + str(i))

func swing(lane: int, tempo: int) -> void:
	var p: Player = court.player
	var b: Ball = court.ball
	var label := "%d/%d" % [lane, tempo]
	ctl.settings.merge({"lane":lane, "tempo":tempo, "width":1, "depth":1, "spread":0}, true)
	ctl._reset_feed()
	var plan: Dictionary = ctl.next_set.duplicate()
	var meet: Vector3 = plan.contact
	var mark: MeshInstance3D = ctl.attack.marker
	check(is_instance_valid(mark) and mark.is_visible_in_tree() and mark.get_parent() == court
			and Vector2(mark.position.x, mark.position.z).distance_to(Vector2(meet.x, meet.z)) < 0.001,
			"court preview before F5 " + label)
	check(mirrored(b, lane), "random sets mirror and stay in lane " + label)

	# Measured displacement for 24 sprint ticks and a 42-tick jump.
	var wing: int = [1, 0, -1, 0, -1][lane]
	var side: float = plan.side
	var travel := Vector3(4.698529 * wing, 0, -7.019521 if wing else -8.324366)
	p.position = Vector3(meet.x, 0, meet.z + 0.46 * side) - travel * side
	p.velocity = Vector3.ZERO
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_F5
		key.pressed = down
		get_viewport().push_input(key, true)
	for i in 8: await get_tree().physics_frame
	check(p.contact_enabled and ctl.wait_ticks > 87 - plan.ticks and b.frozen and not b.visible,
			"ready before charging " + label)
	court.set_physics_process(false)
	driver = {
		"plan":plan, "label":label, "jump":plan.ticks - 42, "rear":lane >= 3,
		"move":Vector2(0.55 * wing, -0.835).normalized() * side,
		"aim":Vector3(meet.x, 0, -side * (b.court_half_l - 2.0)),
		"launched":false, "jumped":false, "done":false
	}
	for i in 210:
		await get_tree().physics_frame
		if driver.done: break
	court.set_physics_process(true)
	check(ctl.feeds == 1, "one release " + label)
	if not driver.done: check(false, "timed out " + label)
	driver = {}
	for i in 165: await get_tree().physics_frame

func _physics_process(delta: float) -> void:
	if driver.is_empty() or driver.done: return
	var p: Player = court.player
	var b: Ball = court.ball
	var plan: Dictionary = driver.plan
	var f: int = -ctl.wait_ticks if ctl.wait_ticks >= 0 else plan.ticks + 12 - ctl._flight
	if f == -20:
		var partner = ctl.partner
		check(partner.active and partner.toss.visible and partner.toss.vel.y < 0 and partner.toss.position.y > 3.0 and not b.visible, "incoming pass " + driver.label)
	if f == 0:
		if not ctl.running:
			check(false, "setter missed " + driver.label)
			driver.done = true
			return
		var setter = ctl.partner.actor
		var incoming = ctl.partner.toss
		check(setter.team_side == p.team_side and setter.position.y > 0.5 and incoming.hit_by == setter
				and incoming.last_hit_kind == Player.TouchKind.SET and not incoming.visible
				and incoming.position.distance_to(b.position) < 0.005,
				"native SET %s body=%s facing=%s" % [driver.label, setter.position, setter.facing_dir()])
		driver.launched = b.visible and not b.frozen and b.position.distance_to(plan.origin) < 0.001
	var j := PlayerInput.new()
	j.aim = driver.aim
	if f >= driver.jump - 24 and f <= driver.jump:
		j.move = driver.move
		j.sprint_held = true
	j.jump_held = f >= driver.jump - 45 and f < driver.jump
	j.jump_released = f == driver.jump
	j.contact_pressed = f > driver.jump and f < plan.ticks
	j.contact_released = f == plan.ticks
	var before := b.position
	var depth: float = p.position.z * p.team_side
	var descending: bool = b.vel.y < 0.0
	p.simulate(j, delta)
	if f == driver.jump:
		driver.jumped = p.velocity.y > 10.0 and (not driver.rear or depth > b.court_half_l / 3.0)
	if f != plan.ticks: return
	driver.done = true
	var error := before.distance_to(plan.contact)
	check(driver.launched and descending and error < 0.005,
			"flight %s tick=%d actual=%s error=%.6f" % [driver.label, f, before, error])
	check(driver.jumped and b.hit_by == p and b.last_hit_kind == Player.TouchKind.SPIKE
			and p.last_perfect and p.last_touch_charge > 0.99 and absf(p.velocity.y) < 0.1,
			"spike %s jump=%d player=%s vy=%.3f kind=%d charge=%.3f perfect=%s" % [
				driver.label, driver.jump, p.position, p.velocity.y, b.last_hit_kind, p.last_touch_charge, p.last_perfect])

# Geometry only. Reuse the same draws on both sides without consuming the
# live controller's RNG or changing the player's team.
func mirrored(b: Ball, lane: int) -> bool:
	var cfg: Dictionary = ctl.settings.duplicate()
	cfg.spread = 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 137
	for i in 12:
		var state := rng.state
		var left: Dictionary = ctl.attack.plan(b, 1.0, cfg, rng)
		rng.state = state
		var right: Dictionary = ctl.attack.plan(b, -1.0, cfg, rng)
		if left.ticks != right.ticks or not is_equal_approx(left.up, right.up): return false
		if not left.horizontal.is_equal_approx(-right.horizontal): return false
		for key in ["origin", "contact"]:
			var pos: Vector3 = left[key]
			var opposite := Vector3(2.0 * b.court_center_x - pos.x, pos.y, -pos.z)
			if opposite.distance_to(right[key]) > 0.001: return false
		if lane >= 3 and left.contact.z <= b.court_half_l / 3.0: return false
		if lane == 1 and cfg.tempo in [2, 3] and left.contact.x >= left.origin.x: return false
		if lane == 1 and cfg.tempo in [4, 5] and left.contact.x <= left.origin.x: return false
	return true
