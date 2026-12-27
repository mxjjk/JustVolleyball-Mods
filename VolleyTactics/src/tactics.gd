extends RefCounted
# One decision per first pass. The team owns this object, never the reverse.
# All x offsets are relative to the attacker's side of the court.
enum Preference { HIGH, HALF, FLAT, AUTO }
const RELEASE_HEIGHT := 4.35
const HALF_TIME := 1.24
const FLAT_TIME := 0.96
const QUICK_TIME := 0.84
const CLOSE_TIME := 0.30
const SHOOT_TIME := 0.35
const RISE_GRAVITY := 22.0
const PLAYER_CUE := 0.28
const MIDDLE_OFFSETS := {"near":-1.85, "shoot":-3.45, "back":1.95}

var local: Player
var preference := Preference.HIGH
var by: Player
var target: Player
var point := Vector3.ZERO
var pass_id := -1
var set_id := -1
var lane := 0
var play := ""
var pace := "high"
var quality := 0
var decoy: Player
var screen := Vector3.ZERO
var screen_airborne := false
var release_frame := -1
var takeoff := -1
var quick_time := 0.0
var player_quick := false
var _attack_at := Vector3.INF
var tip := Vector3.INF
var _last_play := ""
var _last_pace := ""
var _since_tip := 4

func reset(history := false) -> void:
	pass_id = -1
	set_id = -1
	by = null
	target = null
	decoy = null
	screen_airborne = false
	release_frame = -1
	takeoff = -1
	quick_time = 0.0
	player_quick = false
	_attack_at = Vector3.INF
	tip = Vector3.INF
	pace = "high"
	play = ""
	lane = 0
	quality = 0
	if history:
		_last_play = ""
		_last_pace = ""

func setting(r, me: Player) -> bool:
	return pass_id >= 0 and by == me and r.touch_count == 1 and r.touch_side == me.team_side \
			and r.ball.strike_seq == pass_id and r.live and r.serve_done and r.serve_received

func flying(r) -> bool:
	return set_id >= 0 and r.ball.strike_seq == set_id and r.touch_count == 2 \
			and r.last_toucher == by and r.last_touch_kind == Player.TouchKind.SET and r.live

# Re-evaluate on set press, not at reception. A running save, a short clock
# or a pass drifting over the tape must not inherit a fast route.
func pass_grade(team, r, left: float, half_w: float, cx: float) -> int:
	var b: Ball = r.ball
	var s: Player = team.setter
	var meet: Vector3 = team._meeting
	var depth: float = meet.z * team.side
	var width := absf(meet.x - cx) / half_w
	if not team.setter_has_ball(r) or not s.is_bot or not r.serve_received or not team.mobile(s) \
			or b.tip_drop or b.float_serve or not meet.is_finite() or not b.vel.is_finite() \
			or left < 0.26 or left > 0.65 or b.vel.y >= 0 or b.global_position.z * team.side < 0.8 \
			or depth < 0.95 or depth > 4.3 or width > 0.82 or team.gap(s.global_position,meet) > 1.7:
		return 0
	if left < 0.32 or width > 0.62 or depth > 3.35 or team.gap(s.global_position,meet) > 1.22:
		return 1
	return 2

