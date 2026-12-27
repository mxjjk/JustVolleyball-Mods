extends Node
# Offline 6v6. Supply only the first pass and formation. The keyboard seat
# reads the visible cue, then uses ordinary jump and contact actions.
const SPOTS := {"near":-0.62, "shoot":-2.25, "back":3.24, "approach":2.60, "low":-1.17,
		"drift":2.40, "extend":-0.58, "through":2.40, "edge":-3.78535}
const FALLBACK := ["wait", "idle", "poor", "high"]
var ctl
var game
var report: FileAccess
var human: Player
var setter: Player
var scenario := ""
var test_seed := 137
var delay := 10
var swing := 27
var keys := {}
var tick := -1
var yellow := -1
var cue := -1
var go := -1
var up := -1
var release := -1
var strike := -1
var armed := false
var done := false
var feed := 0.0
var height := 0.0
var spike_id := -1
var landed := false

func _ready():
	if DisplayServer.get_name() != "headless" or ProjectSettings.get_setting("application/config/name") != "JVSetterLab": return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--middle-call="): scenario = arg.get_slice("=",1)
		if arg.begins_with("--test-seed="): test_seed = int(arg.get_slice("=",1))
		if arg.begins_with("--reaction="): delay = int(arg.get_slice("=",1))
		if arg.begins_with("--swing-at="): swing = int(arg.get_slice("=",1))
	if scenario not in SPOTS and scenario not in FALLBACK: return
	ctl = get_node("/root/JVFixedSetter")
	report = FileAccess.open(OS.get_executable_path().get_base_dir()+"/report.txt",FileAccess.WRITE)
	process_physics_priority = -25
	call_deferred("start")

func out(value):
	report.store_line(str(value))
	report.flush()

func button(action: String, held: bool):
	if keys.get(action,false) == held: return
	keys[action] = held
	if held: Input.action_press(action)
	else: Input.action_release(action)

func finish(reason := ""):
	if done: return
	done = true
	for key in keys: button(key,false)
	out(["ticks","prepare",yellow,"cue",cue,"jump",up,"set",release,"attack",strike])
	out("FAIL " + reason if reason else "TEST OK " + scenario)
	get_tree().quit()

func start():
	if not ctl.active or get_node("/root/Net").in_match:
		finish("requires an offline lab")
		return
	var g = get_node("/root/GameConfig")
	g.team_size = 6
	g.match_intro = false
	g.instant_replays = false
	g.replay_capture = false
	g.court_half_width = 7.6
	g.court_half_length = 13.6
	g.attack_line = true
	g.difficulty = 2
	ctl.player_role = "MB1"
	ctl.player_tempo = 0 if scenario == "high" else 2
	ctl.home_level = 2 if "--test-elite" in OS.get_cmdline_user_args() else 3
	ctl.away_level = 3
	ctl.attributes_on = "--test-no-stats" not in OS.get_cmdline_user_args()
	ctl.markers_on = "--test-no-tags" not in OS.get_cmdline_user_args()
	ctl.preview_on = true
	seed(test_seed)
	game = load("res://game/main/main.tscn").instantiate()
	get_tree().root.add_child(game)
	game._rally.rot[1] = 0
	human = game.player
	seed(test_seed)

func launch(r):
	r.rot[1] = 0
	ctl._physics_process(1.0/60)
	var home = ctl.teams[1]
	setter = home.setter
	if human.is_bot or home.middle != human or not home.front(human) or not setter.is_bot or r.bots.size() != 11:
		finish("wrong seat or team")
		return
	var first: Player = home.bases.find_key(5)
	for p: Player in home.players:
		p.global_position = home.defense(p,7.6,13.6,0,0)
		p.velocity = Vector3.ZERO
		p.touch_barred_self = p == first
		if p.is_bot:
			var ai = r.bots[p]
			ai._think_timer = 0.0
			ai._react_delay = 0.0
			ai._awaiting_serve = false
			ai._serving = false
			ai._attacking = false
			ai._quick_armed = false
			ai._second_ball_roll = false
			ai._parked = false
	var depth := 4.85 if scenario == "poor" else 2.45
	first.global_position = Vector3(-3.8,0,7.2)
	setter.global_position = Vector3(1.24,0,depth)
	human.global_position = Vector3(SPOTS.get(scenario,SPOTS.near),0,2.0)
	if scenario == "approach":
		setter.global_position = Vector3(0.783,0,2.25)
		human.global_position.z = 4.115
	elif scenario == "low":
		setter.global_position = Vector3(0.772,0,2.26)
		human.global_position.z = 2.45
	elif scenario == "edge":
		setter.global_position = Vector3(3.81,0,7.13)
		human.global_position.z = 2.1285
	human.jumped.connect(jumped)
	human.touched.connect(touched.bind(human))
	setter.touched.connect(touched.bind(setter))
	tick = 0
	serve_pass(r,first,depth)
	home.clear()
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = KEY_X
		key.pressed = down
		get_viewport().push_input(key,true)
	if home.caller != human: finish("X did not reach the setter")

