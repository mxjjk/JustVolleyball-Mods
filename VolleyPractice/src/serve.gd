extends RefCounted
# Partner for both drills. The setter's incoming pass and the server's
# toss use a private ball. No change to the native roster or player input.
const PASS_TICKS := 78
const DT := 1.0 / 60.0
const MIXED := 3
const LANES := [0, 1, 2, 4, 5] # 3 is the random option
const LANE_X := [-0.64, 0.0, 0.64, 0.0, -0.32, 0.32]
var kind := 0
var lane := 0
var band := 0

var actor: Player
var toss: Ball
var active := false
var frame := 0
var impact := 0
var origin: Vector3
var target: Vector3
var _side: float
var _pattern: int
var _landing := 0

func _spawn(court, actor_side: int, role: String) -> void:
	var b: Ball = court.ball
	toss = load(b.scene_file_path).instantiate()
	toss.mirror_off = true
	toss.hints = false
	toss.frozen = true
	toss.visible = false
	court.add_child(toss)
	toss.court_half_l = b.court_half_l
	toss.court_half_w = b.court_half_w
	toss.court_center_x = b.court_center_x
	actor = load(court.player.scene_file_path).instantiate()
	actor.name = role
	actor.ball = toss
	actor.collision_layer = 0
	actor.collision_mask = 1
	actor.mirror_off = true
	actor.is_bot = true
	court.add_child(actor)
	# The floor and the solo player share layer 1. A close approach
	# must not push the setter away from the incoming pass.
	actor.add_collision_exception_with(court.player)
	actor.team_side = actor_side
	actor.set_character(CharacterConfig.new(), court._team_kit_for(actor.team_side))
	actor.set_labels_visible(false)
	actor.set_first_person(false)
	actor.suppress_names(true)
	actor.charge_ui_enabled = false
	actor.indicator_enabled = false

func setter(court, plan: Dictionary) -> void:
	if is_instance_valid(actor): return
	_side = plan.side
	_spawn(court, int(_side), "VolleyPracticeSetter")
	actor.position = _setter_position(plan.origin)
	actor.free_actions = true
	actor.serving = false
	actor.set_rally_live(true)
	actor.contact_enabled = false
	actor.face_net()
	actor.reset_physics_interpolation()

func reset_pass() -> void:
	# A manual repeat can interrupt the previous run-up or toss.
	active = false
	toss.frozen = true
	toss.visible = false

func _setter_position(release: Vector3) -> Vector3:
	return Vector3(release.x + 0.25 * _side, 0, release.z + 0.15 * _side)

func _pass(plan: Dictionary) -> void:
	actor.reset_rally_local_state()
	actor.position = _setter_position(plan.origin)
	actor.velocity = Vector3.ZERO
	actor.set_rally_live(true)
	actor.serving = false
	actor.contact_enabled = true
	actor.touch_barred_self = false
	actor.reset_physics_interpolation()
	var start := Vector3(toss.court_center_x - 1.8 * _side, 1.1, 7.4 * _side)
	var t := PASS_TICKS * DT
	var v: Vector3 = (plan.origin - start) / t
	toss.frozen = false
	toss.visible = true
	toss.serve_held = false
	toss.toss(start, v.y + 0.5 * Ball.PHYS.gravity * (t + DT), Vector3(v.x, 0, v.z))
	toss.reset_physics_interpolation()
	active = true

func set_tick(left: int, plan: Dictionary) -> bool:
	if left == PASS_TICKS: _pass(plan)
	var j := PlayerInput.new()
	# Show the same front-facing preparation for a front or a back set.
	j.aim = Vector3(toss.court_center_x - 5.0 * _side, 0, 1.65 * _side)
	if not active:
		actor.simulate(j, DT)
		return false
	# At the fixed release height of 2.5 the ball is above a standing
	# player's setting range. Arm SET once on takeoff and release by hand.
	j.jump_held = left > 6 and left <= 16
	j.jump_released = left == 6
	j.set_auto = false
	j.set_pressed = j.jump_released
	j.set_released = left == 0
	if left <= 6: j.aim = Vector3(plan.contact.x, 0, plan.contact.z)
	actor.simulate(j, DT)
	if left != 0: return false
	active = false
	actor.contact_enabled = false
	toss.visible = false
	toss.frozen = true
	return toss.hit_by == actor and toss.last_hit_kind == Player.TouchKind.SET and toss.position.distance_to(plan.origin) < 0.005

