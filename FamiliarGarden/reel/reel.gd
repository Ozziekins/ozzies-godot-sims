# ============================================
#  Reel mode: a scripted, recorded vertical reel of the garden (1:39, 9:16).
#
#  The garden becomes a tall 720x1280 bed, laid out for a phone, and renders
#  at exactly 1080x1920. Record it with:
#    Godot --path . --resolution 540x960 --fixed-fps 30 -- --reel --reel-frames=DIR
#  then mix the sound log and encode with reel/tools (see the README).
#
#  The camera, time warp, squiggly circles, captions, stickers and sound
#  effects all follow the voice-over script in LINES. The voice itself is
#  recorded separately and laid on top (captions double as a teleprompter).
# ============================================
extends Node

const PINK := Color(1.0, 0.36, 0.68)
const HIGHLIGHT := Color(1.0, 0.66, 0.86)
const INK := Color(0.24, 0.07, 0.2)
const BLUSH := Color(1.0, 0.84, 0.92)
const LILAC := Color(0.88, 0.84, 1.0)
const BUTTER := Color(1.0, 0.94, 0.72)
const MINT := Color(0.8, 0.98, 0.9)
const SILVER := Color(0.88, 0.92, 1.0)
const VO_START := 0.4
const VW := 720.0                # the reel's layout size (a phone screen)
const VH := 1280.0
const RS := 1.5                  # rendered at 1.5x: 1080x1920
const CENTER := Vector2(360, 640)
const TOP := 150.0               # keep clear of Instagram's top bar

# Caption text (*words* = highlighted), seconds the line takes to say, pause after.
const LINES := [
	["I gave every flower in this garden real *DNA*.", 2.82, 0.15],
	["And then I let the *bugs* decide who gets to have babies.", 3.06, 0.35],
	["Every flower has *two copies* of seven genes. One from mum, one from dad.", 4.87, 0.15],
	["Colour, glow, nectar, petals. A whole little *genome*.", 4.09, 0.3],
	["And the pollinators are picky. *Scientifically* picky.", 3.33, 0.2],
	["Bees can't see red, but they see *ultraviolet*. So: blue and violet, always.", 5.21, 0.2],
	["Hummingbirds want *red* flowers, full of sugar.", 2.85, 0.2],
	["And moths go for the *pale, glowy* ones. Very night-shift energy.", 4.13, 0.3],
	["Now, my favourite gene. The *moon gene*.", 2.86, 0.15],
	["It's *recessive*, so a flower can carry it in secret and look totally normal.", 4.58, 0.2],
	["Cross two secret carriers, and *one in four* of their babies...", 3.66, 0.5],
	["is a *moonflower*.", 1.08, 0.8],
	["Mendel did this with peas in *1866*. I'm doing it with glowing flowers at midnight.", 5.46, 0.35],
	["Now the fun part. *Thirty moths*. Everyone else, go home.", 4.33, 0.45],
	["Moths love pale, glowy flowers, and nothing glows like a *moonflower*.", 4.31, 0.15],
	["So every generation, the garden gets a little more *silver*.", 3.49, 0.2],
	["That's *natural selection*. On fast forward.", 2.95, 0.5],
	["Now look at the *graphs*.", 1.47, 0.35],
	["The *moon allele* was rare for ages, then it shot up the moment the moths took over.", 4.42, 0.25],
	["*Glow* climbs with it, because glow is literally what moths are shopping for.", 4.24, 0.25],
	["And the *colour spectrum*? Basically empty. Moonflowers have no pigment at all.", 4.98, 0.3],
	["But turn *wild seeds* back on, and colour blows in from outside. That's *gene flow*.", 5.10, 0.5],
	["Flowers and pollinators have shaped each other for a *hundred million years*. I just gave them a cuter colour palette.", 6.28, 2.2],
]

var main: Node2D
var layer: CanvasLayer
var hud: Node2D
var sticker_root: Node2D
var top: Node2D
var t := 0.0
var starts: Array[float] = []
var chunks: Array = []          # [t0, t1, [[word, highlighted], ...]]
var cues: Array = []            # [time, order, Callable]
var cue_i := 0
var end_time := 0.0
var done := false

# camera (we set the canvas transform directly, so screen maths is exact)
var cam_pos := CENTER
var cam_z := 1.0
var cam_from_pos := CENTER
var cam_from_z := 1.0
var cam_target: Variant = CENTER          # a Vector2, or anything with .pos
var cam_offset := Vector2.ZERO
var cam_to_z := 1.0
var cam_t0 := -10.0
var cam_dur := 1.0

var warp_from := 1.0
var warp_to := 1.0
var warp_t0 := -10.0
var warp_dur := 1.0
var slides: Array = []          # slider animations
var ui_from_scale := 1.0
var ui_from_offset := Vector2.ZERO
var ui_to_scale := 1.0
var ui_to_offset := Vector2.ZERO
var ui_t0 := -10.0
var ui_dur := 1.0

var squiggles: Array = []
var stickers: Array = []
var players: Array[AudioStreamPlayer] = []
var sfx := {}
var rng := RandomNumberGenerator.new()

var font_cap: SystemFont
var font_pill: SystemFont
var font_title: SystemFont
var mat_white: ShaderMaterial
var mat_shadow: ShaderMaterial

# the cast, chosen as the reel goes
var hero = null
var bee = null
var hum = null
var moth = null
var carrier_a = null
var carrier_b = null
var seed_spots: Array[Vector2] = []
var babies: Array = []          # [flower, sprout time]
var moon_baby = null
var ff_on := false
var meter_on := false
var meter_val := 0.0
var meter_alpha := 0.0
var ff_alpha := 0.0
var title_t0 := -1.0
var stats := {}
var stop_at := -1.0
var holds: Array = []           # [familiar, flower, until]: keep sipping for the close-up
var frames_dir := ""            # --reel-frames=DIR: save 1920x1080 PNGs + a sound log
var frame_i := 0
var sound_log: Array = []


