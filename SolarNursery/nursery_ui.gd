# The nursery's control panel, planet list, event log and on-screen planet labels.
# Hide it all with H for projecting.
class_name NurseryUI
extends CanvasLayer

const SLIDERS := [
	# key, label, min, max, step, lore (tooltip)
	["warp", "Time warp", 0.0, 6.0, 0.1,
		"How fast time runs. Real planet formation takes millions of years; the sim squeezes it into minutes by making growth far faster than real life."],
	["gas", "Gas left", 0.0, 1.0, 0.01,
		"How much gas the disc still has. It drains by itself as the star blows it away, but you can drag it back. No gas means no drag, no new planets and no more gas giants."],
	["gas_life", "Gas lifetime", 50.0, 3000.0, 50.0,
		"Years until the gas is mostly gone. Real discs last a few million years, which sets a deadline: gas giants must form before the gas runs out."],
	["drift", "Dust drift", 0.0, 30.0, 0.5,
		"Gas orbits a bit slower than dust, so grains feel a headwind and spiral inward. This sets how strong that is. Too fast and the dust falls into the star before planets can form (the real 'radial drift barrier')."],
	["zonal", "Gas ripples", 0.0, 0.3, 0.01,
		"Gentle ripples in the gas pressure. Dust slows down and piles up at each crest, making rings. The planets are born in those rings."],
	["turb", "Turbulence", 0.0, 4.0, 0.1,
		"Random stirring from the churning gas. It puffs the dust up and blurs the rings."],
	["infall", "Infall", 0.0, 1.0, 0.05,
		"Chance that an eaten or lost grain is replaced by fresh dust falling in at the outer edge. At 0 the disc can only run down."],
	["lum", "Star brightness", 0.2, 4.0, 0.05,
		"A brighter star pushes the frost line (blue ring) and the habitable zone (green band) outward. Beyond the frost line, ice triples the solid material, which is why giants form out there."],
	["exposure", "Exposure", 0.2, 3.0, 0.05, "Brings out faint dust."],
	["glow", "Glow", 0.0, 2.5, 0.05, "Bloom around the brightest regions."],
	["cam_drift", "Camera drift", 0.0, 4.0, 0.1, "How fast the camera circles. Drag to look around, scroll or pinch to zoom, T for a top-down view."],
]

var main: Node
var stats: Label
var planet_list: RichTextLabel
var event_log: Label
var sliders := {}
var value_labels := {}
var pause_button: Button
var labels: Control
var font: Font


