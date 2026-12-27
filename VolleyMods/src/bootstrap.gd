extends CanvasLayer
# The settings entry stays available even when both gameplay autoloads are off.
const VERSION := "1.0.0"
const PCK_SHA := [
	"5427b9905694aeba0b0130c7756696ff00553082b1804aac4c4ec790806de27d",
	"a41d15091196fe3ca73cdd326afe62b3caffb3fb693f04c6058b82c92442b62e",
]
const MENU := "res://game/ui/menu.gd"
const INK := Color("202e47")
const MUTED := Color("56677f")
const BLUE := Color("286cf1")
const GOLD := Color("ffd345")
const NAMES := {"FixedSetter":["6v6 战术增强","VolleyTactics"], "VolleyPractice":["单人专项训练","VolleyPractice"]}
var registry
var menu: Node
var entry: Button
var overlay: ColorRect
var options := {}
var save_button: Button
var status: Label
var _font: Font
var _focus: Control
var _prior_mode := Node.PROCESS_MODE_INHERIT
var _dialog: PanelContainer
var _form: PanelContainer
var _badge: Control
var _wait := 0

class Glyph extends Control:
	var kind := "grid"
	var marked := false
	var tint := BLUE
	func _draw() -> void:
		var p := size * 0.5
		if kind == "grid":
			for i in 4:
				var c := p+Vector2(-5.5 if i%2==0 else 5.5, -5.5 if i<2 else 5.5)
				draw_rect(Rect2(c-Vector2(4.3,4.3),Vector2(8.6,8.6)),GOLD if i==1 else BLUE)
		elif kind == "check":
			var style := StyleBoxFlat.new()
			style.set_corner_radius_all(6)
			style.bg_color = tint if marked else Color.WHITE
			style.set_border_width_all(2)
			style.border_color = tint if marked else Color("93a6c2")
			draw_style_box(style,Rect2(p-Vector2(13,13),Vector2(26,26)))
			if marked:
				draw_polyline(PackedVector2Array([p+Vector2(-7,0),p+Vector2(-2,5),p+Vector2(7,-5)]),Color.WHITE,3,true)
		elif kind == "reload":
			draw_arc(p,10,-PI*0.25,PI*1.52,40,tint,2.6,true)
			draw_colored_polygon(PackedVector2Array([p+Vector2(-3,-15),p+Vector2(6,-10),p+Vector2(-3,-5)]),tint)
		elif kind == "dot":
			draw_circle(p,4.5,tint,true,-1,true)
		elif kind == "FixedSetter":
			for a in [0.0,TAU/3,2*TAU/3]:
				var v := Vector2.from_angle(a-0.4)
				draw_line(p,p+v*12,Color.WHITE,2.2,true)
				draw_line(p+v*6,p+v*8+v.orthogonal()*9,Color.WHITE,2.2,true)
			draw_arc(p,12,0,TAU,48,Color.WHITE,2.4,true)
		else:
			for r in [5,12]: draw_arc(p,r,0,TAU,40,Color.WHITE,2.4,true)
			draw_line(p,p+Vector2(12,-12),Color.WHITE,2.6,true)

func _ready() -> void:
	layer = 94
	set_process(false)
	set_process_input(false)
	if FileAccess.get_sha256(OS.get_executable_path().get_basename()+".pck") not in PCK_SHA: return
	var script = load(get_script().resource_path.get_base_dir().path_join("registry.gd"))
	if not script or not script.can_instantiate(): return
	registry = script.new()
	get_tree().root.child_entered_tree.connect(_scene)
	for child in get_tree().root.get_children(): _scene(child)

func _scene(node: Node) -> void:
	if not node.get_script() or node.get_script().resource_path != MENU: return
	menu = node
	menu.tree_exiting.connect(_leave.bind(node), CONNECT_ONE_SHOT)
	_wait = 0
	set_process(true)

func _leave(node: Node) -> void:
	if node != menu: return
	_close()
	entry = null
	menu = null
	set_process(false)

func _home() -> bool:
	return is_instance_valid(menu) and not menu.is_queued_for_deletion() and is_instance_valid(menu.get("_home")) \
		and menu._home.is_visible_in_tree() and menu._visible_page() == menu._home

func _process(_delta: float) -> void:
	if not is_instance_valid(menu): return
	if not is_instance_valid(entry):
		_wait += 1
		if _wait > 180: set_process(false)
		if not is_instance_valid(menu.get("_home")) or not is_instance_valid(menu.get("_top_bar")): return
		_mount()
	entry.visible = _home()
	if not entry.visible and is_instance_valid(overlay): _close()