# --------------------------------------------
#  Setup
# --------------------------------------------
func setup(m: Node2D) -> void:
	main = m
	rng.seed = 5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--reel-stop="):
			stop_at = a.get_slice("=", 1).to_float()
		if a.begins_with("--reel-frames="):
			frames_dir = a.get_slice("=", 1)
	if frames_dir != "":
		DirAccess.make_dir_recursive_absolute(frames_dir)
		RenderingServer.frame_post_draw.connect(_save_frame)
	var s: Dictionary = main.settings
	s.bee = 12
	s.moth = 7
	s.hummingbird = 6
	s.warp = 1.0
	for key in main.ui.sliders:
		(main.ui.sliders[key] as HSlider).set_value_no_signal(s[key])
		main.ui._show_value(key, s[key])
	# start in a lively mid-season garden
	main.announce = false
	for i in 2400:
		main.step(1.0 / 60.0)
	main.particles.clear()
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	win.content_scale_size = Vector2i(int(VW * RS), int(VH * RS))
	main.ui.scale = Vector2(RS, RS)
	main.ui.panel.position = Vector2(14, TOP)

	layer = CanvasLayer.new()
	layer.layer = 20
	layer.scale = Vector2(RS, RS)
	add_child(layer)
	hud = Node2D.new()
	hud.draw.connect(_draw_hud)
	layer.add_child(hud)
	sticker_root = Node2D.new()
	layer.add_child(sticker_root)
	top = Node2D.new()
	top.draw.connect(_draw_top)
	layer.add_child(top)

	font_cap = _font(["Avenir Next"], 600)
	font_pill = _font(["Avenir Next"], 800)
	font_title = _font(["Snell Roundhand", "Zapfino"], 700)
	mat_white = _silhouette(Color.WHITE)
	mat_shadow = _silhouette(Color(0.05, 0.0, 0.08, 0.45))

	for n in ["pop", "boop", "whoosh", "scribble", "ffwd", "slowdown", "click", "chime", "sparkle", "ding"]:
		sfx[n] = load("res://reel/sfx/%s.wav" % n)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)

	_build_timeline()
	_build_cues()
	_process(0.0)   # run the opening cue before the first frame is drawn


func _font(names: Array, weight: int) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.multichannel_signed_distance_field = false
	f.oversampling = 2.0
	return f


func _silhouette(c: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform vec4 tint;
void fragment() { COLOR = vec4(tint.rgb, tint.a * texture(TEXTURE, UV).a * COLOR.a); }"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", c)
	return m


func _build_timeline() -> void:
	var cursor := VO_START
	for line in LINES:
		starts.append(cursor)
		var dur: float = line[1]
		# split into caption chunks of up to ~6 words, breaking after punctuation
		var words: Array = []
		var hl := false
		for w in (line[0] as String).split(" "):
			var stars := w.count("*")
			var on := hl or w.begins_with("*")
			if stars == 1:
				hl = w.begins_with("*")   # an opening star starts a highlight, a closing one ends it
			words.append([w.replace("*", ""), on])
		var groups: Array = []
		var cur: Array = []
		for i in words.size():
			cur.append(words[i])
			var wtxt: String = words[i][0]
			var left := words.size() - i - 1
			var punct := wtxt.ends_with(".") or wtxt.ends_with(",") or wtxt.ends_with(":")
			if left > 1 and (cur.size() >= 5 or (cur.size() >= 2 and punct)):
				groups.append(cur)
				cur = []
		if not cur.is_empty():
			if cur.size() == 1 and not groups.is_empty() and groups[-1].size() < 5:
				groups[-1].append_array(cur)
			else:
				groups.append(cur)
		var total := 0.0
		for g in groups:
			total += _chars(g)
		var c0 := cursor
		for gi in groups.size():
			var g: Array = groups[gi]
			var c1 := c0 + dur * _chars(g) / total
			if gi == groups.size() - 1:
				c1 = cursor + dur + minf(float(line[2]), 0.3)
			chunks.append([c0, c1, g])
			c0 = c1
		cursor += dur + float(line[2])
	end_time = cursor
	var info := []
	for i in starts.size():
		info.append("%d:%.2f" % [i + 1, starts[i]])
	print("REEL TIMELINE ", " ".join(info), " end:%.2f" % end_time)


func _chars(g: Array) -> float:
	var n := 0
	for w in g:
		n += (w[0] as String).length() + 1
	return float(n)


## Line i starts (1-based), plus seconds
func L(i: int, plus := 0.0) -> float:
	return starts[i - 1] + plus


func at(time: float, fn: Callable) -> void:
	cues.append([time, cues.size(), fn])


