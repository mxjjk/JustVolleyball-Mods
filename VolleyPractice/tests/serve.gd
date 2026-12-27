extends Node
# Run in the isolated solo court, with -Probe ./tests/serve.gd -Frames 12000.
# First check untouched flights. The final passes use simulated inputs at
# a controlled position to check native contact and upward flight.
var report: FileAccess
var failed := false
var approaches := {}
var styles := {}
var bands := {}
var lanes := {}

func check(ok: bool, title: String) -> void:
	report.store_line(("PASS " if ok else "FAIL ") + title)
	report.flush()
	if not ok: failed = true

func _ready() -> void:
	report = FileAccess.open(OS.get_executable_path().get_base_dir() + "/report.txt", FileAccess.WRITE)
	call_deferred("start")

func start() -> void:
	var scene = load("res://game/main/main.tscn")
	var menu = load("res://game/ui/menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	for i in 20: await get_tree().process_frame
	menu._start_solo_practice(true)
	for i in 10: await get_tree().process_frame
	var a = menu._practice_court.main
	var b: Ball = a.ball
	var p: Player = a.player
	var ctl = get_node_or_null("/root/JVVolleyPractice")
	var path: String = (ctl.get_script() if ctl else get_script()).resource_path
	var s = load(path.get_base_dir().path_join("serve.gd")).new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 137
	var cases := []
	for style in 3:
		for lane in 4:
			for spread in 3:
				cases.append([style, lane, spread, 0])
	for style in 2:
		for lane in [0, 1, 2, 4, 5]:
			for spread in [0, 2]:
				for band in [1, 2, 3]:
					cases.append([style, lane, spread, band])
	for i in 24: cases.append([3, 3, 2, 4])
	var first := Vector3.ZERO
	var replay_seed := 0
	var replay := Vector3.ZERO
	var mixed := {}
	for cfg in cases:
		_arm(a)
		p.position = Vector3(-9, 0, 10)
		if cfg[3] == 4 and mixed.is_empty(): rng.seed = 137
		var before_launch := rng.state
		await _launch(a, s, cfg, rng)
		var style_ok: bool = b.float_serve == (s.kind == 1) and (cfg[0] >= 2 or s.kind == cfg[0])
		var speed := b.vel.length()
		var crossed := false
		var reachable := false
		var before := b.strike_seq
		for i in 125:
			await get_tree().physics_frame
			if b.position.z > 0.0: crossed = true
			if p.contact_enabled and b.position.z > 3.0 and b.position.y < 1.6: reachable = true
			if b.strike_seq != before: break
		var pos := b.position
		var inside := absf(pos.x) <= b.court_half_w and pos.z > 4 and pos.z <= b.court_half_l
		var expected_x: float = [-0.64, 0.0, 0.64, 0.0, -0.32, 0.32][s.lane] * b.court_half_w
		var zone_ok: bool = s.lane != 3 and (cfg[1] == 3 or cfg[1] == s.lane) and absf(pos.x - expected_x) < 2.2
		var depth_ok: bool = s.band in [1, 2, 3] if cfg[3] == 4 else s.band == cfg[3]
		var ratio := pos.z / b.court_half_l
		if s.band == 1: depth_ok = depth_ok and ratio < (0.53 if s.kind == 1 else 0.65)
		if s.band == 2: depth_ok = depth_ok and ratio > 0.62 and ratio < 0.82
		if s.band == 3: depth_ok = depth_ok and ratio > 0.86
		var landed := b.strike_seq != before and pos.y < 0.4
		var speed_ok := speed > (17.0 if s.kind == 1 and s.band == 1 else 24.0)
		check(style_ok and landed and speed_ok and crossed and reachable and inside and zone_ok and depth_ok,
			"cfg=%s actual=%s speed=%.2f landing=%s" % [cfg, [s.kind, s.lane, s.band], speed, pos])
		if cfg == [1, 1, 0, 0]: first = pos
		if cfg[3] == 4:
			styles[s.kind] = true
			bands[s.band] = true
			lanes[s.lane] = true
			if s.kind == 1 and replay == Vector3.ZERO:
				replay_seed = before_launch
				replay = pos
			mixed[[s.kind, s.lane, s.band]] = true
	check(approaches.size() > 8 and styles.size() == 2 and bands.size() == 3 and lanes.size() == 5, "mixed cadence and all styles, depths and lanes")
	check(mixed.size() >= 5 and replay != Vector3.ZERO, "mixed serves vary")
	_arm(a)
	rng.state = replay_seed
	await _launch(a, s, [3, 3, 2, 4], rng)
	await _wait_for_bounce(b)
	check(s.kind == 1 and replay.distance_to(b.position) < 0.01, "random float is repeatable")
	_arm(a)
	await _launch(a, s, [1, 1, 0, 0], rng)
	await _wait_for_bounce(b)
	check(first.distance_to(b.position) < 0.01, "fixed float is repeatable")
	# Style, lane, depth and native pass aim. Only the probe positions the player.
	var contacts := [
		[0, 1, 0, Vector3(1.2, 0, 1.5)],
		[1, 1, 0, Vector3(1.2, 0, 1.5)],
		[0, 1, 0, Vector3(6.0, 0, 1.5)],
		[1, 1, 0, Vector3(6.0, 0, 1.5)],
		[0, 4, 1, Vector3(1.2, 0, 1.5)],
		[1, 5, 1, Vector3(1.2, 0, 1.5)],
		[0, 5, 3, Vector3(-4.0, 0, 1.5)],
		[1, 4, 3, Vector3(1.2, 0, 7.0)],
	]
	for cfg in contacts:
		_arm(a)
		await _launch(a, s, [cfg[0], cfg[1], 0, cfg[2]], rng)
		var before := b.strike_seq
		var passed := false
		for i in 125:
			await get_tree().physics_frame
			if b.strike_seq != before: break
			if b.position.y > 1.3 or b.vel.y >= 0 or b.position.z <= 0: continue
			p.position = b.position + Vector3(0, -b.position.y, 0.4)
			var input := PlayerInput.new()
			input.aim = cfg[3]
			input.contact_pressed = true
			p.simulate(input, 1.0/60.0)
			input.contact_pressed = false
			input.contact_released = true
			p.simulate(input, 1.0/60.0)
			passed = b.hit_by == p and b.last_hit_kind == Player.TouchKind.BUMP and b.vel.y > 0
			p.position = Vector3(-9, 0, 10)
			break
		check(passed, "receive by simulated input cfg=%s" % [cfg])
	s.clear()
	menu._leave_practice()
	for i in 6: await get_tree().process_frame
	menu.queue_free()
	for i in 6: await get_tree().process_frame
	if not failed: report.store_line("TEST OK practice")
	report.flush()
	get_tree().quit()

func _launch(a, s, cfg, rng):
	var b: Ball = a.ball
	b.frozen = true
	b.visible = false
	s.begin(a, {"style":cfg[0], "zone":cfg[1], "spread":cfg[2], "serve_depth":cfg[3]}, rng)
	var start: Vector3 = s.actor.position
	var air := false
	var thrown := false
	var takeoff := false
	var contact := false
	var ticks: int = s.impact - s.frame
	if cfg[0] == 3: approaches[ticks] = true
	for i in ticks:
		var outcome: int = s.advance(b)
		if s.frame == 1: thrown = s.toss.visible and s.toss.vel.y > 8.0
		if s.frame == s.impact - 26:
			takeoff = s.actor.velocity.y > 0 and s.actor.position.z > start.z + 2 and s.actor.position.z < -b.court_half_l
		if s.frame == s.impact - 1: air = s.actor.position.y > 2 and b.frozen and not b.visible
		if outcome != 0:
			contact = outcome == 1 and s.toss.position.distance_to(b.position) < 0.005 and s.toss.float_serve == (s.kind == 1)
			break
		await get_tree().physics_frame
	check(thrown and takeoff and air and contact and s.actor.last_touch_charge > 0.99, "native serve routine %s ticks=%d" % [cfg,ticks])

func _wait_for_bounce(b: Ball) -> void:
	var before := b.strike_seq
	for i in 125:
		await get_tree().physics_frame
		if b.strike_seq != before: break

func _arm(a) -> void:
	var p = a.player
	a._practice.give_ball(p)
	a._rally.do_toss(8.0)
	a._serve_done = true
	a._rally_live = true
	a._rally.serve_received = true
	a._rally.serve_crossed = true
	p.set_rally_live(true)
	p.serving = false
	p.touch_barred_self = false
	a.ball.serve_held = false
	a.ball.frozen = false
	a.ball.visible = true
