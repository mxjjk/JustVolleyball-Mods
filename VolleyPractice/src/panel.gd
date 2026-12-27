extends Control
const INK := Color("0d1e30")
const MINT := Color("57e2c2")
const WHITE := Color("f5faff")
const SUB := Color("bbcfdf")
const options := {
	"mode": ["扣球", "接发球"],
	"lane": ["4 号位", "3 号位", "2 号位", "后三", "后二"],
	"tempo": [],
	"width": ["靠内", "标准", "拉开"],
	"depth": ["靠前", "标准", "靠后"],
	"zone": ["5 号位", "6 号位", "1 号位", "随机", "5/6 缝", "6/1 缝"],
	"style": ["大力跳发", "跳飘", "随机球种", "实战随机"],
	"serve_depth": ["标准", "偏短", "中深", "底线", "随机"],
	"spread": ["固定", "轻微变化", "实战变化"]
}
const HEAD := {
	"mode":"训练项目", "lane":"进攻位置", "tempo":"进攻球路",
	"width":"横向位置", "depth":"离网距离", "zone":"接球区域",
	"style":"发球方式", "serve_depth":"发球深浅", "spread":"来球变化"
}
var font: Font
var opened := false
var entry: Button
var info: Label
var mark: Button
var strip: HBoxContainer
var shade: ColorRect
var card: PanelContainer
var note: Label
var manual: Button
var continuous: Button
var stop: Button
var step: Button
var rows := {}
var choices := {}
var draft := {}
var ctl
var _styles := []

func _ready() -> void:
	ctl = get_parent()
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var fallback := SystemFont.new()
	fallback.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei"])
	font = fallback
	for bg in [Color("20384d"), MINT, Color("305168"), Color("8df0d9")]:
		_styles.append(_box(bg, 8, 8, 4))
	strip = HBoxContainer.new()
	add_child(strip)
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 6)
	entry = _button("专项训练    F6", 32)
	strip.add_child(entry)
	entry.pressed.connect(ctl.open_panel)
	_skin(entry, true)
	info = _hud(strip)
	shade = ColorRect.new()
	shade.color = Color("041324ac")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.hide()
	get_viewport().size_changed.connect(_fit)
	strip.resized.connect(_fit)
	status()

func _box(bg: Color, radius: int, x: int, y: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(radius)
	box.content_margin_left = x
	box.content_margin_right = x
	box.content_margin_top = y
	box.content_margin_bottom = y
	return box

func _label(parent: Node, value: String, px: int, color: Color) -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_override("font", font)
	item.add_theme_font_size_override("font_size", px)
	item.add_theme_color_override("font_color", color)
	parent.add_child(item)
	return item

func _hud(parent: Control) -> Label:
	var item := _label(parent, "", 16, WHITE)
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.add_theme_stylebox_override("normal", _box(Color("0d1e30da"), 8, 14, 5))
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return item

func _skin(btn: Button, on: bool) -> void:
	for state in ["normal", "pressed", "hover", "focus"]:
		var index := int(on) + (2 if state in ["pressed", "hover"] else 0)
		if state == "focus":
			var box := _box(Color.TRANSPARENT, 8, 8, 4)
			box.set_border_width_all(2)
			box.border_color = WHITE
			btn.add_theme_stylebox_override(state, box)
		else:
			btn.add_theme_stylebox_override(state, _styles[index])
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		btn.add_theme_color_override(key, INK if on else WHITE)

func _button(value: String, height := 36) -> Button:
	var b := Button.new()
	b.text = value
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.custom_minimum_size.y = height
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 16)
	_skin(b, false)
	return b

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	return row

func _build() -> void:
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(INK, 18, 24, 20))
	shade.add_child(card)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 592
	list.add_theme_constant_override("separation", 8)
	card.add_child(list)
	var title := _row(list)
	_label(title, "单人专项训练", 24, WHITE)
	_label(title, "   VolleyPractice    " + ctl.VERSION, 15, MINT).size_flags_horizontal = SIZE_EXPAND_FILL
	var cancel := _button("取消    Esc", 32)
	cancel.size_flags_horizontal = SIZE_SHRINK_END
	title.add_child(cancel)
	cancel.pressed.connect(ctl.close_panel)
	for key in options:
		var row := _row(list)
		rows[key] = row
		_label(row, HEAD[key], 16, SUB).custom_minimum_size.x = 88
		choices[key] = []
		var count: int = options[key].size()
		if key == "tempo":
			for routes in ctl.attack.ROUTES: count = maxi(count, routes.size())
		for i in count:
			var button := _button("" if key == "tempo" else options[key][i])
			row.add_child(button)
			choices[key].append(button)
			button.pressed.connect(_pick.bind(key, i))
	var interval := _row(list)
	rows.interval = interval
	_label(interval, "连续间隔", 16, SUB).custom_minimum_size.x = 88
	for i in [-1, 0, 1]:
		var key := _button(["−  1 秒", "", "＋  1 秒"][i + 1])
		interval.add_child(key)
		if i == 0:
			step = key
			step.tooltip_text = "恢复 5 秒间隔"
			step.pressed.connect(_default_interval)
			_skin(step, true)
		else:
			key.pressed.connect(_adjust.bind(i))
	var tip := _row(list)
	note = _label(tip, "", 15, SUB)
	note.size_flags_horizontal = SIZE_EXPAND_FILL
	note.custom_minimum_size.y = 32
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark = _button("", 32)
	mark.size_flags_horizontal = SIZE_SHRINK_END
	mark.custom_minimum_size.x = 104
	mark.pressed.connect(_toggle_mark)
	tip.add_child(mark)
	var buttons := _row(list)
	stop = _button("停止练习", 44)
	manual = _button("手动练习", 44)
	continuous = _button("连续喂球", 44)
	for key in [stop, manual, continuous]: buttons.add_child(key)
	_skin(manual, true)
	stop.pressed.connect(_stop)
	manual.pressed.connect(_apply.bind(false))
	continuous.pressed.connect(_apply.bind(true))

