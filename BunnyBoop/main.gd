# ============================================
#  Bunny Boop: a predator–prey sim (Godot 4)
#  Clover hearts → Bunnies → Kittens in bows
#  On true black, made for a projector.
# ============================================
extends Node2D

const W := 1280
const H := 720

const INITIAL_PREY := 90
const INITIAL_PREDATORS := 5
const MAX_PREY := 420
const MAX_PREDATORS := 55

const CELL_SIZE := 16           # clover grid resolution
const GRASS_REGROW_TIME := 1100 # sim steps until an eaten clover regrows

const PREY := {                 # bunnies
	"max_speed": 2.0,
	"max_force": 0.15,
	"vision": 75.0,
	"size": 14.0,
	"energy_start": 50.0,
	"energy_max": 100.0,
	"reproduce_at": 80.0,
	"metabolism": 0.12,
	"grass_energy": 12.0,
	"flee_strength": 2.5,
}

const PREDATOR := {             # kittens
	"max_speed": 2.5,
	"max_force": 0.12,
	"vision": 120.0,
	"size": 22.0,
	"energy_start": 150.0,
	"energy_max": 260.0,
	"reproduce_at": 250.0,
	"metabolism": 0.32,
	"prey_energy": 38.0,
}

const BUNNY_COLOR := Color(1.0, 0.6, 0.82)
const KITTEN_COLOR := Color(0.72, 0.6, 1.0)
const BOOP_COLOR := Color(1.0, 0.4, 0.7)
const BUNNY_PX := 52.0          # drawn sprite widths
const KITTEN_PX := 70.0
const MAX_PARTICLES := 160

var prey: Array[Agent] = []
var predators: Array[Agent] = []
var grass := PackedInt32Array()   # 0 = fully grown, >0 = steps until regrown
var grid_cols: int
var grid_rows: int
var world_size := Vector2(W, H)
var history: Array[Vector2i] = [] # x = bunnies, y = kittens
var paused := false
var frame_count := 0
var sim_time := 0.0
var particles: Array[Dictionary] = []

var tex_bunny: ImageTexture
var tex_kitten: ImageTexture
var tex_heart: ImageTexture
var grass_image: Image
var grass_texture: ImageTexture
var grass_bytes := PackedByteArray()
var food: ColorRect
var hud: Node2D
var dimmer: CanvasModulate
var font: Font
var hud_box := StyleBoxFlat.new()
var brightness := 1.0
var log_mode := false
var speed := 1
## Capture mode (for README screenshots):
##   godot --path . -- --capture=/some/dir --every=600 --frames=6000 [--hud]
## Hides the HUD unless --hud, ignores input, saves a PNG every N frames, quits.
var capture_dir := ""
var capture_every := 600
var capture_frames := 0
var capture_hud := false


# --------------------------------------------
#  Base agent (steering behaviours)
# --------------------------------------------
class Agent:
	var pos: Vector2
	var vel: Vector2
	var acc := Vector2.ZERO
	var energy: float
	var wander_theta: float
	var dead := false
	var is_predator: bool
	# purely cosmetic
	var phase := randf() * TAU
	var face := 1.0
	var happy := 0.0
	var grow := 1.0

	var max_speed: float
	var max_force: float
	var vision: float
	var size: float
	var energy_max: float
	var reproduce_at: float
	var metabolism: float

	func _init(p: Vector2, cfg: Dictionary, predator: bool, e: float = -1.0) -> void:
		pos = p
		is_predator = predator
		max_speed = cfg.max_speed
		max_force = cfg.max_force
		vision = cfg.vision
		size = cfg.size
		energy_max = cfg.energy_max
		reproduce_at = cfg.reproduce_at
		metabolism = cfg.metabolism
		energy = cfg.energy_start if e < 0.0 else e
		vel = Vector2.from_angle(randf() * TAU) * randf_range(0.5, max_speed)
		wander_theta = randf() * TAU

	func apply_force(f: Vector2) -> void:
		acc += f

	func seek(target: Vector2) -> Vector2:
		var desired: Vector2 = (target - pos).normalized() * max_speed
		return (desired - vel).limit_length(max_force)

	func flee(target: Vector2) -> Vector2:
		var desired: Vector2 = (pos - target).normalized() * max_speed
		return (desired - vel).limit_length(max_force)

	func wander() -> Vector2:
		wander_theta += randf_range(-0.35, 0.35)
		var ahead: Vector2 = vel.normalized() * 30.0
		var offset: Vector2 = Vector2.from_angle(wander_theta + vel.angle()) * 12.0
		return seek(pos + ahead + offset) * 0.5

	func update(world: Vector2) -> void:
		vel = (vel + acc).limit_length(max_speed)
		pos += vel
		acc = Vector2.ZERO

		# Wrap around the world edges
		pos.x = fposmod(pos.x, world.x)
		pos.y = fposmod(pos.y, world.y)

		# Moving fast costs more energy
		var speed_factor: float = 0.6 + 0.4 * (vel.length() / max_speed)
		energy -= metabolism * speed_factor
		if energy <= 0.0:
			dead = true

		# Cosmetics: hop, face the way we're going, settle down after excitement
		phase += 0.08 + 0.22 * vel.length() / max_speed
		if absf(vel.x) > 0.25:
			face = signf(vel.x)
		happy = maxf(happy - 1.0 / 60.0, 0.0)
		grow = minf(grow + 0.01, 1.0)

	## Halves energy and returns true if this agent should have a child.
	func try_reproduce(current_count: int, max_count: int) -> bool:
		if dead or energy < reproduce_at or current_count >= max_count:
			return false
		energy /= 2.0
		return true