func jumped(_bam: bool):
	up = tick

func touched(kind: int, p: Player):
	if p == setter and kind == Player.TouchKind.SET:
		release = tick
		height = human.position.y
	elif p == human and kind == Player.TouchKind.SPIKE:
		strike = tick

func _physics_process(_dt):
	if done or not is_instance_valid(game): return
	var r = game._rally
	if tick < 0:
		if not r.live or not r.serve_done or not r.serve_crossed or game._phase != 4 or r.ball.position.z > -0.65: return
		for p in ctl.teams[1].players:
			if p.knocked() or p.diving() or p.getting_up() or p.sitting: return
		launch(r)
		return
	tick += 1
	var t = ctl.teams[1].tactics
	var b: Ball = r.ball
	# last_toucher clears when the spike crosses the net, often before S
	# lands. Follow the actual strike until a block, a return or a dead ball.
	if spike_id >= 0:
		if not r.live or r.touch_count != 3 or r.touch_side != 1 or b.strike_seq != spike_id:
			finish()
			return
		if setter.diving() or setter.getting_up():
			finish("setter dived after the spike")
			return
		if setter.grounded() and b.position.z < -0.7:
			if not landed: out(["landed",tick,setter.position,setter.stamina])
			landed = true
			if not ctl.teams[1].front(setter) and setter.position.z < 1.65:
				finish("back-row setter chased the outgoing ball into the net")
				return
		if tick > strike + 50:
			finish("" if landed else "setter did not land")
		return
	var preview: Label = ctl._preview_label
	var mine: bool = preview.visible and ctl._target == human
	var line: bool = mine and preview.get_theme_stylebox("normal").border_width_bottom > 0
	if scenario == "approach": button("move_forward",tick > 11 and tick <= 29)
	if scenario in ["drift","through"]:
		button("move_right",tick >= 61 and (scenario == "through" or cue < 0 or tick < cue + 4))
	if scenario == "extend": button("move_left",tick >= 65 and (cue < 0 or tick < cue + 7))
	if mine and yellow < 0:
		if preview.get_theme_color("font_color") != Color("ffda76") or line:
			finish("expected a yellow preparation cue first")
			return
		yellow = tick
		if scenario in SPOTS or scenario == "wait": button("jump",true)
	if line and cue < 0:
		if yellow < 0 or tick <= yellow or release >= 0 or preview.get_theme_color("font_color") != Color("76efd0") \
				or ctl._arrow.scale.x <= 1.0 or preview.text not in ["3 号位","跳传 · 3 号位"]:
			finish("missing or stale jump cue")
			return
		cue = tick
		if scenario == "extend" and t.play != "near":
			finish("expected a close quick before the final step")
			return
		if scenario in SPOTS: go = tick + delay
	if r.touch_count == 2 and not armed:
		armed = true
		feed = t.quick_time
		var eta: float = r.bots[setter]._time_to_height(b,4.35)
		out(["release",t.play,t.pace,t.quality,"height",height,"flight",feed,"descent",eta])
		if release < 0 or r.last_toucher != setter or t.target != human or yellow < 0:
			finish("set lost the caller")
			return
		if scenario in ["poor","high"]:
			if cue >= 0 or t.player_quick or up >= 0 or feed > 0.0 or t.pace != "high":
				finish("bad pass or high preference forced a quick")
				return
		elif cue <= yellow or release - cue < 13 or release - cue > 19 or not t.player_quick:
			finish("missing or mistimed cue")
			return
		elif scenario == "through":
			finish("chased a sprinting caller" if up < 0 or height < 0.12 or feed > 0.0 else "")
			return
		elif scenario in ["idle","wait"]:
			if up >= 0 or t.takeoff >= 0 or feed > 0.0 or not is_finite(eta) or eta < 0.75:
				finish("no jump must leave a normal arc")
				return
			if scenario == "wait":
				# Keep charging through the cue, then jump normally after S releases.
				go = tick + 23
		# The jump may occur first in the same physics tick. Check that the
		# caller was already off the ground in the setter's touch callback.
		elif t.play != {"approach":"back","low":"near","drift":"back","extend":"shoot","edge":"shoot"}.get(scenario,scenario) or t.pace != "quick" \
				or up < 0 or up > release or height < 0.12 \
				or t.release_frame - t.takeoff != release - up or feed < 0.299 or feed > 0.421:
			finish("the set did not meet an airborne caller")
			return
	if armed and tick > release + 2:
		if r.touch_count == 2 and setter.diving():
			finish("setter chased own set")
			return
		if line or ctl._arrow.scale != Vector2.ONE:
			finish("cue survived the set")
			return
		if scenario in ["idle","poor","high"]:
			finish("automatic input" if up >= 0 or strike >= 0 else "")
			return
	if go > 0:
		if tick >= go: button("jump",false)
		button("contact",tick >= go+1 and tick < go+swing)
	if r.touch_count == 3 or not r.live or r.touch_side != 1 or tick > 195:
		out(["spike",r.last_touch_kind,human.last_touch_charge,human._spike_light,b.vel])
		if not armed or up < 0 or strike <= release or human != r.last_toucher or r.touch_count != 3 \
				or r.last_touch_kind != Player.TouchKind.SPIKE or b.vel.z >= 0 or human._spike_light \
				or human.last_touch_charge < (0.4 if scenario in ["drift","extend"] else 0.90):
			finish("missing full keyboard spike")
		elif scenario == "wait" and (up <= release or strike - release < 43):
			finish("waiting should keep the original timing")
		else:
			spike_id = b.strike_seq

