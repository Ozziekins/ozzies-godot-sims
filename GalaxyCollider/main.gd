# ============================================
#  Galaxy Collider
#  A million stars, dark-matter halos, spiral density waves and collisions.
#  Units: 1 length = 3.75 kpc, 1 speed = 220 km/s, 1 time = 16.7 million years.
# ============================================
extends Node3D

const MYR_PER_UNIT := 16.7
const SIM_RATE := 0.6            # sim time units per real second at warp 1
const MAX_DT := 0.02
const MAX_SUBSTEPS := 10
const SCENARIOS := ["spiral", "whirlpool", "antennae", "cartwheel", "trio"]
const SCENARIO_NAMES := {
	"spiral": "Grand Spiral", "whirlpool": "Whirlpool Flyby", "antennae": "Antennae Merger",
	"cartwheel": "Cartwheel Punch", "trio": "Three-Way Chaos",
}

var settings := {
	"warp": 1.0, "dark": 1.0, "spiral": 1.0, "exposure": 1.3,
	"star_size": 1.0, "glow": 1.0, "drift": 1.0,
}

class Core:
	var pos: Vector3
	var vel: Vector3
	var v0sq := 1.0
	var rc := 0.35
	var rt := 7.0
	var mb := 0.25
	var eb := 0.3
	var u := Vector3.RIGHT
	var v := Vector3.BACK
	var n := Vector3.UP
	var spiral := 0.0
	var omega := 0.0
	var rd := 4.0
	var frac_end := 1.0
	var dark := false
	var alive := true
	var bullet := false   # too fast and compact to be slowed by friction

var cores: Array[Core] = []
var sim := GalaxySim.new()
var sim_time := 0.0
var need_init := true
var seed_value := 1
var scenario := "spiral"
var paused := false
var tex_w := 1024
var merged_count := 0

var camera: Camera3D
var env: Environment
var star_mat: ShaderMaterial
var star_mesh: MeshInstance3D
var glows: Array[MeshInstance3D] = []
var yaw := 0.6
var pitch := 0.62
var dist := 13.0
var focus := Vector3.ZERO
var dragging := false
var ui: GalaxyUI
var dimmer: ColorRect
var brightness := 1.0

# Diving into a star: "galaxy" -> "diving" -> "system" -> "leaving" -> "galaxy"
var mode := "galaxy"
var system: StarSystem
var flash: ColorRect
var flash_tint := Color.WHITE
var dive_t := 0.0
var dive_target := Vector3.ZERO
var saved_focus := Vector3.ZERO
var saved_dist := 13.0
var saved_pitch := 0.62
var dive_frame := -1

var capture_dir := ""
var capture_every := 600
var capture_frames := 0
var capture_hud := false
var log_mode := false
var frame_count := 0


func _ready() -> void:
	_parse_args()
	sim.setup(tex_w)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 0.05
	camera.far = 2000.0
	add_child(camera)

	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 4.0
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 1.0
	env.glow_intensity = 0.4
	env.glow_bloom = 0.0
	# only the tighter glow levels: wide ones fog the black background
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.7)
	env.set_glow_level(4, 0.3)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	star_mat = ShaderMaterial.new()
	star_mat.shader = load("res://stars.gdshader")
	star_mat.set_shader_parameter("star_tex", sim.texture)
	star_mesh = MeshInstance3D.new()
	star_mesh.material_override = star_mat
	star_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(star_mesh)
	_build_star_mesh()
	_build_backdrop()

	var glow_shader: Shader = load("res://core_glow.gdshader")
	for i in GalaxySim.MAX_CORES:
		var g := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		g.mesh = q
		var m := ShaderMaterial.new()
		m.shader = glow_shader
		g.material_override = m
		g.visible = false
		g.extra_cull_margin = 100.0
		add_child(g)
		glows.append(g)

	# soft black edges + dimmer, drawn over the 3D view
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var vignette := ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig := ShaderMaterial.new()
	vig.shader = load("res://vignette.gdshader")
	vig.set_shader_parameter("feather", 0.1)
	vignette.material = vig
	layer.add_child(vignette)
	flash = ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1, 1, 1, 0)
	layer.add_child(flash)
	layer.move_child(flash, 0)   # under the vignette, so the edges stay black
	system = StarSystem.new()
	system.visible = false
	add_child(system)
	dimmer = ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dimmer.color = Color(0, 0, 0, 0)
	layer.add_child(dimmer)

	ui = GalaxyUI.new()
	add_child(ui)
	ui.setup(self)
	if capture_dir != "":
		ui.visible = capture_hud
	load_scenario(scenario)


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
			"--dive":
				dive_frame = val.to_int()
			"--scenario":
				if val in SCENARIOS:
					scenario = val
			"--stars":
				tex_w = clampi(val.to_int(), 256, 2048)
			"--set":
				for pair in val.split(","):
					var k := pair.get_slice(":", 0)
					if settings.has(k):
						settings[k] = pair.get_slice(":", 1).to_float()
					elif k in ["yaw", "pitch", "dist"]:
						set(k, pair.get_slice(":", 1).to_float())