# --------------------------------------------
#  Setup / reset
# --------------------------------------------
func _ready() -> void:
	grid_cols = W / CELL_SIZE
	grid_rows = H / CELL_SIZE
	var args := OS.get_cmdline_user_args()
	log_mode = "--log" in args
	for a in args:
		if a.begins_with("--speed="):
			speed = maxi(1, a.get_slice("=", 1).to_int())
		elif a.begins_with("--capture="):
			capture_dir = a.get_slice("=", 1)
		elif a.begins_with("--every="):
			capture_every = maxi(1, a.get_slice("=", 1).to_int())
		elif a.begins_with("--frames="):
			capture_frames = a.get_slice("=", 1).to_int()
		elif a == "--hud":
			capture_hud = true

	tex_bunny = Sprites.bunny()
	tex_kitten = Sprites.kitten()
	tex_heart = Sprites.heart()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	grass_bytes.resize(grid_cols * grid_rows)
	grass_image = Image.create_from_data(grid_cols, grid_rows, false, Image.FORMAT_R8, grass_bytes)
	grass_texture = ImageTexture.create_from_image(grass_image)

	# Clover field, drawn behind the animals
	food = ColorRect.new()
	food.size = world_size
	food.show_behind_parent = true
	food.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var food_mat := ShaderMaterial.new()
	food_mat.shader = load("res://food.gdshader")
	food_mat.set_shader_parameter("grass", grass_texture)
	food_mat.set_shader_parameter("grid", Vector2(grid_cols, grid_rows))
	food.material = food_mat
	add_child(food)

	# Soft black edges so there's no rectangle on the wall
	var vignette := ColorRect.new()
	vignette.size = world_size
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_mat := ShaderMaterial.new()
	vig_mat.shader = load("res://vignette.gdshader")
	vignette.material = vig_mat
	add_child(vignette)

	# HUD sits on top of everything and hides with H
	hud = Node2D.new()
	hud.draw.connect(_draw_hud)
	add_child(hud)

	dimmer = CanvasModulate.new()
	add_child(dimmer)
	if capture_dir != "":
		hud.visible = capture_hud

	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Arial Rounded MT Bold", "Avenir Next", "Helvetica Neue"])
	font = sys
	hud_box.bg_color = Color(0.06, 0.03, 0.08, 0.85)
	hud_box.border_color = Color(1.0, 0.6, 0.85, 0.35)
	hud_box.set_border_width_all(1)
	hud_box.set_corner_radius_all(12)
	reset_sim()


func reset_sim() -> void:
	prey.clear()
	predators.clear()
	history.clear()
	particles.clear()

	grass.resize(grid_cols * grid_rows)
	for i in grass.size():
		grass[i] = 0 if randf() < 0.7 else randi() % GRASS_REGROW_TIME

	for i in INITIAL_PREY:
		prey.append(Agent.new(random_world_pos(), PREY, false))
	for i in INITIAL_PREDATORS:
		predators.append(Agent.new(random_world_pos(), PREDATOR, true))


func edge_pos() -> Vector2:
	return Vector2(randf() * W, 0.0) if randf() < 0.5 else Vector2(0.0, randf() * H)