func setup(m: Node) -> void:
	main = m
	layer = 10
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	font = sys
	var theme := Theme.new()
	theme.default_font = sys
	theme.default_font_size = 13

	labels = Control.new()
	labels.set_anchors_preset(Control.PRESET_FULL_RECT)
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.draw.connect(_draw_labels)
	add_child(labels)

	var panel := PanelContainer.new()
	panel.theme = theme
	panel.position = Vector2(14, 14)
	panel.custom_minimum_size = Vector2(300, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.03, 0.06, 0.86)
	box.border_color = Color(1.0, 0.75, 0.5, 0.3)
	box.set_border_width_all(1)
	box.set_corner_radius_all(14)
	box.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)

	var title := Label.new()
	title.text = "SOLAR SYSTEM NURSERY"
	var wide := SystemFont.new()
	wide.font_names = PackedStringArray(["Futura", "Avenir Next"])
	wide.font_weight = 600
	title.add_theme_font_override("font", wide)
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.72))
	v.add_child(title)
	v.add_child(_label("dust becomes rings · rings become planets", 11, Color(0.85, 0.72, 0.6)))

	for s in SLIDERS:
		v.add_child(_slider_row(s))

	var row := HBoxContainer.new()
	row.add_child(_label("Grains", 12, Color(0.95, 0.9, 0.85)))
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	for item in [["260 thousand", 512], ["1 million", 1024], ["4 million", 2048]]:
		opt.add_item(item[0], item[1])
	opt.select(opt.get_item_index(main.tex_w))
	opt.item_selected.connect(func(i: int) -> void: main.set_grain_count(opt.get_item_id(i)))
	row.add_child(opt)
	pause_button = Button.new()
	pause_button.text = "Pause"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(func() -> void: main.paused = not main.paused)
	row.add_child(pause_button)
	var restart := Button.new()
	restart.text = "New star"
	restart.focus_mode = Control.FOCUS_NONE
	restart.pressed.connect(func() -> void: main.restart())
	row.add_child(restart)
	v.add_child(row)

	stats = _label("", 12, Color(1.0, 0.95, 0.88))
	v.add_child(stats)

	planet_list = RichTextLabel.new()
	planet_list.bbcode_enabled = true
	planet_list.fit_content = true
	planet_list.scroll_active = false
	planet_list.custom_minimum_size = Vector2(272, 0)
	planet_list.add_theme_font_size_override("normal_font_size", 12)
	planet_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(planet_list)

	event_log = _label("", 11, Color(0.75, 0.72, 0.8))
	event_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_log.custom_minimum_size = Vector2(272, 0)
	v.add_child(event_log)

	v.add_child(_label("double-click the disc: plant a planet seed · T top view\ndrag · scroll/pinch · space · R · H hide · F · M · [ ]", 10, Color(0.65, 0.6, 0.62)))


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _slider_row(s: Array) -> Control:
	var key: String = s[0]
	var row := HBoxContainer.new()
	row.tooltip_text = s[5]
	var name_label := _label(s[1], 12, Color(0.95, 0.9, 0.85))
	name_label.custom_minimum_size = Vector2(100, 0)
	name_label.tooltip_text = s[5]
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = s[2]
	slider.max_value = s[3]
	slider.step = s[4]
	slider.value = main.settings[key]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = s[5]
	row.add_child(slider)
	var val := _label("", 12, Color(0.9, 0.85, 0.8))
	val.custom_minimum_size = Vector2(40, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	sliders[key] = slider
	value_labels[key] = val
	_show_value(key, slider.value)
	slider.value_changed.connect(func(x: float) -> void:
		main.settings[key] = x
		_show_value(key, x))
	return row


func _show_value(key: String, x: float) -> void:
	var l: Label = value_labels[key]
	l.text = "%d yr" % int(x) if key == "gas_life" else "%.2f" % x


## The gas drains by itself, so keep its slider in step (without re-triggering it)
func sync_sliders() -> void:
	if sliders.has("gas"):
		(sliders["gas"] as HSlider).set_value_no_signal(main.settings.gas)
		_show_value("gas", main.settings.gas)


static func mass_text(mass: float) -> String:
	var earths := mass / 3.0e-6
	if earths >= 60.0:
		return "%.1f Jupiters" % (mass / 9.5e-4)
	if earths >= 10.0:
		return "%.0f Earths" % earths
	return "%.1f Earths" % earths


func refresh() -> void:
	sync_sliders()
	pause_button.text = "Play" if main.paused else "Pause"
	var alive: Array = []
	for p in main.planets:
		if p.alive:
			alive.append(p)
	alive.sort_custom(func(a, b) -> bool: return a.a < b.a)
	stats.text = "%s years · %d planet%s · gas %d%% · %d fps" % [main._years_text(), alive.size(),
		"" if alive.size() == 1 else "s", int(round(float(main.settings.gas) * 100.0)), Engine.get_frames_per_second()]
	var s := ""
	for p in alive:
		var c := "7dffa8" if p.kind_id == 3 else ("ffd9a0" if p.kind_id == 1 else ("9fd4ff" if p.kind_id == 2 else "e6e0ea"))
		s += "[color=#%s]%s[/color]  %.1f AU · %s · %s\n" % [c, p.letter, p.a, mass_text(p.mass), p.kind]
	if alive.is_empty():
		s = "[color=#9a94a8]no planets yet: watch for a bright ring[/color]\n"
	planet_list.text = s.strip_edges()
	event_log.text = "\n".join(PackedStringArray(main.events))
	labels.queue_redraw()


func _process(_delta: float) -> void:
	if visible:
		labels.queue_redraw()


func _draw_labels() -> void:
	var cam: Camera3D = main.camera
	var inv := labels.get_viewport().get_stretch_transform().affine_inverse()
	for p in main.planets:
		if not p.alive or cam.is_position_behind(p.pos):
			continue
		var at: Vector2 = inv * cam.unproject_position(p.pos)
		var col := Color(0.5, 1.0, 0.66) if p.kind_id == 3 else Color(1, 1, 1, 0.85)
		labels.draw_string(font, at + Vector2(9, -7), p.letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
	# the two landmarks
	var frost: float = main.frost_line()
	var f_at: Vector2 = inv * cam.unproject_position(Vector3(frost, 0, 0).rotated(Vector3.UP, main.yaw + 0.6))
	labels.draw_string(font, f_at + Vector2(6, 4), "frost line", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.6, 0.88, 1.0, 0.7))
	var hz := 1.17 * sqrt(float(main.settings.lum))
	var h_at: Vector2 = inv * cam.unproject_position(Vector3(hz, 0, 0).rotated(Vector3.UP, main.yaw - 0.9))
	labels.draw_string(font, h_at + Vector2(-34, 4), "water zone", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.5, 1.0, 0.66, 0.7))
