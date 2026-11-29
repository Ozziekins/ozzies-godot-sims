# Mission control: pick an encounter, tune the universe. Hide with H for projecting.
class_name GalaxyUI
extends CanvasLayer

const SLIDERS := [
	# key, label, min, max, step, lore (tooltip)
	["warp", "Time warp", 0.0, 5.0, 0.1,
		"How fast time runs. At 1x, each second is about 10 million years."],
	["dark", "Dark matter", 0.0, 1.5, 0.05,
		"The invisible halo each galaxy sits in. Real galaxies spin too fast for their visible stars to hold them together (Vera Rubin, 1970s). Turn this down and watch the outer stars fly away."],
	["spiral", "Spiral waves", 0.0, 3.0, 0.1,
		"Strength of the spiral density wave. Arms aren't fixed groups of stars: they're traffic jams that stars move through (Lin & Shu, 1964)."],
	["exposure", "Exposure", 0.2, 3.0, 0.05, "Like a telescope's exposure time: brings out faint outer stars."],
	["star_size", "Star size", 0.4, 2.5, 0.05, "How big each star is drawn."],
	["glow", "Glow", 0.0, 2.5, 0.05, "Bloom around the brightest regions."],
	["drift", "Camera drift", 0.0, 4.0, 0.1, "How fast the camera circles. Drag to look around, scroll or pinch to zoom."],
]

const LORE := {
	"spiral": "A calm spiral galaxy. Blue young stars and pink nebulae trace the arms; old golden stars fill the centre.",
	"whirlpool": "Like M51, the Whirlpool: a small companion swings past and its tides pull out two grand arms and a bridge.",
	"antennae": "Like the Antennae (NGC 4038/9): two spirals fall together, fling out long tidal tails, and merge.",
	"cartwheel": "Like the Cartwheel galaxy: a compact intruder punches through the disc and rings ripple outward.",
	"trio": "Three galaxies, no plan. Three-body gravity is chaotic: every run ends differently.",
}

var main: Node
var stats: Label
var lore: Label
var value_labels := {}
var scenario_buttons := {}
var pause_button: Button
var main_panel: PanelContainer
var sys_panel: PanelContainer
var sys_text: RichTextLabel


func setup(m: Node) -> void:
	main = m
	layer = 10
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	var theme := Theme.new()
	theme.default_font = sys
	theme.default_font_size = 13

	var panel := PanelContainer.new()
	panel.theme = theme
	panel.position = Vector2(14, 14)
	panel.custom_minimum_size = Vector2(300, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.03, 0.07, 0.86)
	box.border_color = Color(0.6, 0.7, 1.0, 0.3)
	box.set_border_width_all(1)
	box.set_corner_radius_all(14)
	box.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)
	main_panel = panel
	_build_system_panel(theme, box)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)

	var title := Label.new()
	title.text = "GALAXY COLLIDER"
	var wide := SystemFont.new()
	wide.font_names = PackedStringArray(["Futura", "Avenir Next"])
	wide.font_weight = 600
	title.add_theme_font_override("font", wide)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	v.add_child(title)
	v.add_child(_label("a million stars · real gravity · your move", 11, Color(0.65, 0.7, 0.9)))

	var grid := GridContainer.new()
	grid.columns = 2
	for key in main.SCENARIOS:
		var b := Button.new()
		b.text = "%d  %s" % [main.SCENARIOS.find(key) + 1, main.SCENARIO_NAMES[key]]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = LORE[key]
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func() -> void: main.load_scenario(key))
		grid.add_child(b)
		scenario_buttons[key] = b
	var dwarf := Button.new()
	dwarf.text = "D  Hurl a dark dwarf"
	dwarf.focus_mode = Control.FOCUS_NONE
	dwarf.tooltip_text = "Throw a small, dense clump of dark matter (no stars) through the scene. It glows violet so you can follow it."
	dwarf.add_theme_font_size_override("font_size", 12)
	dwarf.pressed.connect(func() -> void: main.hurl_dwarf())
	grid.add_child(dwarf)
	var dive := Button.new()
	dive.text = "V  Dive into a star"
	dive.focus_mode = Control.FOCUS_NONE
	dive.tooltip_text = "Fly into the galaxy and visit one star's planets. Or double-click anywhere on a galaxy to dive there."
	dive.add_theme_font_size_override("font_size", 12)
	dive.pressed.connect(func() -> void: main.dive_random())
	grid.add_child(dive)
	v.add_child(grid)

	lore = _label("", 11, Color(0.8, 0.82, 0.95))
	lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore.custom_minimum_size = Vector2(272, 44)
	v.add_child(lore)

	for s in SLIDERS:
		v.add_child(_slider_row(s))

	var row := HBoxContainer.new()
	row.add_child(_label("Stars", 12, Color(0.88, 0.88, 0.97)))
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	for item in [["260 thousand", 512], ["1 million", 1024], ["4 million", 2048]]:
		opt.add_item(item[0], item[1])
	opt.select(opt.get_item_index(main.tex_w))
	opt.item_selected.connect(func(i: int) -> void: main.set_star_count(opt.get_item_id(i)))
	row.add_child(opt)
	pause_button = Button.new()
	pause_button.text = "Pause"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(func() -> void: main.paused = not main.paused)
	row.add_child(pause_button)
	var restart := Button.new()
	restart.text = "Restart"
	restart.focus_mode = Control.FOCUS_NONE
	restart.pressed.connect(func() -> void: main.load_scenario(main.scenario))
	row.add_child(restart)
	v.add_child(row)

	stats = _label("", 12, Color(0.9, 0.92, 1.0))
	v.add_child(stats)
	v.add_child(_label("drag: look · scroll/pinch: zoom · space · R · H hide · F · M · [ ]", 10, Color(0.6, 0.62, 0.78)))


