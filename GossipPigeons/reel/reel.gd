# ============================================
#  Reel mode: a scripted, recorded vertical reel of the pigeon city (9:16).
#
#  The city becomes a tall 720x1280 street, laid out for a phone, and renders
#  at exactly 1080x1920. Everything follows a recorded voice-over word by word
#  (reel-tools/plan.py writes the plan) and cuts to the person talking.
#  See the README for the full recipe.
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
const VW := 720.0                # the reel's layout size (a phone screen)
const VH := 1280.0
const RS := 1.5                  # rendered at 1.5x: 1080x1920
const CENTER := Vector2(360, 640)
const TOP := 150.0               # keep clear of Instagram's top bar

# The chain of mishearings shown in the reel, matched to the voice-over (the
# mutation engine knows these sound-alikes too: moth -> marmot, stole -> rode ...)
const CHAIN := ["a moth stole the bees' honey", "a moth rode the bees' honey",
	"a marmot rode the bees' honey", "a marmot drove the bees' money",
	"marmots drove with the bees' money", "a month ago Lenny drove the big Honda"]

var main: Node2D
var layer: CanvasLayer
var hud: Node2D
var sticker_root: Node2D
var top: Node2D
var t := -1.0 / 30.0           # so the first saved frame is the voice-over's time 0
var word_t: Array = []          # when each word of the voice-over starts (after the cuts)
var word_e: Array = []          # ...and ends
var word_text: Array = []       # ...and what it was
var cam_ranges: Array = []      # when the reel shows the camera instead of the city
var cam_dir := ""
var cam_layer: CanvasLayer
var cam_rect: TextureRect
var cam_tex: ImageTexture
var cam_shown := -1
var in_cam := false
var last_scribble := -100.0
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
var mat_white: ShaderMaterial
var mat_shadow: ShaderMaterial

# the cast, chosen as the reel goes
var chain: Array = []           # Version objects for CHAIN
var origin = null               # the pigeon who hears it first
var star = null                 # the pigeon we interview at the end
var typing := ""                # what the panel's text box is typing
var typing_t0 := -1.0
var typing_t1 := -1.0
var ff_on := false
var ff_alpha := 0.0
var stop_at := -1.0
var frames_dir := ""            # --reel-frames=DIR: save 1080x1920 PNGs + a sound log
var frame_i := 0
var sound_log: Array = []
var plan_path := ""
var media_dir := ""             # --reel-media=DIR: kendall.png, paper_p1/p3.png + .json (see README)
var media: Node2D
var photo_rim: Node2D
var photo: Node2D
var cards: Node2D
var tex_kendall: Texture2D
var pages: Array = []           # [{tex, marks: [[rect, ...] per phrase]}]
var dk_card_t0 := -100.0        # the Daley-Kendall card and photo
var dk_photo_t0 := -100.0
var dk_t1 := -100.0
var tex_marmot: Texture2D
var marmot_t0 := -100.0         # the marmot, on its first mention
var marmot_t1 := -100.0
var paper_t0 := -100.0          # the 2018 paper
var paper_t1 := -100.0
var paper_page := 0
var paper_prev_page := -1
var paper_switch_t0 := -100.0
var paper_view := Rect2()
var paper_from_view := Rect2()
var paper_view_t0 := -100.0
var paper_marks: Array = []     # [page, phrase, t0, dur]
var font_serif: SystemFont
var font_serif_b: SystemFont
var font_serif_i: SystemFont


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
		if a.begins_with("--reel-plan="):
			plan_path = a.get_slice("=", 1)
		if a.begins_with("--reel-camera="):
			cam_dir = a.get_slice("=", 1)
		if a.begins_with("--reel-media="):
			media_dir = a.get_slice("=", 1)
	if frames_dir != "":
		DirAccess.make_dir_recursive_absolute(frames_dir)
		RenderingServer.frame_post_draw.connect(_save_frame)
	var s: Dictionary = main.settings
	s.pigeons = 70
	s.mutation = 0.3
	s.drama = 0.6
	s.flight = 1.0
	s.warp = 1.0
	for key in main.ui.sliders:
		(main.ui.sliders[key] as HSlider).set_value_no_signal(s[key])
		main.ui._show_value(key, s[key])
	# a settled, quiet city: everyone perched, nobody has heard anything yet
	for i in 600:
		main.step(1.0 / 60.0)
	main.particles.clear()
	main.bubbles.clear()
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	win.content_scale_size = Vector2i(int(VW * RS), int(VH * RS))
	main.ui.scale = Vector2(RS, RS)
	main.ui.panel.position = Vector2(14, TOP)

	cam_layer = CanvasLayer.new()
	cam_layer.layer = 15
	cam_layer.visible = false
	add_child(cam_layer)
	cam_rect = TextureRect.new()
	cam_rect.size = Vector2(VW * RS, VH * RS)
	cam_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cam_rect.stretch_mode = TextureRect.STRETCH_SCALE
	cam_layer.add_child(cam_rect)

	layer = CanvasLayer.new()
	layer.layer = 20
	layer.scale = Vector2(RS, RS)
	add_child(layer)
	media = Node2D.new()
	media.draw.connect(_draw_dim)
	layer.add_child(media)
	photo_rim = Node2D.new()
	photo_rim.draw.connect(_draw_photo.bind(true))
	media.add_child(photo_rim)
	photo = Node2D.new()
	photo.draw.connect(_draw_photo.bind(false))
	media.add_child(photo)
	cards = Node2D.new()
	cards.draw.connect(_draw_cards)
	media.add_child(cards)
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
	mat_white = _silhouette(Color.WHITE)
	mat_shadow = _silhouette(Color(0.05, 0.0, 0.08, 0.45))
	photo_rim.material = mat_white
	font_serif = _font(["Georgia", "Times New Roman"], 400)
	font_serif_b = _font(["Georgia", "Times New Roman"], 700)
	font_serif_i = _font(["Georgia", "Times New Roman"], 400)
	font_serif_i.font_italic = true
	_load_media()

	for n in ["pop", "boop", "whoosh", "scribble", "ffwd", "slowdown", "click", "chime", "sparkle", "ding"]:
		sfx[n] = load("res://reel/sfx/%s.wav" % n)
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)

	_load_plan()
	_build_cues()
	_process(0.0)   # run the opening cue before the first frame is drawn