func random_world_pos() -> Vector2:
	return Vector2(randf() * W, randf() * H)


# --------------------------------------------
#  Main loop (fixed 60 steps/s)
# --------------------------------------------
func _physics_process(delta: float) -> void:
	if not paused:
		for i in speed:
			step()
		sim_time += delta
	update_particles(delta)
	queue_redraw()
	hud.queue_redraw()
	if capture_dir != "":
		_capture()


func _capture() -> void:
	if frame_count > 0 and frame_count % capture_every == 0:
		var path := capture_dir.path_join("cap_%05d.png" % frame_count)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved %s  bunnies=%d kittens=%d" % [path, prey.size(), predators.size()])
	if capture_frames > 0 and frame_count >= capture_frames:
		get_tree().quit()


func step() -> void:
	frame_count += 1
	update_grass()

	for p in prey:
		behave_prey(p)
	for p in predators:
		behave_predator(p)

	for p in prey:
		p.update(world_size)
	for p in predators:
		p.update(world_size)

	# Reproduction
	var new_prey: Array[Agent] = []
	for p in prey:
		if p.try_reproduce(prey.size() + new_prey.size(), MAX_PREY):
			new_prey.append(make_child(p, PREY))
	prey.append_array(new_prey)

	var new_preds: Array[Agent] = []
	for p in predators:
		if p.try_reproduce(predators.size() + new_preds.size(), MAX_PREDATORS):
			var kit := make_child(p, PREDATOR)
			new_preds.append(kit)
			pop_text(kit.pos + Vector2(0, -30), "mew!", KITTEN_COLOR)
	predators.append_array(new_preds)

	# Remove dead agents
	prey = prey.filter(func(a: Agent) -> bool: return not a.dead)
	predators = predators.filter(func(a: Agent) -> bool: return not a.dead)

	# Strays wander in so nothing stays extinct (an all-night wall needs this)
	if frame_count % 180 == 0:
		if prey.size() < 6:
			for i in 4:
				var b := Agent.new(edge_pos(), PREY, false)
				prey.append(b)
		if predators.is_empty() and prey.size() > 80 and randf() < 0.5:
			var k := Agent.new(edge_pos(), PREDATOR, true)
			predators.append(k)
			pop_text(k.pos + Vector2(0, -30), "hewwo", KITTEN_COLOR)

	# Record populations every few steps
	if frame_count % 5 == 0:
		history.append(Vector2i(prey.size(), predators.size()))
		if history.size() > 600:
			history.pop_front()
	if log_mode and frame_count % 300 == 0:
		print("t=%ds  bunnies=%d  kittens=%d" % [frame_count / 60, prey.size(), predators.size()])


func make_child(parent: Agent, cfg: Dictionary) -> Agent:
	var offset: Vector2 = Vector2.from_angle(randf() * TAU) * parent.size
	var child := Agent.new(parent.pos + offset, cfg, parent.is_predator, parent.energy)
	child.grow = 0.4
	if randf() < 0.35:
		pop_heart(child.pos, BUNNY_COLOR if not parent.is_predator else KITTEN_COLOR, 0.35)
	return child


# --------------------------------------------
#  Clover
# --------------------------------------------
func update_grass() -> void:
	for i in grass.size():
		if grass[i] > 0:
			grass[i] -= 1


func grass_index_at(pos: Vector2) -> int:
	var c: int = clampi(int(pos.x / CELL_SIZE), 0, grid_cols - 1)
	var r: int = clampi(int(pos.y / CELL_SIZE), 0, grid_rows - 1)
	return r * grid_cols + c


func refresh_grass_texture() -> void:
	for i in grass.size():
		grass_bytes[i] = 255 - int(255.0 * grass[i] / GRASS_REGROW_TIME)
	grass_image.set_data(grid_cols, grid_rows, false, Image.FORMAT_R8, grass_bytes)
	grass_texture.update(grass_image)