func _build_system_panel(theme: Theme, box: StyleBox) -> void:
	sys_panel = PanelContainer.new()
	sys_panel.theme = theme
	sys_panel.position = Vector2(14, 14)
	sys_panel.custom_minimum_size = Vector2(320, 0)
	sys_panel.add_theme_stylebox_override("panel", box)
	sys_panel.visible = false
	add_child(sys_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	sys_panel.add_child(v)
	sys_text = RichTextLabel.new()
	sys_text.bbcode_enabled = true
	sys_text.fit_content = true
	sys_text.scroll_active = false
	sys_text.custom_minimum_size = Vector2(292, 0)
	sys_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sys_text)
	var note := _label("An imagined system: the galaxy sim doesn't track planets. In the real Milky Way, though, most stars have them. Sizes and distances are squeezed to fit. The orbit timing is real: one Earth year takes 6 seconds at time warp 1.", 10, Color(0.62, 0.65, 0.8))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(292, 0)
	v.add_child(note)
	var row := HBoxContainer.new()
	var back := Button.new()
	back.text = "V  Back to the galaxy"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: main.leave_system())
	row.add_child(back)
	var again := Button.new()
	again.text = "Another star"
	again.focus_mode = Control.FOCUS_NONE
	again.tooltip_text = "Visit a different star without flying back out."
	again.pressed.connect(func() -> void:
		main.system.generate(randi())
		main.dist = main.system.outer_radius * 1.5 + 4.0
		sys_text.text = main.system.describe())
	row.add_child(again)
	v.add_child(row)


func on_mode(mode: String) -> void:
	main_panel.visible = mode != "system"
	sys_panel.visible = mode == "system"
	if mode == "system":
		sys_text.text = main.system.describe()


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
	var name_label := _label(s[1], 12, Color(0.88, 0.88, 0.97))
	name_label.custom_minimum_size = Vector2(96, 0)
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
	var val := _label("", 12, Color(0.8, 0.84, 0.95))
	val.custom_minimum_size = Vector2(40, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	value_labels[key] = val
	val.text = "%.2f" % slider.value
	slider.value_changed.connect(func(x: float) -> void:
		main.settings[key] = x
		val.text = "%.2f" % x)
	return row


func on_scenario(key: String) -> void:
	for k in scenario_buttons:
		scenario_buttons[k].button_pressed = k == key
	lore.text = LORE[key]


func refresh() -> void:
	pause_button.text = "Play" if main.paused else "Pause"
	var myr: float = main.sim_time * main.MYR_PER_UNIT
	var when := "%.0f million years" % myr if myr < 1000.0 else "%.2f billion years" % (myr / 1000.0)
	var gal := 0
	var dwarfs := 0
	for c in main.cores:
		if not c.alive:
			continue
		if c.dark:
			dwarfs += 1
		else:
			gal += 1
	var s := "%s elapsed\n%s stars · %d galax%s" % [when, _count(main.tex_w * main.tex_w), gal, "y" if gal == 1 else "ies"]
	if main.merged_count > 0:
		s += " · %d merger%s" % [main.merged_count, "" if main.merged_count == 1 else "s"]
	if dwarfs > 0:
		s += " · %d dark dwarf%s" % [dwarfs, "" if dwarfs == 1 else "s"]
	s += " · %d fps" % Engine.get_frames_per_second()
	stats.text = s


func _count(n: int) -> String:
	if n >= 1000000:
		return "%.1f million" % (n / 1000000.0)
	return "%d thousand" % (n / 1000)