func _load_plan() -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plan_path))
	word_t = plan.words
	word_e = plan.ends
	word_text = plan.text
	cam_ranges = plan.camera
	end_time = plan.duration
	for c in plan.captions:
		chunks.append([float(c.t0), float(c.t1), c.words])
	print("REEL plan: %.1f s, %d words, %d captions, %d camera cuts" % [end_time, word_t.size(), chunks.size(), cam_ranges.size()])


const NUMBER_WORDS := {"one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6",
	"seven": "7", "eight": "8", "nine": "9", "ten": "10"}


static func _norm(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "'":
			out += ch
	return NUMBER_WORDS.get(out, out)


## The index of the first word of a phrase in the voice-over, searching from
## word `after` (so cues survive rewording: anchor on distinctive words).
## Returns -1 if it isn't there.
func P(phrase: String, after := 0) -> int:
	var toks := []
	for w in phrase.split(" "):
		toks.append(_norm(w))
	for i in range(maxi(after, 0), word_text.size()):
		var ok := true
		for k in toks.size():
			if i + k >= word_text.size() or not _norm(word_text[i + k]).begins_with(toks[k]):
				ok = false
				break
		if ok:
			return i
	push_warning("REEL phrase not found: " + phrase)
	return -1


## When word i starts / ends, plus seconds (or -1 if the anchor was missing)
func W(i: int, plus := 0.0) -> float:
	return float(word_t[i]) + plus if i >= 0 else -1.0


func E(i: int, plus := 0.0) -> float:
	return float(word_e[i]) + plus if i >= 0 else -1.0


func cam_start(k: int) -> float:
	return float(cam_ranges[k][0])


func cam_end(k: int) -> float:
	return float(cam_ranges[k][1])


func at(time: float, fn: Callable) -> void:
	if time < -0.5:
		return   # its anchor word wasn't said
	cues.append([time, cues.size(), fn])


# --------------------------------------------
#  The script (anchored to words in the voice-over)
# --------------------------------------------
func _build_cues() -> void:
	# the whole chain exists from the start, so every retelling links back to the original
	chain.clear()
	main.versions.clear()
	main.roots.clear()
	var prev = null
	for text in CHAIN:
		var v = main.make_version(text, prev, 1.0 if prev else 0.0)
		chain.append(v)
		prev = v
	_unlock(0)

	# 0 · intro on camera; the city waits, wide
	at(-0.1, func() -> void:
		origin = _pick_central()
		cam_pos = CENTER
		cam_z = 1.0
		main.ui.visible = true)    # lay the panel out once, hidden behind the intro
	at(0.3, func() -> void: main.ui.visible = false)
	var city := P("city of pigeons")
	at(W(city), func() -> void:
		cam_pos = Vector2(360, 600)
		cam_z = 1.25
		cam_go(CENTER, 1.0, 3.0))
	var tea := P("spill the tea")
	var hood := P("neighbours")
	at(W(hood, -0.4), func() -> void:
		var pair: Array = _neighbours()
		cam_go(pair[0], 2.2, 1.2)
		squiggle(_pigeon_rect(pair[0]), 1.6, 6.0))

	# 1 · start a rumour (or: spill the tea)
	var rumour := P("rumour")
	var linda := P("moth", rumour)
	var boat := P("honey", linda)
	at(W(rumour), func() -> void:
		cam_go(CENTER, 1.0, 0.6)
		main.ui.visible = true
		var row: Control = main.ui.entry.get_parent()
		ui_zoom(row.get_global_rect().grow(16.0), 2.0, 0.7))
	at(W(tea), func() -> void: sticker("spill the tea", Vector2(360, 790), W(tea, 2.0), {"pill": true, "fill": BUTTER, "rot": -0.05, "sound": true, "size": 32}))
	at(W(linda), func() -> void:
		typing = CHAIN[0]
		typing_t0 = t
		typing_t1 = maxf(E(boat), t + 1.0))
	at(maxf(E(boat), W(linda, 1.0)) + 0.15, func() -> void:
		squiggle(_ui_control(main.ui.coo_button), 0.9, 4.0)
		play("pop"))
	at(maxf(E(boat), W(linda, 1.0)) + 0.6, func() -> void:
		main.ui.entry.text = ""
		ui_zoom(Rect2(), 1.0, 0.3)
		main.ui.visible = false
		_start_chain_at(origin)
		cam_go(origin, 2.6, 0.8))
	var knows := P("one pigeon knows")
	at(W(knows), func() -> void: squiggle(_pigeon_rect(origin), 1.6, 6.0))
	var tells := P("tells", knows)
	at(W(tells), func() -> void:
		cam_go(origin, 1.5, 1.6)
		warp_go(2.0, 0.6))
	var colour := P("colour", tells)
	at(W(colour), func() -> void:
		cam_go(CENTER, 1.0, 1.4))

	# 2 · terrible listeners: stole -> rode, moth -> marmot
	at(W(P("terrible")), func() -> void: warp_go(1.0, 0.5))
	at(W(P("retold")), func() -> void: _unlock(1))
	var rode := P("rode")
	at(W(rode, -0.9), func() -> void:
		_stage_bubble(1)
		cam_fit(_bubble_frame(), 0.7, 2.6))
	at(W(rode), func() -> void:
		squiggle(_bubble_rect(), 1.4, 6.0)
		sticker("stole → rode", Vector2(360, 250), W(rode, 1.4), {"pill": true, "fill": BLUSH, "rot": -0.04}))
	var marmot := P("marmot", rode)
	at(W(marmot, -0.9), func() -> void:
		_unlock(2)
		_stage_bubble(2)
		cam_fit(_bubble_frame(), 0.6, 2.6))
	marmot_t0 = W(marmot)
	marmot_t1 = W(P("different story"), 0.2)
	at(W(marmot), func() -> void:
		play("pop")
		squiggle(_bubble_rect(), 1.8, 6.0)
		sticker("moth → marmot", Vector2(360, 250), W(marmot, 2.2), {"pill": true, "fill": LILAC, "rot": 0.04}))
	var story := P("different story")
	at(W(story, -0.4), func() -> void:
		cam_go(CENTER, 1.0, 1.2)
		warp_go(2.0, 0.8))

	# 3 · Daley-Kendall: the man and his model, side by side
	var cool := P("cool bit")
	at(W(cool), func() -> void: sticker("nerd alert", Vector2(360, 300), W(P("mathematical"), -0.1), {"pill": true, "fill": MINT, "rot": -0.04, "sound": true}))
	var maths := P("mathematical")
	var dk := P("daley", maths)
	var pair := P("pairwise", dk)
	var each := P("each pigeon is", maths)
	dk_card_t0 = W(maths)
	dk_photo_t0 = W(dk)
	dk_t1 = W(each, -0.3)
	at(W(maths), func() -> void: warp_go(1.0, 0.5))
	at(W(P("1964", maths)), func() -> void: squiggle(func() -> Rect2: return _dk_rect("year"), 1.6, 5.0))
	at(W(dk), func() -> void:
		play("pop")
		sticker("D. G. Kendall", func() -> Vector2: return _dk_photo_rect().position + Vector2(_dk_photo_rect().size.x * 0.5, -6), dk_t1, {"pill": true, "fill": BLUSH, "rot": -0.05, "size": 20}))
	at(W(pair), func() -> void: squiggle(func() -> Rect2: return _dk_rect("rules"), dk_t1 - W(pair) - 0.2, 6.0))

	# 4 · the graph: the three kinds of pigeon
	at(W(each, -0.3), func() -> void:
		cam_go(CENTER, 1.0, 0.6)
		main.ui.visible = true
		ui_zoom(_chart_area(), minf(2.3, (VW - 20.0) / _chart_area().size.x), 0.8))
	at(W(P("hasn't", each)), func() -> void: squiggle(_chart_rect(Rect2(70, 0, 80, 14)), 1.4, 3.0))
	at(W(P("spreading", each)), func() -> void: squiggle(_chart_rect(Rect2(152, 0, 58, 14)), 1.2, 3.0))
	at(W(P("over it", each)), func() -> void: squiggle(_chart_rect(Rect2(212, 0, 34, 14)), 1.6, 3.0))

	# 5 · more drama, the leaderboard, the winner
	var juicier := P("juicier")
	at(W(juicier, -0.5), func() -> void:
		_unlock(4)
		ui_zoom(Rect2(), 1.0, 0.01)
		_rekindle()
		cam_go(CENTER, 1.0, 0.01))
	at(W(juicier), func() -> void:
		slide("drama", 2.0, 0.8)
		squiggle(_ui_row("drama"), 1.8, 2.0)
		warp_go(2.0, 0.6))
	var top_v := P("top versions")
	at(W(top_v, -0.6), func() -> void:
		var r: Rect2 = main.ui.top_label.get_global_rect()
		ui_zoom(r.grow(12.0), minf(2.1, (VW - 20.0) / (r.size.x + 24.0)), 0.7))
	var nowhere := P("nowhere", top_v)
	at(W(nowhere, -0.3), func() -> void: squiggle(_ui_control(main.ui.top_label), 1.4, 4.0))
	var marmots := P("marmots", nowhere)
	at(W(marmots, -0.8), func() -> void:
		ui_zoom(Rect2(), 1.0, 0.3)
		main.ui.visible = false
		warp_go(1.0, 0.3)
		_stage_bubble(4)
		cam_fit(_bubble_frame(), 0.6, 2.6))
	at(W(marmots), func() -> void: squiggle(_bubble_rect(), 2.4, 6.0))

	# 6 · not just pigeons: the 2018 paper, highlighted
	var notjust := P("not just pigeons")
	var falsen := P("false news", notjust)
	var six := P("six times", falsen)
	var fun := P("more fun", six)
	var reality := P("reality", fun)
	paper_t0 = W(notjust, -0.2)
	paper_t1 = E(reality, 0.2)
	at(paper_t0, func() -> void:
		cam_go(CENTER, 1.0, 0.6)
		warp_go(2.0, 0.6)
		_paper_show(0, Rect2(95, 60, 1060, 790)))
	at(W(notjust, 0.1), func() -> void: sticker("Vosoughi, Roy & Aral · Science, 2018", Vector2(360, 205), paper_t1, {"pill": true, "fill": MINT, "rot": -0.02, "size": 19}))
	at(W(falsen), func() -> void: _paper_mark(0, 0, 1.3))
	at(W(six, -0.2), func() -> void: _paper_show(1, Rect2(636, 1702, 528, 196)))
	at(W(six), func() -> void: _paper_mark(1, 0, 1.2))
	at(W(fun, -0.3), func() -> void:
		_paper_show(0, Rect2(95, 420, 1060, 330))
		_paper_mark(0, 0, 0.01))
	at(W(fun), func() -> void: _paper_mark(0, 1, 1.2))
	at(W(P("broken telephone", fun)), func() -> void: sticker("broken telephone, but real", Vector2(360, 820), paper_t1, {"pill": true, "fill": BUTTER, "rot": 0.04}))

	# 8 · wanderlust, then interview a pigeon
	var wander := P("wanderlust")
	at(W(wander, -0.5), func() -> void:
		cam_go(CENTER, 1.0, 0.6)
		main.ui.visible = true)
	at(W(wander), func() -> void:
		slide("flight", 4.0, 0.8)
		squiggle(_ui_row("flight"), 1.8, 2.0)
		warp_go(2.0, 0.6))
	at(W(wander, 2.2), func() -> void: main.ui.visible = false)
	var ask := P("ask this one")
	at(W(ask, -0.3), func() -> void:
		_unlock(5)
		warp_go(1.0, 0.3)
		star = _stage_interview()
		main.selected = star
		cam_fit(_card_frame(star), 0.8, 2.2))
	var hear := P("what did you hear", ask)
	var month := P("a month ago", hear)
	var honda := P("honda", month)
	at(W(hear), func() -> void: cam_fit(_card_frame(star).grow(-10.0), 0.6, 2.6))
	at(W(month), func() -> void: squiggle(_card_line(star, 1), E(honda) - W(month) + 0.4, 4.0))
	var random := P("random", month)
	at(W(random), func() -> void: sticker("so random", Vector2(360, 300), W(random, 1.6), {"pill": true, "fill": BLUSH, "rot": -0.05, "sound": true}))
	at(W(P("regardless", random)), func() -> void: squiggle(_card_line(star, 3), 1.2, 4.0))

	cues.sort_custom(func(a, b) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))