# --------------------------------------------
#  Bunnies
# --------------------------------------------
func behave_prey(p: Agent) -> void:
	if p.dead:
		return

	# Flee from every kitten in sight, closer ones matter more
	var flee_force := Vector2.ZERO
	var threatened := false
	for pr in predators:
		var d: float = p.pos.distance_to(pr.pos)
		if d < p.vision:
			flee_force += p.flee(pr.pos) * (1.0 - d / p.vision)
			threatened = true

	if threatened:
		p.apply_force(flee_force * PREY.flee_strength)
	else:
		p.apply_force(p.wander())

	# Nibble the clover under its feet
	var idx := grass_index_at(p.pos)
	if grass[idx] == 0 and p.energy < p.energy_max:
		p.energy = minf(p.energy + PREY.grass_energy, p.energy_max)
		grass[idx] = GRASS_REGROW_TIME
		if randf() < 0.004:
			pop_text(p.pos + Vector2(0, -22), "nom", Color(0.6, 1.0, 0.8))


# --------------------------------------------
#  Kittens
# --------------------------------------------
func behave_predator(p: Agent) -> void:
	if p.dead:
		return

	# Find the nearest bunny in sight
	var closest: Agent = null
	var closest_d: float = p.vision
	for q in prey:
		if q.dead:
			continue
		var d: float = p.pos.distance_to(q.pos)
		if d < closest_d:
			closest_d = d
			closest = q

	if closest:
		p.apply_force(p.seek(closest.pos) * 1.5)

		# Boop!
		if closest_d < (p.size + closest.size) / 2.0:
			closest.dead = true
			p.energy = minf(p.energy + PREDATOR.prey_energy, p.energy_max)
			p.happy = 0.8
			boop(closest.pos)
	else:
		p.apply_force(p.wander())


# --------------------------------------------
#  Particles: hearts and silly words
# --------------------------------------------
func boop(at: Vector2) -> void:
	# One word per neighbourhood, so a big hunt doesn't turn into a word cloud
	var crowded := false
	for p in particles:
		if p.text != "" and p.pos.distance_squared_to(at) < 130.0 * 130.0:
			crowded = true
			break
	if not crowded:
		pop_text(at + Vector2(0, -26), "boop!", BOOP_COLOR)
	for i in 3:
		pop_heart(at, BUNNY_COLOR, 0.5)


func pop_heart(at: Vector2, color: Color, scale: float) -> void:
	if particles.size() >= MAX_PARTICLES:
		return
	particles.append({
		"pos": at, "vel": Vector2(randf_range(-30, 30), randf_range(-70, -40)),
		"life": 1.4, "max": 1.4, "color": color, "scale": scale * randf_range(0.7, 1.2),
		"text": "", "spin": randf_range(-1.5, 1.5)})


func pop_text(at: Vector2, text: String, color: Color) -> void:
	if particles.size() >= MAX_PARTICLES:
		return
	particles.append({
		"pos": at, "vel": Vector2(0, -28), "life": 1.1, "max": 1.1,
		"color": color, "scale": 1.0, "text": text, "spin": 0.0})


func update_particles(dt: float) -> void:
	for p in particles:
		p.pos += p.vel * dt
		p.vel *= 0.97
		p.life -= dt
	particles = particles.filter(func(p: Dictionary) -> bool: return p.life > 0.0)


# --------------------------------------------
#  Drawing
# --------------------------------------------
func _draw() -> void:
	refresh_grass_texture()

	for p in prey:
		var hop: float = -absf(sin(p.phase)) * 9.0 * (0.3 + 0.7 * p.vel.length() / p.max_speed)
		var squish: float = 1.0 + 0.08 * sin(p.phase * 2.0)
		draw_sprite(tex_bunny, p.pos + Vector2(0, hop), 0.0,
			BUNNY_PX * p.grow, p.face, squish, energy_tint(p))

	for p in predators:
		var wiggle: float = sin(sim_time * 30.0) * 0.35 * p.happy
		var bob: float = sin(p.phase) * 1.5
		draw_sprite(tex_kitten, p.pos + Vector2(0, bob), wiggle,
			KITTEN_PX * p.grow, p.face, 1.0, energy_tint(p))

	for p in particles:
		var t: float = p.life / p.max
		var c: Color = p.color
		c.a = minf(1.0, t * 2.0)
		if p.text == "":
			var s: float = 40.0 * p.scale * (1.2 - 0.4 * t)
			draw_sprite(tex_heart, p.pos, p.spin * (1.0 - t), s, 1.0, 1.0, c)
		else:
			draw_set_transform_matrix(Transform2D.IDENTITY)
			draw_string(font, p.pos - Vector2(80, 0), p.text, HORIZONTAL_ALIGNMENT_CENTER, 160, 30, c)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func draw_sprite(tex: Texture2D, at: Vector2, rot: float, px: float, face: float, squish: float, tint: Color) -> void:
	var k := px / tex.get_width()
	draw_set_transform(at, rot, Vector2(k * face * squish, k / squish))
	draw_texture(tex, -tex.get_size() / 2.0, tint)


