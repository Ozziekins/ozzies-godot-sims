# ============================================
#  Familiar Garden: flowers evolve, familiars choose
#  Diploid genetics + pollination syndromes, on true black
# ============================================
extends Node2D

var W := 1280                   # the garden's size (the reel makes it a tall 720x1280)
var H := 720
const MAX_FLOWERS := 260
const START_FLOWERS := 140
const MIN_SPACING := 40.0
const MARGIN := 46.0
const MOON_FREQ := 0.15         # starting frequency of the recessive moon allele
const QUAD_PAD := 1.7           # must match flower.gdshader's pad

# Familiars. Each species has a real "pollination syndrome" preference.
const SPECIES := {
	"bee": {"speed": 120.0, "px": 44.0, "flap": 34.0, "hover": Vector2(0.6, 1.2)},
	"moth": {"speed": 80.0, "px": 52.0, "flap": 16.0, "hover": Vector2(0.8, 1.6)},
	"hummingbird": {"speed": 190.0, "px": 62.0, "flap": 60.0, "hover": Vector2(0.3, 0.6)},
	"beetle": {"speed": 60.0, "px": 46.0, "flap": 40.0, "hover": Vector2(1.6, 3.2)},
}
const KINDS := ["bee", "moth", "hummingbird", "beetle"]
const MAX_FIREFLIES := 28
const MAX_WISPS := 320
const DAWN_TOD := 0.3           # a run starts just after sunrise

var settings := {
	"bee": 14, "moth": 12, "hummingbird": 6, "beetle": 8,
	"mutation": 0.06, "wild": 4.0, "life": 45.0, "warp": 1.0,
	"day": 40.0,                # seconds for one day and night, about one flower lifetime (0 = no cycle: everyone always out)
	"daylight": 0.0,            # 0 = wall mode (black stays black), 1 = daylight colours on the ground
}

var flowers: Array[Flower] = []
var familiars: Array[Familiar] = []
var particles: Array[Dictionary] = []
var next_id := 1
var sim_time := 0.0
var wild_acc := 0.0
var paused := false
var selected: Flower = null
var moonflowers_bloomed := 0
var max_gen := 0

var mm: MultiMesh
var flower_mat: ShaderMaterial
var ground: Node2D
var fireflies: Array[Dictionary] = []
var wisps: Array[Dictionary] = []
var overlay: Node2D
var ui: GardenUI
var dimmer: CanvasModulate
var brightness := 1.0
var font: Font
var card_box := StyleBoxFlat.new()
var tex := {}                   # kind -> [wings up, wings down]

var stats_timer := 0.0
var history_timer := 0.0
var history: Array[Dictionary] = []

var capture_dir := ""
var capture_every := 600
var capture_frames := 0
var capture_hud := false
var log_mode := false
var reel_mode := false          # --reel: a scripted, recorded reel (see reel/reel.gd)
var reel_seed := 11
var announce := true            # pop "a moonflower bloomed!" (off during fast-forwards)
var next_log := 0.0
var frame_count := 0


# --------------------------------------------
#  Flowers and familiars
# --------------------------------------------
class Flower:
	var pos: Vector2
	var g: Genome
	var rot := randf() * TAU
	var age := 0.0
	var life := 45.0
	var pollen: Array[Dictionary] = []
	var nectar_left := 1.0
	var id := 0
	var dead := false
	var announced := false

	func bloom() -> float:
		return smoothstep(0.0, 3.0, age)

	func fade() -> float:
		return 1.0 - 0.75 * clampf((age - life * 0.85) / (life * 0.15), 0.0, 1.0)

	func is_open() -> bool:
		return age > 2.0 and age < life * 0.85

	func radius() -> float:
		return lerpf(13.0, 22.0, g.size)


class Familiar:
	var kind: String
	var pos: Vector2
	var vel := Vector2.ZERO
	var target: Flower = null
	var last: Flower = null
	var hover := 0.0
	var think := 0.0
	var carrying := {}
	var carry_from := -1
	var phase := randf() * TAU
	var heading := randf() * TAU
	var face := 1.0
	var leaving := false