# --------------------------------------------
#  Staging (real versions, shown on cue)
# --------------------------------------------
## Mishearings unlock one at a time, as the voice-over gets to them: chain[k]
## can only be misheard as chain[k + 1] once k < stage; until then it stays put.
func _unlock(stage: int) -> void:
	for i in CHAIN.size():
		main.forced[CHAIN[i]] = CHAIN[i + 1] if i < stage and i + 1 < CHAIN.size() else CHAIN[i]


func _pick_central():
	var best = null
	var best_d := 1e9
	for p in main.pigeons:
		var d: float = p.pos.distance_to(Vector2(360, 560))
		if d < best_d:
			best_d = d
			best = p
	return best


func _start_chain_at(p) -> void:
	p.version = chain[0]
	p.state = 1
	p.talk_timer = 0.3
	p.heard_from = -1
	main.pop_text(p.pos + Vector2(0, -50), "psst...", Color.from_hsv(chain[0].hue, 0.5, 1.0))


var staged_bubble: Dictionary = {}


## A spreading pigeon near the middle says version k of the chain, right now.
func _stage_bubble(k: int) -> void:
	var best = null
	var best_d := 1e9
	for p in main.pigeons:
		if p.flying:
			continue
		var d: float = p.pos.distance_to(Vector2(360, 620))
		if p.pos.y < 260 or p.pos.y > 1000:
			d += 500.0
		if d < best_d:
			best_d = d
			best = p
	best.version = chain[k]
	best.state = 1
	best.talk_timer = 3.0
	main.bubbles = main.bubbles.filter(func(b) -> bool: return not (b.rect as Rect2).grow(60).intersects(main.bubble_geometry(best, chain[k].text).rect))
	main.show_bubble(best, chain[k])
	for b in main.bubbles:
		if b.pigeon == best:
			b.life = 4.0
			b.max = 4.0
			staged_bubble = b


