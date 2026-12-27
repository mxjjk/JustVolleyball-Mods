extends Node
# Lab only. Start a real local rally with 12 native bots. Place a first
# pass and hold the two formations until S commits. Do not inject a hitter,
# route, jump, touch, second pass or score. Both teams then move freely.
var ctl
var game
var report: FileAccess
var test_seed := 137
var scenario := ""
var side := 1
var tick := -1
var launch := -1
var release := -1
var decoy_jump := -1
var spike_jump := -1
var jump_frame := -1
var set_frame := -1
var spike_frame := -1
var rear_jump_legal := false
var stationary := {}
var chosen: Player
var relay: Player
var done := false
var expected_pace := ""
var tip_id := -1
var quick_spot := Vector3.INF
var quick_tick := -1
var elite := false
var stats := true
const PLAYS := ["left","right","near","shoot","back","late","tandem","pipe","d","tip","broken"]
const WIDTH := 7.6
const LENGTH := 13.6

func _ready():
	if DisplayServer.get_name() != "headless" or ProjectSettings.get_setting("application/config/name") != "JVSetterLab": return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play-case="): scenario = arg.get_slice("=",1)
		if arg.begins_with("--test-seed="): test_seed = int(arg.get_slice("=",1))
		if arg == "--test-mirror": side = -1
		if arg == "--test-elite": elite = true
		if arg == "--test-no-stats": stats = false
	if scenario not in PLAYS: return
	process_physics_priority = -25
	report = FileAccess.open(OS.get_executable_path().get_base_dir()+"/report.txt", FileAccess.WRITE)
	ctl = get_node("/root/JVFixedSetter")
	call_deferred("start")

func out(line):
	report.store_line(str(line))
	report.flush()

func finish(reason := ""):
	if done: return
	done = true
	out("TEST OK "+scenario if reason.is_empty() else "FAIL "+reason)
	get_tree().quit()

func start():
	if not ctl.active or get_node("/root/Net").in_match:
		finish("requires an isolated offline lab")
		return
	var g = get_node("/root/GameConfig")
	g.team_size = 6
	g.match_intro = false
	g.instant_replays = false
	g.replay_capture = false
	g.court_half_width = WIDTH
	g.court_half_length = LENGTH
	g.difficulty = 2
	g.attack_line = true
	ctl.home_level = 2 if elite else 3
	ctl.away_level = ctl.home_level
	ctl.attributes_on = stats
	ctl.back_attacks = scenario in ["pipe","d","broken"]
	seed(test_seed)
	game = load("res://game/main/main.tscn").instantiate()
	get_tree().root.add_child(game)
	var body: Player = game.player
	var bot = load("res://game/bot/team_bot.gd").new()
	bot.apply_difficulty(g.difficulty)
	bot.configure(WIDTH,LENGTH,game._rally.slots[body],6,0.0)
	game._seat_owner.erase(body)
	game._spectating = true
	game.player = null
	body.is_bot = true
	game._bots[body] = bot
	ctl._team_reference = body
	seed(test_seed)

