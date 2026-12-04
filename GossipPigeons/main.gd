# ============================================
#  Gossip Pigeons: rumours spread and mutate across a night city
#  Daley–Kendall rumour model + telephone-game mutation + drama selection
# ============================================
extends Node2D

var W := 1280                   # the city's size (the reel makes it a tall 720x1280)
var H := 720
const SLOT_GAP := 34.0
const PIGEON_PX := 46.0
const TALK_RADIUS := 150.0
const MAX_BUBBLES := 5
const MAX_PIGEONS := 120

enum { IGNORANT, SPREADER, BORED }

var settings := {
	"pigeons": 60, "chatty": 1.0, "mutation": 0.3, "flight": 1.0,
	"boredom": 0.5, "forget": 60.0, "drama": 0.6, "warp": 1.0, "auto": 1.0,
}

var pigeons: Array[Pigeon] = []
var slots: Array[Dictionary] = []      # {pos, taken}
var versions := {}                     # text -> Version
var roots: Array[Version] = []
var bubbles: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var buildings: Array[Dictionary] = []
var wires: Array[PackedVector2Array] = []
var stars := PackedVector2Array()
var sim_time := 0.0
var quiet_time := 0.0
var rumour_timer := 0.0
var next_version_id := 1
var paused := false
var selected: Pigeon = null

var tex_perched: ImageTexture
var tex_up: ImageTexture
var tex_down: ImageTexture
var glow_tex: GradientTexture2D
var font: Font
var bubble_font: Font
var bubble_box := StyleBoxFlat.new()
var card_box := StyleBoxFlat.new()
var overlay: Node2D
var ui: GossipUI
var dimmer: CanvasModulate
var brightness := 1.0

var history: Array[Vector3i] = []      # ignorant, spreaders, bored
var history_timer := 0.0
var ui_timer := 0.0

var capture_dir := ""
var capture_every := 600
var capture_frames := 0
var capture_hud := false
var log_mode := false
var reel_mode := false          # --reel: a scripted, recorded reel (see reel/reel.gd)
var reel_seed := 11
var forced := {}                # reel staging: text -> the retelling to use when it's misheard
var next_log := 0.0
var frame_count := 0


class Version:
	var id: int
	var text: String
	var juice := 0.0
	var hue := 0.0
	var gen := 0
	var parent: Version = null
	var root: Version = null
	var born := 0.0
	var holders := 0


class Pigeon:
	var id: int
	var pos: Vector2
	var slot := -1
	var state := 0
	var version: Version = null
	var heard_from := -1
	var bored_time := 0.0
	var talk_timer := randf_range(1.0, 4.0)
	var flying := false
	var fly_from: Vector2
	var fly_to: Vector2
	var fly_ctrl: Vector2
	var fly_t := 0.0
	var fly_dur := 1.0
	var face := 1.0 if randf() < 0.5 else -1.0
	var bob := 0.0
	var hop := 0.0
	var phase := randf() * TAU
	var tells := 0
	var patience := randi_range(4, 8)