func _bubble_frame() -> Rect2:
	if staged_bubble.is_empty():
		return Rect2(CENTER - Vector2(150, 150), Vector2(300, 300))
	var r: Rect2 = staged_bubble.rect
	return r.expand((staged_bubble.pigeon as Object).pos + Vector2(0, 20)).grow(30.0)


func _bubble_rect() -> Callable:
	var b := staged_bubble
	return func() -> Rect2: return rect_to_screen(b.rect) if not b.is_empty() else Rect2()


## Someone already in the know hears it again: "old news".
func _stage_old_news() -> Array:
	var teller = null
	var listener = null
	var best_d := 1e9
	for p in main.pigeons:
		if p.flying or p.version == null:
			continue
		for q in main.pigeons:
			if q == p or q.flying or q.version == null:
				continue
			var d: float = p.pos.distance_to(q.pos)
			var c: float = d + q.pos.distance_to(Vector2(360, 620)) * 0.5
			if d < 140.0 and c < best_d and q.pos.y > 260 and q.pos.y < 1000:
				best_d = c
				teller = p
				listener = q
	if teller == null:
		teller = _pick_central()
		listener = teller
	listener.version = teller.version
	listener.hop = 0.35
	main.particles.append({"pos": listener.pos + Vector2(0, -44), "vel": Vector2(0, -16), "life": 2.4, "max": 2.4,
		"text": "old news", "color": Color(1.0, 0.8, 0.92)})
	main._bore(teller)
	return [teller, listener]