# --------------------------------------------
#  The script
# --------------------------------------------
func _build_cues() -> void:
	# 1 · hook: a close-up that pulls back to reveal the garden
	at(0.0, func() -> void:
		hero = _pick_hero()
		cam_pos = hero.pos + Vector2(40, 0)
		cam_z = 2.3
		cam_go(hero, 2.6, L(2) - 0.1, Vector2(40, 0)))
	at(L(1, 1.6), func() -> void: sticker("🧬", Vector2(560, 330), L(2, 1.0), {"size": 74, "rot": 0.14}))
	at(L(2, 0.0), func() -> void:
		play("whoosh")
		cam_go(CENTER, 1.0, 1.2))
	at(L(2, 1.3), func() -> void: sticker("the bugs run the dating app 💅", Vector2(360, 260), L(3, 0.3), {"pill": true, "fill": BLUSH, "rot": 0.05}))

	# 2 · the genome card
	at(L(3, 0.0), func() -> void:
		main.selected = hero
		play("pop")
		cam_fit(_card_frame(hero), 1.0, 2.1))
	at(L(3, 0.9), func() -> void: squiggle(_card_lines_rect(hero, 3, 9), L(5) - L(3, 0.9), 8.0))
	at(L(3, 2.7), func() -> void: sticker("diploid 🤓", _card_corner(hero, Vector2(-30, -6)), L(5, 0.1), {"pill": true, "fill": LILAC, "rot": 0.08, "size": 19}))
	at(L(4, 2.4), func() -> void: sticker("✨", _card_corner(hero, Vector2(-300, 0), true), L(5, 0.2), {"size": 52, "rot": -0.2}))

	# 3 · picky pollinators
	at(L(5, 0.0), func() -> void:
		main.selected = null
		play("whoosh")
		cam_go(CENTER, 1.15, 0.9))
	at(L(5, 1.4), func() -> void: sticker("🔬 scientifically picky", Vector2(360, 250), L(6, 0.4), {"pill": true, "fill": BUTTER, "rot": -0.04}))
	at(L(5, 0.5), func() -> void:
		bee = _pick_and_send("bee", 0.0)
		holds.append([bee, bee.target, L(7)]))
	at(L(6, 3.6), func() -> void:
		hum = _pick_and_send("hummingbird", 300.0)
		holds.append([hum, hum.target, L(8)]))
	at(L(5, 0.6), func() -> void:
		moth = _pick_and_send("moth", 0.0)
		holds.append([moth, moth.target, L(9)]))
	at(L(6, 0.0), func() -> void:
		cam_go(bee, 3.0, 0.9))
	at(L(6, 0.8), func() -> void: sticker("🐝", Vector2(560, 420), L(7, 0.05), {"size": 70, "rot": 0.12}))
	at(L(6, 1.0), func() -> void: squiggle(_familiar_rect(bee), 3.6, 6.0))
	at(L(6, 2.6), func() -> void: sticker("sees UV 👀", Vector2(200, 440), L(7, 0.05), {"pill": true, "fill": LILAC, "rot": -0.07}))
	at(L(7, 0.0), func() -> void:
		play("whoosh", -6.0)
		cam_go(hum.target if hum.target != null else hum, 2.7, 0.8))
	at(L(7, 1.1), func() -> void: squiggle(_familiar_rect(hum), 2.0, 6.0))
	at(L(7, 1.2), func() -> void: sticker("sugar rush 🍭", Vector2(500, 430), L(8, 0.05), {"pill": true, "fill": BLUSH, "rot": 0.06}))
	at(L(8, 0.0), func() -> void:
		play("whoosh", -6.0)
		cam_go(moth.target if moth.target != null else moth, 2.7, 0.8))
	at(L(8, 1.2), func() -> void: squiggle(_familiar_rect(moth), 2.8, 6.0))
	at(L(8, 0.9), func() -> void: sticker("🌙", Vector2(170, 430), L(9, 0.05), {"size": 66, "rot": -0.15}))
	at(L(8, 2.6), func() -> void: sticker("night-shift energy ✨", Vector2(470, 440), L(9, 0.05), {"pill": true, "fill": SILVER, "rot": 0.05}))

	# 4 · the moon gene, Mendel style
	at(L(9, 0.0), func() -> void:
		_pick_carriers()
		play("whoosh")
		cam_fit(_cross_frame(false), 1.1, 2.3))
	at(L(9, 1.3), func() -> void: sticker("🌕 the moon gene", Vector2(360, 250), L(10, 0.5), {"pill": true, "fill": SILVER, "rot": -0.03, "size": 24}))
	at(L(10, 0.15), func() -> void:
		main.selected = carrier_a
		play("pop")
		cam_fit(_cross_frame(true), 0.8, 2.1))
	at(L(10, 0.9), func() -> void: squiggle(_card_lines_rect(carrier_a, 2, 2), 3.4, 3.0))
	at(L(10, 2.5), func() -> void: sticker("🤫", _card_line_end(carrier_a, 2, Vector2(26, -26)), L(11, 0.7), {"size": 54, "rot": 0.15}))
	at(L(11, 0.1), func() -> void: squiggle(_flower_rect(carrier_a), 1.0, 4.0))
	at(L(11, 0.55), func() -> void: squiggle(_flower_rect(carrier_b), 1.0, 4.0))
	at(L(11, 1.2), func() -> void:
		main.selected = null
		_dab_pollen())
	at(L(11, 1.9), func() -> void: _plant_babies())
	at(L(12, 0.1), func() -> void:
		play("chime")
		for i in 14:
			main.sparkle(moon_baby.pos, Color(0.85, 0.9, 1.0))
		cam_go(moon_baby, 2.8, 0.9))
	at(L(12, 0.3), func() -> void: squiggle(_flower_rect(moon_baby), 2.6, 6.0))
	at(L(12, 0.7), func() -> void: sticker("1 in 4 ✨", func() -> Vector2: return to_screen(moon_baby.pos) + Vector2(0, 34.0 * cam_z + 34.0), L(13, 0.8), {"pill": true, "fill": SILVER, "rot": 0.08, "size": 22}))
	at(L(13, 0.3), func() -> void: sticker("Mendel, 1866: peas 🌱", Vector2(270, 250), L(14, 0.1), {"pill": true, "fill": MINT, "rot": -0.06}))
	at(L(13, 3.0), func() -> void: sticker("me: glowing flowers 🌙", Vector2(440, 330), L(14, 0.1), {"pill": true, "fill": BLUSH, "rot": 0.05}))

	# 5 · thirty moths, then natural selection on fast forward
	at(L(14, 0.0), func() -> void:
		play("whoosh")
		cam_go(CENTER, 1.0, 0.9))
	at(L(14, 0.7), func() -> void:
		main.ui.visible = true
		play("pop"))
	at(L(14, 1.5), func() -> void:
		slide("moth", 30.0, 0.7)
		squiggle(_ui_row("moth"), 1.9, 2.0))
	at(L(14, 2.9), func() -> void:
		slide("bee", 0.0, 0.5)
		slide("hummingbird", 0.0, 0.5)
		slide("wild", 0.0, 0.5))
	at(L(14, 3.1), func() -> void: sticker("bye bees 👋", Vector2(520, 330), L(15, 0.4), {"pill": true, "fill": BUTTER, "rot": -0.06}))
	at(L(15, 0.0), func() -> void:
		main.ui.visible = false
		main.announce = false
		ff_on = true
		meter_on = true
		main.particles.clear()
		play("ffwd")
		warp_go(60.0, 1.2))
	at(L(16, 1.0), func() -> void: sticker("it's giving silver 🪩", Vector2(360, 300), L(17, 0.15), {"pill": true, "fill": SILVER, "rot": 0.04}))
	at(L(17, 0.2), func() -> void: sticker("natural selection 🧬", Vector2(360, 300), L(18, 0.2), {"pill": true, "fill": BLUSH, "rot": -0.03, "size": 28}))
	at(L(17, 0.35), func() -> void: play("ding"))
	at(L(17, 0.6), func() -> void: squiggle(func() -> Rect2: return _meter_rect(), 2.0, 6.0))
	at(L(17, 2.2), func() -> void:
		print("REEL silver at end of fast-forward: %.0f%%" % (stats.moon_frac * 100.0))
		play("slowdown")
		warp_go(1.0, 0.8))
	at(L(17, 3.0), func() -> void: ff_on = false)

	# 6 · reading the graphs, and one more control: gene flow
	at(L(18, 0.0), func() -> void:
		meter_on = false
		main.ui.visible = true
		play("whoosh", -4.0)
		var area := _chart_area()
		ui_zoom(area, minf(2.15, (VW - 20.0) / area.size.x), 0.9))
	at(L(19, 0.9), func() -> void: squiggle(_moon_line_rect(), 3.4, 4.0))
	at(L(19, 2.6), func() -> void: sticker("📈", func() -> Vector2: return _ui_point(_moon_line_rect().call().end) + Vector2(30, -20), L(20, 0.2), {"size": 56, "rot": 0.12}))
	at(L(20, 0.15), func() -> void: squiggle(_chart_rect(Rect2(58, 86, 36, 16)), 2.4, 4.0))
	at(L(20, 2.4), func() -> void: sticker("✨ shopping list", Vector2(360, 215), L(21, 0.2), {"pill": true, "fill": BUTTER, "rot": 0.05}))
	at(L(21, 0.6), func() -> void: squiggle(_chart_rect(Rect2(0, 18, -1, 52)), 3.6, 4.0))
	at(L(21, 2.9), func() -> void: sticker("no pigment 🤍", Vector2(360, 215), L(22, 0.2), {"pill": true, "fill": SILVER, "rot": -0.05}))
	at(L(22, 0.0), func() -> void: ui_zoom(Rect2(), 1.0, 0.8))
	at(L(22, 1.0), func() -> void:
		ff_on = true
		slide("wild", 30.0, 0.8)
		squiggle(_ui_row("wild"), 1.8, 2.0)
		warp_go(12.0, 0.8))
	at(L(22, 3.4), func() -> void: sticker("gene flow 🌬️", Vector2(520, 330), L(23, 0.5), {"pill": true, "fill": MINT, "rot": 0.04, "size": 24}))
	at(L(22, 4.6), func() -> void: warp_go(1.0, 0.6))
	at(L(22, 5.2), func() -> void: ff_on = false)

	# 7 · outro
	at(L(23, 0.0), func() -> void:
		main.ui.visible = false
		cam_go(_silver_spot(), 1.7, 6.5))
	at(L(23, 3.8), func() -> void:
		title_t0 = t
		play("sparkle"))
	at(L(23, 4.3), func() -> void: sticker("🌸", Vector2(170, 490), end_time + 1.0, {"size": 54, "rot": -0.2}))
	at(L(23, 4.6), func() -> void: sticker("🌙", Vector2(550, 484), end_time + 1.0, {"size": 54, "rot": 0.2}))

	cues.sort_custom(func(a, b) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))