# --------------------------------------------
#  Setup
# --------------------------------------------
func _ready() -> void:
	_parse_args()
	if reel_mode:
		seed(reel_seed)
		Sprites.res = 3
	if "--mutate-test" in OS.get_cmdline_user_args():
		_mutate_test()
		get_tree().quit()
		return
	tex_perched = Sprites.pigeon(0)
	tex_up = Sprites.pigeon(1)
	tex_down = Sprites.pigeon(2)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = grad
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 64
	glow_tex.height = 64

	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	font = sys
	var chalk := SystemFont.new()
	chalk.font_names = PackedStringArray(["Chalkboard SE", "Marker Felt", "Avenir Next"])
	bubble_font = chalk
	if reel_mode:
		sys.multichannel_signed_distance_field = true    # crisp when the camera zooms in
		chalk.multichannel_signed_distance_field = true
	bubble_box.bg_color = Color(0.07, 0.05, 0.1, 0.92)
	bubble_box.set_border_width_all(2)
	bubble_box.set_corner_radius_all(14)
	card_box.bg_color = Color(0.07, 0.04, 0.1, 0.92)
	card_box.border_color = Color(0.85, 0.75, 1.0, 0.4)
	card_box.set_border_width_all(1)
	card_box.set_corner_radius_all(10)

	build_city()

	var vignette := ColorRect.new()
	vignette.size = Vector2(W, H)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig := ShaderMaterial.new()
	vig.shader = load("res://vignette.gdshader")
	vignette.material = vig
	add_child(vignette)

	overlay = Node2D.new()
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	dimmer = CanvasModulate.new()
	add_child(dimmer)

	ui = GossipUI.new()
	add_child(ui)
	ui.setup(self)
	if capture_dir != "":
		ui.visible = capture_hud
	reset_city()
	if reel_mode:
		ui.visible = false
		var reel = load("res://reel/reel.gd").new()
		add_child(reel)
		reel.setup(self)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0)
		var val := a.get_slice("=", 1)
		match key:
			"--capture":
				capture_dir = val
			"--every":
				capture_every = maxi(1, val.to_int())
			"--frames":
				capture_frames = val.to_int()
			"--hud":
				capture_hud = true
			"--log":
				log_mode = true
			"--reel":
				reel_mode = true
				W = 720
				H = 1280
				settings.auto = 0.0
			"--set":
				for pair in val.split(","):
					var k := pair.get_slice(":", 0)
					if settings.has(k):
						settings[k] = pair.get_slice(":", 1).to_float()


func _mutate_test() -> void:
	# check: no cheeky made-up words across thousands of retellings
	var bad := 0
	for n in 300:
		var t2: String = Rumours.PRESETS[n % Rumours.PRESETS.size()]
		for i in 15:
			t2 = Rumours.mutate(t2).text
			for word in t2.split(" "):
				if Rumours.is_cheeky(word) and not Rumours.is_cheeky(Rumours.PRESETS[n % Rumours.PRESETS.size()]):
					bad += 1
					if bad <= 25:
						print("  flagged: " + word)
	print("cheeky words in 4500 retellings: %d" % bad)
	for start in ["Linda bought a boat", "the baker is secretly three raccoons", "Brenda's hat can talk"]:
		var t: String = start
		print("\n" + t)
		for i in 10:
			t = Rumours.mutate(t).text
			print("  -> " + t)


func build_city() -> void:
	buildings.clear()
	wires.clear()
	slots.clear()
	# skyline along the bottom
	var x := -10.0
	while x < W:
		var bw := randf_range(90, 180)
		var bh := randf_range(110, 290) if H < 1000 else randf_range(180, 430)
		var b := {"rect": Rect2(x, H - bh, bw, bh + 10), "windows": []}
		for wy in range(int(H - bh + 18), H - 20, 26):
			for wx in range(int(x + 14), int(x + bw - 18), 22):
				if randf() < 0.28:
					b.windows.append({"r": Rect2(wx, wy, 9, 13), "on": randf() < 0.7, "t": randf() * 20.0})
		buildings.append(b)
		var sx := x + 16.0
		while sx < x + bw - 16.0:
			if sx > 20 and sx < W - 20:
				slots.append({"pos": Vector2(sx, H - bh), "taken": false})
			sx += SLOT_GAP
		x += bw + randf_range(-4, 10)
	# telephone wires sagging across the sky
	var n_wires := 3 if H < 1000 else 6
	for i in n_wires:
		var y0 := 170.0 + i * (95.0 if H < 1000 else 120.0) + randf_range(-20, 20)
		var y1 := y0 + randf_range(-40, 40)
		var sag := randf_range(30, 60)
		var pts := PackedVector2Array()
		for k in 65:
			var t := k / 64.0
			pts.append(Vector2(lerpf(-20, W + 20, t), lerpf(y0, y1, t) + sag * (1.0 - pow(2.0 * t - 1.0, 2.0))))
		wires.append(pts)
		var t2 := 0.04
		while t2 < 0.97:
			var px := lerpf(-20, W + 20, t2)
			var py := lerpf(y0, y1, t2) + sag * (1.0 - pow(2.0 * t2 - 1.0, 2.0))
			slots.append({"pos": Vector2(px, py), "taken": false})
			t2 += SLOT_GAP / (W + 40.0)
	stars.clear()
	for i in 70:
		stars.append(Vector2(randf() * W, randf() * H * 0.6))