# Keep actual native human picks and calls. Personal tempo belongs only
# to the local hitter. The setter, relief sets and back-row calls stay manual/high.
func choose(team, r, me: Player, hitter: Player, aim: Vector3, left: float, level: int, half_w: float, cx: float) -> void:
	if pass_id == r.ball.strike_seq: return
	reset()
	if not is_instance_valid(hitter) or hitter == me or not team.roles.has(hitter) \
			or me != team.setter or not me.is_bot or not team.setter_has_ball(r) or not r.serve_received: return
	var personal := hitter == local and not hitter.is_bot
	if not personal and (level < 2 or not hitter.is_bot): return
	var rear: bool = team.back_by == me and team.back_target == hitter and team.back_pass == r.ball.strike_seq
	if not rear and not team.front(hitter): return
	if not aim.is_finite() or aim.z * team.side < 0.2: return
	by = me
	pass_id = r.ball.strike_seq
	quality = pass_grade(team,r,left,half_w,cx)
	target = hitter
	point = aim
	lane = team.back_lane if rear else team.bases[hitter]
	play = ("d" if lane == 2 else "pipe") if rear else ("middle" if lane == 3 else ("left" if lane == 4 else "right"))
	if personal:
		if not rear and preference != Preference.HIGH and quality:
			_personal(team,r,half_w,cx,level)
		return
	if not quality or team.caller != null: return
	if rear:
		if level == 3 and quality == 2: _mask(team,half_w,cx,true)
		return
	if not team.mobile(hitter): return
	if level == 3 and quality == 2 and _combination(team,r,half_w,cx): return
	if hitter == team.middle:
		if quality == 2 and team.quick_ready(half_w,cx):
			_middle(team,r,level,half_w,cx)
	elif lane == 2 or lane == 4:
		_wing(team,r,level,half_w,cx)
	if level == 3 and quality == 2 and not decoy and pace != "quick" and _since_tip >= 4 and team.front(me):
		tip = _hole(team,r,half_w,cx)

# Re-read the block on release. Only trade an ordinary front-row set
# for a layered attack if there is an actual quick threat in front, a
# blocker to occupy, and a legal, reachable runner behind that threat.
func _combination(team, r, half_w: float, cx: float) -> bool:
	if not team.back_enabled or _last_play in ["pipe","d"] or not team.middle.is_bot: return false
	var mb: Player = team.middle
	if not team.quick_ready(half_w,cx) or not team.mobile(mb) or not mb.grounded(): return false
	if not team._last_hitter or not team.front(team._last_hitter): return false
	var block: float = team._opening(r,mb.global_position.x,3)
	if block > 1.8: return false
	var original: float = team._opening(r,team._attack_x(target,half_w,cx),3)
	if target != mb and original > 1.75 and team._last_hitter != target: return false
	var runner: Player
	var best := original - (1.0 if target == team._last_hitter or target == mb else 0.35)
	for q: Player in [team.bases.find_key(6),team.opposite]:
		if not q or not q.is_bot or team.front(q) or not team.mobile(q) or q.in_front_zone(): continue
		var dest: Vector3 = team.rear_point(team.rear_lane(q),half_w,cx)
		var offset := absf(dest.x-mb.global_position.x)
		var run: float = team.gap(q.global_position,dest)
		var span: float = team.gap(team._meeting,dest)
		if offset > 2.85 or run > 3.8 or span > half_w or span < 1.8: continue
		var value: float = team._rear_opening(r,dest,half_w,cx,3) - offset*0.12 - run*0.08
		if value <= best: continue
		runner = q
		best = value
	if not runner: return false
	var previous := target
	var original_aim := point
	target = runner
	point = team.rear_point(team.rear_lane(runner),half_w,cx)
	if not _mask(team,half_w,cx,true):
		target = previous
		point = original_aim
		return false
	lane = team.rear_lane(runner)
	play = "d" if lane == 2 else "pipe"
	team._begin_back(r,by,runner,lane,half_w,cx)
	return true

func _personal(team, r, half_w: float, cx: float, level: int) -> void:
	if not team.mobile(target) or target.global_position.y > 0.35: return
	# Only an explicit front-row quick request opts into a first-tempo ball.
	# A normal set, automatic choice or a different hitter keeps the old arc.
	if team._called_by == by and quality == 2:
		var route := called_lane(team,target,half_w,cx)
		if not route.is_empty():
			play = route
			pace = "quick"
			player_quick = true
			var x: float = team._meeting.x+MIDDLE_OFFSETS[route]*team.side
			point = Vector3(clampf(target.global_position.x,x-0.4,x+0.4),0,1.85*team.side)
			return
	var side: int = team.side
	var spot := Vector3(team._attack_x(target,half_w,cx),0,1.85 * side)
	var run: float = team.gap(target.global_position,spot)
	var span: float = team.gap(team._meeting,spot)
	var wide := lane != 3
	# Keep the familiar X destination. A retreat beyond the sideline or a
	# late switch takes priority over the speed preference.
	if run > (3.65 if wide else 2.55) or span > 1.23 * half_w: return
	if wide and absf(target.global_position.x - spot.x) > 2.6: return
	var fast := quality == 2 and run <= (2.85 if wide else 1.65) and span <= (8.9 if wide else 3.85)
	if wide and span < 2.6: fast = false
	if preference == Preference.AUTO:
		var space: float = team._opening(r,spot.x,level)
		if run > 3.15: return
		fast = fast and run <= 2.35 and space > 0.85
	elif preference == Preference.FLAT and not fast:
		return
	point = spot
	if preference == Preference.HALF or not fast:
		pace = "half"
	else:
		pace = "flat" if wide else "quick"