func _build_star_mesh() -> void:
	var verts := PackedVector3Array()
	verts.resize(tex_w * tex_w)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	mesh.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	star_mesh.mesh = mesh
	star_mat.set_shader_parameter("tex_w", tex_w)
	star_mat.set_shader_parameter("density_scale", 1048576.0 / float(tex_w * tex_w))


## A sparse shell of faraway stars, so the camera's motion has something to move against.
func _build_backdrop() -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 2600:
		var z := rng.randf_range(-1.0, 1.0)
		var a := rng.randf() * TAU
		var s := sqrt(1.0 - z * z)
		verts.append(Vector3(s * cos(a), z, s * sin(a)) * 900.0)
		var b := pow(rng.randf(), 6.0) * 0.8 + 0.08
		var warm := rng.randf()
		colors.append(Color(lerpf(0.7, 1.0, warm), 0.85, lerpf(1.0, 0.7, warm), b))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = load("res://backdrop.gdshader")
	mi.material_override = m
	add_child(mi)


func set_star_count(width: int) -> void:
	if width == tex_w:
		return
	tex_w = width
	sim.setup(tex_w)
	_build_star_mesh()
	need_init = true
	load_scenario(scenario)


# --------------------------------------------
#  Scenarios: real galaxy encounters
# --------------------------------------------
func make_core(pos: Vector3, vel: Vector3, normal: Vector3, mass: float, frac_end: float) -> Core:
	var c := Core.new()
	var s := sqrt(mass)
	c.pos = pos
	c.vel = vel
	c.v0sq = mass
	c.rc = 0.35 * s
	c.rt = 7.0 * s
	c.mb = 0.25 * mass
	c.eb = 0.3 * s
	c.rd = 4.0 * s
	c.n = normal.normalized()
	var ref := Vector3.RIGHT if absf(c.n.x) < 0.9 else Vector3.UP
	c.u = c.n.cross(ref).normalized()
	c.v = c.n.cross(c.u)
	c.spiral = 0.015
	c.omega = sqrt(mass) / (0.6 * c.rd)   # corotation at 60% of the disc
	c.frac_end = frac_end
	return c


func load_scenario(name: String) -> void:
	_snap_to_galaxy()
	scenario = name
	cores.clear()
	sim_time = 0.0
	merged_count = 0
	seed_value = randi() % 100000
	match name:
		"spiral":
			cores.append(make_core(Vector3.ZERO, Vector3.ZERO, Vector3(0.05, 1, 0.08), 1.0, 1.0))
			dist = 9.5
		"whirlpool":
			# M51: a small companion swings past in the same direction the disc spins
			cores.append(make_core(Vector3.ZERO, Vector3.ZERO, Vector3.UP, 1.0, 0.88))
			cores.append(make_core(Vector3(9.5, 1.2, 2.0), Vector3(-0.62, -0.05, -0.62), Vector3(0.6, 0.6, 0.3), 0.3, 1.0))
			dist = 17.0
		"antennae":
			# NGC 4038/4039: two equal spirals, both spinning the way they orbit
			cores.append(make_core(Vector3(-7, 0, 0), Vector3(0.36, 0, 0.27), Vector3(0.3, 1, 0.2), 1.0, 0.5))
			cores.append(make_core(Vector3(7, 0, 0), Vector3(-0.36, 0, -0.27), Vector3(-0.4, 1, -0.15), 1.0, 1.0))
			dist = 20.0
		"cartwheel":
			# a compact intruder drops straight through the middle of the disc
			var big := make_core(Vector3.ZERO, Vector3.ZERO, Vector3.UP, 1.0, 0.95)
			big.spiral = 0.0
			cores.append(big)
			var intruder := make_core(Vector3(0.35, 10, 0.1), Vector3(0, -1.9, 0), Vector3(1, 0.3, 0), 0.6, 1.0)
			intruder.bullet = true
			intruder.rd *= 0.6
			cores.append(intruder)
			dist = 15.0
			pitch = 0.75
		"trio":
			cores.append(make_core(Vector3(-7, 0, -3), Vector3(0.3, 0.05, 0.3), Vector3(0.2, 1, 0.3), 1.0, 0.42))
			cores.append(make_core(Vector3(7, 1, -2), Vector3(-0.32, 0, 0.22), Vector3(-0.5, 0.8, 0.2), 0.8, 0.78))
			cores.append(make_core(Vector3(0, -1, 8), Vector3(0.05, 0, -0.5), Vector3(0.8, 0.4, -0.3), 0.5, 1.0))
			dist = 26.0
	focus = _mass_centre()
	need_init = true
	if ui:
		ui.on_scenario(name)