# --------------------------------------------
#  Setup
# --------------------------------------------
func _ready() -> void:
	_parse_args()
	if reel_mode:
		seed(reel_seed)
		Sprites.res = 3
		settings.day = 0.0      # the recorded reel predates day and night
		settings.beetle = 0
	for k in KINDS:
		tex[k] = [_sprite(k, true), _sprite(k, false)]
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	# Daylight on the ground (only when "daylight colours" is on), behind everything
	ground = Node2D.new()
	ground.show_behind_parent = true
	ground.draw.connect(_draw_ground)
	add_child(ground)

	# Flowers: one GPU-instanced quad each
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = MAX_FLOWERS
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = mm
	mmi.show_behind_parent = true
	flower_mat = ShaderMaterial.new()
	flower_mat.shader = load("res://flower.gdshader")
	flower_mat.set_shader_parameter("pad", QUAD_PAD)
	mmi.material = flower_mat
	add_child(mmi)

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

	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	if reel_mode:
		sys.multichannel_signed_distance_field = true   # crisp when the camera zooms in
	font = sys
	card_box.bg_color = Color(0.07, 0.04, 0.1, 0.9)
	card_box.border_color = Color(0.85, 0.75, 1.0, 0.4)
	card_box.set_border_width_all(1)
	card_box.set_corner_radius_all(10)
	card_box.set_content_margin_all(10)

	ui = GardenUI.new()
	add_child(ui)
	ui.setup(self)
	if capture_dir != "":
		ui.visible = capture_hud
	reset_garden()
	if reel_mode:
		ui.visible = false
		var reel = load("res://reel/reel.gd").new()
		add_child(reel)
		reel.setup(self)


func _sprite(kind: String, up: bool) -> ImageTexture:
	match kind:
		"bee":
			return Sprites.bee(up)
		"moth":
			return Sprites.moth(up)
		"beetle":
			return Sprites.beetle(up)
	return Sprites.hummingbird(up)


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
			"--reel-seed":
				reel_seed = val.to_int()
			"--set":
				for pair in val.split(","):
					var k := pair.get_slice(":", 0)
					if settings.has(k):
						settings[k] = pair.get_slice(":", 1).to_float()


func reset_garden() -> void:
	flowers.clear()
	familiars.clear()
	particles.clear()
	fireflies.clear()
	wisps.clear()
	history.clear()
	selected = null
	sim_time = 0.0
	moonflowers_bloomed = 0
	max_gen = 0
	for i in START_FLOWERS:
		var spot := random_spot()
		if spot.x < 0.0:
			continue
		var f := add_flower(spot, Genome.wild(MOON_FREQ), 0.0)
		f.age = randf() * f.life * 0.6   # stagger lifetimes
		f.announced = true               # don't celebrate the starting crop
	if ui:
		ui.refresh_stats(compute_stats())


func add_flower(pos: Vector2, g: Genome, age: float) -> Flower:
	var f := Flower.new()
	f.pos = pos
	f.g = g
	f.id = next_id
	next_id += 1
	f.age = age
	# Glow, nectar and scent are expensive: flashy flowers live shorter lives
	f.life = float(settings.life) * (1.0 - 0.25 * g.glow - 0.25 * g.nectar - 0.1 * g.scent) * randf_range(0.85, 1.15)
	flowers.append(f)
	max_gen = maxi(max_gen, g.gen)
	return f


func is_free(p: Vector2) -> bool:
	if p.x < MARGIN or p.x > W - MARGIN or p.y < MARGIN or p.y > H - MARGIN:
		return false
	for f in flowers:
		if not f.dead and f.pos.distance_squared_to(p) < MIN_SPACING * MIN_SPACING:
			return false
	return true


func random_spot() -> Vector2:
	if flowers.size() >= MAX_FLOWERS:
		return Vector2(-1, -1)
	for i in 12:
		var p := Vector2(randf_range(MARGIN, W - MARGIN), randf_range(MARGIN, H - MARGIN))
		if is_free(p):
			return p
	return Vector2(-1, -1)


func spot_near(center: Vector2) -> Vector2:
	if flowers.size() >= MAX_FLOWERS:
		return Vector2(-1, -1)
	for i in 8:
		var p := center + Vector2.from_angle(randf() * TAU) * randf_range(MIN_SPACING, 130.0)
		if is_free(p):
			return p
	return Vector2(-1, -1)


# --------------------------------------------
#  Main loop
# --------------------------------------------
func _physics_process(delta: float) -> void:
	frame_count += 1
	if not paused:
		var warp: float = settings.warp
		var steps := maxi(1, int(ceil(warp / 1.5)))
		for i in steps:
			step(delta * warp / steps)
	update_particles(delta)
	update_multimesh()
	var light := daylight()
	flower_mat.set_shader_parameter("day", light)
	flower_mat.set_shader_parameter("sky", float(settings.daylight))
	ground.queue_redraw()
	queue_redraw()
	overlay.queue_redraw()

	stats_timer += delta
	if stats_timer >= 0.5:
		stats_timer = 0.0
		var s := compute_stats()
		history_timer += 0.5
		if history_timer >= 1.0:
			history_timer = 0.0
			history.append(s)
			if history.size() > 240:
				history.pop_front()
		ui.refresh_stats(s)
		if log_mode and sim_time >= next_log:
			next_log += 30.0 if not day_on() else float(settings.day) / 6.0
			_log(s)
	if capture_dir != "":
		_capture()