func middle_request(team, p: Player) -> bool:
	return preference == Preference.FLAT and p == local and p == team.middle and team.caller == p \
			and team.front(p) and team.mobile(p)

# Use the caller's run rather than a second hotkey. A player who waits on
# the floor gets the original set to the lane chosen at commitment.
func called_lane(team, p: Player, half_w: float, cx: float) -> String:
	if not middle_request(team,p) or not p.grounded(): return ""
	return _middle_lane(team,p,half_w,cx)

func _middle_lane(team, p: Player, half_w: float, cx: float) -> String:
	var meet: Vector3 = team._meeting
	var pos := p.global_position
	var offset: float = (pos.x-meet.x)*team.side
	if not meet.is_finite() or absf(offset) < 0.95 or pos.z*team.side < 1.05: return ""
	var route := "back" if offset > 0.0 else ("shoot" if offset < -2.65 else "near")
	var dx: float = MIDDLE_OFFSETS[route]
	var dest := Vector3(meet.x+dx*team.side,0,1.85*team.side)
	if team.gap(dest,pos) > 1.25 or absf(dest.x-cx) > half_w*0.56 \
			or team.gap(dest,team.setter.global_position) > 4.4 or _crowded(team,p,dest,team.setter,1.25): return ""
	return route

func player_takeoff(r, p: Player) -> void:
	if player_quick and target == p and local == p and takeoff < 0 and setting(r,by):
		takeoff = Engine.get_physics_frames()

# The three quick routes are different meeting points relative to S.
# Use the lane the MB actually reached after making room for the setter.
func _middle(team, r, level: int, half_w: float, cx: float) -> void:
	var meet: Vector3 = team._meeting
	var side: int = team.side
	var best := -INF
	for option: String in MIDDLE_OFFSETS:
		var dx: float = MIDDLE_OFFSETS[option]
		var dest := Vector3(meet.x + side * dx,0,1.78 * side)
		var run: float = team.gap(target.global_position,dest)
		if absf(dest.x - cx) > half_w * 0.52 or run > 2.25 or team.gap(by.global_position,dest) > 4.25: continue
		if target.global_position.y > 0.35 or (target.global_position.x - meet.x) * side * signf(dx) < -0.35: continue
		if _crowded(team, target, dest, by, 1.55): continue
		var value: float = team._opening(r,dest.x,level) * 0.87 - run * 0.57
		if _last_play == option: value -= 0.6
		if option == "near": value += 0.24
		if value > best:
			best = value
			point = dest
			play = option
			pace = "quick"

func _wing(team, r, level: int, half_w: float, cx: float) -> void:
	var side: int = team.side
	var pin := Vector3(cx + side * half_w * (0.745 if lane == 2 else -0.745),0,side * 1.9)
	var run: float = team.gap(target.global_position,pin)
	var span: float = team.gap(team._meeting,pin)
	if not target.grounded() or run > 3.6 or span > 1.25 * half_w or span < 2.65: return
	if _crowded(team,target,pin,by,1.65): return
	var opening: float = team._opening(r,pin.x,level)
	# Leave enough high balls for a genuine sprint, especially after a
	# deep retreat. A wing already in stride can beat a closing block.
	if level == 3 and quality == 2 and lane == 4 and _last_play != "tandem" \
			and opening < 2.45 and run < 3.35 and _mask(team,half_w,cx,false):
		return
	if quality == 2 and opening >= 0.8 and run < 3.05 and span <= 9.1 and _last_pace != "flat" \
			and (level == 3 or (opening > 1.35 and run < 2.4)):
		point = pin
		pace = "flat"
	elif run < 2.8 and opening > 0.55 and _last_pace != "half":
		point = pin
		pace = "half"