func reset_city() -> void:
	for s in slots:
		s.taken = false
	pigeons.clear()
	versions.clear()
	roots.clear()
	bubbles.clear()
	particles.clear()
	history.clear()
	selected = null
	sim_time = 0.0
	quiet_time = 0.0
	rumour_timer = 0.0
	sync_pigeons()
	if settings.auto > 0.5:
		start_rumour(Rumours.PRESETS[randi() % Rumours.PRESETS.size()], null)


func free_slot(near: Vector2 = Vector2(-1, -1), radius := 1e9) -> int:
	var cands := []
	for i in slots.size():
		if not slots[i].taken and (near.x < 0 or slots[i].pos.distance_to(near) < radius):
			cands.append(i)
	if cands.is_empty():
		return -1
	return cands[randi() % cands.size()]


func sync_pigeons() -> void:
	var want := mini(int(settings.pigeons), mini(MAX_PIGEONS, slots.size()))
	while pigeons.size() < want:
		var s := free_slot()
		if s < 0:
			break
		var p := Pigeon.new()
		p.id = randi() % 9000 + 1000
		p.slot = s
		slots[s].taken = true
		p.pos = slots[s].pos
		pigeons.append(p)
	while pigeons.size() > want:
		var p: Pigeon = pigeons.pop_back()
		if p.slot >= 0:
			slots[p.slot].taken = false
		if selected == p:
			selected = null


# --------------------------------------------
#  Rumours and versions
# --------------------------------------------
func make_version(text: String, parent: Version, juice_add: float) -> Version:
	if versions.has(text):
		return versions[text]
	var v := Version.new()
	v.id = next_version_id
	next_version_id += 1
	v.text = text
	v.born = sim_time
	if parent:
		v.parent = parent
		v.root = parent.root
		v.gen = parent.gen + 1
		v.juice = parent.juice + juice_add
		v.hue = fposmod(parent.hue + randf_range(-0.06, 0.06), 1.0)   # colour drifts down the family tree
	else:
		v.root = v
		v.hue = randf()
		roots.append(v)
	versions[text] = v
	return v


func start_rumour(text: String, at: Pigeon) -> void:
	text = text.strip_edges()
	if text == "" or pigeons.is_empty():
		return
	versions.erase(text)   # a re-told preset counts as fresh news
	var v := make_version(text, null, 0.0)
	rumour_timer = 0.0
	var p := at if at else pigeons[randi() % pigeons.size()]
	p.version = v
	p.state = SPREADER
	p.talk_timer = 0.3
	p.heard_from = -1
	pop_text(p.pos + Vector2(0, -50), "psst…", Color.from_hsv(v.hue, 0.5, 1.0))


func score(v: Version) -> float:
	# drama sells, but old news goes stale
	return v.juice * float(settings.drama) - (sim_time - v.root.born) * 0.04


func retell(v: Version) -> Version:
	if randf() < float(settings.mutation):
		if forced.has(v.text):
			return make_version(forced[v.text], v, 1.0)
		var m := Rumours.mutate(v.text)
		if m.text != v.text:
			return make_version(m.text, v, m.juice)
	return v


# --------------------------------------------
#  Main loop
# --------------------------------------------
func _physics_process(delta: float) -> void:
	if get_tree() == null or ui == null:
		return
	frame_count += 1
	if not paused:
		var warp: float = settings.warp
		var steps := maxi(1, int(ceil(warp / 1.5)))
		for i in steps:
			step(delta * warp / steps)
	update_effects(delta)
	queue_redraw()
	overlay.queue_redraw()

	history_timer += delta
	if history_timer >= 1.0:
		history_timer = 0.0
		history.append(counts())
		if history.size() > 240:
			history.pop_front()
	ui_timer += delta
	if ui_timer >= 0.5:
		ui_timer = 0.0
		ui.refresh()
	if log_mode and sim_time >= next_log:
		next_log += 20.0
		_log()
	if capture_dir != "":
		_capture()


