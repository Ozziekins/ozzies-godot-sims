# The garden grimoire: familiar sliders, live genetics charts and help.
# Hide it with H for projecting.
class_name GardenUI
extends CanvasLayer

const SLIDERS := [
	# key, label, min, max, step, lore (tooltip)
	["bee", "Bees", 0, 30, 1,
		"Bees see blue, violet and ultraviolet but not red. They pick saturated blue-violet flowers, so more bees push the garden toward violet."],
	["moth", "Moths", 0, 30, 1,
		"Moths come out at dusk and find flowers mostly by scent: a fragrant flower can be smelled from far away. Up close they pick pale blooms that catch the moonlight, and moonflowers most of all."],
	["hummingbird", "Hummingbirds", 0, 30, 1,
		"Hummingbirds see red well and need lots of energy: they choose red, nectar-rich, tube-shaped (pointy) flowers."],
	["beetle", "Beetles", 0, 30, 1,
		"Beetles fly at night and follow their noses: they want strongly scented, open bowl-shaped (round) flowers in pale or dull colours. Some of the oldest pollinators, they were visiting flowers before bees existed."],
	["mutation", "Mutation", 0.0, 0.3, 0.01,
		"Chance that each gene copies slightly wrong when pollen or an egg is made. This is the raw material of evolution."],
	["wild", "Wild seeds /min", 0.0, 30.0, 0.5,
		"Seeds blowing in from outside the garden (gene flow). They bring fresh variety, but they dilute what your familiars selected."],
	["life", "Flower life (s)", 15.0, 120.0, 1.0,
		"How long a flower lives. Glow, nectar and scent are costly, so flashy flowers live shorter lives."],
	["warp", "Time warp", 0.25, 6.0, 0.25,
		"Speed up the seasons. Evolution takes generations."],
	["day", "Day length (s)", 0, 240, 5,
		"Seconds for one day and night. Bees and hummingbirds work by day; moths come out at dusk, beetles and fireflies at night.\nKeep it near a flower's lifetime, so every flower meets both shifts. Much longer and flowers live and die inside a single day or night.\n0 turns the clock off: endless night with everyone out."],
]

const BEE_C := Color(1.0, 0.82, 0.35)
const MOTH_C := Color(0.85, 0.8, 1.0)
const HUM_C := Color(0.4, 1.0, 0.7)
const GLOW_C := Color(1.0, 0.75, 0.4)
const NECTAR_C := Color(1.0, 0.5, 0.7)
const MOON_C := Color(0.8, 0.9, 1.0)
const BEETLE_C := Color(1.0, 0.68, 0.42)
const SCENT_C := Color(0.88, 0.72, 1.0)

var main: Node
var panel: PanelContainer
var chart: Control
var stats_label: Label
var value_labels := {}
var sliders := {}
var last_stats := {}
var body_font: Font
var title_font: Font