# --------------------------------------------
#  Day and night
# --------------------------------------------
func day_on() -> bool:
	return float(settings.day) > 0.0


## Time of day, 0..1: 0 midnight, 0.25 sunrise, 0.5 noon, 0.75 sunset.
func time_of_day() -> float:
	if not day_on():
		return 0.5
	return fposmod(DAWN_TOD + sim_time / float(settings.day), 1.0)


## How high the sun is, from −1 (midnight) to +1 (noon).
func sun_height() -> float:
	return -cos(TAU * time_of_day())


## 0 at night, 1 in full day. With the cycle off it stays 0: the original night garden.
func daylight() -> float:
	if not day_on():
		return 0.0
	return smoothstep(-0.15, 0.25, sun_height())


func part_of_day() -> String:
	if not day_on():
		return "endless night"
	var e := sun_height()
	if e > 0.35:
		return "day"
	if e > -0.12:
		return "dawn" if time_of_day() < 0.5 else "dusk"
	return "night"


## Who is awake: bees and hummingbirds by day, moths from dusk, beetles at night.
func activity(kind: String) -> float:
	if not day_on():
		return 0.0 if kind == "firefly" else 1.0
	var e := sun_height()
	match kind:
		"bee":
			return smoothstep(0.0, 0.35, e)
		"hummingbird":
			return smoothstep(-0.05, 0.3, e)    # up a little earlier than the bees
		"moth":
			return 1.0 - smoothstep(-0.1, 0.15, e)
		"beetle":
			return 1.0 - smoothstep(-0.25, 0.0, e)
		"firefly":
			return 1.0 - smoothstep(-0.15, 0.1, e)
	return 1.0


func step(dt: float) -> void:
	sim_time += dt
	var night := 1.0 - daylight()

	for f in flowers:
		f.age += dt
		f.nectar_left = minf(1.0, f.nectar_left + (0.1 + 0.3 * f.g.nectar) * dt)
		# scent drifts off open flowers, most of all at night
		if f.is_open() and wisps.size() < MAX_WISPS and randf() < 0.8 * f.g.scent * f.g.scent * (0.25 + 0.75 * night) * dt:
			wisps.append({"pos": f.pos + Vector2.from_angle(randf() * TAU) * f.radius() * 0.5,
				"vel": Vector2(randf_range(4, 12), randf_range(-14, -6)), "life": 3.0, "seed": randf() * TAU})
		if not f.announced and f.age > 3.0:
			f.announced = true
			if f.g.moon:
				moonflowers_bloomed += 1
				if announce:
					pop_text(f.pos + Vector2(0, -34), "a moonflower bloomed!", Color(0.85, 0.9, 1.0), 2.5)
					for i in 8:
						sparkle(f.pos, Color(0.85, 0.9, 1.0))
		if f.age >= f.life and not f.dead:
			f.dead = true
			set_seed(f)
	flowers = flowers.filter(func(f: Flower) -> bool: return not f.dead)
	if selected and selected.dead:
		selected = null

	# Wild seeds blow in from outside the garden (gene flow), faster if the
	# garden is nearly empty so it never dies out completely
	var rate: float = float(settings.wild) / 60.0
	if flowers.size() < 20:
		rate += 1.0
	wild_acc += rate * dt
	while wild_acc >= 1.0:
		wild_acc -= 1.0
		var spot := random_spot()
		if spot.x >= 0.0:
			add_flower(spot, Genome.wild(MOON_FREQ * 0.5), -randf_range(0.5, 2.0))

	sync_familiars()
	update_fireflies(dt)
	for p in familiars:
		update_familiar(p, dt)
	familiars = familiars.filter(func(p: Familiar) -> bool:
		return not (p.leaving and (p.pos.x < -60 or p.pos.x > W + 60 or p.pos.y < -60 or p.pos.y > H + 60)))