func energy_tint(p: Agent) -> Color:
	# Hungry animals fade a little, but stay visible on the wall
	return Color(1, 1, 1, clampf(0.7 + 0.3 * p.energy / p.energy_max, 0.0, 1.0))


# --------------------------------------------
#  HUD: counts, graph, help (H hides it all)
# --------------------------------------------
func hud_text(text: String, top_left: Vector2, size: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	hud.draw_string(font, top_left + Vector2(0, font.get_ascent(size)), text, align, width, size, color)


func _draw_hud() -> void:
	var soft := Color(0.92, 0.85, 0.95)
	var box := Rect2(16, 16, 300, 96)
	hud.draw_style_box(hud_box, box)
	hud_text("Bunny Boop", Vector2(30, 24), 18, Color(1.0, 0.75, 0.9))
	hud_text("bunnies %d" % prey.size(), Vector2(30, 50), 14, BUNNY_COLOR)
	hud_text("kittens %d" % predators.size(), Vector2(160, 50), 14, KITTEN_COLOR)
	hud_text("click bunnies · shift+click kitten · space · R", Vector2(30, 74), 11, soft)
	hud_text("H hide · F full · M projector · [ ] dim", Vector2(30, 90), 11, soft)

	var g := Rect2(16, H - 126, 320, 110)
	hud.draw_style_box(hud_box, g)
	if history.size() >= 2:
		var max_val := 10
		for h in history:
			max_val = maxi(max_val, maxi(h.x, h.y * 6))
		var pad := 14.0
		var g_h := g.size.y - pad * 2.0
		var dx := (g.size.x - pad * 2.0) / 600.0
		var bun := PackedVector2Array()
		var kit := PackedVector2Array()
		for i in history.size():
			var h := history[i]
			var x := g.position.x + pad + i * dx
			bun.append(Vector2(x, g.end.y - pad - float(h.x) / max_val * g_h))
			kit.append(Vector2(x, g.end.y - pad - float(h.y * 6) / max_val * g_h))
		hud.draw_polyline(bun, BUNNY_COLOR, 2.0, true)
		hud.draw_polyline(kit, KITTEN_COLOR, 2.0, true)
	hud_text("kittens ×6", g.position + Vector2(0, 6), 10, Color(KITTEN_COLOR, 0.7),
		HORIZONTAL_ALIGNMENT_RIGHT, g.size.x - 12)

	if paused:
		hud_text("~ paused ~", Vector2(0, H / 2.0 - 16), 30, Color(1.0, 0.8, 0.92),
			HORIZONTAL_ALIGNMENT_CENTER, W)


# --------------------------------------------
#  Interaction
# --------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if log_mode or capture_dir != "":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m := get_global_mouse_position()
		if event.shift_pressed:
			var k := Agent.new(m, PREDATOR, true)
			k.grow = 0.4
			predators.append(k)
			pop_text(m + Vector2(0, -30), "mew!", KITTEN_COLOR)
		else:
			for i in 5:
				var b := Agent.new(m + Vector2(randf_range(-10, 10), randf_range(-10, 10)), PREY, false)
				b.grow = 0.4
				prey.append(b)
			pop_heart(m, BUNNY_COLOR, 0.6)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_R:
				reset_sim()
			KEY_H, KEY_ESCAPE:
				hud.visible = not hud.visible
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.visible else Input.MOUSE_MODE_HIDDEN
			KEY_F:
				toggle_fullscreen()
			KEY_M:
				var screens := DisplayServer.get_screen_count()
				var win := get_window()
				win.mode = Window.MODE_WINDOWED
				win.current_screen = (win.current_screen + 1) % screens
				win.mode = Window.MODE_FULLSCREEN
			KEY_BRACKETLEFT:
				set_brightness(brightness - 0.1)
			KEY_BRACKETRIGHT:
				set_brightness(brightness + 0.1)


func toggle_fullscreen() -> void:
	var win := get_window()
	win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func set_brightness(v: float) -> void:
	brightness = clampf(v, 0.2, 1.0)
	dimmer.color = Color(brightness, brightness, brightness)
