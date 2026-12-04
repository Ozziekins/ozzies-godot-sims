# The gossip desk: start rumours, tune the city, watch the spread.
# Hide it with H for projecting.
class_name GossipUI
extends CanvasLayer

const SLIDERS := [
	# key, label, min, max, step, lore (tooltip)
	["pigeons", "Pigeons", 10, 120, 1, "How many pigeons live in the city."],
	["chatty", "Chattiness", 0.2, 3.0, 0.1, "How often a spreading pigeon tells someone. Like the transmission rate in an epidemic."],
	["mutation", "Mishearing", 0.0, 1.0, 0.05, "Chance each retelling changes the story. 1 = every pigeon gets it wrong."],
	["drama", "Love of drama", 0.0, 2.0, 0.1, "How much juicier versions win arguments. High drama selects for chaos, like natural selection for stories."],
	["boredom", "Boredom", 0.0, 1.0, 0.05, "Chance a spreader gives up when told \"old news\". This is the Daley–Kendall stifling rule."],
	["forget", "Memory (s)", 10.0, 180.0, 5.0, "How long bored pigeons remember before they can be told again."],
	["flight", "Wanderlust", 0.0, 4.0, 0.1, "How often pigeons fly across town, carrying gossip to new neighbourhoods."],
	["warp", "Time warp", 0.25, 4.0, 0.25, "Speed everything up."],
]

const IGN_C := Color(0.6, 0.6, 0.7)
const SPR_C := Color(1.0, 0.45, 0.75)
const BOR_C := Color(0.65, 0.55, 1.0)

var main: Node
var chart: Control
var top_label: RichTextLabel
var entry: LineEdit
var value_labels := {}
var sliders := {}
var panel: PanelContainer
var coo_button: Button
var body_font: Font


func setup(m: Node) -> void:
	main = m
	layer = 10
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	body_font = sys
	var theme := Theme.new()
	theme.default_font = body_font
	theme.default_font_size = 13

	panel = PanelContainer.new()
	panel.theme = theme
	panel.position = Vector2(14, 14)
	panel.custom_minimum_size = Vector2(310, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.03, 0.09, 0.9)
	box.border_color = Color(1.0, 0.6, 0.85, 0.3)
	box.set_border_width_all(1)
	box.set_corner_radius_all(14)
	box.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)

	var title := Label.new()
	title.text = "Gossip Pigeons"
	var fancy := SystemFont.new()
	fancy.font_names = PackedStringArray(["Marker Felt", "Chalkboard SE"])
	title.add_theme_font_override("font", fancy)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.92))
	v.add_child(title)
	v.add_child(_label("start a rumour · watch the city get it wrong", 11, Color(0.75, 0.7, 0.85)))

	var row := HBoxContainer.new()
	entry = LineEdit.new()
	entry.placeholder_text = "Linda bought a boat"
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.text_submitted.connect(func(_t: String) -> void: _coo())
	row.add_child(entry)
	var coo := Button.new()
	coo_button = coo
	coo.text = "Coo it!"
	coo.focus_mode = Control.FOCUS_NONE
	coo.pressed.connect(_coo)
	row.add_child(coo)
	var rnd := Button.new()
	rnd.text = "🎲"
	rnd.tooltip_text = "a random rumour"
	rnd.focus_mode = Control.FOCUS_NONE
	rnd.pressed.connect(func() -> void:
		main.start_rumour(Rumours.PRESETS[randi() % Rumours.PRESETS.size()], main.selected))
	row.add_child(rnd)
	v.add_child(row)

	for s in SLIDERS:
		v.add_child(_slider_row(s))

	chart = Control.new()
	chart.custom_minimum_size = Vector2(282, 96)
	chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.draw.connect(_draw_chart)
	v.add_child(chart)

	top_label = RichTextLabel.new()
	top_label.bbcode_enabled = true
	top_label.fit_content = true
	top_label.scroll_active = false
	top_label.custom_minimum_size = Vector2(282, 0)
	top_label.add_theme_font_size_override("normal_font_size", 12)
	top_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top_label)

	v.add_child(_label("click a pigeon: who said what · space · R · H hide · F · M · [ ]", 10, Color(0.65, 0.6, 0.72)))


func _coo() -> void:
	var t := entry.text.strip_edges()
	if t == "":
		t = entry.placeholder_text
	main.start_rumour(t, main.selected)
	entry.text = ""
	entry.release_focus()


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
	var name_label := _label(s[1], 12, Color(0.88, 0.85, 0.95))
	name_label.custom_minimum_size = Vector2(104, 0)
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
	var val := _label("", 12, Color(0.85, 0.82, 0.9))
	val.custom_minimum_size = Vector2(36, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	value_labels[key] = val
	sliders[key] = slider
	_show_value(key, slider.value)
	slider.value_changed.connect(func(x: float) -> void:
		main.settings[key] = x
		_show_value(key, x))
	return row


func _show_value(key: String, x: float) -> void:
	var l: Label = value_labels[key]
	if key in ["pigeons", "forget"]:
		l.text = "%d" % int(x)
	elif key == "warp":
		l.text = "%sx" % str(snappedf(x, 0.01))
	else:
		l.text = "%.2f" % x


func refresh() -> void:
	chart.queue_redraw()
	var tops: Array = main.top_versions(4)
	var s := "[color=#bfb3d9]top versions right now:[/color]\n"
	for v in tops:
		var c := Color.from_hsv(v.hue, 0.5, 1.0).to_html(false)
		s += "[color=#%s]● %d[/color]  %s\n" % [c, v.holders, _esc(v.text)]
	if not tops.is_empty():
		var top = tops[0]
		var ago := "the original!" if top.gen == 0 else ("1 retelling ago" if top.gen == 1 else "%d retellings ago" % top.gen)
		s += "[color=#8f86a3]original: \"%s\" · %s[/color]" % [_esc(top.root.text), ago]
	top_label.text = s


func _esc(t: String) -> String:
	return t.replace("[", "(").replace("]", ")")


func _draw_chart() -> void:
	var w := chart.size.x
	var hh := chart.size.y
	var f := body_font
	chart.draw_string(f, Vector2(0, 11), "who knows?", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.7, 0.85))
	chart.draw_string(f, Vector2(72, 11), "haven't heard", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, IGN_C)
	chart.draw_string(f, Vector2(154, 11), "spreading", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, SPR_C)
	chart.draw_string(f, Vector2(214, 11), "bored", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, BOR_C)
	var top := 18.0
	var gh := hh - top - 2.0
	chart.draw_rect(Rect2(0, top, w, gh), Color(1, 1, 1, 0.04))
	var hist: Array = main.history
	if hist.size() < 2:
		return
	var mx := 1.0
	for c in hist:
		mx = maxf(mx, c.x + c.y + c.z)
	var dx := w / 239.0
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	var d := PackedVector2Array()
	for i in hist.size():
		var c: Vector3i = hist[i]
		var x := i * dx
		a.append(Vector2(x, top + gh - c.x / mx * gh))
		b.append(Vector2(x, top + gh - c.y / mx * gh))
		d.append(Vector2(x, top + gh - c.z / mx * gh))
	chart.draw_polyline(a, IGN_C, 1.5, true)
	chart.draw_polyline(d, BOR_C, 1.5, true)
	chart.draw_polyline(b, SPR_C, 2.0, true)