static func _crowded(team, hitter: Player, dest: Vector3, ignore: Player, radius: float) -> bool:
	for q: Player in team.players:
		if q == hitter or q == ignore or q.sitting or q.vacant: continue
		if team.gap(q.global_position,dest) < radius: return true
	return false

# A delayed OH runs behind a first-tempo middle. On a pipe/D, MB holds
# the first line and the runner stays behind the attack line. No fake jumps
# on a human call, by a human middle or through the setter's approach.
func _mask(team, half_w: float, cx: float, rear: bool) -> bool:
	var mb: Player = team.middle
	var side: int = team.side
	if not mb.is_bot or not team.mobile(mb) or not mb.grounded() or mb.stamina_locked \
			or team._passer == mb or not target.is_bot or not team.mobile(target): return false
	if mb.global_position.z * side < 0.65 or mb.global_position.z * side > 3.3: return false
	var dest := Vector3(clampf(mb.global_position.x,cx-half_w*0.47,cx+half_w*0.47),0,1.42*side)
	if not rear:
		if (mb.global_position.x-cx) * side > 0.25 or (team._meeting.x-cx) * side < -0.35: return false
		dest.x = cx - half_w * side * 0.31
	if team.gap(mb.global_position,dest) > 1.8 or team.gap(by.global_position,dest) < 1.8 \
			or team.gap(team._meeting,dest) < 1.85 or team.gap(team._meeting,dest) > 4.25 \
			or _crowded(team,mb,dest,by,1.85): return false
	if rear:
		if absf(dest.x-point.x) > half_w * 0.46 or team.gap(mb.global_position,point) < 3.45: return false
	else:
		var behind := Vector3(cx - side * half_w * 0.52,0,side * 2.96)
		if team.gap(target.global_position,behind) > 3.1 or team.gap(mb.global_position,behind) < 2.1 \
				or _crowded(team,target,behind,mb,1.8): return false
		point = behind
		play = "tandem"
		pace = "half"
	decoy = mb
	screen = dest
	return true

# A front-row jump setter can take a second-contact tip only into a visible
# hole. Check the crossing point as well as the open court behind it.
func _hole(team, r, half_w: float, cx: float) -> Vector3:
	var side: int = team.side
	var meet: Vector3 = team._meeting
	if meet.z * side > 2.65 or by.global_position.z * side > 2.85: return Vector3.INF
	var best := 2.72
	var result := Vector3.INF
	for x in [-0.62,-0.31,0.0,0.31,0.62]:
		var dest := Vector3(cx + x * half_w * side,0,-side * 4.35)
		if absf(dest.x - meet.x) > 4.35: continue
		var cross := lerpf(meet.x,dest.x,absf(meet.z) / (absf(meet.z)+4.35))
		if team._opening(r,cross,3) < 1.5: continue
		var value := 5.0
		for q: Player in r.players:
			if q.team_side == side or not team.mobile(q): continue
			var pos := q.global_position + q.velocity.limit_length(6.0) * 0.24
			value = minf(value,team.gap(pos,dest))
		value -= absf(dest.x - meet.x) * 0.13
		if value > best:
			result = dest
			best = value
	return result

func launched_tip(team) -> void:
	play = "tip"
	pace = "tip"
	point = tip
	_since_tip = 0
	if team.attack_event.is_valid():
		team.attack_event.call("second side=%d stage=takeoff" % team.side)