## Send a small, dense, starless clump of dark matter through the scene.
func hurl_dwarf() -> void:
	var slot := -1
	for i in cores.size():
		if not cores[i].alive:
			slot = i
			break
	if slot < 0 and cores.size() >= GalaxySim.MAX_CORES:
		return
	var dir := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)).normalized()
	var target := focus + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	var c := make_core(target + dir * 13.0, -dir * 1.45, Vector3.UP, 0.22, 2.0)
	c.dark = true
	c.spiral = 0.0
	c.rc = 0.25
	c.eb = 0.2
	if slot >= 0:
		cores[slot] = c
	else:
		cores.append(c)


func kill_core(c: Core) -> void:
	# slots stay put (stars remember their home galaxy by slot), so a removed
	# centre just becomes massless
	c.alive = false
	c.v0sq = 0.0
	c.mb = 0.0
	c.spiral = 0.0


func _mass_centre() -> Vector3:
	var sum := Vector3.ZERO
	var m := 0.0
	for c in cores:
		if not c.dark and not c.bullet and c.alive:
			sum += c.pos * c.v0sq
			m += c.v0sq
	return sum / maxf(m, 0.001)


# --------------------------------------------
#  Galaxy centres: a tiny N-body on the CPU
# --------------------------------------------
func core_accel(on: Vector3, c: Core) -> Vector3:
	var r := on - c.pos
	var r2 := r.length_squared()
	var dark: float = settings.dark
	var halo := c.v0sq / (r2 + c.rc * c.rc) if r2 < c.rt * c.rt \
		else c.v0sq * pow(c.rt, 3.0) / ((c.rt * c.rt + c.rc * c.rc) * r2 * sqrt(r2))
	var bulge := c.mb / pow(r2 + c.eb * c.eb, 1.5)
	return -r * (halo * dark + bulge)


func step_cores(dt: float) -> void:
	var n := cores.size()
	var acc: Array[Vector3] = []
	for i in n:
		var a := Vector3.ZERO
		var ci := cores[i]
		for j in n:
			var cj := cores[j]
			if i == j or not ci.alive or not cj.alive:
				continue
			a += core_accel(ci.pos, cj)
			# Dynamical friction: overlapping halos drag on each other, which is
			# why colliding galaxies end up merging instead of bouncing forever.
			var d := ci.pos.distance_to(cj.pos)
			var reach := (ci.rd + cj.rd) * 0.55
			if d < reach and not ci.dark and not cj.dark and not ci.bullet and not cj.bullet:
				a -= 0.22 * (1.0 - d / reach) * cj.v0sq / (ci.v0sq + cj.v0sq) * (ci.vel - cj.vel)
				# a close encounter stirs the disc and washes out its spiral wave
				ci.spiral *= exp(-dt * 0.25)
		acc.append(a)
	for i in n:
		if cores[i].alive:
			cores[i].vel += acc[i] * dt
			cores[i].pos += cores[i].vel * dt

	# merge centres that have settled together, drop dwarfs that left
	for i in n:
		var ci := cores[i]
		if not ci.alive:
			continue
		if ci.dark and ci.pos.distance_to(focus) > 45.0:
			kill_core(ci)
			continue
		for j in range(i + 1, n):
			var cj := cores[j]
			if cj.alive and not ci.dark and not cj.dark and ci.pos.distance_to(cj.pos) < 0.3 \
					and (ci.vel - cj.vel).length() < 0.7:
				var mi := ci.v0sq
				var mj := cj.v0sq
				ci.pos = (ci.pos * mi + cj.pos * mj) / (mi + mj)
				ci.vel = (ci.vel * mi + cj.vel * mj) / (mi + mj)
				ci.v0sq = maxf(mi, mj) + 0.5 * minf(mi, mj)
				ci.mb += cj.mb
				ci.rt = maxf(ci.rt, cj.rt) * 1.1
				ci.spiral = 0.0
				kill_core(cj)
				merged_count += 1


