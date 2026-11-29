class_name Grimoire
extends PanelContainer
## The spellbook: every simulation knob as a live slider, built from Spells.

signal spell_changed(key: String, value: float)
signal choice_changed(key: String, index: int)
signal action_pressed(action: String)

const INK := Color(0.96, 0.89, 0.76)
const GOLD := Color(0.86, 0.69, 0.40)
const DIM := Color(0.68, 0.60, 0.70)
const BG := Color(0.06, 0.035, 0.09)

var _sliders := {}
var _tool_buttons: Array[Button] = []
var _options := {}
var _moon: MoonDial
var _moon_label: Label
var _status: Label
var _chart: PopulationChart
var _census_label: Label


func build(values: Dictionary, choices: Dictionary) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(BG, 0.94)
	sb.border_color = GOLD.darkened(0.3)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(14)
	add_theme_stylebox_override("panel", sb)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var title := _label("~ Grimoire of the Ring ~", GOLD, 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	# Moon
	var moon_row := HBoxContainer.new()
	moon_row.add_theme_constant_override("separation", 12)
	_moon = MoonDial.new()
	moon_row.add_child(_moon)
	var moon_text := VBoxContainer.new()
	moon_text.alignment = BoxContainer.ALIGNMENT_CENTER
	_moon_label = _label("Waxing Crescent", INK, 15)
	moon_text.add_child(_moon_label)
	_status = _label("", DIM, 12)
	moon_text.add_child(_status)
	moon_row.add_child(moon_text)
	box.add_child(moon_row)

	# Wand tools
	box.add_child(_label("Wand  (drag on the wall)", GOLD, 14))
	var tools := HBoxContainer.new()
	var group := ButtonGroup.new()
	for i in Spells.TOOLS.size():
		var b := _button("%d %s" % [i + 1, Spells.TOOLS[i]])
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = i == int(choices.get("tool", 0))
		b.pressed.connect(func(): choice_changed.emit("tool", i))
		tools.add_child(b)
		_tool_buttons.append(b)
	box.add_child(tools)

	# Palette + population
	box.add_child(_option_row("Palette", "palette", Spells.PALETTES.map(func(p): return p.name), int(choices.get("palette", 0))))
	box.add_child(_option_row("Population", "population",
		Spells.POPULATIONS.map(func(n): return "%dk tips (on reset)" % (n / 1000)), int(choices.get("population", 2))))

	# Actions
	var actions := HFlowContainer.new()
	for pair in [["Reset Ring", "reset"], ["Pause", "pause"], ["Pop Out", "popout"],
			["Hide (H)", "hide"], ["Snapshot", "snapshot"], ["Defaults", "defaults"],
			["Summon Moths", "summon_moths"], ["Summon Frog", "summon_frog"], ["Clear Creatures", "clear_creatures"]]:
		var b := _button(pair[0])
		var act: String = pair[1]
		b.pressed.connect(func(): action_pressed.emit(act))
		actions.add_child(b)
	box.add_child(actions)

	box.add_child(_label("Census  (each line scaled to its own peak)", GOLD, 14))
	_chart = PopulationChart.new()
	box.add_child(_chart)
	_census_label = _label("", INK, 13)
	box.add_child(_census_label)

	for section in Spells.SECTIONS:
		_add_section(box, section, values)

	var keys := _label("H hide  ·  F fullscreen  ·  M next screen\nG pop out  ·  Space pause  ·  R reset\nP snapshot  ·  1-4 wand  ·  right-drag = broom", DIM, 12)
	box.add_child(keys)


func set_values(values: Dictionary) -> void:
	for key in values:
		if _sliders.has(key):
			_sliders[key].value = values[key]


func set_tool(index: int) -> void:
	if index >= 0 and index < _tool_buttons.size():
		_tool_buttons[index].button_pressed = true


func set_moon(phase: float) -> void:
	_moon.phase = phase
	_moon.queue_redraw()
	const NAMES := ["New Moon", "Waxing Crescent", "First Quarter", "Waxing Gibbous",
		"Full Moon", "Waning Gibbous", "Last Quarter", "Waning Crescent"]
	_moon_label.text = NAMES[int(round(phase * 8.0)) % 8]


func record_census(mushrooms: int, moths: int, frogs: int) -> void:
	_chart.push(mushrooms, moths, frogs)
	_census_label.text = "Mushrooms %d   ·   Moths %d   ·   Frogs %d" % [mushrooms, moths, frogs]


func set_status(text: String) -> void:
	_status.text = text


# --- building blocks -----------------------------------------------------------

func _add_section(box: VBoxContainer, section: Dictionary, values: Dictionary) -> void:
	var header := _button("▾  " + section.title)
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_color_override("font_color", GOLD)
	header.add_theme_color_override("font_hover_color", GOLD.lightened(0.3))
	header.add_theme_font_size_override("font_size", 16)
	box.add_child(header)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 2)
	box.add_child(content)
	header.pressed.connect(func():
		content.visible = not content.visible
		header.text = ("▾  " if content.visible else "▸  ") + section.title)

	for spell in section.spells:
		content.add_child(_slider_row(spell, values.get(spell.key, spell.default)))