func begin(court, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	var ball: Ball = court.ball
	var side := float(court.player.team_side)
	_side = side
	if not is_instance_valid(actor): _spawn(court, -int(side), "VolleyPracticeServer")
	var mixed: bool = cfg.style == MIXED
	var style: int = 2 if mixed else cfg.style
	var zone: int = 3 if mixed else cfg.zone
	var serve_depth: int = 4 if mixed else cfg.serve_depth
	var spread: int = 2 if mixed else cfg.spread
	kind = rng.randi_range(0, 1) if style == 2 else style
	lane = LANES[rng.randi_range(0, LANES.size() - 1)] if zone == 3 else zone
	band = rng.randi_range(1, 3) if serve_depth == 4 else serve_depth
	var noise: float = [0.0, 0.35, 1.0][spread]
	var x: float = LANE_X[lane] * ball.court_half_w + rng.randf_range(-1.1, 1.1) * noise
	var depth := _aim_depth(ball.court_half_l, noise, rng)
	# Exactly x = 0 throughout a drive bounces off the native solo net
	# even when above the tape. Start a little off the centre line.
	var start_x := 0.65 + rng.randf_range(-3.5, 3.5) * noise
	origin = Vector3(ball.court_center_x + side * start_x, 4.45, -side * (ball.court_half_l + 0.65))
	target = Vector3(ball.court_center_x + side * x, 0, side * depth)
	_pattern = 1268 if spread == 0 else rng.randi_range(1, 65535)
	# Shorter toss on a float. A fixed series takes three seconds, while
	# mixed practice varies both the wait in hand and the flight of the toss.
	impact = (102 if kind == 0 else 90) + roundi(rng.randf_range(-7, 6) * noise)
	frame = -roundi(lerpf(180.0 - impact, rng.randf_range(32, 106), noise))
	active = true
	_landing = 0
	actor.reset_rally_local_state()
	actor.position = Vector3(origin.x, 0, -side * (ball.court_half_l + 5.7))
	actor.velocity = Vector3.ZERO
	actor.set_rally_live(false)
	actor.serving = true
	actor.contact_enabled = true
	actor.touch_barred_self = false
	actor.face_net()
	actor.reset_physics_interpolation()
	toss.serve_held = true
	toss.serve_assist = true
	toss.frozen = true
	toss.position = actor.serve_cradle_point(true)
	toss.reset_physics_interpolation()
	toss.visible = true

func _throw() -> void:
	actor.set_rally_live(true)
	actor.present_serve_toss(true)
	toss.frozen = false
	toss.serve_held = false
	var t := impact * DT
	var v := (origin - toss.position) / t
	toss.toss(toss.position, v.y + 0.5 * Ball.PHYS.gravity * (t + DT), Vector3(v.x, 0, v.z))
	toss.serve_assist = true

func _input() -> PlayerInput:
	var j := PlayerInput.new()
	var jump := impact - 26
	j.aim = target if frame >= jump else Vector3(origin.x, 0, -10.0 * _side)
	if frame >= jump - 34 and frame <= jump:
		j.move = Vector2(0, _side)
	j.jump_held = frame >= jump - 43 and frame < jump
	j.jump_released = frame == jump
	j.contact_pressed = frame > jump and frame < impact
	j.contact_released = frame == impact
	if kind == 1 and frame > jump:
		j.move = Vector2(0, -_side)
		j.move_raw = j.move
		j.strafe_held = true
	return j

# Run before the game's physics step. A miss must never generate a serve.
# Return 1 for a native strike, -1 for an interrupted toss and 0 otherwise.
func advance(ball: Ball) -> int:
	if not active:
		if _landing > 0:
			actor.simulate(PlayerInput.new(), DT)
			_landing -= 1
		return 0
	frame += 1
	if frame < 0: toss.position = actor.serve_cradle_point()
	if frame == 0:
		toss.position = actor.serve_cradle_point(true)
		_throw()
	actor.simulate(_input(), DT)
	if frame < impact: return 0
	active = false
	_landing = 74
	actor.contact_enabled = false
	actor.serving = false
	toss.visible = false
	toss.frozen = true
	if toss.hit_by != actor or toss.last_hit_kind != Player.TouchKind.SPIKE or toss.float_serve != (kind == 1):
		return -1
	# Reuse the calibrated native solvers for selectable depths and an exact
	# F4 repeat. The live ball is never steered after leaving the hand.
	ball.frozen = false
	ball.visible = true
	var v: Vector3
	if kind == 1:
		v = Ball.solve_float(origin, target, 0.30, 1.0)
	else:
		v = Ball.solve_serve(origin, target, 0.94)[0]
	ball.toss(origin, v.y, Vector3(v.x, 0, v.z))
	if kind == 1:
		ball.start_float(Ball.float_seed_for(_pattern, 1.0))
	return 1

func clear() -> void:
	active = false
	_landing = 0
	for node in [actor, toss]:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	actor = null
	toss = null

func _aim_depth(half_length: float, noise: float, rng: RandomNumberGenerator) -> float:
	if band == 0:
		return half_length * (0.85 if kind == 1 else 0.95) + rng.randf_range(-1.1, 0.55) * noise
	# Solver inputs calibrated against untouched first ground contacts. The
	# native drive stops getting shorter near 0.62 and lands before its aim
	# point on deep serves. Floats can land shorter and need room to drift.
	var ratio: float = [0.0, 0.63, 0.80, 1.026][band]
	var radius: float = [0.0, 0.025, 0.04, 0.03][band]
	if kind == 1:
		ratio = [0.0, 0.42, 0.72, 0.95][band]
		radius = [0.0, 0.04, 0.045, 0.02][band]
	return half_length * (ratio + rng.randf_range(-radius, radius) * noise)