# --------------------------------------------
#  Picking the cast
# --------------------------------------------
func _pick_hero():
	var best = null
	var best_s := -1e9
	for f in main.flowers:
		if not f.is_open() or f.g.moon or f.g.sat < 0.6:
			continue
		if f.pos.x < 90 or f.pos.x > 330 or f.pos.y < 380 or f.pos.y > 900:
			continue
		var s: float = f.g.sat + f.g.glow + 0.5 * f.g.size - f.pos.distance_to(Vector2(220, 640)) / 600.0
		if s > best_s:
			best_s = s
			best = f
	if best == null:
		best = main.flowers[0]
	best.life = maxf(best.life, best.age + 40.0)
	return best


func _pick_familiar(kind: String):
	var best = null
	var best_s := -1e9
	for p in main.familiars:
		if p.kind != kind or p.leaving:
			continue
		var s: float = -p.pos.distance_to(CENTER) / 700.0
		if p.target != null:
			s += 2.0 * main.preference(kind, p.target.g)
			if p.hover > 0.0:
				s += 0.6
		if p.pos.x < 100 or p.pos.x > VW - 100 or p.pos.y < 150 or p.pos.y > VH - 150:
			s -= 2.0
		if s > best_s:
			best_s = s
			best = p
	return best


## Point a familiar at the open flower it likes best nearby (a choice it would
## make anyway, just sooner), so the close-up shows the preference on cue.
func _send_to_favourite(p) -> void:
	var taken := {}
	for q in main.familiars:
		if q != p and q.target != null:
			taken[q.target] = true
	var best = null
	var best_s := -1e9
	for f in main.flowers:
		if not f.is_open() or f.age > f.life * 0.7 or taken.has(f):
			continue
		if not _textbook(p.kind, f.g):
			continue
		var d: float = f.pos.distance_to(p.pos)
		var s: float = main.preference(p.kind, f.g) - d / 500.0
		if s > best_s:
			best_s = s
			best = f
	if best != null:
		best.life = maxf(best.life, best.age + 15.0)
		p.target = best
		p.hover = 0.0
		p.leaving = false


## A flower that clearly shows the pollinator's taste, so the close-up reads at a glance
## The familiar of this kind that is closest to a flower showing its taste,
## already on its way there.
func _pick_and_send(kind: String, max_d: float):
	var taken := {}
	for q in main.familiars:
		if q.target != null:
			taken[q.target] = true
	var best_p = null
	var best_f = null
	var best_d := 1e9
	for p in main.familiars:
		if p.kind != kind or p.leaving:
			continue
		var strict := max_d > 0.0
		if strict and (p.pos.x < 100 or p.pos.x > VW - 100 or p.pos.y < 150 or p.pos.y > VH - 150):
			continue
		for f in main.flowers:
			if not f.is_open():
				continue
			if strict and (f.age > f.life * 0.7 or (taken.has(f) and p.target != f)):
				continue
			if not strict and (f.pos.x < 70 or f.pos.x > VW - 70 or f.pos.y < 120 or f.pos.y > VH - 120):
				continue
			if not _textbook(kind, f.g):
				continue
			var d: float = p.pos.distance_to(f.pos)
			if max_d > 0.0 and d > max_d:
				continue
			if d < best_d:
				best_d = d
				best_p = p
				best_f = f
	if best_p == null:
		if max_d > 0.0:
			return _pick_and_send(kind, 0.0)   # look further afield
		return _pick_familiar(kind)
	best_f.life = maxf(best_f.life, best_f.age + 50.0)
	best_p.target = best_f
	best_p.hover = 0.0
	return best_p


func _textbook(kind: String, g) -> bool:
	match kind:
		"bee":
			return not g.moon and g.sat > 0.6 and main.hue_dist(g.hue, 0.7) < 0.06
		"hummingbird":
			return not g.moon and g.sat > 0.8 and main.hue_dist(g.hue, 0.0) < 0.035
		"moth":
			return g.moon or (g.sat < 0.3 and g.glow > 0.25)
	return true


func _is_carrier(f) -> bool:
	return f.is_open() and not f.g.moon and f.g.moon_a != f.g.moon_b and f != hero


func _pick_carriers() -> void:
	var best_s := -1e9
	for a in main.flowers:
		if not _is_carrier(a):
			continue
		for b in main.flowers:
			if b == a or not _is_carrier(b):
				continue
			var d: float = a.pos.distance_to(b.pos)
			if d < 60.0 or d > 170.0 or b.pos.x <= a.pos.x:
				continue
			var mid: Vector2 = (a.pos + b.pos) / 2.0
			var s := -mid.distance_to(Vector2(300, 600)) / 300.0 - absf(d - 110.0) / 100.0 - absf(b.pos.y - a.pos.y) / 200.0
			if s > best_s:
				best_s = s
				carrier_a = a
				carrier_b = b
	for f in [carrier_a, carrier_b]:
		f.life = maxf(f.life, f.age + 45.0)
	# where the babies will grow: a little row under (or over) the pair
	var mid: Vector2 = (carrier_a.pos + carrier_b.pos) / 2.0
	var dy := 82.0 if mid.y < VH - 220.0 else -82.0
	var lowest: float = maxf(carrier_a.pos.y, carrier_b.pos.y) if dy > 0.0 else minf(carrier_a.pos.y, carrier_b.pos.y)
	seed_spots.clear()
	for i in 4:
		var x := clampf(mid.x + (i - 1.5) * 50.0, 60.0, VW - 60.0)
		seed_spots.append(Vector2(x, lowest + dy + (6.0 if i in [1, 2] else 0.0) * signf(dy)))