func core_bytes() -> PackedByteArray:
	var f := PackedFloat32Array()
	f.resize(GalaxySim.MAX_CORES * GalaxySim.CORE_FLOATS)
	var k := 0
	var wave: float = settings.spiral
	for c in cores:
		var vals := [c.pos.x, c.pos.y, c.pos.z, c.v0sq, c.vel.x, c.vel.y, c.vel.z, c.rc,
			c.u.x, c.u.y, c.u.z, c.mb, c.v.x, c.v.y, c.v.z, c.eb,
			c.n.x, c.n.y, c.n.z, c.spiral * wave, c.rt, c.omega, c.rd, c.frac_end]
		for x in vals:
			f[k] = x
			k += 1
	return f.to_byte_array()


# --------------------------------------------
#  Main loop
# --------------------------------------------
func _process(delta: float) -> void:
	frame_count += 1
	var steps := []
	if need_init:
		need_init = false
		steps.append([core_bytes(), PackedFloat32Array([0.0, 0.0, 1.0, seed_value, 0, cores.size(), settings.dark, 0])])
	if not paused and mode == "galaxy":
		var total := minf(delta, 0.05) * SIM_RATE * float(settings.warp)
		var n := clampi(int(ceil(total / MAX_DT)), 1, MAX_SUBSTEPS)
		var dt := minf(total / n, MAX_DT)
		for i in n:
			step_cores(dt)
			sim_time += dt
			steps.append([core_bytes(), PackedFloat32Array([dt, sim_time, 0.0, seed_value, 0, cores.size(), settings.dark, 0])])
	if not steps.is_empty():
		sim.step(steps)

	_update_view(delta)
	if frame_count == dive_frame:
		dive_random()
	if not dragging:
		yaw += delta * 0.035 * float(settings.drift)
	var dir := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	camera.position = focus + dir * dist
	camera.look_at(focus, Vector3.UP)

	var h := float(get_window().size.y)
	star_mat.set_shader_parameter("px_scale", h / 720.0)
	# pulling the camera back spreads the same light over fewer pixels, so
	# lengthen the exposure to keep faint tidal tails visible
	var auto_exposure := clampf(pow(dist / 10.0, 1.5), 0.6, 6.0)
	star_mat.set_shader_parameter("exposure", float(settings.exposure) * auto_exposure)
	star_mat.set_shader_parameter("star_size", settings.star_size)
	env.glow_intensity = 0.4 * float(settings.glow)

	for i in glows.size():
		var g := glows[i]
		g.visible = star_mesh.visible and i < cores.size() and cores[i].alive
		if g.visible:
			var c := cores[i]
			g.position = c.pos
			var m: ShaderMaterial = g.material_override
			m.set_shader_parameter("tint", Color(0.6, 0.35, 1.0) if c.dark else Color(1.0, 0.85, 0.6))
			m.set_shader_parameter("power", (0.9 if c.dark else 1.6) * float(settings.exposure))
			m.set_shader_parameter("size", (0.9 if c.dark else 1.3) * sqrt(c.v0sq))

	if ui.visible and frame_count % 15 == 0:
		ui.refresh()
	if log_mode and frame_count % 300 == 0:
		print("t=%.0f Myr  merged=%d  fps=%d  sep=%.2f" % [sim_time * MYR_PER_UNIT, merged_count,
			Engine.get_frames_per_second(), cores[0].pos.distance_to(cores[-1].pos)])
	if capture_dir != "":
		_capture()