func step(dt: float) -> void:
	sim_time += dt
	sync_pigeons()
	var spreaders := 0
	for p in pigeons:
		if p.flying:
			p.fly_t += dt / p.fly_dur
			if p.fly_t >= 1.0:
				p.flying = false
				p.pos = p.fly_to
			else:
				var t := p.fly_t
				p.pos = (1 - t) * (1 - t) * p.fly_from + 2 * (1 - t) * t * p.fly_ctrl + t * t * p.fly_to
			continue
		match p.state:
			SPREADER:
				spreaders += 1
				p.talk_timer -= dt * float(settings.chatty)
				if p.talk_timer <= 0.0:
					p.talk_timer = randf_range(2.0, 5.0)
					gossip(p)
				# even the keenest gossip gets bored eventually
				if randf() < dt / 120.0:
					p.state = BORED
					p.bored_time = 0.0
			BORED:
				p.bored_time += dt
				if p.bored_time > float(settings.forget) * randf_range(0.8, 1.2):
					p.state = IGNORANT
					p.version = null
		# sometimes fly to another perch, taking the gossip with them
		if randf() < dt * 0.02 * float(settings.flight):
			fly(p)

	# Ambient mode: fresh gossip every so often, sooner if the city goes quiet
	rumour_timer += dt
	if rumour_timer > 75.0 and settings.auto > 0.5:
		rumour_timer = 0.0
		start_rumour(Rumours.PRESETS[randi() % Rumours.PRESETS.size()], null)
	if spreaders == 0:
		quiet_time += dt
		if quiet_time > 6.0 and settings.auto > 0.5:
			quiet_time = 0.0
			start_rumour(Rumours.PRESETS[randi() % Rumours.PRESETS.size()], null)
	else:
		quiet_time = 0.0


func fly(p: Pigeon) -> void:
	var s := free_slot(p.pos, 420.0) if randf() < 0.65 else free_slot()
	if s < 0:
		return
	slots[p.slot].taken = false
	slots[s].taken = true
	p.slot = s
	p.flying = true
	p.fly_from = p.pos
	p.fly_to = slots[s].pos
	p.fly_ctrl = (p.fly_from + p.fly_to) / 2.0 + Vector2(0, -randf_range(80, 160))
	p.fly_t = 0.0
	p.fly_dur = p.fly_from.distance_to(p.fly_to) / 260.0 + 0.5
	p.face = signf(p.fly_to.x - p.fly_from.x) if absf(p.fly_to.x - p.fly_from.x) > 1 else p.face


## The Daley–Kendall step: a spreader tells a neighbour.
func gossip(t: Pigeon) -> void:
	var near: Array[Pigeon] = []
	for q in pigeons:
		if q != t and not q.flying and q.pos.distance_squared_to(t.pos) < TALK_RADIUS * TALK_RADIUS:
			near.append(q)
	if near.is_empty():
		return
	var l: Pigeon = near[randi() % near.size()]
	t.face = signf(l.pos.x - t.pos.x) if absf(l.pos.x - t.pos.x) > 1 else t.face
	l.face = -t.face
	t.bob = 0.6
	var told := retell(t.version)
	show_bubble(t, told)
	# nobody can tell the same story forever
	t.tells += 1
	if t.tells >= t.patience:
		_bore(t)

	if l.version == null:
		# fresh ears!
		l.version = told
		l.state = SPREADER
		l.heard_from = t.id
		l.talk_timer = randf_range(0.8, 2.5)
		react(l, ["!!", "omg", "no WAY", "coo?!", "SHUT UP", "wait, really?"])
	elif l.version.text == told.text:
		react(l, ["old news", "ugh, knew that", "yes and?", "everyone knows"])
		if randf() < float(settings.boredom):
			_bore(t)
	else:
		# two different versions meet: the juicier one tends to win
		var p_win := clampf(0.5 + (score(told) - score(l.version)) * 0.5, 0.05, 0.95)
		if l.state == BORED:
			p_win *= 0.4   # bored pigeons are hard to impress
		if randf() < p_win:
			l.version = told
			l.state = SPREADER
			l.heard_from = t.id
			l.talk_timer = randf_range(0.8, 2.5)
			react(l, ["WAIT WHAT", "no WAY", "that's worse!!", "I KNEW it"])
		elif randf() < 0.5:
			t.version = l.version
			react(t, ["oh, I heard it wrong", "ohhh", "even better"])
		else:
			react(l, ["that's not what I heard", "um, no", "fake news"])
			if randf() < float(settings.boredom):
				_bore(t)