## The gossip flares up again (a few pigeons who still believe a late version),
## and the original has been retold out of existence ("the original? nowhere").
func _rekindle() -> void:
	for p in main.pigeons:
		if p.version == chain[0]:
			p.version = chain[1 + rng.randi() % 4]
	var n := 0
	for p in main.pigeons:
		if n >= 6:
			break
		if p.flying or p.pos.y < 200:
			continue
		if rng.randf() < 0.15:
			p.version = chain[3 + n % 2]
			p.state = 1
			p.talk_timer = rng.randf_range(0.2, 1.5)
			n += 1


## The pigeon we interview: believes the latest version, heard it from a neighbour.
func _stage_interview():
	var best = null
	var best_d := 1e9
	for p in main.pigeons:
		if p.flying:
			continue
		var d: float = p.pos.distance_to(Vector2(200, 640))
		if p.pos.y < 300 or p.pos.y > 950:
			d += 600.0
		if d < best_d:
			best_d = d
			best = p
	best.version = chain[5]
	best.state = 1
	best.heard_from = (main.pigeons[rng.randi() % main.pigeons.size()] as Object).id
	return best


# --------------------------------------------
#  Overlays: Daley-Kendall (photo + model card) and the 2018 paper
# --------------------------------------------
func _load_media() -> void:
	if media_dir == "":
		return
	var k := media_dir.path_join("kendall.png")
	if FileAccess.file_exists(k):
		tex_kendall = ImageTexture.create_from_image(Image.load_from_file(k))
	var mm := media_dir.path_join("marmot.png")
	if FileAccess.file_exists(mm):
		tex_marmot = ImageTexture.create_from_image(Image.load_from_file(mm))
	for name in ["paper_p1", "paper_p3"]:
		var png := media_dir.path_join(name + ".png")
		if not FileAccess.file_exists(png):
			continue
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(media_dir.path_join(name + ".json")))
		var marks: Array = []
		for ph in info.phrases:
			var rects: Array = []
			for r in ph:
				rects.append(Rect2(r[0], r[1], r[2], r[3]))
			marks.append(rects)
		pages.append({"tex": ImageTexture.create_from_image(Image.load_from_file(png)), "marks": marks})


func _window(t0: float, t1: float, fin := 0.35, fout := 0.3) -> float:
	if t < t0 or t > t1:
		return 0.0
	return minf(clampf((t - t0) / fin, 0.0, 1.0), clampf((t1 - t) / fout, 0.0, 1.0))


func _ease_back(k: float) -> float:
	var x := clampf(k, 0.0, 1.0) - 1.0
	return 1.0 + 2.70158 * x * x * x + 1.70158 * x * x


func _overlay_alpha() -> float:
	return maxf(_window(dk_card_t0, dk_t1), _window(paper_t0, paper_t1))


func _draw_dim() -> void:
	var a := _overlay_alpha()
	if a > 0.0 and not in_cam:
		media.draw_rect(Rect2(0, 0, VW, VH), Color(0.03, 0.0, 0.05, 0.62 * a))


const PHOTO_H := 430.0


func _dk_photo_rect() -> Rect2:
	var sz := Vector2(PHOTO_H * 475.0 / 643.0, PHOTO_H)
	if tex_kendall:
		sz = Vector2(PHOTO_H * tex_kendall.get_width() / tex_kendall.get_height(), PHOTO_H)
	var k := _ease_back((t - dk_photo_t0) / 0.5)
	return Rect2(Vector2(14.0 + (k - 1.0) * 380.0, 490.0), sz)


## Cut-out photos with a white sticker rim: [texture, rect, rotation, alpha]
func _cutouts() -> Array:
	var out: Array = []
	var a := _window(dk_photo_t0, dk_t1, 0.2)
	if a > 0.0 and tex_kendall:
		out.append([tex_kendall, _dk_photo_rect(), -0.04, a])
	var ma := _window(marmot_t0, marmot_t1, 0.15, 0.25)
	if ma > 0.0 and tex_marmot:
		out.append([tex_marmot, _marmot_rect(), 0.06, ma])
	return out


func _marmot_rect() -> Rect2:
	var h := 300.0
	var sz := Vector2(h * tex_marmot.get_width() / tex_marmot.get_height(), h)
	var k := _ease_back((t - marmot_t0) / 0.4)
	var c := Vector2(VW - 28.0 - sz.x / 2.0, 905.0 - sz.y / 2.0)
	return Rect2(c - sz * k / 2.0, sz * k)


func _draw_photo(rim: bool) -> void:
	if in_cam:
		return
	var node := photo_rim if rim else photo
	for c in _cutouts():
		var tex: Texture2D = c[0]
		var r: Rect2 = c[1]
		var a: float = c[3]
		node.draw_set_transform(r.get_center(), c[2], Vector2.ONE)
		var local := Rect2(-r.size / 2.0, r.size)
		if rim:
			for i in 20:
				node.draw_texture_rect(tex, Rect2(local.position + Vector2.from_angle(TAU * i / 20.0) * 6.0, local.size), false, Color(1, 1, 1, a))
		else:
			node.draw_texture_rect(tex, local, false, Color(1, 1, 1, a))
	node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


