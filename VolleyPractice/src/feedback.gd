extends RefCounted
# Keep the registered filename for compatibility with existing installers.
# Only the set and its pre-contact court mark live here. No player observers.
# Horizontal offsets are from court centre, in the attacker's frame.
# For back rows "depth" starts at the attack line. All times are 60 Hz ticks.
const ROUTES := [
	[
		{"name":"高球",   "x":-4.64405, "depth":1.63766, "height":4.59213, "ticks":87},
		{"name":"半高球", "x":-4.85,    "depth":1.60,    "height":4.52,    "ticks":69},
		{"name":"平拉开", "x":-5.65,    "depth":1.45,    "height":4.42,    "ticks":48},
	],
	[
		{"name":"高球",   "x":0.0,   "depth":1.75, "height":4.55, "ticks":82},
		{"name":"半高球", "x":0.0,   "depth":1.60, "height":4.50, "ticks":62},
		{"name":"近体快", "x":0.30,  "depth":1.35, "height":4.10, "ticks":38},
		{"name":"短平快", "x":-1.90, "depth":1.45, "height":4.25, "ticks":44},
		{"name":"背快",   "x":2.10,  "depth":1.35, "height":4.12, "ticks":39},
		{"name":"背飞",   "x":4.10,  "depth":1.50, "height":4.40, "ticks":53},
	],
	[
		{"name":"背高球", "x":4.65, "depth":1.65, "height":4.56, "ticks":82},
		{"name":"背半高", "x":4.85, "depth":1.60, "height":4.50, "ticks":64},
		{"name":"背平快", "x":5.50, "depth":1.45, "height":4.30, "ticks":44},
	],
	[
		{"name":"高球",   "x":0.0, "depth":1.35, "height":4.55, "ticks":80},
		{"name":"平快球", "x":0.0, "depth":0.85, "height":4.46, "ticks":56},
	],
	[
		{"name":"高球",   "x":4.20, "depth":1.35, "height":4.55, "ticks":80},
		{"name":"平快球", "x":4.45, "depth":0.85, "height":4.46, "ticks":56},
	],
]
var marker: MeshInstance3D
var pointer: MeshInstance3D

func plan(ball: Ball, side: float, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var lane: int = cfg.lane
	var route: Dictionary = ROUTES[lane][cfg.tempo]
	var x: float = route.x * ball.court_half_w / 7.6
	var z: float = route.depth
	if lane == 0 or lane == 2:
		x += signf(x) * (cfg.width - 1) * 0.85
	if lane >= 3:
		z += ball.court_half_l / 3.0
	else:
		z += [-0.50, 0.0, 0.85][cfg.depth]
	var noise: float = [0.0, 0.35, 1.0][cfg.spread]
	# Keep the front and back quick lanes on their own sides of the setter.
	var jitter := 0.35 if lane == 1 else 0.65
	x += rng.randf_range(-jitter, jitter) * noise
	z += rng.randf_range(-0.20, 0.40) * noise
	x = clampf(x, -ball.court_half_w + 0.45, ball.court_half_w - 0.45)
	var centre := ball.court_center_x
	var origin := Vector3(centre + 1.2 * side, 2.5, 1.5 * side)
	var contact := Vector3(centre + side * x, route.height, side * z)
	var flat := Vector3(contact.x - origin.x, 0, contact.z - origin.z)
	var ticks: int = route.ticks + roundi(rng.randf_range(-3, 3) * noise)
	# Respect the horizontal speed limit on the widest sets, and make
	# contact on the descending branch under the native discrete gravity.
	var gravity: float = Ball.PHYS.gravity
	var dy := contact.y - origin.y
	ticks = maxi(ticks, ceili(60.0 * maxf(flat.length() / 9.0, sqrt(2.0 * dy / gravity))) + 1)
	var t := ticks / 60.0
	var up := dy / t + 0.5 * gravity * (t + 1.0 / 60.0)
	return {"origin":origin, "contact":contact, "ticks":ticks, "up":up, "horizontal":flat / t, "side":side}

func mark(court: Node, contact: Vector3) -> void:
	if not is_instance_valid(marker):
		marker = MeshInstance3D.new()
		marker.name = "VolleyPracticeContact"
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.mesh = _ring()
		pointer = MeshInstance3D.new()
		pointer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pointer.mesh = _pointer()
		marker.add_child(pointer)
		court.add_child(marker)
	marker.position = Vector3(contact.x, 0.045, contact.z)
	pointer.show()
	marker.show()

func release() -> void:
	if is_instance_valid(pointer): pointer.hide()

func clear() -> void:
	if is_instance_valid(marker):
		marker.hide()
		marker.queue_free()
	marker = null
	pointer = null

# A small upright tip makes a foreshortened ring easier to find from
# the end line. Take it away as soon as the ball is in play.
func _pointer() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var outer := [Vector3(0, 0.25, 0), Vector3(-0.31, 0.78, 0), Vector3(0.31, 0.78, 0)]
	var inner := [Vector3(0, 0.39, 0), Vector3(-0.19, 0.71, 0), Vector3(0.19, 0.71, 0)]
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, paint)
	mesh.surface_set_color(Color("18263d").srgb_to_linear())
	for i in 3:
		var j := (i + 1) % 3
		for v in [inner[i], outer[i], outer[j], outer[j], inner[j], inner[i]]:
			mesh.surface_add_vertex(v)
	mesh.surface_set_color(Color("ffde16").srgb_to_linear())
	for v in inner: mesh.surface_add_vertex(v)
	mesh.surface_end()
	return mesh

# A dark border separates the mark from both the floor and the native hints.
# Neither mesh has a physics shape.
func _ring() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ink := Color("18263d").srgb_to_linear()
	var gold := Color("ffde16").srgb_to_linear()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, paint)
	var radii := [0.0, 0.095, 0.145, 0.32, 0.385, 0.57, 0.64]
	for k in [0, 1, 3, 4, 5]:
		mesh.surface_set_color(gold if k in [0, 4] else ink)
		var inner: float = radii[k]
		var outer: float = radii[k+1]
		for i in 48:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 48)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 48)
			mesh.surface_add_vertex(a * inner)
			mesh.surface_add_vertex(a * outer)
			mesh.surface_add_vertex(b * outer)
			if inner > 0:
				mesh.surface_add_vertex(a * inner)
				mesh.surface_add_vertex(b * outer)
				mesh.surface_add_vertex(b * inner)
	mesh.surface_end()
	return mesh