func _bore(p: Pigeon) -> void:
	p.state = BORED
	p.bored_time = 0.0
	p.tells = 0


func counts() -> Vector3i:
	var c := Vector3i.ZERO
	for p in pigeons:
		match p.state:
			IGNORANT:
				c.x += 1
			SPREADER:
				c.y += 1
			BORED:
				c.z += 1
	return c


## Versions currently held by at least one pigeon, most popular first.
func top_versions(n: int) -> Array[Version]:
	for v in versions.values():
		v.holders = 0
	for p in pigeons:
		if p.version:
			p.version.holders += 1
	var alive: Array[Version] = []
	for v in versions.values():
		if v.holders > 0:
			alive.append(v)
	alive.sort_custom(func(a: Version, b: Version) -> bool: return a.holders > b.holders)
	return alive.slice(0, n)


# --------------------------------------------
#  Bubbles, reactions, particles
# --------------------------------------------
func show_bubble(p: Pigeon, v: Version) -> void:
	var geo := bubble_geometry(p, v.text)
	var r: Rect2 = geo.rect
	for b in bubbles:
		if b.pigeon == p or (b.rect as Rect2).grow(10).intersects(r):
			pop_text(p.pos + Vector2(0, -40), "coo coo", Color(0.8, 0.8, 0.95, 0.8))
			return
	if bubbles.size() >= MAX_BUBBLES:
		pop_text(p.pos + Vector2(0, -40), "coo coo", Color(0.8, 0.8, 0.95, 0.8))
		return
	geo.merge({"pigeon": p, "text": v.text, "color": Color.from_hsv(v.hue, 0.55, 1.0),
		"life": 3.2, "max": 3.2})
	bubbles.append(geo)


## Where a speech bubble goes: above the speaker, or below if there's no room.
func bubble_geometry(p: Pigeon, text: String) -> Dictionary:
	var ts := bubble_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, 240.0, 16)
	var box := Vector2(ts.x + 24, ts.y + 16)
	var anchor := p.pos + Vector2(0, -36)
	var above := anchor.y - box.y - 14 > 8
	var pos := Vector2(anchor.x - box.x / 2.0, anchor.y - box.y - 14 if above else p.pos.y + 14)
	pos.x = clampf(pos.x, 8, W - box.x - 8)
	return {"rect": Rect2(pos, box), "above": above, "anchor": anchor, "text_w": ts.x}


func react(p: Pigeon, options: Array) -> void:
	p.hop = 0.35
	if particles.size() < 40 and randf() < 0.7:
		pop_text(p.pos + Vector2(0, -44), options[randi() % options.size()], Color(1.0, 0.8, 0.92))


func pop_text(at: Vector2, text: String, color: Color) -> void:
	particles.append({"pos": at, "vel": Vector2(0, -20), "life": 1.4, "max": 1.4, "text": text, "color": color})


func update_effects(dt: float) -> void:
	for b in bubbles:
		b.life -= dt
	bubbles = bubbles.filter(func(b: Dictionary) -> bool: return b.life > 0.0)
	for p in particles:
		p.pos += p.vel * dt
		p.life -= dt
	particles = particles.filter(func(p: Dictionary) -> bool: return p.life > 0.0)
	for p in pigeons:
		p.bob = maxf(0.0, p.bob - dt)
		p.hop = maxf(0.0, p.hop - dt)
		p.phase += dt * (22.0 if p.flying else 1.0)