# --------------------------------------------
#  Diving into a star
# --------------------------------------------
func _update_view(delta: float) -> void:
	match mode:
		"galaxy":
			# follow the centre of mass
			focus = focus.lerp(_mass_centre(), 1.0 - exp(-delta * 1.2))
		"diving":
			dive_t = minf(dive_t + delta / 3.2, 1.0)
			var e := smoothstep(0.0, 1.0, dive_t)
			focus = saved_focus.lerp(dive_target, minf(1.0, e * 1.8))
			dist = saved_dist * pow(0.015 / saved_dist, e)
			flash.color = Color(flash_tint, smoothstep(0.78, 1.0, dive_t))
			if dive_t >= 1.0:
				mode = "system"
				star_mesh.visible = false
				system.visible = true
				focus = Vector3.ZERO
				dist = system.outer_radius * 1.5 + 4.0
				pitch = 0.42
				ui.on_mode(mode)
		"system":
			if not paused:
				system.advance(delta * float(settings.warp))
			flash.color.a = maxf(0.0, flash.color.a - delta * 1.3)
		"leaving":
			dive_t = minf(dive_t + delta / 2.8, 1.0)
			if dive_t < 0.2:
				flash.color = Color(flash_tint, dive_t / 0.2)
			else:
				if system.visible:
					system.visible = false
					star_mesh.visible = true
					pitch = saved_pitch
				var e := smoothstep(0.0, 1.0, (dive_t - 0.2) / 0.8)
				dist = saved_dist * pow(0.015 / saved_dist, 1.0 - e)
				focus = dive_target.lerp(saved_focus, e)
				flash.color.a = 1.0 - smoothstep(0.2, 0.5, dive_t)
				if dive_t >= 1.0:
					mode = "galaxy"
					dist = saved_dist
					ui.on_mode(mode)


func start_dive(target: Vector3) -> void:
	if mode != "galaxy":
		return
	saved_focus = focus
	saved_dist = dist
	saved_pitch = pitch
	dive_target = target
	system.generate(randi())
	flash_tint = (system.star.tint as Color).lerp(Color.WHITE, 0.5)
	dive_t = 0.0
	mode = "diving"
	ui.on_mode(mode)


func leave_system() -> void:
	if mode == "system":
		dive_t = 0.0
		mode = "leaving"
		ui.on_mode(mode)


## Dive somewhere in the disc of the first galaxy.
func dive_random() -> void:
	for c in cores:
		if c.alive and not c.dark:
			var ang := randf() * TAU
			start_dive(c.pos + (c.u * cos(ang) + c.v * sin(ang)) * c.rd * randf_range(0.3, 0.75))
			return


## Dive to the spot in a galaxy's disc that's under the mouse.
func dive_at_cursor() -> void:
	var m := get_viewport().get_stretch_transform() * get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(m)
	var ray := camera.project_ray_normal(m)
	var best := INF
	var hit := Vector3.ZERO
	for c in cores:
		if not c.alive or c.dark:
			continue
		var denom := ray.dot(c.n)
		if absf(denom) < 1e-4:
			continue
		var t := (c.pos - origin).dot(c.n) / denom
		var pt := origin + ray * t
		if t > 0.0 and t < best and pt.distance_to(c.pos) < c.rd * 1.15:
			best = t
			hit = pt
	if best < INF:
		start_dive(hit)


func _snap_to_galaxy() -> void:
	if mode == "galaxy" or system == null:
		return
	mode = "galaxy"
	system.visible = false
	star_mesh.visible = true
	flash.color.a = 0.0
	pitch = saved_pitch
	ui.on_mode(mode)


func _capture() -> void:
	if frame_count % capture_every == 0:
		var path := capture_dir.path_join("cap_%05d.png" % frame_count)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved %s  t=%.0f Myr  cores=%d  fps=%d" % [path.get_file(), sim_time * MYR_PER_UNIT,
			cores.size(), Engine.get_frames_per_second()])
	if capture_frames > 0 and frame_count >= capture_frames:
		sim.cleanup()
		get_tree().quit()


func _exit_tree() -> void:
	sim.cleanup()


# --------------------------------------------
#  Input
# --------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if capture_dir != "" or log_mode:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if event.pressed and event.double_click and mode == "galaxy":
				dive_at_cursor()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(1.5, dist * 0.92)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(160.0, dist * 1.08)
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.006, -1.5, 1.5)
	elif event is InputEventMagnifyGesture:
		dist = clampf(dist / event.factor, 1.5, 120.0)
	elif event is InputEventPanGesture:
		dist = clampf(dist * (1.0 + event.delta.y * 0.03), 1.5, 120.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_R:
				load_scenario(scenario)
			KEY_D:
				if mode == "galaxy":
					hurl_dwarf()
			KEY_V:
				if mode == "galaxy":
					dive_random()
				else:
					leave_system()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				load_scenario(SCENARIOS[event.keycode - KEY_1])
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
	dimmer.color = Color(0, 0, 0, 1.0 - brightness)