func _silver_spot() -> Vector2:
	# aim the last push-in at the brightest silver patch
	var best := CENTER
	var best_n := -1
	for f in main.flowers:
		if not f.g.moon:
			continue
		var n := 0
		for g in main.flowers:
			if g.g.moon and g.pos.distance_squared_to(f.pos) < 160.0 * 160.0:
				n += 1
		var central: bool = f.pos.x > 160 and f.pos.x < 560 and f.pos.y > 350 and f.pos.y < 900
		if central and n > best_n:
			best_n = n
			best = f.pos
	return best


# --------------------------------------------
#  The cross: pollen dab and four babies
# --------------------------------------------
func _dab_pollen() -> void:
	play("boop")
	var a: Vector2 = carrier_a.pos
	var b: Vector2 = carrier_b.pos
	for i in 9:
		var k := float(i) / 8.0
		var p := a.lerp(b, k) + Vector2(0, -sin(k * PI) * 30.0)
		at(t + k * 0.55, func() -> void:
			main.sparkle(p, Color(1.0, 0.85, 0.4))
			main.sparkle(p, Color(1.0, 0.85, 0.4)))
	at(t + 0.6, func() -> void:
		main.pop_text(b + Vector2(0, -30), "pollinated!", Color(1.0, 0.85, 0.45))
		play("sparkle", -4.0)
		for i in 6:
			main.sparkle(b, Color(1.0, 0.85, 0.45)))
	_resort()


func _plant_babies() -> void:
	# Real meiosis from the two carriers. We look for a seed of the random
	# generator where the four babies come out as the textbook 1 in 4, so the
	# reel shows the average case rather than a lucky or unlucky litter.
	var mut: float = main.settings.mutation
	var pick := 1
	for k in range(1, 500):
		seed(k)
		var moons := 0
		for i in 4:
			var egg: Dictionary = carrier_b.g.gamete(mut)
			var pollen: Dictionary = carrier_a.g.gamete(mut)
			if egg.m and pollen.m:
				moons += 1
		if moons == 1:
			pick = k
			break
	seed(pick)
	var kids: Array = []
	for i in 4:
		kids.append(Genome.from_gametes(carrier_b.g.gamete(mut), carrier_a.g.gamete(mut)))
	seed(main.reel_seed * 7919 + pick)
	kids.sort_custom(func(x, y) -> bool: return int(x.moon) < int(y.moon))  # moonflower last
	# clear the little plot
	for f in main.flowers:
		if f == carrier_a or f == carrier_b:
			continue
		for s in seed_spots:
			if f.pos.distance_to(s) < 40.0:
				f.dead = true
	var order := [0, 3, 1, 2]   # sprout left, right, then the middle pair
	var bloom_times := [L(11, 2.9), L(11, 3.3), L(11, 3.7), L(12, 0.1)]
	for i in 4:
		var f = main.add_flower(seed_spots[order[i]], kids[i], -0.4)
		f.life = 70.0
		f.announced = false
		var sprout: float = bloom_times[i] - 2.1
		babies.append([f, sprout])
		if kids[i].moon:
			moon_baby = f
		var label: String = kids[i].moon_genotype()
		var fill := SILVER if kids[i].moon else (LILAC if label == "M m" else BLUSH)
		var txt := label + (" ✨" if kids[i].moon else "")
		var baby = f
		at(bloom_times[i] - 0.1, func() -> void:
			sticker(txt, func() -> Vector2: return to_screen(baby.pos) + Vector2(0, -26.0 * cam_z - 26.0), L(13, 1.2), {"pill": true, "fill": fill, "size": 17, "rot": rng.randf_range(-0.08, 0.08), "quiet": true}))
	if moon_baby == null:
		moon_baby = babies[-1][0]
	_resort()


func _grow_babies() -> void:
	for b in babies:
		var f = b[0]
		var sprout: float = b[1]
		if t > L(13, 2.0):
			continue
		f.age = -0.4 if t < sprout else (t - sprout) * 1.6 - 0.3


# --------------------------------------------
#  Main loop
# --------------------------------------------
func _process(delta: float) -> void:
	t += delta
	while cue_i < cues.size() and cues[cue_i][0] <= t:
		(cues[cue_i][2] as Callable).call()
		cue_i += 1
	_grow_babies()
	for h in holds:
		var p = h[0]
		if t < h[2] and p.target == h[1] and p.hover > 0.0:
			p.hover = maxf(p.hover, 0.25)
	_update_warp()
	_update_slides()
	_update_ui_zoom()
	_update_camera(delta)
	_update_stickers()
	stats = main.compute_stats()
	meter_val = lerpf(meter_val, stats.moon_frac, 1.0 - exp(-5.0 * delta))
	meter_alpha = move_toward(meter_alpha, 1.0 if meter_on else 0.0, delta * 4.0)
	ff_alpha = move_toward(ff_alpha, 1.0 if ff_on else 0.0, delta * 5.0)
	hud.queue_redraw()
	top.queue_redraw()
	if (t >= end_time or (stop_at > 0.0 and t >= stop_at)) and not done:
		done = true
		print("REEL DONE t=%.2f moonflowers=%.0f%% gen=%.1f frames=%d" % [t, stats.moon_frac * 100.0, stats.gen, frame_i])
		if frames_dir != "":
			# the first saved frame shows the reel at t = 1/30 s, so sounds shift by that much
			var f := FileAccess.open(frames_dir.path_join("sounds.json"), FileAccess.WRITE)
			f.store_string(JSON.stringify({"fps": 30, "first_frame_t": 1.0 / 30.0, "starts": starts, "sounds": sound_log}))
			f.close()
			RenderingServer.frame_post_draw.disconnect(_save_frame)
		get_tree().quit()