func setup(m: Node) -> void:
	main = m
	layer = 10
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	body_font = sys
	var fancy := SystemFont.new()
	fancy.font_names = PackedStringArray(["Snell Roundhand", "Zapfino", "Avenir Next"])
	fancy.font_weight = 700
	title_font = fancy

	var theme := Theme.new()
	theme.default_font = body_font
	theme.default_font_size = 13

	panel = PanelContainer.new()
	panel.theme = theme
	panel.position = Vector2(14, 14)
	panel.custom_minimum_size = Vector2(300, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.03, 0.09, 0.88)
	box.border_color = Color(0.85, 0.75, 1.0, 0.3)
	box.set_border_width_all(1)
	box.set_corner_radius_all(14)
	box.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)

	var title := Label.new()
	title.text = "Familiar Garden"
	title.add_theme_font_override("font", title_font)
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.95))
	v.add_child(title)
	var sub := _label("summon familiars · watch flowers evolve", 11, Color(0.75, 0.7, 0.85))
	v.add_child(sub)

	for s in SLIDERS:
		v.add_child(_slider_row(s))
	var sky := CheckButton.new()
	sky.text = "Daylight colours"
	sky.tooltip_text = "Off (wall mode): the ground stays black, for the projector.\nOn: the ground lights up with the sun, a soft meadow by day."
	sky.button_pressed = float(main.settings.daylight) > 0.5
	sky.focus_mode = Control.FOCUS_NONE
	sky.add_theme_font_size_override("font_size", 12)
	sky.toggled.connect(func(on: bool) -> void: main.settings.daylight = 1.0 if on else 0.0)
	v.add_child(sky)

	chart = Control.new()
	chart.custom_minimum_size = Vector2(272, 190)
	chart.draw.connect(_draw_chart)
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(chart)

	stats_label = _label("", 12, Color(0.9, 0.88, 0.95))
	v.add_child(stats_label)

	var help := _label("click flower: genome · shift+click: cross-pollinate\nright-click: sow a wild seed · space · R · H hide · F · M · [ ]", 10, Color(0.65, 0.6, 0.72))
	v.add_child(help)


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
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var name_label := _label(s[1], 12, _key_color(key))
	name_label.custom_minimum_size = Vector2(108, 0)
	name_label.tooltip_text = s[5]
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = s[2]
	slider.max_value = s[3]
	slider.step = s[4]
	slider.value = main.settings[key]
	slider.custom_minimum_size = Vector2(120, 0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	slider.tooltip_text = s[5]
	row.add_child(slider)
	var val := _label("", 12, Color(0.85, 0.82, 0.9))
	val.custom_minimum_size = Vector2(38, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	value_labels[key] = val
	sliders[key] = slider
	_show_value(key, slider.value)
	slider.value_changed.connect(func(x: float) -> void:
		main.settings[key] = x
		_show_value(key, x))
	return row


func _key_color(key: String) -> Color:
	match key:
		"bee":
			return BEE_C
		"moth":
			return MOTH_C
		"hummingbird":
			return HUM_C
		"beetle":
			return BEETLE_C
	return Color(0.85, 0.82, 0.9)


func _show_value(key: String, x: float) -> void:
	var l: Label = value_labels[key]
	if key == "day" and x <= 0.0:
		l.text = "off"
	elif key in ["bee", "moth", "hummingbird", "beetle", "life", "day"]:
		l.text = "%d" % int(x)
	elif key == "warp":
		l.text = "%sx" % str(snappedf(x, 0.01))
	else:
		l.text = "%.2f" % x


func refresh_stats(s: Dictionary) -> void:
	last_stats = s
	if stats_label == null:
		return
	var out := []
	for k in ["bee", "hummingbird", "moth", "beetle"]:
		var c: int = s.familiars[k]
		if c > 0:
			out.append("%d %s" % [c, {"bee": "bees", "hummingbird": "hummingbirds", "moth": "moths", "beetle": "beetles"}[k]])
	var clock := "%s · %s" % [s.part, ", ".join(out) if not out.is_empty() else "nobody about"]
	stats_label.text = "%s\n%d flowers · avg generation %.1f (max %d)\nmoon allele m: %.0f%% · moonflowers %.0f%% (Hardy–Weinberg q² %.0f%%)\nmoonflowers bloomed so far: %d" % [
		clock, s.n, s.gen, s.max_gen, s.q * 100.0, s.moon_frac * 100.0, s.hw * 100.0, s.bloomed]
	chart.queue_redraw()


func _hsv(h: float, s: float, v: float) -> Color:
	return Color.from_hsv(h, s, v)


func _draw_chart() -> void:
	var w := chart.size.x
	var f := body_font

	# 1) The colour spectrum of the garden right now
	chart.draw_string(f, Vector2(0, 12), "colour spectrum", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.7, 0.85))
	var top := 18.0
	var hh := 50.0
	if not last_stats.is_empty():
		var hues: PackedFloat32Array = last_stats.hues
		var mx := 1.0
		for x in hues:
			mx = maxf(mx, x)
		var bw := w / 24.0
		for i in 24:
			var bar := hues[i] / mx * hh
			chart.draw_rect(Rect2(i * bw + 1, top + hh - bar, bw - 2, bar), _hsv((i + 0.5) / 24.0, 0.75, 0.95))
			chart.draw_rect(Rect2(i * bw + 1, top + hh + 2, bw - 2, 3), _hsv((i + 0.5) / 24.0, 0.75, 0.6))
		# where each familiar's favourite colour sits
		chart.draw_string(f, Vector2(0.7 * w - 8, top + hh + 16), "bee", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, BEE_C)
		chart.draw_string(f, Vector2(2, top + hh + 16), "hum", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, HUM_C)

	# 2) Trait trends over time
	var t0 := top + hh + 30.0
	chart.draw_string(f, Vector2(0, t0), "over time:", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.7, 0.85))
	chart.draw_string(f, Vector2(58, t0), "glow", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GLOW_C)
	chart.draw_string(f, Vector2(88, t0), "nectar", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, NECTAR_C)
	chart.draw_string(f, Vector2(128, t0), "scent", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SCENT_C)
	chart.draw_string(f, Vector2(164, t0), "moon m", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MOON_C)
	chart.draw_string(f, Vector2(214, t0), "violet", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.55, 1.0))
	var gt := t0 + 6.0
	var gh := chart.size.y - gt - 2.0
	chart.draw_rect(Rect2(0, gt, w, gh), Color(1, 1, 1, 0.04))
	var hist: Array = main.history
	if hist.size() < 2:
		return
	var dx := w / 239.0
	var lines := {"glow": PackedVector2Array(), "nectar": PackedVector2Array(), "scent": PackedVector2Array(), "q": PackedVector2Array(), "violet": PackedVector2Array()}
	for i in hist.size():
		var s: Dictionary = hist[i]
		var x := i * dx
		lines.glow.append(Vector2(x, gt + gh - s.glow * gh))
		lines.nectar.append(Vector2(x, gt + gh - s.nectar * gh))
		lines.scent.append(Vector2(x, gt + gh - s.get("scent", 0.0) * gh))
		lines.q.append(Vector2(x, gt + gh - s.q * gh))
		var hues: PackedFloat32Array = s.hues
		var tot := 0.0
		var vio := 0.0
		for j in 24:
			tot += hues[j]
			if j >= 15 and j <= 18:
				vio += hues[j]
		lines.violet.append(Vector2(x, gt + gh - (vio / maxf(tot, 0.001)) * gh))
	chart.draw_polyline(lines.glow, GLOW_C, 1.5, true)
	chart.draw_polyline(lines.nectar, NECTAR_C, 1.5, true)
	chart.draw_polyline(lines.scent, SCENT_C, 1.5, true)
	chart.draw_polyline(lines.violet, Color(0.7, 0.55, 1.0), 1.5, true)
	chart.draw_polyline(lines.q, MOON_C, 2.0, true)