func _formation(r):
	var team = ctl.teams[side]
	var rivals = ctl.teams[-side]
	var front := scenario not in ["left","right","tandem"]
	for rot in 6:
		r.rot[side] = rot
		team.sync(r)
		if team.front(team.setter) == front: break
	var first: Player = team.bases.find_key(5)
	relay = team.middle
	chosen = team.outside
	expected_pace = "flat"
	var mb := Vector2(-3.8,3.8)
	var net := [0.0,2.7,5.2]
	var depth := 2.45
	match scenario:
		"right":
			chosen = team.opposite
			net = [-5.25,-1.8,0.2]
		"near","shoot","back","late":
			expected_pace = "quick"
			chosen = relay
			var path := "near" if scenario == "late" else scenario
			mb = {"near":Vector2(-0.62,1.85),"shoot":Vector2(-2.25,1.85),"back":Vector2(3.24,1.85)}[path]
			net = {"near":[-5.3,-3.9,3.6],"shoot":[-5.3,-4.9,0.6],"back":[-5.3,-4.65,-2.85]}[path]
			# Still a valid quick lane. MB cannot safely brake for a pre-jump.
			if scenario == "late":
				depth = 2.35
				mb = Vector2(-0.54,3.98)
		"tandem":
			expected_pace = "half"
			mb = Vector2(-2.26,1.6)
			net = [-3.58,-0.5,5.2]
		"pipe","d":
			expected_pace = "high"
			chosen = team.bases.find_key(6) if scenario == "pipe" else team.opposite
			mb = Vector2(-1.1,1.72) if scenario == "pipe" else Vector2(3.32,1.72)
			net = [-5.2,-2.0,4.5] if scenario == "pipe" else [-5.2,-0.65,2.8]
			team._last_hitter = team.middle
		"tip":
			net = [-5.3,-3.0,-0.6]
			chosen = team.setter
			expected_pace = "tip"
		"broken":
			depth = 4.85
			expected_pace = "high"
	for p: Player in r.players:
		var ai = r.bots[p]
		ai._think_timer = 0.0
		ai._react_delay = 0.0
		ai._awaiting_serve = false
		ai._serving = false
		ai._attacking = false
		ai._quick_armed = false
		ai._second_ball_roll = false
		ai._parked = false
		p.touch_barred_self = p == first
		p.velocity = Vector3.ZERO
		if p.team_side != side:
			var lane: int = rivals.bases[p]
			if rivals.front(p): p.global_position = Vector3(net[lane-2]*side,0,-1.2*side)
			else: p.global_position = Vector3({1:-4.6,5:4.5,6:0.0}[lane]*side,0,-9.2*side)
		elif p == team.setter:
			p.global_position = Vector3(1.24*side,0,depth*side)
			continue
		elif p == relay: p.global_position = Vector3(mb.x*side,0,mb.y*side)
		elif p == first: p.global_position = Vector3(-3.8*side,0,7.3*side)
		elif p == team.outside: p.global_position = Vector3(-5.5*side,0,3.4*side)
		elif team.front(p): p.global_position = Vector3(5.45*side,0,3.2*side)
		else:
			var spot: Vector3 = team.rear_point(team.rear_lane(p),WIDTH,0.0)
			p.global_position = Vector3(spot.x,0,side*7.4)
		stationary[p] = p.global_position
	for p: Player in team.players: p.jumped.connect(_jumped.bind(p))
	team.setter.touched.connect(_touch.bind(team.setter))
	if chosen != team.setter: chosen.touched.connect(_touch.bind(chosen))
	out(["formation",scenario,"side",side,"zone",team.zones[team.setter],"block",net,"MB",mb])
	_first_pass(r,first,depth)
	tick = 0

func _first_pass(r, first: Player, depth: float):
	var b: Ball = r.ball
	r.serve_received = true
	r.serve_crossed = true
	r.serve_attack_window = false
	r.prev_ball_side = side
	r.serve_side = -side
	r.touch_count = 1
	r.touch_side = side
	r.last_touch_side = side
	r.last_touch_kind = 1
	r.last_toucher = first
	r.team_last_toucher[side] = first
	r.touch_lock = 0.0
	b.hit_by = first
	b.strike_source = first
	b.last_hit_kind = 1
	b.global_position = Vector3(-3.9*side,1.17,(depth+4.45)*side)
	b.vel = Vector3(3.1*side,9.4,-2.68*side)
	b.strike_seq += 1
	b.dive_g = 1.0
	b.float_serve = false
	b.curve = 0.0
	b.frozen = false
	b.hitstop_left = 0.0
	b._pending_hitstop = 0.0
	b.spike_lock = 0.0
	ctl._physics_process(1.0/60.0)

func _jumped(_bam: bool, p: Player):
	if p == chosen:
		spike_jump = tick
		jump_frame = Engine.get_physics_frames()
		rear_jump_legal = not p.in_front_zone()
	elif p == relay: decoy_jump = tick