func _resort() -> void:
	# cues added while running: keep the not-yet-run tail sorted
	var tail := cues.slice(cue_i)
	tail.sort_custom(func(a, b) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	cues = cues.slice(0, cue_i) + tail


# --------------------------------------------
#  Camera
# --------------------------------------------
func cam_go(target: Variant, zoom: float, dur: float, offset := Vector2.ZERO) -> void:
	cam_from_pos = cam_pos
	cam_from_z = cam_z
	cam_target = target
	cam_offset = offset
	cam_to_z = zoom
	cam_t0 = t
	cam_dur = maxf(dur, 0.01)


func cam_fit(rect: Rect2, dur: float, max_zoom: float) -> void:
	var z := clampf(minf(VW / rect.size.x, VH / rect.size.y) * 0.86, 1.0, max_zoom)
	cam_go(rect.get_center(), z, dur)


func _goal() -> Vector2:
	if cam_target is Vector2:
		return cam_target + cam_offset
	return cam_target.pos + cam_offset


func _update_camera(delta: float) -> void:
	var k := clampf((t - cam_t0) / cam_dur, 0.0, 1.0)
	var e := k * k * k * (k * (6.0 * k - 15.0) + 10.0)   # smootherstep
	cam_z = cam_from_z * pow(cam_to_z / cam_from_z, e)
	var goal := _goal()
	if k < 1.0:
		cam_pos = cam_from_pos.lerp(goal, e)
	else:
		cam_pos = cam_pos.lerp(goal, 1.0 - exp(-5.0 * delta))
	_apply_camera()


func _apply_camera() -> void:
	var half := CENTER / cam_z
	cam_pos.x = clampf(cam_pos.x, half.x, VW - half.x)
	cam_pos.y = clampf(cam_pos.y, half.y, VH - half.y)
	var z := cam_z * RS
	main.get_viewport().canvas_transform = Transform2D(0.0, Vector2(z, z), 0.0, (CENTER - cam_pos * cam_z) * RS)


func to_screen(p: Vector2) -> Vector2:
	return (p - cam_pos) * cam_z + CENTER


func rect_to_screen(r: Rect2) -> Rect2:
	return Rect2(to_screen(r.position), r.size * cam_z)


# --------------------------------------------
#  Time warp and sliders
# --------------------------------------------
func warp_go(v: float, dur: float) -> void:
	warp_from = main.settings.warp
	warp_to = v
	warp_t0 = t
	warp_dur = dur


func _update_warp() -> void:
	var k := clampf((t - warp_t0) / warp_dur, 0.0, 1.0)
	main.settings.warp = lerpf(warp_from, warp_to, k * k * (3.0 - 2.0 * k))


func slide(key: String, to: float, dur: float) -> void:
	var s: HSlider = main.ui.sliders[key]
	slides.append({"slider": s, "from": s.value, "to": to, "t0": t, "dur": dur, "last": s.value})


func _update_slides() -> void:
	for sl in slides:
		var k := clampf((t - sl.t0) / sl.dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		var s: HSlider = sl.slider
		s.value = lerpf(sl.from, sl.to, e)
		if absf(s.value - sl.last) >= maxf(s.step, 0.5) * 2.0:
			sl.last = s.value
			play("click", -8.0)
	slides = slides.filter(func(sl) -> bool: return t - sl.t0 < sl.dur + 0.1)


# --------------------------------------------
#  Rects to circle (all in screen space, recomputed every frame)
# --------------------------------------------
func _flower_rect(f) -> Callable:
	return func() -> Rect2:
		var r: float = f.radius() * 1.35 * cam_z
		var c := to_screen(f.pos)
		return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func _familiar_rect(p) -> Callable:
	return func() -> Rect2:
		var px: float = {"bee": 44.0, "moth": 52.0, "hummingbird": 62.0}[p.kind]
		var r := px * 0.42 * cam_z
		var c := to_screen(p.pos)
		return Rect2(c - Vector2(r * 1.15, r), Vector2(r * 2.3, r * 2.0))


func _card_lines_rect(f, first: int, last: int) -> Callable:
	return func() -> Rect2:
		var card: Dictionary = main.card_layout(f)
		var rects: Array = card.line_rects
		var r: Rect2 = rects[first]
		for i in range(first + 1, last + 1):
			r = r.merge(rects[i])
		# hug the text, not the whole card width
		var widest := 0.0
		for i in range(first, last + 1):
			var line: Array = card.lines[i]
			widest = maxf(widest, main.font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2]).x)
		r.size.x = widest + 10.0
		return rect_to_screen(r)


func _card_corner(f, offset: Vector2, bottom := false) -> Callable:
	return func() -> Vector2:
		var card: Rect2 = main.card_layout(f).rect
		var p := Vector2(card.end.x, card.end.y if bottom else card.position.y)
		return to_screen(p) + offset


func _card_line_end(f, i: int, offset: Vector2) -> Callable:
	return func() -> Vector2:
		var card: Dictionary = main.card_layout(f)
		var r: Rect2 = card.line_rects[i]
		var line: Array = card.lines[i]
		var w: float = main.font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2]).x
		return to_screen(Vector2(r.position.x + 14.0 + w, r.get_center().y)) + offset


func _card_frame(f) -> Rect2:
	var r: Rect2 = main.card_layout(f).rect
	return r.expand(f.pos - Vector2(40, 40)).expand(f.pos + Vector2(40, 40)).grow(20.0)


func _cross_frame(with_card: bool) -> Rect2:
	var r := Rect2(carrier_a.pos, Vector2.ZERO)
	for p in [carrier_b.pos] + seed_spots:
		r = r.expand(p)
	r = r.grow(60.0)
	if with_card:
		r = r.merge(main.card_layout(carrier_a).rect.grow(16.0))
	return r


func _ui_row(key: String) -> Callable:
	var row: Control = (main.ui.sliders[key] as HSlider).get_parent()
	return func() -> Rect2: return _ui_rect(row.get_global_rect().grow(2.0))


## The panel's charts, and pieces of them, in screen space
func _chart_area() -> Rect2:
	var c: Rect2 = main.ui.chart.get_global_rect()
	return c.merge(main.ui.stats_label.get_global_rect()).grow(10.0)


func _chart_rect(local: Rect2) -> Callable:
	return func() -> Rect2:
		var c: Rect2 = main.ui.chart.get_global_rect()
		var size := local.size
		if size.x < 0.0:
			size.x = c.size.x
		return _ui_rect(Rect2(c.position + local.position, size))


func _moon_line_rect() -> Callable:
	# the newest stretch of the "over time" graph, where the moon allele takes off
	return func() -> Rect2:
		var c: Rect2 = main.ui.chart.get_global_rect()
		var n: int = main.history.size()
		var dx: float = c.size.x / 239.0
		var x1: float = maxf(n - 1, 1) * dx
		var x0: float = maxf(x1 - 22.0 * dx, 0.0)
		var gt := 104.0
		return _ui_rect(Rect2(c.position + Vector2(x0, gt), Vector2(x1 - x0 + 6.0, c.size.y - gt - 2.0)))


func _ui_rect(r: Rect2) -> Rect2:
	var ui: CanvasLayer = main.ui
	var uz: float = ui.scale.x / RS
	return Rect2(r.position * uz + ui.offset / RS, r.size * uz)


func _ui_point(p: Vector2) -> Vector2:
	return p   # already in screen space (callers pass rects from _ui_rect)