const CARD := Rect2(338, 168, 366, 404)
const IGN_INK := Color(0.42, 0.42, 0.52)
const SPR_INK := Color(0.85, 0.2, 0.52)
const BOR_INK := Color(0.42, 0.32, 0.85)


func _dk_card_origin() -> Vector2:
	var k := _ease_back((t - dk_card_t0) / 0.5)
	return CARD.position + Vector2((1.0 - k) * 420.0, 0)


## Parts of the model card to circle, in screen space
func _dk_rect(part: String) -> Rect2:
	var o := _dk_card_origin()
	match part:
		"year":
			return Rect2(o + Vector2(18, 16), Vector2(112, 24))
		"rules":
			return Rect2(o + Vector2(16, 222), Vector2(334, 84))
	return Rect2(o, CARD.size)


func _draw_cards() -> void:
	if in_cam:
		return
	var a := _window(dk_card_t0, dk_t1, 0.25)
	if a > 0.0:
		_draw_dk_card(a)
		var cr := _window(dk_photo_t0, dk_t1, 0.3)
		if cr > 0.0:
			var pr := _dk_photo_rect()
			cards.draw_string(font_cap, Vector2(pr.position.x + 4, pr.end.y + 22), "photo: Konrad Jacobs, MFO · CC BY-SA 2.0 DE",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.75 * cr))
	var ma := _window(marmot_t0, marmot_t1, 0.15, 0.25)
	if ma > 0.0 and tex_marmot:
		var mr := _marmot_rect()
		var credit := "photo: Armin Kübelbeck · CC BY-SA 3.0"
		var cw := font_cap.get_string_size(credit, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		cards.draw_string_outline(font_cap, Vector2(VW - 24.0 - cw, mr.end.y + 22), credit, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, Color(0, 0, 0, 0.6 * ma))
		cards.draw_string(font_cap, Vector2(VW - 24.0 - cw, mr.end.y + 22), credit, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.8 * ma))
	var pa := _window(paper_t0, paper_t1, 0.3)
	if pa > 0.0 and not pages.is_empty():
		_draw_paper(pa)