## A pollinated flower drops seeds when it dies. Each seed gets one gamete
## from the mother and one from a random pollen grain she received.
func set_seed(mother: Flower) -> void:
	if mother.pollen.is_empty():
		return
	var n := mini(mother.pollen.size() + (1 if randf() < 0.5 else 0), 3)
	for i in n:
		var pollen: Dictionary = mother.pollen[randi() % mother.pollen.size()]
		var child := Genome.from_gametes(mother.g.gamete(settings.mutation), pollen)
		var spot := spot_near(mother.pos)
		if spot.x < 0.0:
			continue
		add_flower(spot, child, -randf_range(1.0, 4.0))


# --------------------------------------------
#  Familiars
# --------------------------------------------
static func hue_dist(a: float, b: float) -> float:
	var d := absf(a - b)
	return minf(d, 1.0 - d)


## How much a familiar likes a flower (real pollination syndromes):
##   bees: blue / violet (they see into the ultraviolet, not red)
##   hummingbirds: red, nectar-rich, pointy tubular petals
##   moths: scent first, then pale, glowing flowers that show up in moonlight
##   beetles: strong scent, open bowl-shaped (round) flowers, pale or dull colours
func preference(kind: String, g: Genome) -> float:
	match kind:
		"bee":
			return 0.04 + exp(-pow(hue_dist(g.hue, 0.7) / 0.1, 2.0)) * g.sat * (0.5 + 0.5 * g.nectar) * (0.85 + 0.3 * g.scent)
		"hummingbird":
			return 0.04 + exp(-pow(hue_dist(g.hue, 0.0) / 0.07, 2.0)) * g.sat * (0.2 + g.nectar) * (0.5 + 0.5 * g.shape)
		"moth":
			return 0.04 + pow(g.scent * 0.4 + (1.0 - g.sat) * 0.3 + g.glow * 0.3, 2.0) * 2.0 * (0.5 + 0.5 * g.nectar)
		"beetle":
			return 0.04 + g.scent * g.scent * 1.6 * (0.4 + 0.6 * (1.0 - g.shape)) * (0.6 + 0.4 * (1.0 - g.sat)) * (0.7 + 0.3 * g.nectar)
	return 0.0


## How far away a familiar notices a flower (px). Night foragers follow their
## noses: a strongly scented flower can be smelled from four times as far.
func reach(kind: String, g: Genome) -> float:
	if kind == "moth" or kind == "beetle":
		return 240.0 * (0.5 + 1.5 * g.scent)
	return 240.0


func sync_familiars() -> void:
	for kind in KINDS:
		var want := int(round(float(settings[kind]) * activity(kind)))
		var active: Array[Familiar] = []
		for p in familiars:
			if p.kind == kind and not p.leaving:
				active.append(p)
		while active.size() < want:
			var p := Familiar.new()
			p.kind = kind
			p.pos = edge_pos()
			p.heading = (Vector2(W, H) / 2.0 - p.pos).angle()
			familiars.append(p)
			active.append(p)
		for i in range(want, active.size()):
			active[i].leaving = true
			active[i].target = null


func edge_pos() -> Vector2:
	match randi() % 4:
		0:
			return Vector2(randf() * W, -30)
		1:
			return Vector2(randf() * W, H + 30)
		2:
			return Vector2(-30, randf() * H)
	return Vector2(W + 30, randf() * H)


func choose_flower(p: Familiar) -> Flower:
	var n := flowers.size()
	if n == 0:
		return null
	var cands: Array[Flower] = []
	var weights: Array[float] = []
	var total := 0.0
	for i in 14:
		var f := flowers[randi() % n]
		if not f.is_open() or f == p.last:
			continue
		var d := p.pos.distance_to(f.pos)
		var w := preference(p.kind, f.g) * (0.15 + f.nectar_left) / (1.0 + pow(d / reach(p.kind, f.g), 2.0))
		cands.append(f)
		weights.append(w)
		total += w
	if total <= 0.0:
		return null
	var r := randf() * total
	for i in cands.size():
		r -= weights[i]
		if r <= 0.0:
			return cands[i]
	return cands[-1]