# Only adjust an actual same-side SET by this CPU, after native aim and the
# optional passing stat. Preserve lateral error and solve the ballistic arc
# at attack height. No extra hit, no global physics or player stat changes.
func release(team, r, p: Player) -> void:
	var b: Ball = r.ball
	if pass_id < 0 or set_id >= 0 or by != p or not p.is_bot or not r.live or r.touch_side != team.side \
			or r.touch_count != 2 or r.last_toucher != by or b.strike_seq == pass_id: return
	if play == "tip":
		if team.attack_event.is_valid() and r.last_touch_kind == Player.TouchKind.SPIKE and b.vel.z * team.side < 0:
			team.attack_event.call("second side=%d stage=hit" % team.side)
		reset()
		return
	if r.last_touch_kind != Player.TouchKind.SET or not is_instance_valid(target): return
	set_id = b.strike_seq
	release_frame = Engine.get_physics_frames()
	_since_tip += 1
	if pace != "high" and not _shape(team,b):
		if pace != "quick" or b.vel.y > 9.5: pace = "high"
		if play == "tandem":
			decoy = null
			play = "left"
	var eta: float = quick_time if quick_time > 0.0 else r.bots[by]._time_to_height(b,RELEASE_HEIGHT)
	if is_finite(eta) and eta > 0.0:
		_attack_at = b.global_position + b.vel*eta
		_attack_at.y = 0.0
	# An off-target ball can turn a feint into an emergency dig.
	if decoy and (not _attack_at.is_finite() or team.gap(_attack_at,point) > 1.8 \
			or team.gap(_attack_at,target.global_position) > 4.5):
		decoy = null
	_last_play = play
	_last_pace = pace
	if team.attack_event.is_valid():
		team.attack_event.call("route side=%d play=%s pace=%s grade=%d role=%s mask=%s" % [
			team.side,play,pace,quality,team.roles[target],decoy != null])
		if quick_time > 0.0:
			team.attack_event.call("%s side=%d play=%s lead=%d flight=%d" % [
				"player_quick" if player_quick else "first",team.side,play,release_frame-takeoff,
				roundi(quick_time*Engine.physics_ticks_per_second)])

func _shape(team, b: Ball) -> bool:
	if b.tip_drop or not is_zero_approx(b.curve) or not b.vel.is_finite() or b.vel.y <= 0.0 \
			or not team.mobile(target) or b.global_position.z * team.side < 0.7: return false
	var pos := b.global_position
	var g: float = Ball.PHYS.gravity
	var quick := pace == "quick"
	var time := HALF_TIME if pace == "half" else (QUICK_TIME if quick else FLAT_TIME)
	# Check a real takeoff before rejecting an airborne recipient. The caller
	# keeps control of movement, jump, aim, charge and swing throughout.
	if quick and takeoff >= 0 and (player_quick or (target.is_bot and release_frame > takeoff)) \
			and _feed_jump(team,b): return true
	if not target.is_bot:
		var reach := 2.1 if quick else (3.4 if pace == "flat" else 4.1)
		if team.gap(target.global_position,point) > reach or target.global_position.y > 0.45: return false
	elif team.gap(target.global_position,point) > (2.85 if quick else 3.95):
		return false
	var disc := b.vel.y*b.vel.y + 2.0*g*(pos.y - RELEASE_HEIGHT)
	if disc < 0 and not quick: return false
	var native := (b.vel.y + sqrt(maxf(disc,0.0))) / g
	var miss := pos + b.vel * native - point
	miss.y = 0.0
	if miss.length() > 2.0 or time < 0.1: return false
	var end := point + miss
	if absf(end.x-b.court_center_x) > b.court_half_w-0.25 or end.z * team.side < 0.85: return false
	var v := (end-pos) / time
	v.y = (RELEASE_HEIGHT-pos.y) / time + 0.5*g*time
	if not v.is_finite() or v.y < 0 or v.y >= g*time or Vector2(v.x,v.z).length() > 10.2: return false
	b.vel = v
	return true

func flight_time(route := play) -> float:
	if player_quick and takeoff >= 0 and release_frame >= takeoff:
		# Give the hitter a consistent interval from jump to swing. An earlier
		# takeoff gets a quicker feed. Never chase a player already descending.
		var age := float(release_frame - takeoff) / Engine.physics_ticks_per_second
		return clampf(0.45 - age,0.32 if route == "shoot" else 0.30,0.42)
	return SHOOT_TIME if route == "shoot" else CLOSE_TIME

func remaining_flight() -> float:
	var elapsed := float(Engine.get_physics_frames() - release_frame) / Engine.physics_ticks_per_second
	return maxf(0.0,quick_time-elapsed)