# --------------------------------------------
#  Drawing
# --------------------------------------------
func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# sky: a few stars and a moon
	for i in stars.size():
		var tw := 0.5 + 0.5 * sin(t * 0.7 + i * 1.7)
		draw_circle(stars[i], 1.1, Color(0.8, 0.8, 1.0, 0.15 + 0.25 * tw))
	draw_circle(Vector2(W - 150, 90), 34, Color(0.95, 0.92, 0.8, 0.85), true, -1.0, true)
	draw_circle(Vector2(W - 136, 82), 30, Color(0, 0, 0), true, -1.0, true)

	# skyline: dim outlines and a few warm windows
	for b in buildings:
		var r: Rect2 = b.rect
		draw_rect(r, Color(0.02, 0.015, 0.035))
		draw_polyline(PackedVector2Array([r.position + Vector2(0, r.size.y), r.position,
			r.position + Vector2(r.size.x, 0), r.end]), Color(0.55, 0.5, 0.8, 0.28), 1.5, true)
		for w in b.windows:
			var lit: bool = w.on != (fmod(t + w.t, 40.0) < 3.0)
			if lit:
				draw_rect(w.r, Color(1.0, 0.78, 0.45, 0.22))
	for wire in wires:
		draw_polyline(wire, Color(0.6, 0.55, 0.85, 0.35), 1.5, true)

	# pigeons: a soft glow in the colour of the version they believe
	for p in pigeons:
		if p.version and not p.flying:
			var c := Color.from_hsv(p.version.hue, 0.6, 1.0)
			c.a = 0.55 if p.state == SPREADER else 0.2
			draw_texture_rect(glow_tex, Rect2(p.pos + Vector2(-38, -54), Vector2(76, 76)), false, c)
	for p in pigeons:
		var tex: Texture2D = tex_perched
		var lift := 0.0
		if p.flying:
			tex = tex_up if sin(p.phase) > 0.0 else tex_down
		else:
			lift = -absf(sin(p.hop * 18.0)) * 8.0 * (1.0 if p.hop > 0.0 else 0.0) - absf(sin(p.bob * 20.0)) * 3.0
		var k := PIGEON_PX / tex.get_width()
		var tint := Color(1, 1, 1, 0.55 if p.state == BORED else 1.0)
		draw_set_transform(p.pos + Vector2(0, -20.0 * k + lift), 0.0, Vector2(k * p.face, k))
		draw_texture(tex, -tex.get_size() / 2.0, tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)

	for b in bubbles:
		_draw_bubble(b)
	for p in particles:
		var c: Color = p.color
		c.a *= minf(1.0, p.life / p.max * 2.0)
		draw_string(bubble_font, p.pos - Vector2(100, 0), p.text, HORIZONTAL_ALIGNMENT_CENTER, 200, 15, c)


func _draw_bubble(b: Dictionary) -> void:
	var p: Pigeon = b.pigeon
	var size := 16
	var r: Rect2 = b.rect
	var pos := r.position
	var box := r.size
	var above: bool = b.above
	var anchor: Vector2 = b.anchor
	var a := minf(1.0, b.life / 0.4) * minf(1.0, (b.max - b.life) / 0.15)
	var col: Color = b.color
	bubble_box.border_color = Color(col, 0.9 * a)
	bubble_box.bg_color = Color(0.07, 0.05, 0.1, 0.92 * a)
	draw_style_box(bubble_box, r)
	# the little tail pointing at the speaker
	var tip := anchor + Vector2(0, 6) if above else p.pos + Vector2(0, 8)
	var base_y := pos.y + box.y - 1 if above else pos.y + 1
	var bx := clampf(anchor.x, pos.x + 16, pos.x + box.x - 16)
	draw_colored_polygon(PackedVector2Array([Vector2(bx - 8, base_y), Vector2(bx + 8, base_y), tip]),
		Color(0.07, 0.05, 0.1, 0.92 * a))
	draw_polyline(PackedVector2Array([Vector2(bx - 8, base_y), tip, Vector2(bx + 8, base_y)]), Color(col, 0.9 * a), 2.0, true)
	draw_multiline_string(bubble_font, pos + Vector2(12, 8 + bubble_font.get_ascent(size)), b.text,
		HORIZONTAL_ALIGNMENT_CENTER, b.text_w, size, -1, Color(1, 1, 1, a))


func _draw_overlay() -> void:
	if selected == null or (not ui.visible and not reel_mode):
		return
	var p := selected
	overlay.draw_arc(p.pos + Vector2(0, -14), 26, 0, TAU, 40, Color(1, 1, 1, 0.7), 1.5, true)
	var card := card_layout(p)
	var pos: Vector2 = card.rect.position
	var w: float = card.rect.size.x
	overlay.draw_style_box(card_box, card.rect)
	for i in card.lines.size():
		var l: Array = card.lines[i]
		var s: int = l[2]
		var y: float = (card.line_rects[i] as Rect2).position.y
		overlay.draw_multiline_string(font, Vector2(pos.x + 12, y + font.get_ascent(s)), l[0], HORIZONTAL_ALIGNMENT_LEFT, w - 24, s, -1, l[1])