func _box(bg: Color, radius: int, border := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(width)
	style.set_content_margin_all(0)
	return style

func _button(text: String, size: Vector2, bg: Color, fg := INK) -> Button:
	var b := Button.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",_font)
	b.add_theme_font_size_override("font_size",18)
	for key in ["normal","hover","pressed","disabled","focus"]:
		var c: Color = bg
		if key == "hover": c = bg.lerp(BLUE,0.1)
		if key == "pressed": c = bg.darkened(0.09)
		if key == "disabled": c = Color("e5eaf1")
		var box := _box(c, 22, Color("d6e0f1"), 2 if bg == Color.WHITE else 0)
		if key == "focus": box = _box(Color.TRANSPARENT,22,BLUE,2)
		b.add_theme_stylebox_override(key,box)
		b.add_theme_color_override("font_"+key+"_color" if key != "normal" else "font_color",Color("8190a6") if key == "disabled" else fg)
	b.add_theme_constant_override("outline_size",0)
	return b

func _place(parent: Node, child: Control, x: float, y: float, w: float, h: float) -> void:
	parent.add_child(child)
	child.position = Vector2(x,y)
	child.size = Vector2(w,h)

func _glyph(parent: Control, kind: String, center: Vector2, tint := BLUE) -> Glyph:
	var g := Glyph.new()
	g.kind = kind
	g.tint = tint
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(parent,g,center.x-16,center.y-16,32,32)
	return g

func _label(parent: Node, text: String, px: int, color: Color, rect: Rect2, middle := false) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font",_font)
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if middle: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(parent,l,rect.position.x,rect.position.y,rect.size.x,rect.size.y)
	return l

func _mount() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","SimHei"])
	font.font_weight = 650
	_font = font
	entry = _button("",Vector2(152,46),Color.WHITE)
	entry.name = "ModSettings"
	entry.tooltip_text = "查看战术与练习 Mod 的加载状态"
	# Use the home page's canvas, below the native gear. Never add a tab
	# to the game's dynamically measured team bar or use a topmost HUD here.
	var host: Control = menu._home.get_parent()
	host.add_child(entry)
	entry.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	entry.offset_left = -180
	entry.offset_right = -28
	entry.offset_top = 118
	entry.offset_bottom = 164
	_glyph(entry,"grid",Vector2(28,23))
	_label(entry,"Mod 设置",19,INK,Rect2(43,0,96,46),true)
	registry.scan(get_tree().root)
	_badge = Panel.new()
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_stylebox_override("panel",_box(GOLD,16))
	_place(entry,_badge,41,51,111,33)
	_glyph(_badge,"reload",Vector2(21,17),INK)
	_label(_badge,"需重启",16,INK,Rect2(37,0,64,33),true)
	_badge.visible = registry.pending()
	entry.pressed.connect(_open)

func _card(width: int, height: int) -> PanelContainer:
	var card := PanelContainer.new()
	var style := _box(Color.WHITE,24,Color("dce5f2"),2)
	style.shadow_color = Color("05193530")
	style.shadow_size = 12
	style.shadow_offset = Vector2(0,6)
	card.add_theme_stylebox_override("panel",style)
	card.custom_minimum_size = Vector2(width,height)
	overlay.add_child(card)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -width * 0.5
	card.offset_top = -height * 0.5
	card.offset_right = width * 0.5
	card.offset_bottom = height * 0.5
	card.add_child(Control.new())
	return card

func _row(body: Control, id: String, y: float) -> void:
	var data: Dictionary = registry.rows[id]
	var b := _button("",Vector2(600,88),Color.WHITE)
	b.name = id
	b.toggle_mode = true
	b.button_pressed = data.enabled
	b.disabled = not data.editable
	b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
	var off := _box(Color("f5f7fb"),16,Color("e5eaf3"),2)
	var on := _box(Color("f0f6ff"),16,Color("dae7fc"),2)
	b.add_theme_stylebox_override("normal",off)
	b.add_theme_stylebox_override("disabled",off)
	b.add_theme_stylebox_override("pressed",on)
	for state in ["hover","hover_pressed"]: b.add_theme_stylebox_override(state,_box(Color("e8f1ff"),16,Color("a2c5ff"),2))
	b.add_theme_stylebox_override("focus",_box(Color.TRANSPARENT,16,BLUE,2))
	_place(body,b,28,y,600,88)
	options[id] = b
	var icon := Panel.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_theme_stylebox_override("panel",_box(BLUE if id=="FixedSetter" else Color("18b97b"),15))
	_place(b,icon,19,19,50,50)
	_glyph(icon,id,Vector2(25,25))
	var version := "" if data.version in ["","?"] else "  v"+str(data.version)
	_label(b,NAMES[id][0],21,INK,Rect2(85,12,250,34))
	_label(b,NAMES[id][1]+version,15,MUTED,Rect2(85,46,255,28)).name = "PackageVersion"
	var state := "已加载" if data.loaded else "未加载"
	var color := Color("06835a") if data.loaded else MUTED
	if not data.editable:
		state = "未安装" if data.version == "" and not data.present else "请检查安装"
		color = MUTED if state == "未安装" else Color("ac5511")
	elif data.present and not data.loaded:
		state = "加载异常"
		color = Color("ac5511")
	_glyph(b,"dot",Vector2(355,44),color)
	_label(b,state,17,color,Rect2(369,0,122,88))
	var mark := _glyph(b,"check",Vector2(533,44),BLUE if data.editable else Color("acbacd"))
	mark.marked = b.button_pressed
	b.toggled.connect(func(value):
		mark.marked = value
		mark.queue_redraw()
		_refresh()
	)

func _open() -> void:
	if not _home() or is_instance_valid(overlay) or not menu.can_process(): return
	registry.scan(get_tree().root)
	_focus = get_viewport().gui_get_focus_owner()
	_prior_mode = menu.process_mode
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	overlay = ColorRect.new()
	overlay.name = "ModSettingsOverlay"
	overlay.color = Color("0b1c3e93")
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(_outside)
	_form = _card(656,394)
	var body := _form.get_child(0) as Control
	_glyph(body,"grid",Vector2(44,44))
	_label(body,"Mod 设置",28,INK,Rect2(69,18,146,50))
	var own := _label(body,"VolleyMods  v"+VERSION,15,MUTED,Rect2(222,22,228,46))
	own.name = "ManagerVersion"
	var back := _button("返回  Esc",Vector2(112,39),Color("eef2f8"),MUTED)
	back.pressed.connect(_close)
	_place(body,back,516,24,112,39)
	_label(body,"Mod 名称",16,MUTED,Rect2(46,83,270,27))
	_label(body,"当前状态",16,MUTED,Rect2(355,83,133,27),true)
	_label(body,"下次启动",16,MUTED,Rect2(503,83,116,27),true)
	_row(body,"FixedSetter",119)
	_row(body,"VolleyPractice",217)
	status = _label(body,"",16,MUTED,Rect2(34,323,413,46))
	save_button = _button("保存设置",Vector2(154,48),GOLD)
	save_button.name = "Save"
	save_button.pressed.connect(_save)
	_place(body,save_button,474,323,154,48)
	_refresh()
	set_process_input(true)
	for b in options.values():
		if not b.disabled:
			b.grab_focus()
			return
	back.grab_focus()

func _refresh() -> void:
	var dirty := false
	for id in options:
		if options[id].button_pressed != registry.rows[id].enabled: dirty = true
	save_button.disabled = not dirty
	status.text = "勾选后，下次启动游戏时加载。"
	if registry.pending(): status.text = "设置已保存，重启游戏后生效。"
	if dirty: status.text = "保存后需重启游戏。"
	if registry.warning != "": status.text = registry.warning

func _save() -> void:
	if not _home() or not is_instance_valid(overlay) or not _form.visible or save_button.disabled: return
	var choices := {}
	for id in options: choices[id] = options[id].button_pressed
	var problem: String = registry.save(choices)
	if problem != "":
		status.text = problem
		status.add_theme_color_override("font_color",Color("a94327"))
		return
	registry.scan(get_tree().root)
	_badge.visible = registry.pending()
	if not _badge.visible:
		_close()
		return
	_form.hide()
	_dialog = _card(480,272)
	var body := _dialog.get_child(0) as Control
	var symbol := Panel.new()
	symbol.add_theme_stylebox_override("panel",_box(GOLD,22))
	_place(body,symbol,218,23,44,44)
	_glyph(symbol,"reload",Vector2(22,22),INK)
	_label(body,"已保存，重启后生效",25,INK,Rect2(12,75,456,45),true)
	_label(body,"请退出游戏，再从 Steam 启动。",17,MUTED,Rect2(10,121,460,34),true)
	var ok := _button("知道了",Vector2(192,46),GOLD)
	ok.name = "Dismiss"
	_place(body,ok,144,192,192,46)
	ok.pressed.connect(_close)
	ok.grab_focus()

func _outside(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_close()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	if not is_instance_valid(overlay): return
	set_process_input(false)
	overlay.hide()
	overlay.queue_free()
	overlay = null
	options.clear()
	if is_instance_valid(menu):
		menu.process_mode = _prior_mode
		if is_instance_valid(_focus) and _focus.is_visible_in_tree() and not menu.is_queued_for_deletion():
			_focus.grab_focus()
	_focus = null