func _touch(kind: int, p: Player):
	if kind == Player.TouchKind.SET: set_frame = Engine.get_physics_frames()
	if p == chosen and kind == Player.TouchKind.SPIKE: spike_frame = Engine.get_physics_frames()

# Check alternatives against the same actual first pass, in a separate plan.
# Restore the rotation and caller before any player or ball can move.
func _guard_checks(team, r, live) -> bool:
	var s: Player = team.setter
	var wing: Player = team.outside
	var b: Ball = r.ball
	var aim := Vector3(-5.4 * side,0,1.9 * side)
	var probe = live.get_script().new()
	if not live.tip.is_finite() or live.quality != 2 or not team.front(s) or team.back_enabled: return false
	probe.choose(team,r,s,wing,aim,0.38,3,WIDTH,0.0)
	if not probe.tip.is_finite(): return false
	var original: Vector3 = probe.tip
	probe.choose(team,r,s,team.middle,aim,0.08,3,WIDTH,0.0)
	if probe.tip != original or probe.target != wing: return false
	# No autonomous speed-up on either lower difficulty, no tip in Elite.
	for level in [0,1,2]:
		probe.reset()
		probe.choose(team,r,s,wing,aim,0.38,level,WIDTH,0.0)
		if probe.tip.is_finite() or probe.decoy or (level < 2 and probe.pass_id >= 0): return false
	for time in [0.08,0.74]:
		probe.reset()
		probe.choose(team,r,s,wing,aim,time,3,WIDTH,0.0)
		if probe.tip.is_finite() or probe.quality or probe.pace != "high" or probe.decoy: return false
	var zone: int = team.zones[s]
	team.zones[s] = 1
	probe.reset()
	probe.choose(team,r,s,wing,aim,0.38,3,WIDTH,0.0)
	team.zones[s] = zone
	if probe.tip.is_finite(): return false
	var caller: Player = team.caller
	team.caller = wing
	probe.reset()
	probe.choose(team,r,s,wing,aim,0.38,3,WIDTH,0.0)
	team.caller = caller
	if probe.tip.is_finite() or probe.decoy or probe.target != wing or probe.pace != "high": return false
	probe.reset()
	probe._since_tip = 3
	probe.choose(team,r,s,wing,aim,0.38,3,WIDTH,0.0)
	if probe.tip.is_finite(): return false
	var previous: int = r.touch_side
	r.touch_side = -side
	probe.observe(team,r)
	r.touch_side = previous
	if probe.pass_id >= 0 or probe.target or probe.decoy: return false
	if not live.setting(r,s) or live.pass_id != b.strike_seq or not live.tip.is_finite(): return false
	out(["guards","single decision","tiers","clock","back setter","X","cooldown","change of possession"])
	return true