func update_familiar(p: Familiar, dt: float) -> void:
	var sp: Dictionary = SPECIES[p.kind]
	var speed: float = sp.speed
	p.phase += dt * float(sp.flap)

	if p.leaving:
		var out := (p.pos - Vector2(W, H) / 2.0).normalized()
		p.vel = p.vel.lerp(out * speed, 2.0 * dt)
		p.pos += p.vel * dt
		_face(p)
		return

	if p.target and (p.target.dead or not p.target.is_open()):
		p.target = null
		p.hover = 0.0

	if p.target == null:
		p.think -= dt
		if p.think <= 0.0:
			p.target = choose_flower(p)
			p.think = 0.4
		# meander, curving back toward the middle near the edges
		p.heading += randf_range(-2.5, 2.5) * dt
		var home := Vector2(W, H) / 2.0 - p.pos
		if absf(home.x) > W * 0.4 or absf(home.y) > H * 0.4:
			p.heading = lerp_angle(p.heading, home.angle(), 1.5 * dt)
		p.vel = p.vel.lerp(Vector2.from_angle(p.heading) * speed * 0.5, 2.0 * dt)
	elif p.hover > 0.0:
		# sipping nectar
		p.hover -= dt
		var sip := p.target.pos + Vector2(sin(p.phase * 0.1) * 3.0, -6.0 + cos(p.phase * 0.07) * 2.0)
		p.pos = p.pos.lerp(sip, 6.0 * dt)
		p.vel = Vector2.ZERO
		if p.hover <= 0.0:
			visit(p, p.target)
			p.last = p.target
			p.target = null
			p.think = randf_range(0.05, 0.3)
			p.heading = randf() * TAU
			p.vel = Vector2.from_angle(p.heading) * speed * 0.4
		return
	else:
		var to := p.target.pos - p.pos
		var d := to.length()
		if d < 8.0:
			var hv: Vector2 = sp.hover
			p.hover = randf_range(hv.x, hv.y)
		else:
			var desired := to / d * speed * clampf(d / 60.0, 0.35, 1.0)
			p.vel = p.vel.lerp(desired, 4.0 * dt)
			p.heading = p.vel.angle()

	# a little flutter sideways to the direction of flight
	var side := p.vel.orthogonal().normalized() * sin(p.phase * 0.15) * 14.0
	p.pos += (p.vel + side) * dt
	_face(p)


func _face(p: Familiar) -> void:
	if absf(p.vel.x) > 5.0:
		p.face = signf(p.vel.x)


func visit(p: Familiar, f: Flower) -> void:
	f.nectar_left = maxf(0.0, f.nectar_left - 0.6)
	# Deliver pollen from a different flower (flowers can't pollinate themselves)
	if not p.carrying.is_empty() and p.carry_from != f.id and f.pollen.size() < 4:
		f.pollen.append(p.carrying)
		if randf() < 0.35:
			sparkle(f.pos, Color(1.0, 0.85, 0.4))
	p.carrying = f.g.gamete(settings.mutation)
	p.carry_from = f.id


# --------------------------------------------
#  Particles
# --------------------------------------------
func sparkle(at: Vector2, color: Color) -> void:
	if particles.size() > 200:
		return
	particles.append({"pos": at, "vel": Vector2.from_angle(randf() * TAU) * randf_range(15, 45),
		"life": 1.0, "max": 1.0, "color": color, "text": ""})


func pop_text(at: Vector2, text: String, color: Color, life := 1.4) -> void:
	particles.append({"pos": at, "vel": Vector2(0, -18), "life": life, "max": life,
		"color": color, "text": text})


func update_particles(dt: float) -> void:
	for p in particles:
		p.pos += p.vel * dt
		p.vel *= 0.96
		p.life -= dt
	particles = particles.filter(func(p: Dictionary) -> bool: return p.life > 0.0)
	for w in wisps:
		w.seed += dt * 1.3
		w.pos += (w.vel + Vector2(sin(w.seed) * 6.0, 0.0)) * dt
		w.life -= dt
	wisps = wisps.filter(func(w: Dictionary) -> bool: return w.life > 0.0)


## Fireflies: glowing scenery from dusk on (they rarely pollinate, so they don't visit flowers).
func update_fireflies(dt: float) -> void:
	var want := int(round(MAX_FIREFLIES * activity("firefly")))
	while fireflies.size() < want:
		fireflies.append({"pos": Vector2(randf_range(MARGIN, W - MARGIN), randf_range(MARGIN, H - MARGIN)),
			"heading": randf() * TAU, "phase": randf() * TAU, "rate": randf_range(1.6, 3.2), "fade": 0.0, "leaving": false})
	var keep := 0
	for f in fireflies:
		keep += 1
		f.leaving = keep > want
		f.fade = clampf(f.fade + (-0.5 if f.leaving else 0.5) * dt, 0.0, 1.0)
		f.phase += f.rate * dt
		f.heading += randf_range(-1.5, 1.5) * dt
		var home: Vector2 = Vector2(W, H) / 2.0 - f.pos
		if absf(home.x) > W * 0.42 or absf(home.y) > H * 0.42:
			f.heading = lerp_angle(f.heading, home.angle(), 1.2 * dt)
		f.pos += Vector2.from_angle(f.heading) * 18.0 * dt
	fireflies = fireflies.filter(func(f: Dictionary) -> bool: return not (f.leaving and f.fade <= 0.0))