func _draw_dk_card(a: float) -> void:
	var o := _dk_card_origin()
	cards.draw_set_transform(o + CARD.size / 2.0, 0.02, Vector2.ONE)
	var p0 := -CARD.size / 2.0
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.99, 0.98, 0.95, a)
	box.set_corner_radius_all(10)
	box.shadow_color = Color(0, 0, 0, 0.35 * a)
	box.shadow_size = 14
	box.shadow_offset = Vector2(0, 6)
	box.anti_aliasing = true
	cards.draw_style_box(box, Rect2(p0, CARD.size))
	var ink := Color(0.1, 0.09, 0.12, a)
	var grey := Color(0.4, 0.38, 0.44, a)
	var x := p0.x + 22.0
	var y := p0.y
	cards.draw_string(font_pill, Vector2(x, y + 34), "NATURE · 1964", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.78, 0.1, 0.16, a))
	cards.draw_string(font_serif_b, Vector2(x, y + 70), "Epidemics and Rumours", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink)
	cards.draw_string(font_serif_i, Vector2(x, y + 95), "D. J. Daley & D. G. Kendall", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, grey)
	cards.draw_line(Vector2(x, y + 110), Vector2(p0.x + CARD.size.x - 22, y + 110), Color(0, 0, 0, 0.15 * a), 1.5)
	var rows := [["x", "ignorant: hasn't heard it", IGN_INK], ["y", "spreader: spreading it", SPR_INK], ["z", "stifler: so over it", BOR_INK]]
	for i in rows.size():
		var yy := y + 138 + i * 25
		var c: Color = rows[i][2]
		cards.draw_circle(Vector2(x + 6, yy - 6), 5.5, Color(c, a))
		cards.draw_string(font_serif_i, Vector2(x + 20, yy), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(c, a))
		cards.draw_string(font_serif, Vector2(x + 40, yy), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	cards.draw_string(font_pill, Vector2(x, y + 222), "WHEN TWO MEET", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, grey)
	var rules := [["x + y  →  2y", "tells someone new"], ["y + y  →  2z", "both bored"], ["y + z  →  2z", "\"old news\""]]
	for i in rules.size():
		var yy := y + 248 + i * 26
		cards.draw_string(font_serif_i, Vector2(x + 4, yy), rules[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
		cards.draw_string(font_serif_i, Vector2(x + 168, yy), rules[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, grey)
	cards.draw_line(Vector2(x, y + 318), Vector2(p0.x + CARD.size.x - 22, y + 318), Color(0, 0, 0, 0.15 * a), 1.5)
	var eqs := ["dx/dt  =  −xy", "dy/dt  =  xy − y² − yz", "dz/dt  =  y² + yz"]
	for i in eqs.size():
		cards.draw_string(font_serif_i, Vector2(x + 4, y + 344 + i * 25), eqs[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, ink)
	cards.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Show part of a page of the paper (pixels of the rendered page)
func _paper_show(page: int, view: Rect2) -> void:
	page = mini(page, pages.size() - 1)
	if page != paper_page or paper_view.size == Vector2.ZERO:
		paper_prev_page = paper_page if paper_view.size != Vector2.ZERO else -1
		paper_switch_t0 = t
		paper_page = page
		paper_view = view
		paper_from_view = view
		play("whoosh")
	else:
		paper_from_view = _paper_cur_view()
		paper_view = view
	paper_view_t0 = t


## Sweep a highlighter over one of the phrases found on a page
func _paper_mark(page: int, phrase: int, dur: float) -> void:
	paper_marks.append([page, phrase, t, dur])


func _paper_cur_view() -> Rect2:
	var k := clampf((t - paper_view_t0) / 0.6, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return Rect2(paper_from_view.position.lerp(paper_view.position, k), paper_from_view.size.lerp(paper_view.size, k))


func _draw_paper(a: float) -> void:
	var view := _paper_cur_view()
	var dw := 680.0
	var sc := dw / view.size.x
	var h := view.size.y * sc
	var slide_k := 1.0 - pow(1.0 - clampf((t - paper_t0) / 0.45, 0.0, 1.0), 3.0)
	var dest := Rect2(20.0, clampf(560.0 - h / 2.0, 250.0, 900.0 - h) + (1.0 - slide_k) * 80.0, dw, h)
	var fade_in := clampf((t - paper_switch_t0) / 0.3, 0.0, 1.0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, a)
	box.set_corner_radius_all(8)
	box.shadow_color = Color(0, 0, 0, 0.4 * a)
	box.shadow_size = 16
	box.shadow_offset = Vector2(0, 6)
	box.anti_aliasing = true
	cards.draw_style_box(box, dest.grow(12.0))
	var pg: Dictionary = pages[paper_page]
	cards.draw_texture_rect_region(pg.tex, dest, view, Color(1, 1, 1, a * fade_in))
	for m in paper_marks:
		if m[0] != paper_page:
			continue
		var rects: Array = pg.marks[m[1]] if m[1] < pg.marks.size() else []
		var total := 0.0
		for r in rects:
			total += (r as Rect2).size.x
		var done_w := clampf((t - float(m[2])) / maxf(float(m[3]), 0.01), 0.0, 1.0) * total
		for r: Rect2 in rects:
			var w := minf(r.size.x, done_w)
			done_w -= w
			if w <= 0.0:
				break
			var sr := Rect2(dest.position + (r.position - view.position) * sc - Vector2(3, 2), Vector2(w * sc + 6, r.size.y * sc + 4))
			sr = sr.intersection(dest)
			if sr.size.x > 0.0 and sr.size.y > 0.0:
				cards.draw_rect(sr, Color(1.0, 0.85, 0.12, 0.42 * a * fade_in))


func _neighbours() -> Array:
	var best = null
	var best_d := 1e9
	for p in main.pigeons:
		if p.flying or p.pos.y < 380 or p.pos.y > 900:
			continue
		var d: float = p.pos.distance_to(Vector2(360, 640))
		if d < best_d:
			best_d = d
			best = p
	return [best if best else _pick_central()]


# --------------------------------------------
#  Rects to circle (screen space, recomputed every frame)
# --------------------------------------------
func _pigeon_rect(p) -> Callable:
	return func() -> Rect2:
		var c := to_screen(p.pos + Vector2(0, -16))
		var r := 22.0 * cam_z
		return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func _card_frame(p) -> Rect2:
	var r: Rect2 = main.card_layout(p).rect
	return r.expand(p.pos - Vector2(40, 50)).expand(p.pos + Vector2(40, 30)).grow(20.0)


func _card_line(p, i: int) -> Callable:
	return func() -> Rect2:
		var card: Dictionary = main.card_layout(p)
		var r: Rect2 = card.line_rects[i]
		var l: Array = card.lines[i]
		var w: float = main.font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[2]).x
		r.size.x = minf(r.size.x, w + 12.0)
		return rect_to_screen(r)


func _ui_control(c: Control) -> Callable:
	return func() -> Rect2: return _ui_rect(c.get_global_rect().grow(3.0))


func _spreader_peak_rect() -> Callable:
	# the stretch of the "who knows?" graph where the spreaders peak
	return func() -> Rect2:
		var c: Rect2 = main.ui.chart.get_global_rect()
		var hist: Array = main.history
		var n := hist.size()
		var dx: float = c.size.x / 239.0
		var best := 0
		for i in n:
			if (hist[i] as Vector3i).y > (hist[best] as Vector3i).y:
				best = i
		var x0: float = maxf((best - 10) * dx, 0.0)
		var x1: float = minf((n - 1) * dx, (best + 14) * dx)
		return _ui_rect(Rect2(c.position + Vector2(x0, 16), Vector2(maxf(x1 - x0, 20.0), c.size.y - 16)))


# --------------------------------------------
#  Main loop
# --------------------------------------------
func _process(delta: float) -> void:
	t += delta
	while cue_i < cues.size() and cues[cue_i][0] <= t:
		(cues[cue_i][2] as Callable).call()
		cue_i += 1
	_update_camera_layer()
	_update_typing()
	_update_warp()
	_update_slides()
	_update_ui_zoom()
	_update_camera(delta)
	_update_stickers()
	ff_on = main.settings.warp > 1.4 and _overlay_alpha() < 0.05
	ff_alpha = move_toward(ff_alpha, 1.0 if ff_on else 0.0, delta * 5.0)
	hud.queue_redraw()
	top.queue_redraw()
	media.queue_redraw()
	photo_rim.queue_redraw()
	photo.queue_redraw()
	cards.queue_redraw()
	if (t >= end_time or (stop_at > 0.0 and t >= stop_at)) and not done:
		done = true
		print("REEL DONE t=%.2f versions=%d frames=%d" % [t, main.versions.size(), frame_i])
		if frames_dir != "":
			var f := FileAccess.open(frames_dir.path_join("sounds.json"), FileAccess.WRITE)
			f.store_string(JSON.stringify({"fps": 30, "first_frame_t": 0.0, "starts": [], "sounds": sound_log}))
			f.close()
			RenderingServer.frame_post_draw.disconnect(_save_frame)
		get_tree().quit()


## The panel types the rumour, a letter at a time, in step with the voice
func _update_typing() -> void:
	if typing == "" or t < typing_t0:
		return
	var k := clampf((t - typing_t0) / maxf(typing_t1 - typing_t0, 0.1), 0.0, 1.0)
	var n := int(round(k * typing.length()))
	var shown: String = typing.substr(0, n)
	if shown != main.ui.entry.text:
		main.ui.entry.text = shown
		if n % 2 == 0:
			play("click")
	if k >= 1.0:
		typing = ""


func _update_camera_layer() -> void:
	in_cam = false
	for r in cam_ranges:
		if t >= float(r[0]) and t < float(r[1]):
			in_cam = true
	cam_layer.visible = in_cam
	sticker_root.visible = not in_cam
	if not in_cam or cam_dir == "":
		return
	var n := int(round(t * 30.0))
	if n == cam_shown:
		return
	var path := cam_dir.path_join("f%05d.jpg" % n)
	if not FileAccess.file_exists(path):
		return
	var img := Image.load_from_file(path)
	if cam_tex == null:
		cam_tex = ImageTexture.create_from_image(img)
		cam_rect.texture = cam_tex
	else:
		cam_tex.update(img)
	cam_shown = n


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
#  Time warp, sliders and the panel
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
			if int(s.value) % 4 == 0:
				play("click")
	slides = slides.filter(func(sl) -> bool: return t - sl.t0 < sl.dur + 0.1)


func _ui_row(key: String) -> Callable:
	var row: Control = (main.ui.sliders[key] as HSlider).get_parent()
	return func() -> Rect2: return _ui_rect(row.get_global_rect().grow(2.0))


func _chart_area() -> Rect2:
	var c: Rect2 = main.ui.chart.get_global_rect()
	return c.grow(10.0)


func _ui_rect(r: Rect2) -> Rect2:
	var ui: CanvasLayer = main.ui
	var uz: float = ui.scale.x / RS
	return Rect2(r.position * uz + ui.offset / RS, r.size * uz)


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


func _chart_rect(local: Rect2) -> Callable:
	return func() -> Rect2:
		var c: Rect2 = main.ui.chart.get_global_rect()
		return _ui_rect(Rect2(c.position + local.position, local.size))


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
	if t - last_scribble > 5.0:   # not every circle squeaks
		last_scribble = t
		play("scribble")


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
	if opts.get("sound", false):
		play("pop")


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
#  HUD: captions and the fast-forward badge
# --------------------------------------------
func _draw_hud() -> void:
	if not in_cam:
		_draw_squiggles()
		if ff_alpha > 0.0:
			_draw_ff()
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
	var x0 := VW - 26.0 - 130.0 if main.ui.visible else 26.0
	var y0 := TOP + 6.0 if not main.ui.visible else TOP + 560.0
	if main.ui.visible:
		x0 = VW - 26.0 - 130.0
		y0 = TOP + 6.0
	var r := Rect2(x0, y0, 130, 50)
	hud.draw_style_box(box, r)
	var blink := 0.55 + 0.45 * (1.0 if fmod(t, 0.6) < 0.36 else 0.0)
	hud.draw_string(font_pill, Vector2(x0 + 20, y0 + 34), "▶▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(PINK, a * blink))
	hud.draw_string(font_pill, Vector2(x0 + 66, y0 + 34), "%d×" % int(round(maxf(main.settings.warp, 2.0))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, a))


func _draw_top() -> void:
	var fade := clampf((t - (end_time - 0.5)) / 0.5, 0.0, 1.0)
	if fade > 0.0:
		top.draw_rect(Rect2(0, 0, VW, VH), Color(0, 0, 0, fade))


# --------------------------------------------
#  Fonts, frames and sound
# --------------------------------------------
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


func _save_frame() -> void:
	if done:
		return
	var img := get_viewport().get_texture().get_image()
	if img.get_size() != Vector2i(int(VW * RS), int(VH * RS)):
		img.resize(int(VW * RS), int(VH * RS), Image.INTERPOLATE_LANCZOS)
	img.save_png(frames_dir.path_join("f%05d.png" % frame_i))
	frame_i += 1


const SOUND_DB := {"pop": -16.0, "boop": -13.0, "whoosh": -15.0, "scribble": -15.0, "ffwd": -11.0,
	"slowdown": -12.0, "click": -20.0, "chime": -7.0, "sparkle": -14.0, "ding": -9.0}


func play(name: String, db := 0.0) -> void:
	db += SOUND_DB.get(name, -10.0)
	if frames_dir != "":
		# recording: log it for the offline mix instead of playing it out loud
		sound_log.append([t, name, db, rng.randf_range(0.96, 1.05)])
		return
	for p in players:
		if not p.playing:
			p.stream = sfx[name]
			p.volume_db = db
			p.pitch_scale = rng.randf_range(0.96, 1.05)
			p.play()
			return