func _stop() -> void:
	ctl.close_panel()
	ctl.stop()

func _apply(automatic: bool) -> void:
	ctl.apply(draft, automatic)

func open(values: Dictionary) -> void:
	if not card: _build()
	draft = values.duplicate()
	opened = true
	strip.hide()
	shade.show()
	_refresh()
	manual.grab_focus()

func close() -> void:
	opened = false
	shade.hide()
	strip.show()
	status()

func _pick(key: String, index: int) -> void:
	if key == "lane" and draft.lane != index: draft.tempo = 0
	draft[key] = index
	_refresh()

func _adjust(delta: int) -> void:
	draft.interval = clampi(maxi(draft.interval, _minimum()) + delta, _minimum(), 15)
	_refresh()

func _minimum() -> int:
	return 5 if draft.mode == 1 else 3

func _default_interval() -> void:
	draft.interval = 5
	_refresh()

func _toggle_mark() -> void:
	draft.mark = 1 - draft.mark
	_refresh()

func _refresh() -> void:
	var spike: bool = draft.mode == 0
	var routes: Array = ctl.attack.ROUTES[draft.lane]
	rows.lane.visible = spike
	rows.tempo.visible = spike
	rows.width.visible = spike and draft.lane in [0, 2]
	rows.depth.visible = spike and draft.lane < 3
	var mixed: bool = not spike and draft.style == ctl.partner.MIXED
	rows.style.visible = not spike
	rows.zone.visible = not spike and not mixed
	rows.serve_depth.visible = not spike and not mixed
	rows.spread.visible = not mixed
	for key in options:
		for i in choices[key].size():
			var btn: Button = choices[key][i]
			if key == "tempo":
				btn.visible = i < routes.size()
				if not btn.visible: continue
				btn.text = routes[i].name
			_skin(btn, draft[key] == i)
	step.text = "%d 秒" % maxi(draft.interval, _minimum())
	stop.visible = ctl.running
	mark.visible = spike
	mark.text = "扣球点  " + ("开" if draft.mark else "关")
	_skin(mark, draft.mark == 1)
	if mixed:
		note.text = "每球随机变化发球方式、站位、深浅、方向和节奏。F4 重练同一球。"
	elif not spike:
		note.text = "F5 开始发球，观察对方抛球和起跳。F4 重练同一球。"
	elif not draft.mark:
		note.text = "F5 喂球，F4 重练。手动出球前有 1.5 秒准备时间。"
	elif draft.lane >= 3:
		note.text = "在进攻线后起跳。黄环标出预计触球位置。"
	else:
		note.text = "黄环标出预计触球位置，起跳时要留出前冲距离。"
	card.reset_size()
	_fit()
	_fit.call_deferred()

func _fit() -> void:
	if not is_instance_valid(strip): return
	var area := get_viewport_rect().size
	var k := clampf((area.x - 24) / maxf(1, strip.size.x), 0.45, 1.0)
	strip.scale = Vector2.ONE * k
	# Keep the toss visible at the top of the receiver's camera.
	var left := (area.x - strip.size.x * k) * 0.5
	if ctl.running and ctl.settings.mode == 1: left = 12.0
	strip.position = Vector2(left, 16).round()
	if not is_instance_valid(card): return
	var s := minf(1.0, minf((area.y-20)/card.size.y, (area.x-20)/card.size.x))
	card.scale = Vector2.ONE * s
	card.position = ((area - card.size * s) * 0.5).round()

func status() -> void:
	if opened: return
	var value := "F5 单球     F8 连续"
	if ctl.running:
		var cfg: Dictionary = ctl.settings
		var next := "F5 单球"
		if ctl.wait_ticks >= 0:
			next = "出球 %.1f 秒" % (ceilf(ctl.wait_ticks / 6.0) / 10.0)
		var lane: String = options.zone[cfg.zone] if cfg.mode == 1 else options.lane[cfg.lane]
		var tempo: String = options.style[cfg.style] if cfg.mode == 1 else ctl.attack.ROUTES[cfg.lane][cfg.tempo].name
		if cfg.mode == 1:
			if ctl.partner.active: next = "准备接发"
			elif ctl.wait_ticks > 0: next = "连续喂球"
		var replay := "    F4 重练" if ctl.feeds > 0 else ""
		value = "F9 %s    F10 %s      %s%s    F8 停止" % [lane, tempo, next, replay]
		if cfg.mode == 1 and cfg.style == ctl.partner.MIXED:
			value = "F10 实战随机      %s%s    F8 停止" % [next, replay]
	if info.text != value:
		info.text = value
		strip.reset_size()
		_fit()