# Meet a rising middle. A first-tempo ball can be hit before its apex.
# The point where the ball would come back down is not the attack point.
func _feed_jump(team, b: Ball) -> bool:
	if target != team.middle or not team.front(target) or target.grounded() or target.velocity.y < 3.0 \
			or target.global_position.y < 0.12 or quality != 2: return false
	var pos := b.global_position
	var body := target.global_position
	var vel := target.velocity
	var route := play
	var anchor := point
	# One more step can turn a close front quick into a shoot, or vice versa.
	# Recheck the same legal lanes at release. Keep the original aim for
	# measuring the setter's error and never switch across the setter.
	if player_quick and play in ["near","shoot"] and team.gap(body,point) > 1.25:
		var last := _middle_lane(team,target,b.court_half_w,b.court_center_x)
		if last != play and last in ["near","shoot"]:
			route = last
			anchor.x = team._meeting.x + MIDDLE_OFFSETS[last]*team.side
	var window := flight_time(route)
	var end := body + Vector3(vel.x,0.0,vel.z)*window
	end.z -= 0.16*team.side
	if team.gap(pos,end) > 4.85: return false
	if route != play or team.gap(end,point) > 1.55:
		# The caller may be braking on the last step. Allow a small amount
		# of airborne drift from a reachable position, never a sprint through
		# the setter, a switch to the other side or a chase into traffic.
		var direction := 1.0 if play == "back" else -1.0
		if not player_quick or team.gap(body,anchor) > 1.55 or team.gap(body,end) > 1.05 \
				or (end.x-pos.x)*team.side*direction < 0.75 or absf(end.z-anchor.z) > 1.0 \
				or _crowded(team,target,end,by,1.0): return false
	# Retain the lateral miss in the setter's original launch direction.
	var axis := Vector2(b.vel.x,b.vel.z).normalized()
	var delta := Vector2(point.x - pos.x, point.z - pos.z)
	if axis.dot(delta) <= 0.0: return false
	var miss := axis*axis.dot(delta) - delta
	if miss.length() > 0.85: return false
	end.x += miss.x
	end.z += miss.y
	# Use the actual takeoff (including stamina and the optional role stat).
	# These are the rising phase and hand offset, not a change to jump height.
	end.y = body.y + vel.y*window - 0.5*RISE_GRAVITY*window*window + 1.73
	var v := (end - pos) / window
	v.y += 0.5*Ball.PHYS.gravity*window
	if not v.is_finite() or end.y < 3.05 or v.y <= 0.0 or end.z*team.side < 0.8 \
			or absf(end.x-b.court_center_x) > b.court_half_w-0.25: return false
	b.vel = v
	play = route
	point = anchor
	quick_time = window
	return true

func observe(team, r) -> void:
	if pass_id < 0: return
	if not r.live or not r.serve_done or r.touch_side != team.side:
		reset()
		return
	if setting(r,by):
		if team.organizer(r) != by: reset()
		return
	if flying(r):
		if decoy and (not team.mobile(decoy) or not team.mobile(target)): decoy = null
		if decoy and not screen_airborne and decoy.global_position.y > 0.32:
			screen_airborne = true
			if team.attack_event.is_valid():
				team.attack_event.call("screen side=%d play=%s stage=jump" % [team.side,play])
		return
	reset()

func receiver(team, r, landing: Vector3, eta: float) -> Player:
	if not flying(r) or not team.mobile(target) or not landing.is_finite(): return null
	if not team.front(target) or (target == team.outside and not target.is_bot): return null
	if quick_time > 0.0 and remaining_flight() > 0.0 and not target.grounded(): return target
	if pace == "high" and not decoy:
		# A well placed high ball belongs to the planned hitter too.
		# Let the closest teammate save a broken play or a changed set.
		if quality < 2 or not _attack_at.is_finite() or team.gap(_attack_at,point) > 1.6: return null
		if absf(_attack_at.x-team._attack_x(target,r.ball.court_half_w,r.ball.court_center_x)) > 1.6 \
				or _attack_at.z * team.side < 1.05 or team.gap(target.global_position,_attack_at) > 3.8: return null
	if team.gap(landing,point) > 2.55 or team.gap(target.global_position,landing) > 2.25 + 6.1 * maxf(eta,0.0):
		return null
	return target