# --------------------------------------------
#  Drawing
# --------------------------------------------
func update_multimesh() -> void:
	var n := 0
	for f in flowers:
		if f.age <= 0.0:
			continue
		var s := f.radius() * 2.0 * QUAD_PAD
		mm.set_instance_transform_2d(n, Transform2D(f.rot, Vector2(s, s), 0.0, f.pos))
		mm.set_instance_color(n, Color(f.g.shape, f.bloom(), 1.0 if f.g.moon else 0.0, f.fade()))
		mm.set_instance_custom_data(n, Color(f.g.hue, f.g.sat, f.g.glow, (f.g.petals - 3) / 6.0))
		n += 1
	mm.visible_instance_count = n


func _draw() -> void:
	# seeds waiting in the soil
	for f in flowers:
		if f.age <= 0.0:
			var tw := 0.5 + 0.5 * sin(sim_time * 4.0 + f.id)
			draw_circle(f.pos, 2.0, Color(1.0, 0.85, 0.5, 0.35 + 0.4 * tw), true, -1.0, true)

	# scent drifting off the flowers
	for w in wisps:
		var t: float = w.life / 3.0
		draw_circle(w.pos, 2.0 + 5.0 * (1.0 - t), Color(0.92, 0.82, 1.0, 0.16 * t * minf(1.0, (1.0 - t) * 6.0)), true, -1.0, true)

	_draw_sky_clock()

	for p in familiars:
		var sp: Dictionary = SPECIES[p.kind]
		var frames: Array = tex[p.kind]
		var t: Texture2D = frames[0] if sin(p.phase) > 0.0 else frames[1]
		var k: float = float(sp.px) / t.get_width()
		var tilt := clampf(p.vel.y / 400.0, -0.35, 0.35) * p.face
		draw_set_transform(p.pos, tilt, Vector2(k * p.face, k))
		draw_texture(t, -t.get_size() / 2.0)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		if not p.carrying.is_empty():
			# a dusting of pollen
			draw_circle(p.pos + Vector2(-4.0 * p.face, 6), 2.2, Color(1.0, 0.85, 0.35, 0.9), true, -1.0, true)

	for f in fireflies:
		var b: float = pow(maxf(0.0, sin(f.phase)), 6.0) * f.fade
		if b > 0.01:
			draw_circle(f.pos, 11.0, Color(0.75, 1.0, 0.35, 0.07 * b), true, -1.0, true)
			draw_circle(f.pos, 5.0, Color(0.8, 1.0, 0.4, 0.22 * b), true, -1.0, true)
			draw_circle(f.pos, 1.8, Color(0.95, 1.0, 0.7, 0.95 * b), true, -1.0, true)

	for p in particles:
		var t: float = p.life / p.max
		var c: Color = p.color
		c.a = minf(1.0, t * 2.0)
		if p.text == "":
			draw_circle(p.pos, 2.5 * t + 0.5, c, true, -1.0, true)
		else:
			draw_string(font, p.pos - Vector2(160, 0), p.text, HORIZONTAL_ALIGNMENT_CENTER, 320, 20, c)


## A soft sun crossing the top of the garden by day, and a small moon by night.
func _draw_sky_clock() -> void:
	if not day_on() or reel_mode:
		return
	var tod := time_of_day()
	var e := sun_height()
	if e > -0.1:
		var k := fposmod(tod - 0.25, 1.0) / 0.5             # 0 at sunrise, 1 at sunset
		var pos := Vector2(lerpf(W * 0.08, W * 0.92, k), H * (0.24 - 0.1 * maxf(e, 0.0)))
		var a := smoothstep(-0.1, 0.1, e)
		for i in 6:
			draw_circle(pos, 14.0 + i * 9.0, Color(1.0, 0.82, 0.5, 0.035 * a), true, -1.0, true)
		draw_circle(pos, 9.0, Color(1.0, 0.9, 0.62, 0.75 * a), true, -1.0, true)
	if e < 0.1:
		var k := fposmod(tod - 0.75, 1.0) / 0.5             # 0 at dusk, 1 at dawn
		var pos := Vector2(lerpf(W * 0.08, W * 0.92, k), H * (0.24 - 0.1 * maxf(-e, 0.0)))
		var a := 1.0 - smoothstep(-0.1, 0.1, e)
		for i in 4:
			draw_circle(pos, 12.0 + i * 7.0, Color(0.8, 0.86, 1.0, 0.025 * a), true, -1.0, true)
		draw_circle(pos, 8.0, Color(0.9, 0.93, 1.0, 0.7 * a), true, -1.0, true)
		draw_circle(pos + Vector2(3.5, -2.0), 7.0, ground_colour(), true, -1.0, true)   # crescent