func ui_zoom(focus: Rect2, zoom: float, dur: float) -> void:
	var ui: CanvasLayer = main.ui
	ui_from_scale = ui.scale.x / RS
	ui_from_offset = ui.offset / RS
	ui_to_scale = zoom
	ui_to_offset = Vector2.ZERO if zoom <= 1.0 else Vector2(360, 560) - focus.get_center() * zoom
	ui_t0 = t
	ui_dur = dur


func _update_ui_zoom() -> void:
	var k := clampf((t - ui_t0) / ui_dur, 0.0, 1.0)
	if k >= 1.0 and t - ui_t0 > ui_dur + 0.1:
		return
	var e := k * k * k * (k * (6.0 * k - 15.0) + 10.0)
	var ui: CanvasLayer = main.ui
	var sc := lerpf(ui_from_scale, ui_to_scale, e)
	ui.scale = Vector2(sc, sc) * RS
	ui.offset = ui_from_offset.lerp(ui_to_offset, e) * RS


func _meter_rect() -> Rect2:
	return Rect2(VW - 26 - 250, TOP, 250, 62)


# --------------------------------------------
#  Squiggly marker circles
# --------------------------------------------
func squiggle(getter: Callable, hold: float, pad := 8.0) -> void:
	var pts := PackedVector2Array()
	var n := 72
	var a0 := rng.randf_range(-2.6, -1.8)
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	for i in n + 1:
		var u := float(i) / n
		var a := a0 + u * TAU * 1.13
		var r := 1.0 + 0.045 * sin(3.0 * a + ph1) + 0.03 * sin(7.0 * a + ph2) + 0.08 * (u - 0.5)
		pts.append(Vector2(cos(a), sin(a)) * r)
	squiggles.append({"get": getter, "t0": t, "hold": hold, "pts": pts, "pad": pad, "tilt": rng.randf_range(-0.2, 0.2), "flat": false})
	play("scribble", -2.0)


func _draw_squiggles() -> void:
	var keep: Array = []
	for s in squiggles:
		var age: float = t - s.t0
		if age > s.hold + 0.35:
			continue
		keep.append(s)
		var rect: Rect2 = (s.get as Callable).call()
		var c := rect.get_center()
		var rad := rect.size / 2.0 * 1.1 + Vector2(s.pad, s.pad)
		var tilt: float = s.tilt * clampf(2.5 * rect.size.y / maxf(rect.size.x, 1.0), 0.0, 1.0)
		var k := clampf(age / 0.42, 0.0, 1.0)
		k = 1.0 - (1.0 - k) * (1.0 - k)
		var pts: PackedVector2Array = s.pts
		var m := clampi(int(ceil(pts.size() * k)), 2, pts.size())
		var out := PackedVector2Array()
		for i in m:
			out.append(Vector2(pts[i].x * rad.x, pts[i].y * rad.y).rotated(tilt) + c)
		var alpha := 1.0 - clampf((age - s.hold) / 0.35, 0.0, 1.0)
		hud.draw_polyline(out, Color(PINK, 0.25 * alpha), 10.0, true)
		hud.draw_polyline(out, Color(PINK, alpha), 3.8, true)
	squiggles = keep


# --------------------------------------------
#  Stickers
# --------------------------------------------
class Sticker extends Node2D:
	var text := ""
	var pill := false
	var font: Font
	var size := 22
	var fill := Color.WHITE
	var ink := Color.BLACK
	var t0 := 0.0
	var t1 := 0.0
	var base_rot := 0.0
	var phase := 0.0
	var anchor: Variant
	var box := StyleBoxFlat.new()

	func _text_size() -> Vector2:
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)

	func _draw() -> void:
		var ts := _text_size()
		var origin := Vector2(-ts.x / 2.0, -ts.y / 2.0 + font.get_ascent(size))
		if pill:
			draw_style_box(box, Rect2(-ts.x / 2.0 - 15.0, -ts.y / 2.0 - 8.0, ts.x + 30.0, ts.y + 16.0))
			draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)
		else:
			draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


class Outline extends Node2D:
	var owner_sticker: Sticker
	var radius := 5.0
	var offsets := 16
	var shift := Vector2.ZERO

	func _draw() -> void:
		var s := owner_sticker
		var ts := s._text_size()
		var origin := Vector2(-ts.x / 2.0, -ts.y / 2.0 + s.font.get_ascent(s.size)) + shift
		for i in offsets:
			var o := Vector2.from_angle(TAU * i / offsets) * radius
			draw_string(s.font, origin + o, s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s.size, Color.WHITE)


func sticker(text: String, anchor: Variant, until: float, opts := {}) -> void:
	var s := Sticker.new()
	s.text = text
	s.pill = opts.get("pill", false)
	s.font = font_pill
	s.size = opts.get("size", 23 if s.pill else 60)
	s.ink = INK
	s.t0 = t
	s.t1 = until
	s.base_rot = opts.get("rot", 0.0)
	s.phase = rng.randf() * TAU
	s.anchor = anchor
	if s.pill:
		s.box.bg_color = opts.get("fill", BLUSH)
		s.box.border_color = Color.WHITE
		s.box.set_border_width_all(3)
		s.box.set_corner_radius_all(40)
		s.box.shadow_color = Color(0.05, 0.0, 0.08, 0.45)
		s.box.shadow_size = 8
		s.box.shadow_offset = Vector2(0, 3)
		s.box.anti_aliasing = true
	else:
		# a die-cut emoji sticker: white border and a soft shadow behind it
		var shadow := Outline.new()
		shadow.owner_sticker = s
		shadow.radius = 6.0
		shadow.shift = Vector2(2, 5)
		shadow.material = mat_shadow
		shadow.show_behind_parent = true
		s.add_child(shadow)
		var rim := Outline.new()
		rim.owner_sticker = s
		rim.radius = 6.0
		rim.material = mat_white
		rim.show_behind_parent = true
		s.add_child(rim)
	sticker_root.add_child(s)
	stickers.append(s)
	_place(s)
	s.scale = Vector2.ZERO
	if not opts.get("quiet", false):
		play("pop", -3.0)
	else:
		play("pop", -9.0)


func _place(s: Sticker) -> void:
	var p: Vector2 = (s.anchor as Callable).call() if s.anchor is Callable else s.anchor
	var hw: float = (s._text_size().x / 2.0 + 18.0) if s.pill else (s.size * 0.6)
	p.x = clampf(p.x, hw + 10.0, VW - hw - 10.0)
	s.position = p + Vector2(0, sin(t * 1.7 + s.phase) * 2.5)
	s.rotation = s.base_rot + sin(t * 2.3 + s.phase) * 0.035