func serve_pass(r, first: Player, depth: float) -> void:
	var b: Ball = r.ball
	seed(test_seed)
	r.serve_received = true
	r.serve_crossed = true
	r.serve_attack_window = false
	r.prev_ball_side = 1
	r.serve_side = -1
	r.touch_count = 1
	r.touch_side = 1
	r.last_touch_side = 1
	r.last_touch_kind = Player.TouchKind.BUMP
	r.last_toucher = first
	r.team_last_toucher[1] = first
	r.touch_lock = 0.0
	b.hit_by = first
	b.strike_source = first
	b.last_hit_kind = Player.TouchKind.BUMP
	b.global_position = Vector3(-3.9,1.17,depth+4.45)
	b.vel = Vector3(3.1,9.4,-2.68)
	if scenario == "approach":
		# The native receiver previously switched to MB1 during this run.
		b.global_position = Vector3(-2.44755,1.17,6.50149)
		b.vel = Vector3(1.95544,9.37577,-2.57376)
	elif scenario == "low":
		# At this trajectory the narrower jump-set reach cancels the jump.
		b.global_position = Vector3(-0.132775,1.17,7.636365)
		b.vel = Vector3(0.58458,8.826676,-3.472031)
	elif scenario == "edge":
		# A borderline jump was abandoned after the green line. The standing
		# set arrived 23 ticks after the cue and the caller swung at air.
		b.global_position = Vector3(-4.366502,1.460219,8.162707)
		b.vel = Vector3(2.664076,8.079307,-3.500868)
	b.strike_seq += 1
	b.dive_g = 1.0
	b.float_serve = false
	b.curve = 0
	b.frozen = false
	b.hitstop_left = 0.0
	b._pending_hitstop = 0.0
	b.spike_lock = 0
	ctl._physics_process(1.0/60)