## The ground: black in wall mode; with daylight colours on, a soft meadow by
## day, a warm glow at dawn and dusk, and black again at night.
func ground_colour() -> Color:
	if float(settings.daylight) < 0.5 or not day_on():
		return Color.BLACK
	var e := sun_height()
	var c := Color.BLACK.lerp(Color(0.3, 0.2, 0.18), smoothstep(-0.2, 0.05, e))
	return c.lerp(Color(0.34, 0.44, 0.29), smoothstep(0.05, 0.4, e))


func _draw_ground() -> void:
	var c := ground_colour()
	if c != Color.BLACK:
		ground.draw_rect(Rect2(0, 0, W, H), c)


func _draw_overlay() -> void:
	if selected == null or (not ui.visible and not reel_mode):
		return
	var f := selected
	var card := card_layout(f)
	overlay.draw_arc(f.pos, card.ring, 0, TAU, 48, Color(1, 1, 1, 0.7), 1.5, true)
	overlay.draw_style_box(card_box, card.rect)
	var lines: Array = card.lines
	var rects: Array = card.line_rects
	var pos: Vector2 = card.rect.position
	for i in lines.size():
		var l: Array = lines[i]
		var size: int = l[2]
		var y: float = (rects[i] as Rect2).position.y + 2.0
		overlay.draw_string(font, Vector2(pos.x + 12, y + font.get_ascent(size)), l[0], HORIZONTAL_ALIGNMENT_LEFT, card.rect.size.x - 20, size, l[1])


## Where the genome card sits (world coords): its rect, its text lines and one
## rect per line, so the reel can circle a single line.
func card_layout(f: Flower) -> Dictionary:
	var r := f.radius() * 1.25 + 4.0
	var g := f.g
	var lines := [
		["Flower #%d · generation %d" % [f.id, g.gen], Color(1.0, 0.9, 0.98), 15],
		["%s · %d petals · %s%s" % [g.colour_name(), g.petals, "pointy" if g.shape > 0.5 else "round", " · fragrant" if g.scent > 0.6 else ""], Color(0.9, 0.85, 1.0), 13],
		["moon gene: %s" % g.moon_label(), Color(0.8, 0.88, 1.0), 13],
	]
	for i in Genome.N:
		var va: float = g.a[i]
		var vb: float = g.b[i]
		lines.append(["%-7s %.2f | %.2f" % [Genome.GENE_NAMES[i], va, vb], Color(0.75, 0.72, 0.82), 12])
	lines.append(["pollen received: %d · %s" % [f.pollen.size(), "will set seed" if f.pollen.size() > 0 else "unpollinated"], Color(1.0, 0.85, 0.45), 12])
	lines.append(["shift+click another flower to cross-pollinate", Color(0.7, 0.65, 0.75), 11])

	var w := 300.0
	var h := 20.0
	for l in lines:
		h += float(l[2]) + 6.0
	var pos := f.pos + Vector2(r + 14, -h / 2.0)
	if pos.x + w > W - 8:
		pos.x = f.pos.x - r - 14 - w
	pos.y = clampf(pos.y, 8, H - h - 8)
	var rects := []
	var y := pos.y + 10.0
	for l in lines:
		var size: int = l[2]
		rects.append(Rect2(pos.x + 8, y - 2, w - 16, size + 6))
		y += size + 6.0
	return {"rect": Rect2(pos, Vector2(w, h)), "ring": r, "lines": lines, "line_rects": rects}