func _update_stickers() -> void:
	var keep: Array = []
	for s in stickers:
		var age: float = t - s.t0
		var left: float = s.t1 - t
		if left <= 0.0:
			s.queue_free()
			continue
		keep.append(s)
		var sc := 1.0
		if age < 0.3:
			var x := age / 0.3 - 1.0
			sc = 1.0 + 2.70158 * x * x * x + 1.70158 * x * x   # ease-out-back
		elif left < 0.2:
			sc = left / 0.2
		s.scale = Vector2(sc, sc)
		_place(s)
	stickers = keep


# --------------------------------------------
#  HUD: captions, fast-forward badge, moonflower meter, title, fade
# --------------------------------------------
func _draw_hud() -> void:
	_draw_squiggles()
	if ff_alpha > 0.0:
		_draw_ff()
	if meter_alpha > 0.0:
		_draw_meter()
	_draw_caption()


func _draw_caption() -> void:
	for c in chunks:
		if t < c[0] or t >= c[1]:
			continue
		var words: Array = c[2]
		var size := 27
		var space := font_cap.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var total := -space
		for w in words:
			total += font_cap.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + space
		var alpha := clampf((t - c[0]) / 0.08, 0.0, 1.0)
		var x := VW / 2.0 - total / 2.0
		var y := 968.0
		var band := StyleBoxFlat.new()
		band.bg_color = Color(0.03, 0.0, 0.05, 0.55 * alpha)
		band.set_corner_radius_all(10)
		band.anti_aliasing = true
		hud.draw_style_box(band, Rect2(x - 14.0, y - 29.0, total + 28.0, 41.0))
		for w in words:
			var ww := font_cap.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			hud.draw_string_outline(font_cap, Vector2(x, y), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 7, Color(0.03, 0.0, 0.05, 0.85 * alpha))
			hud.draw_string(font_cap, Vector2(x, y), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(HIGHLIGHT if w[1] else Color.WHITE, alpha))
			x += ww + space
		return


func _draw_ff() -> void:
	var a := ff_alpha
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.02, 0.08, 0.78 * a)
	box.border_color = Color(PINK, 0.8 * a)
	box.set_border_width_all(2)
	box.set_corner_radius_all(30)
	box.anti_aliasing = true
	var x0 := VW - 26.0 - 300.0 if main.ui.visible else 26.0
	var y0 := TOP + 6.0 if not main.ui.visible else TOP + 560.0
	if main.ui.visible:
		x0 = VW - 26.0 - 300.0
		y0 = TOP + 6.0
	var r := Rect2(x0, y0, 300, 50)
	hud.draw_style_box(box, r)
	var blink := 0.55 + 0.45 * (1.0 if fmod(t, 0.6) < 0.36 else 0.0)
	hud.draw_string(font_pill, Vector2(x0 + 20, y0 + 34), "▶▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(PINK, a * blink))
	hud.draw_string(font_pill, Vector2(x0 + 66, y0 + 34), "%d×" % int(round(main.settings.warp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, a))
	hud.draw_string(font_cap, Vector2(x0 + 132, y0 + 33), "generation %d" % int(round(stats.get("gen", 0.0))), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.92, 0.88, 1.0, a))


func _draw_meter() -> void:
	var a := meter_alpha
	var r := _meter_rect()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.02, 0.08, 0.78 * a)
	box.border_color = Color(SILVER, 0.6 * a)
	box.set_border_width_all(2)
	box.set_corner_radius_all(18)
	box.anti_aliasing = true
	hud.draw_style_box(box, r)
	hud.draw_string(font_cap, r.position + Vector2(16, 26), "🌙 moonflowers", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.92, 0.9, 1.0, a))
	var pct := "%d%%" % int(round(meter_val * 100.0))
	var pw := font_pill.get_string_size(pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	hud.draw_string(font_pill, r.position + Vector2(r.size.x - 16 - pw, 27), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, a))
	var bar := Rect2(r.position + Vector2(16, 38), Vector2(r.size.x - 32, 10))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12 * a)
	bg.set_corner_radius_all(5)
	hud.draw_style_box(bg, bar)
	if meter_val > 0.01:
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(SILVER, a)
		fill.set_corner_radius_all(5)
		fill.shadow_color = Color(0.75, 0.85, 1.0, 0.6 * a)
		fill.shadow_size = 6
		hud.draw_style_box(fill, Rect2(bar.position, Vector2(maxf(bar.size.x * meter_val, 10.0), bar.size.y)))


func _draw_top() -> void:
	if title_t0 >= 0.0:
		var a := clampf((t - title_t0) / 0.6, 0.0, 1.0)
		var size := 70
		var w := font_title.get_string_size("Familiar Garden", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var p := Vector2(VW / 2.0 - w / 2.0, 600.0 + (1.0 - a) * 10.0)
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.03, 0.0, 0.05, 0.62 * a)
		back.set_corner_radius_all(60)
		back.shadow_color = Color(0.03, 0.0, 0.05, 0.5 * a)
		back.shadow_size = 40
		back.anti_aliasing = true
		top.draw_style_box(back, Rect2(VW / 2.0 - w / 2.0 - 40.0, 522.0, w + 80.0, 140.0))
		top.draw_string_outline(font_title, p, "Familiar Garden", HORIZONTAL_ALIGNMENT_LEFT, -1, size, 14, Color(0.04, 0.0, 0.07, 0.75 * a))
		top.draw_string(font_title, p, "Familiar Garden", HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 0.86, 0.95, a))
		var sub := "a genetics sim · made in Godot"
		var sw := font_cap.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		top.draw_string_outline(font_cap, Vector2(VW / 2.0 - sw / 2.0, 642.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0.04, 0.0, 0.07, 0.8 * a))
		top.draw_string(font_cap, Vector2(VW / 2.0 - sw / 2.0, 642.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.9, 0.86, 1.0, a))
	var fade := clampf((t - (end_time - 0.7)) / 0.7, 0.0, 1.0)
	if fade > 0.0:
		top.draw_rect(Rect2(0, 0, VW, VH), Color(0, 0, 0, fade))


# --------------------------------------------
#  Sound
# --------------------------------------------
func _save_frame() -> void:
	if done:
		return
	var img := get_viewport().get_texture().get_image()
	if img.get_size() != Vector2i(int(VW * RS), int(VH * RS)):
		img.resize(int(VW * RS), int(VH * RS), Image.INTERPOLATE_LANCZOS)
	img.save_png(frames_dir.path_join("f%05d.png" % frame_i))
	frame_i += 1


func play(name: String, db := 0.0) -> void:
	if frames_dir != "":
		# recording: log it for the offline mix instead of playing it out loud
		sound_log.append([t, name, db - 4.0, rng.randf_range(0.96, 1.05)])
		return
	for p in players:
		if not p.playing:
			p.stream = sfx[name]
			p.volume_db = db - 4.0
			p.pitch_scale = rng.randf_range(0.96, 1.05)
			p.play()
			return