## Where a pigeon's card sits (world coords), its lines and one rect per line
func card_layout(p: Pigeon) -> Dictionary:
	var lines: Array = [["Pigeon #%d · %s" % [p.id, ["hasn't heard", "SPREADING IT", "bored of it"][p.state]], Color(1.0, 0.9, 0.98), 15]]
	if p.version:
		var v := p.version
		lines.append(["\"%s\"" % v.text, Color.from_hsv(v.hue, 0.45, 1.0), 14])
		lines.append(["retelling #%d · drama %.1f" % [v.gen, v.juice], Color(0.8, 0.78, 0.88), 12])
		lines.append(["original: \"%s\"" % v.root.text, Color(0.7, 0.68, 0.78), 12])
		if p.heard_from > 0:
			lines.append(["heard it from pigeon #%d" % p.heard_from, Color(0.7, 0.68, 0.78), 12])
	if not reel_mode:
		lines.append(["type a rumour in the panel to start it here", Color(0.65, 0.6, 0.72), 11])
	var w := 320.0
	var hgt := 16.0
	for l in lines:
		hgt += font.get_multiline_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, w - 24, l[2]).y + 4
	var pos := p.pos + Vector2(34, -hgt / 2.0 - 14)
	if pos.x + w > W - 8:
		pos.x = p.pos.x - 34 - w
	pos.x = maxf(pos.x, 8)
	pos.y = clampf(pos.y, 8, H - hgt - 8)
	var rects := []
	var y := pos.y + 10
	for l in lines:
		var s: int = l[2]
		var lh := font.get_multiline_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, w - 24, s).y
		rects.append(Rect2(pos.x + 8, y - 2, w - 16, lh + 4))
		y += lh + 4
	return {"rect": Rect2(pos, Vector2(w, hgt)), "lines": lines, "line_rects": rects}


# --------------------------------------------
#  Logging / capture
# --------------------------------------------
func _log() -> void:
	var c := counts()
	var top := top_versions(1)
	print("t=%4ds  heard-not=%d spreading=%d bored=%d  versions alive=%d  top: \"%s\"" % [
		int(sim_time), c.x, c.y, c.z, top_versions(999).size(), top[0].text if not top.is_empty() else "-"])


func _capture() -> void:
	if ui.visible and selected == null and capture_hud:
		for p in pigeons:
			if p.version and p.state == SPREADER and p.pos.x > 760 and p.pos.y < 520:
				selected = p
				break
	if frame_count % capture_every == 0:
		var path := capture_dir.path_join("cap_%05d.png" % frame_count)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved %s" % path.get_file())
	if capture_frames > 0 and frame_count >= capture_frames:
		get_tree().quit()


# --------------------------------------------
#  Input
# --------------------------------------------
func pigeon_at(m: Vector2) -> Pigeon:
	var best: Pigeon = null
	var bd := 30.0
	for p in pigeons:
		var d := (p.pos + Vector2(0, -14)).distance_to(m)
		if d < bd:
			bd = d
			best = p
	return best


func _unhandled_input(event: InputEvent) -> void:
	if capture_dir != "" or log_mode or reel_mode:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		selected = pigeon_at(get_global_mouse_position())
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_R:
				reset_city()
			KEY_H, KEY_ESCAPE:
				ui.visible = not ui.visible
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if ui.visible else Input.MOUSE_MODE_HIDDEN
			KEY_F:
				var win := get_window()
				win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_M:
				var win := get_window()
				win.mode = Window.MODE_WINDOWED
				win.current_screen = (win.current_screen + 1) % DisplayServer.get_screen_count()
				win.mode = Window.MODE_FULLSCREEN
			KEY_BRACKETLEFT:
				set_brightness(brightness - 0.1)
			KEY_BRACKETRIGHT:
				set_brightness(brightness + 0.1)


func set_brightness(v: float) -> void:
	brightness = clampf(v, 0.2, 1.0)
	dimmer.color = Color(brightness, brightness, brightness)