# --------------------------------------------
#  Stats (for the grimoire charts)
# --------------------------------------------
func compute_stats() -> Dictionary:
	var hues := PackedFloat32Array()
	hues.resize(24)
	var n := 0
	var glow := 0.0
	var nectar := 0.0
	var scent := 0.0
	var moon_alleles := 0
	var moon_flowers := 0
	var gen_sum := 0
	for f in flowers:
		if f.age <= 0.0:
			continue
		n += 1
		var g := f.g
		if g.moon:
			moon_flowers += 1
		else:
			hues[int(g.hue * 24.0) % 24] += g.sat
		glow += g.glow
		nectar += g.nectar
		scent += g.scent
		moon_alleles += int(g.moon_a) + int(g.moon_b)
		gen_sum += g.gen
	var q := moon_alleles / maxf(2.0 * n, 1.0)
	var counts := {}
	for k in KINDS:
		counts[k] = 0
	for p in familiars:
		if not p.leaving:
			counts[p.kind] += 1
	return {
		"n": n, "hues": hues, "glow": glow / maxf(n, 1), "nectar": nectar / maxf(n, 1), "scent": scent / maxf(n, 1),
		"q": q, "moon_frac": float(moon_flowers) / maxf(n, 1), "hw": q * q,
		"gen": gen_sum / maxf(n, 1), "max_gen": max_gen, "bloomed": moonflowers_bloomed,
		"familiars": counts, "time": sim_time, "part": part_of_day(), "tod": time_of_day(),
	}


func _log(s: Dictionary) -> void:
	var hues: PackedFloat32Array = s.hues
	var best := 0
	for i in 24:
		if hues[i] > hues[best]:
			best = i
	print("t=%4ds %-5s flowers=%3d gen=%.1f q(moon)=%.2f moonflowers=%.0f%% (HW %.0f%%) glow=%.2f nectar=%.2f scent=%.2f top hue=%s out=%s" % [
		int(s.time), s.part, s.n, s.gen, s.q, s.moon_frac * 100.0, s.hw * 100.0, s.glow, s.nectar, s.scent,
		Genome.hue_name((best + 0.5) / 24.0), s.familiars])


func _capture() -> void:
	if capture_hud and selected == null:
		# show off the genome card: pick a blooming flower near the middle
		for f in flowers:
			if f.is_open() and f.pos.distance_to(Vector2(W * 0.62, H * 0.5)) < 160.0:
				selected = f
				break
	if frame_count % capture_every == 0:
		var path := capture_dir.path_join("cap_%05d.png" % frame_count)
		get_viewport().get_texture().get_image().save_png(path)
		var s := compute_stats()
		print("saved %s  flowers=%d moonflowers=%d" % [path.get_file(), s.n, int(s.moon_frac * s.n)])
	if capture_frames > 0 and frame_count >= capture_frames:
		get_tree().quit()


# --------------------------------------------
#  Input
# --------------------------------------------
func flower_at(p: Vector2) -> Flower:
	var best: Flower = null
	var best_d := 1e9
	for f in flowers:
		if f.age <= 0.0:
			continue
		var d := f.pos.distance_to(p)
		if d < f.radius() * 1.3 and d < best_d:
			best = f
			best_d = d
	return best


func _unhandled_input(event: InputEvent) -> void:
	if capture_dir != "" or log_mode or reel_mode:
		return
	if event is InputEventMouseButton and event.pressed:
		var m := get_global_mouse_position()
		if event.button_index == MOUSE_BUTTON_LEFT:
			var f := flower_at(m)
			if event.shift_pressed and selected and f and f != selected:
				hand_pollinate(selected, f)
			else:
				selected = f
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if is_free(m) and flowers.size() < MAX_FLOWERS:
				add_flower(m, Genome.wild(MOON_FREQ), -0.5)
				pop_text(m + Vector2(0, -20), "sown", Color(1.0, 0.85, 0.5))
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_R:
				reset_garden()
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


## The witch's tweezers: dab pollen from one flower onto another.
func hand_pollinate(from: Flower, to: Flower) -> void:
	if to.pollen.size() >= 4:
		to.pollen.pop_front()
	var pollen := from.g.gamete(settings.mutation)
	to.pollen.append(pollen)
	pop_text(to.pos + Vector2(0, -28), "pollinated!", Color(1.0, 0.85, 0.45))
	for i in 6:
		sparkle(to.pos, Color(1.0, 0.85, 0.45))
	# This grain carries one moon allele; the egg's is still a coin flip.
	if pollen.m:
		var chance := (int(to.g.moon_a) + int(to.g.moon_b)) * 50
		if chance > 0:
			pop_text(to.pos + Vector2(0, -50), "this pollen carries m · %d%% moonflower chance per seed" % chance,
				Color(0.8, 0.88, 1.0), 2.5)


func set_brightness(v: float) -> void:
	brightness = clampf(v, 0.2, 1.0)
	dimmer.color = Color(brightness, brightness, brightness)