func _physics_process(_dt):
	if done or not is_instance_valid(game): return
	var r = game._rally
	var b: Ball = r.ball
	if tick < 0:
		if not r.live or not r.serve_done or not r.serve_crossed or game._phase != 4 or b.global_position.z > -0.65: return
		if r.bots.size() != 12 or ctl._brains.size() != 12:
			finish("incomplete lineup")
			return
		_formation(r)
		return
	tick += 1
	var team = ctl.teams[side]
	var t = team.tactics
	if not r.live or tick > 238:
		finish("rally ended before attack")
		return
	if launch < 0:
		if r.touch_count == 1 and team._set_started != b.strike_seq:
			for p in stationary:
				p.global_position = stationary[p]
				p.velocity = Vector3.ZERO
			return
		launch = tick
		out(["decision",launch,t.play,t.pace,t.quality,team.roles.get(t.target),t.point,t.screen,t.tip])
		if scenario == "tip" and not _guard_checks(team,r,t):
			finish("tactical guard check")
			return
	if release < 0:
		if r.touch_count == 1: return
		release = tick
		out(["contact",release,team.roles.get(r.last_toucher),r.last_touch_kind,b.global_position,b.vel,t.play,t.pace,t.quality])
		if r.last_toucher != team.setter or r.touch_count != 2:
			finish("missing setter")
			return
		if scenario == "tip":
			if not team.front(chosen) or not chosen._spike_light or spike_jump < launch or r.last_touch_kind != 3 or b.vel.z*side >= 0:
				finish("no legal second contact tip")
				return
			tip_id = b.strike_seq
			return
		if not t.flying(r) or t.target != chosen or t.pace != expected_pace or r.last_touch_kind != 2:
			finish("wrong set or changed hitter")
			return
		if scenario == "broken":
			if t.quality != 0 or t.decoy or team.back_target:
				finish("unsafe pass kept a fast route")
				return
		elif t.play != ("near" if scenario == "late" else scenario):
			finish("did not choose expected route")
			return
		if scenario == "late":
			var eta: float = r.bots[team.setter]._time_to_height(b,4.35)
			if spike_jump >= 0 or t.quick_time > 0.0 or not is_finite(eta) or eta < 0.74 or eta > 0.92:
				finish("middle committed before ready or lost the higher fallback")
				return
			quick_spot = b.global_position + b.vel*eta
			quick_tick = roundi(eta * Engine.physics_ticks_per_second)
		elif expected_pace == "quick":
			# Airborne and contact are signals. Polling the rally below sees
			# the new touch on the next tick and would add a spurious frame.
			var lead := set_frame-jump_frame
			out(["first tempo",lead,chosen.position.y,chosen.velocity.y,team.setter.position.y,t.quick_time])
			if t.takeoff != jump_frame or t.release_frame != set_frame or spike_jump < launch or lead < 3 or lead > 10 \
					or chosen.grounded() or chosen.position.y < 0.25 or chosen.velocity.y <= 0:
				finish("middle was not rising at setter contact")
				return
			if team.setter.grounded() != elite or not is_equal_approx(t.quick_time,0.35 if scenario == "shoot" else 0.30):
				finish("wrong setter or feed timing")
				return
			quick_spot = b.global_position + b.vel*t.quick_time
			quick_tick = roundi(t.quick_time * Engine.physics_ticks_per_second)
		elif t.quick_time > 0.0 or t.takeoff >= 0:
			finish("pre-jump leaked into a different route")
			return
		if scenario in ["tandem","pipe","d"] and t.decoy != relay: finish("missing middle run")
		if scenario in ["d","pipe"] and team.back_target != chosen: finish("missing back row runner")
		return
	if scenario == "tip":
		if b.strike_seq != tip_id and b.global_position.z*side >= 0: finish("tip did not cross")
		elif b.global_position.z * side < -0.15:
			out(["over net",tick,b.global_position])
			finish()
		return
	if r.touch_count == 2 and r.touch_side == side: return
	out(["attack",tick-release,team.roles.get(r.last_toucher),r.last_touch_kind,decoy_jump,spike_jump,rear_jump_legal])
	if r.touch_count != 3 or r.last_toucher != chosen or r.last_touch_kind != 3 or spike_jump < launch:
		finish("designated hitter did not spike")
	elif (expected_pace != "quick" or scenario == "late") and spike_jump < release:
		finish("early jump on a regular set")
	elif expected_pace == "quick" and (chosen._spike_light or b.vel.z*side >= 0 or chosen.last_touch_charge < 0.95 or b.position.y < 3.2):
		finish("quick did not yield a full swing")
	elif expected_pace == "quick" and (absi(spike_frame-set_frame-quick_tick) > (6 if scenario == "late" else 2) or team.gap(quick_spot,chosen.position) > 1.3):
		# A late hit can hide an overrun. Check where the hitter met the ball,
		# not only who got credit for the third touch.
		finish("middle chased the quick beyond the attack point")
	elif scenario in ["tandem","pipe","d"] and (decoy_jump <= release or decoy_jump+8 > spike_jump):
		finish("missing or late fake jump")
	elif scenario in ["pipe","d"] and (not rear_jump_legal or team.front(chosen)):
		finish("illegal rear approach")
	else:
		finish()