func _slider_row(spell: Dictionary, value: float) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	var name_label := _label(spell.name, INK, 14)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.tooltip_text = spell.lore
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	var value_label := _label("", DIM, 13)
	top.add_child(name_label)
	top.add_child(value_label)
	row.add_child(top)

	var s := HSlider.new()
	s.min_value = spell.min
	s.max_value = spell.max
	s.step = spell.step
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.tooltip_text = spell.lore
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var decimals := step_decimals(spell.step)
	value_label.text = String.num(value, decimals)
	var key: String = spell.key
	s.value_changed.connect(func(v: float):
		value_label.text = String.num(v, decimals)
		spell_changed.emit(key, v))
	row.add_child(s)
	_sliders[key] = s
	return row


func _option_row(text: String, key: String, items: Array, selected: int) -> Control:
	var row := HBoxContainer.new()
	var l := _label(text, INK, 14)
	l.custom_minimum_size.x = 90
	row.add_child(l)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		o.add_item(item)
	o.select(selected)
	o.item_selected.connect(func(i: int): choice_changed.emit(key, i))
	row.add_child(o)
	_options[key] = o
	return row


func _label(text: String, color: Color, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	return b


class MoonDial extends Control:
	var phase := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(58, 58)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.4
		draw_circle(c, r, Color(0.98, 0.95, 0.85))
		var off: float
		if phase < 0.5:
			off = -2.0 * r * (phase / 0.5)
		else:
			off = 2.0 * r * (1.0 - (phase - 0.5) / 0.5)
		draw_circle(c + Vector2(off, 0.0), r * 1.03, Color(0.06, 0.035, 0.09))
		draw_arc(c, r + 3.0, 0.0, TAU, 48, Color(0.86, 0.69, 0.40, 0.8), 1.5, true)


class PopulationChart extends Control:
	const KEEP := 240
	const COLORS := [Color(0.86, 0.69, 0.40), Color(0.85, 0.80, 1.0), Color(0.45, 0.85, 0.45)]
	var series := [[], [], []]

	func _init() -> void:
		custom_minimum_size = Vector2(0, 80)

	func push(a: int, b: int, c: int) -> void:
		var vals := [a, b, c]
		for i in 3:
			series[i].append(float(vals[i]))
			if series[i].size() > KEEP:
				series[i].pop_front()
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.08, 0.14, 0.9))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.86, 0.69, 0.40, 0.3), false, 1.0)
		for i in 3:
			var s: Array = series[i]
			if s.size() < 2:
				continue
			var peak: float = maxf(s.max(), 1.0)
			var pts := PackedVector2Array()
			for j in s.size():
				var x: float = size.x * (j + KEEP - s.size()) / float(KEEP - 1)
				pts.append(Vector2(x, size.y - 4.0 - (size.y - 8.0) * s[j] / peak))
			draw_polyline(pts, COLORS[i], 1.5, true)
