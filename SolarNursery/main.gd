# ============================================
#  Solar System Nursery
#  A young star's disc of dust and gas grows rings, gaps and planets.
#  Units: lengths in AU, star mass = 1, GM = 1, so one year = 2*pi time units.
# ============================================
extends Node3D

const R_IN := 0.35
const R_OUT := 8.0
const EARTH := 3.0e-6            # Earth's mass, in star masses
const JUPITER := 9.5e-4
const EMBRYO := 3.0e-7           # a newborn planet seed: a tenth of an Earth
const GRAIN_MASS := 6.0e-10      # mass unit per grain at 1M grains: rocky = 0.4, icy = 3
const SIM_RATE := 4.0            # time units per real second at warp 1
const MAX_DT := 0.03
const MAX_SUBSTEPS := 12
const ALPHA := 1.0e-3            # gas viscosity (sets how easily planets open gaps)
const SPAWN_RATIO := 3.0         # dust must be this concentrated before a planet seed forms
const MAX_ALIVE := 12

var settings := {
	"warp": 1.0, "gas": 1.0, "gas_life": 500.0, "drift": 10.0, "zonal": 0.12,
	"turb": 1.0, "infall": 0.5, "lum": 1.0, "exposure": 1.0, "grain_size": 1.0,
	"glow": 1.0, "cam_drift": 1.0, "bump": 0.6,
}

class Planet:
	var alive := false
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var mass := 0.0
	var rock := 0.0
	var ice := 0.0
	var gasm := 0.0
	var letter := ""
	var a := 1000.0       # orbit size
	var rh := 0.0         # Hill radius: how far its gravity rules
	var depth := 0.0      # depth of the gap it carves in the gas
	var width := 1.0
	var racc := 0.0       # capture radius
	var kind := ""
	var kind_id := -1
	var announced := {}
	var node: MeshInstance3D
	var halo: MeshInstance3D

var planets: Array[Planet] = []
var sim := NurserySim.new()
var sim_time := 0.0
var need_init := true
var seed_value := 1
var paused := false
var tex_w := 1024
var next_letter := 0
var events: Array[String] = []
var gas_gone_announced := false

var prev_counters := PackedInt32Array()
var last_serial := 0
var hist := PackedFloat32Array()
var hist_steps := 0
var read_timer := 0.0
var next_spawn_check := 12.0

var camera: Camera3D
var env: Environment
var dust_mat: ShaderMaterial
var dust_mesh: MeshInstance3D
var gas_mat: ShaderMaterial
var star_body: MeshInstance3D
var star_halo: MeshInstance3D
var hz_band: MeshInstance3D
var frost_ring: MeshInstance3D
var planet_shader: Shader = preload("res://planet.gdshader")
var glow_shader: Shader = preload("res://core_glow.gdshader")
var ring_shader: Shader = preload("res://ring.gdshader")
var yaw := 0.5
var pitch := 0.95
var dist := 13.0
var dragging := false
var ui: NurseryUI
var dimmer: ColorRect
var brightness := 1.0

var capture_dir := ""
var capture_every := 600
var capture_frames := 0
var capture_hud := false
var log_mode := false
var frame_count := 0


func _ready() -> void:
	_parse_args()
	for i in NurserySim.MAX_PLANETS:
		planets.append(Planet.new())
	hist.resize(NurserySim.BINS)
	sim.setup(tex_w)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 0.05
	camera.far = 3000.0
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
	env.glow_bloom = 0.0
	# only the tighter glow levels: wide ones fog the black background
	for i in 7:
		env.set_glow_level(i, [0.0, 1.0, 1.0, 0.7, 0.3, 0.0, 0.0][i])
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	dust_mat = ShaderMaterial.new()
	dust_mat.shader = load("res://dust.gdshader")
	dust_mat.set_shader_parameter("dust_tex", sim.texture)
	dust_mesh = MeshInstance3D.new()
	dust_mesh.material_override = dust_mat
	add_child(dust_mesh)
	_build_dust_mesh()
	_build_backdrop()

	# gas haze
	var gas_plane := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2.ONE * 22.0
	gas_plane.mesh = gp
	gas_mat = ShaderMaterial.new()
	gas_mat.shader = load("res://gas_disc.gdshader")
	gas_mat.set_shader_parameter("extent", 11.0)
	gas_mat.set_shader_parameter("r_out", R_OUT)
	gas_plane.material_override = gas_mat
	add_child(gas_plane)

	# the star
	star_body = MeshInstance3D.new()
	star_body.mesh = _sphere(0.13)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://star_surface.gdshader")
	star_body.material_override = sm
	add_child(star_body)
	star_halo = _glow_quad()
	add_child(star_halo)

	hz_band = _ring_plane(Color(0.3, 1.0, 0.55), 0.014)
	hz_band.position.y = -0.01
	add_child(hz_band)
	frost_ring = _ring_plane(Color(0.5, 0.85, 1.0), 0.1)
	add_child(frost_ring)

	for p in planets:
		p.node = MeshInstance3D.new()
		p.node.mesh = _sphere(1.0)
		var pm := ShaderMaterial.new()
		pm.shader = planet_shader
		pm.set_shader_parameter("seed", randf() * 50.0)
		p.node.material_override = pm
		p.node.visible = false
		add_child(p.node)
		p.halo = _glow_quad()
		p.halo.visible = false
		add_child(p.halo)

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
	dimmer = ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dimmer.color = Color(0, 0, 0, 0)
	layer.add_child(dimmer)

	ui = NurseryUI.new()
	add_child(ui)
	ui.setup(self)
	if capture_dir != "":
		ui.visible = capture_hud
	restart()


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
			"--stars":
				tex_w = clampi(val.to_int(), 256, 2048)
			"--set":
				for pair in val.split(","):
					var k := pair.get_slice(":", 0)
					if settings.has(k):
						settings[k] = pair.get_slice(":", 1).to_float()
					elif k in ["yaw", "pitch", "dist"]:
						set(k, pair.get_slice(":", 1).to_float())


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 40
	m.rings = 20
	return m


func _glow_quad() -> MeshInstance3D:
	var g := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	g.mesh = q
	var m := ShaderMaterial.new()
	m.shader = glow_shader
	g.material_override = m
	g.extra_cull_margin = 100.0
	return g


func _ring_plane(tint: Color, strength: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	mi.mesh = plane
	var m := ShaderMaterial.new()
	m.shader = ring_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("stripes", 0.0)
	m.set_shader_parameter("strength", strength)
	mi.material_override = m
	return mi


func _build_dust_mesh() -> void:
	var verts := PackedVector3Array()
	verts.resize(tex_w * tex_w)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	mesh.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	dust_mesh.mesh = mesh
	dust_mat.set_shader_parameter("tex_w", tex_w)
	dust_mat.set_shader_parameter("density_scale", 1048576.0 / float(tex_w * tex_w))


func _build_backdrop() -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 2600:
		var z := rng.randf_range(-1.0, 1.0)
		var a := rng.randf() * TAU
		var s := sqrt(1.0 - z * z)
		verts.append(Vector3(s * cos(a), z, s * sin(a)) * 1500.0)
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


func set_grain_count(width: int) -> void:
	if width == tex_w:
		return
	tex_w = width
	sim.setup(tex_w)
	_build_dust_mesh()
	restart()


func restart() -> void:
	for p in planets:
		p.alive = false
		p.mass = 0.0
	sim_time = 0.0
	seed_value = randi() % 100000
	next_letter = 0
	events.clear()
	gas_gone_announced = false
	settings.gas = 1.0
	prev_counters = PackedInt32Array()
	hist.fill(0.0)
	hist_steps = 0
	next_spawn_check = 12.0
	need_init = true
	push_event("a new star switches on")
	if ui:
		ui.sync_sliders()


func push_event(text: String) -> void:
	events.append("%s yr · %s" % [_years_text(), text])
	if events.size() > 5:
		events.pop_front()
	if log_mode:
		print("EVENT ", events[-1])


func _years_text() -> String:
	return "%.0f" % (sim_time / TAU)


# --------------------------------------------
#  Disc physics shared with the shaders
# --------------------------------------------
func frost_line() -> float:
	return 2.7 * sqrt(float(settings.lum))


## Gas density at r, relative to a smooth disc with all its gas (matches dust.glsl)
func gas_factor(r: float) -> float:
	var s := -pow(r / R_OUT, 6.0)
	for p in planets:
		if p.alive:
			var x := (r - p.a) / p.width
			s += log(maxf(1.0 - p.depth * exp(-x * x), 0.004))
	var xb := (r - frost_line()) / (0.1 * frost_line())
	s += log(1.0 + float(settings.bump) * exp(-xb * xb))
	s += float(settings.zonal) * sin(TAU * log(r) / 0.42)
	return float(settings.gas) * exp(s)


func update_derived(p: Planet) -> void:
	var rr := p.pos.length()
	var inv_a := 2.0 / rr - p.vel.length_squared()
	p.a = clampf(1.0 / inv_a, 0.2, 60.0) if inv_a > 0.02 else rr
	var q := p.mass
	p.rh = p.a * pow(q / 3.0, 1.0 / 3.0)
	# How deep and wide a gap this planet opens in the gas (Kanagawa et al. 2015-16)
	var h := 0.05 * pow(p.a, 0.25)
	var k := q * q / (ALPHA * pow(h, 5.0))
	p.depth = minf(1.0 - 1.0 / (1.0 + 0.04 * k), 0.995)
	p.width = maxf(maxf(2.0 * p.rh, 0.03 * p.a), 0.2 * p.a * sqrt(q) * pow(h, -0.75) * pow(ALPHA, -0.25))
	p.racc = maxf(0.035 * sqrt(p.a), p.rh)


func classify(p: Planet) -> void:
	var r := p.pos.length()
	var lum: float = settings.lum
	var earths := p.mass / EARTH
	var id := 0
	var kind := "rocky world"
	var cols := [Color(0.6, 0.5, 0.45), Color(0.42, 0.36, 0.34), Color(0.28, 0.25, 0.25)]
	if p.gasm > 0.5 * p.mass:
		id = 1
		kind = "gas giant"
		cols = [Color(0.88, 0.74, 0.52), Color(0.66, 0.45, 0.32), Color(0.98, 0.92, 0.8)]
	elif earths > 4.0 and p.ice + p.gasm > 0.5 * p.mass:
		id = 2
		kind = "ice giant"
		cols = [Color(0.45, 0.75, 0.9), Color(0.3, 0.5, 0.85), Color(0.8, 0.95, 1.0)]
	elif earths < 0.3:
		kind = "planet seed"
		if r > frost_line():
			cols = [Color(0.8, 0.84, 0.92), Color(0.6, 0.64, 0.75), Color(0.45, 0.45, 0.5)]
	elif r < 0.5 * sqrt(lum):
		id = 4
		kind = "lava world"
		cols = [Color(0.25, 0.18, 0.16), Color(0.4, 0.25, 0.2), Color(1.0, 0.4, 0.1)]
	elif r >= 0.85 * sqrt(lum) and r <= 1.5 * sqrt(lum):
		# Water has to be delivered: icy bodies get scattered inward once a giant
		# planet has formed beyond the frost line (one idea for Earth's oceans)
		var delivery := false
		for q in planets:
			if q.alive and q != p and q.a > frost_line() * 0.9 and q.mass > 10.0 * EARTH:
				delivery = true
		if p.ice > 0.01 * p.mass or delivery:
			id = 3
			kind = "ocean world"
			cols = [Color(0.08, 0.25, 0.6), Color(0.25, 0.5, 0.25), Color(1, 1, 1)]
		else:
			kind = "dry temperate rock"
			cols = [Color(0.7, 0.45, 0.3), Color(0.5, 0.3, 0.25), Color(0.3, 0.2, 0.2)]
	elif r > frost_line():
		kind = "ice world"
		cols = [Color(0.8, 0.86, 0.95), Color(0.58, 0.66, 0.8), Color(0.4, 0.45, 0.55)]
	elif r < 0.85 * sqrt(lum):
		kind = "hot desert world"
		cols = [Color(0.85, 0.6, 0.35), Color(0.6, 0.35, 0.22), Color(0.4, 0.25, 0.2)]
	if kind != p.kind:
		if p.kind != "" and kind in ["gas giant", "ice giant", "ocean world"] and not p.announced.has(kind):
			p.announced[kind] = true
			push_event("%s became %s %s" % [p.letter, "an" if kind[0] in "aeiou" else "a", kind])
		p.kind = kind
		p.kind_id = id
		var m: ShaderMaterial = p.node.material_override
		m.set_shader_parameter("kind", id)
		m.set_shader_parameter("col_a", cols[0])
		m.set_shader_parameter("col_b", cols[1])
		m.set_shader_parameter("col_c", cols[2])
		var hm: ShaderMaterial = p.halo.material_override
		hm.set_shader_parameter("tint", (cols[0] as Color).lerp(Color.WHITE, 0.4))


func add_planet(r: float, angle: float) -> Planet:
	var alive := 0
	var slot: Planet = null
	for p in planets:
		if p.alive:
			alive += 1
		elif slot == null:
			slot = p
	if slot == null or alive >= MAX_ALIVE:
		return null
	slot.alive = true
	slot.pos = Vector3(cos(angle), 0, sin(angle)) * r
	slot.vel = Vector3(-sin(angle), 0, cos(angle)) / sqrt(r)
	slot.mass = EMBRYO
	slot.rock = EMBRYO if r < frost_line() else EMBRYO * 0.35
	slot.ice = EMBRYO - slot.rock
	slot.gasm = 0.0
	slot.letter = char(98 + next_letter % 24)
	next_letter += 1
	slot.kind = ""
	slot.announced = {}
	update_derived(slot)
	classify(slot)
	return slot


func kill(p: Planet) -> void:
	p.alive = false
	p.mass = 0.0
	p.depth = 0.0
	p.racc = 0.0
	p.a = 1000.0
	p.width = 1.0


# --------------------------------------------
#  Planets: a small N-body on the CPU
# --------------------------------------------
func step_planets(dt: float) -> void:
	var gas: float = settings.gas
	for p in planets:
		if not p.alive:
			continue
		var r := p.pos.length()
		var acc := -p.pos / (r * r * r)
		for q in planets:
			if q.alive and q != p:
				var d := q.pos - p.pos
				var e := 0.2 * (p.rh + q.rh)
				acc += q.mass * d / pow(d.length_squared() + e * e, 1.5)
		p.vel += acc * dt
	for p in planets:
		if not p.alive:
			continue
		p.pos += p.vel * dt
		var r := maxf(Vector2(p.pos.x, p.pos.z).length(), 0.05)
		# While there's gas, it calms orbits back toward circles in the disc plane
		if gas > 0.01:
			var k := minf(1.0, 0.03 * pow(r, -1.5) * gas * dt)
			var circ := Vector3(-p.pos.z, 0, p.pos.x) / r / sqrt(r)
			p.vel = p.vel.lerp(circ, k)
			p.pos.y *= 1.0 - k
		update_derived(p)
		# Runaway gas accretion: a core over ~10 Earths pulls gas straight from
		# the disc, until its own gap starves it or the gas runs out
		var gas_local := gas * (1.0 - p.depth)
		if p.mass > 10.0 * EARTH and gas_local > 0.002 and p.mass < 4.0e-3:
			# close to the star there's little gas within reach, so giants grow slowly there
			var reach := clampf(pow(p.a / frost_line(), 1.5), 0.03, 1.0)
			var dm := p.mass * 0.012 * gas_local * reach * dt
			p.mass += dm
			p.gasm += dm
		if r < 0.22:
			push_event("%s fell into the star" % p.letter)
			kill(p)
		elif r > 70.0:
			push_event("%s was flung out into space" % p.letter)
			kill(p)

	# giant impacts
	for i in planets.size():
		var p := planets[i]
		if not p.alive:
			continue
		for j in range(i + 1, planets.size()):
			var q := planets[j]
			if q.alive and p.pos.distance_to(q.pos) < 0.35 * (p.rh + q.rh) + 0.01:
				var big := p if p.mass >= q.mass else q
				var small := q if big == p else p
				var m := big.mass + small.mass
				big.pos = (big.pos * big.mass + small.pos * small.mass) / m
				big.vel = (big.vel * big.mass + small.vel * small.mass) / m
				big.mass = m
				big.rock += small.rock
				big.ice += small.ice
				big.gasm += small.gasm
				push_event("%s and %s collided and merged" % [big.letter, small.letter])
				kill(small)
				if not p.alive:
					break


func planet_bytes() -> PackedByteArray:
	var f := PackedFloat32Array()
	f.resize(NurserySim.MAX_PLANETS * 8)
	for i in planets.size():
		var p := planets[i]
		var k := i * 8
		f[k] = p.pos.x
		f[k + 1] = p.pos.y
		f[k + 2] = p.pos.z
		f[k + 3] = p.mass if p.alive else 0.0
		f[k + 4] = p.a if p.alive else 1000.0
		f[k + 5] = p.depth if p.alive else 0.0
		f[k + 6] = p.width if p.alive else 1.0
		f[k + 7] = p.racc if p.alive else 0.0
	return f.to_byte_array()


func _params(dt: float, mode: float, hist_on: float) -> PackedFloat32Array:
	return PackedFloat32Array([dt, sim_time, mode, seed_value,
		0, settings.zonal, settings.gas, 0,
		settings.drift, frost_line(), settings.turb, settings.infall,
		R_IN, R_OUT, settings.bump, hist_on])


# --------------------------------------------
#  What the planets ate, and where new ones are born
# --------------------------------------------
func apply_counters(c: PackedInt32Array) -> void:
	if c.size() < NurserySim.COUNTERS:
		return
	if prev_counters.size() == c.size():
		var unit := GRAIN_MASS * 1048576.0 / float(tex_w * tex_w)
		for i in planets.size():
			var p := planets[i]
			var d_rock := (c[i] - prev_counters[i]) & 0xFFFFFFFF
			var d_ice := (c[16 + i] - prev_counters[16 + i]) & 0xFFFFFFFF
			if p.alive and d_rock + d_ice > 0:
				# inside the frost line only rock is solid; beyond it, ice adds far more
				p.rock += unit * (0.4 * d_rock + d_ice)
				p.ice += unit * 2.0 * d_ice
				p.mass += unit * (0.4 * d_rock + 3.0 * d_ice)
		if hist_steps > 0:
			for b in NurserySim.BINS:
				var d := float((c[32 + b] - prev_counters[32 + b]) & 0xFFFFFFFF) / hist_steps
				hist[b] = lerpf(hist[b], d, 0.5)
	prev_counters = c
	hist_steps = 0


func bin_radius(b: float) -> float:
	return R_IN + (b + 0.5) / NurserySim.BINS * (R_OUT * 1.1 - R_IN)


## How concentrated the dust is in a bin, relative to the gas: the trigger for
## the streaming instability, where dust clumps collapse into planetesimals.
func dust_to_gas(b: int) -> float:
	var r := bin_radius(b)
	var bin_w := (R_OUT * 1.1 - R_IN) / NurserySim.BINS
	var expected := float(tex_w * tex_w) * bin_w / (R_OUT - R_IN) * (3.0 if r > frost_line() else 1.0)
	return hist[b] / expected / maxf(gas_factor(r), 0.02)


func try_spawn_seed() -> void:
	if float(settings.gas) < 0.03:
		return   # no gas, no streaming instability
	var best := -1
	var best_score := 0.0
	for b in range(1, NurserySim.BINS - 1):
		var r := bin_radius(b)
		if r > R_OUT:
			continue
		var ratio := dust_to_gas(b)
		if ratio < SPAWN_RATIO:
			continue
		var clear := true
		for p in planets:
			if p.alive and absf(r - p.a) < maxf(0.22 * r, 5.0 * p.rh):
				clear = false
				break
		var score := (ratio - SPAWN_RATIO) * randf()
		if clear and score > best_score:
			best_score = score
			best = b
	if best >= 0 and randf() < clampf(0.25 * best_score + 0.15, 0.0, 0.8):
		var r := bin_radius(best + randf() - 0.5)
		var p := add_planet(r, randf() * TAU)
		if p:
			push_event("%s is born in a dust ring at %.1f AU" % [p.letter, r])


# --------------------------------------------
#  Main loop
# --------------------------------------------
func _process(delta: float) -> void:
	frame_count += 1
	var steps := []
	if need_init:
		need_init = false
		steps.append([planet_bytes(), _params(0.0, 1.0, 0.0)])
	if not paused:
		var total := minf(delta, 0.05) * SIM_RATE * float(settings.warp)
		if total > 0.0:
			var n := clampi(int(ceil(total / MAX_DT)), 1, MAX_SUBSTEPS)
			var dt := minf(total / n, MAX_DT)
			for i in n:
				step_planets(dt)
				sim_time += dt
				# the star's light and wind slowly blow the gas away
				settings.gas = float(settings.gas) * exp(-dt / (float(settings.gas_life) * TAU))
				steps.append([planet_bytes(), _params(dt, 0.0, 1.0 if i == 0 else 0.0)])
			hist_steps += 1
	if not steps.is_empty():
		sim.step(steps)

	read_timer += delta
	if read_timer > 0.2:
		read_timer = 0.0
		sim.request_counters()
	if sim.counters_serial != last_serial:
		last_serial = sim.counters_serial
		apply_counters(sim.counters)
	if sim_time >= next_spawn_check and not paused:
		next_spawn_check = sim_time + 5.0
		try_spawn_seed()
	if not gas_gone_announced and float(settings.gas) < 0.03:
		gas_gone_announced = true
		push_event("the gas has blown away")

	_update_visuals(delta)
	if ui.visible and frame_count % 10 == 0:
		ui.refresh()
	if log_mode and frame_count % 600 == 0:
		_log()
	if capture_dir != "":
		_capture()


func _update_visuals(delta: float) -> void:
	if not dragging:
		yaw += delta * 0.03 * float(settings.cam_drift)
	var dir := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	camera.position = dir * dist
	camera.look_at(Vector3.ZERO, Vector3.UP if pitch < 1.5 else Vector3(-sin(yaw), 0, -cos(yaw)))

	var h := float(get_window().size.y)
	var auto_exposure := clampf(pow(dist / 13.0, 1.5), 0.5, 5.0)
	var frost := frost_line()
	dust_mat.set_shader_parameter("px_scale", h / 720.0)
	dust_mat.set_shader_parameter("exposure", float(settings.exposure) * auto_exposure)
	dust_mat.set_shader_parameter("grain_size", settings.grain_size)
	dust_mat.set_shader_parameter("frost", frost)
	env.glow_intensity = 0.4 * float(settings.glow)

	var arr := PackedVector4Array()
	for p in planets:
		arr.append(Vector4(p.a, p.depth, p.width, 0.0) if p.alive else Vector4(1000, 0, 1, 0))
	gas_mat.set_shader_parameter("planets", arr)
	gas_mat.set_shader_parameter("gas", settings.gas)
	gas_mat.set_shader_parameter("frost", frost)
	gas_mat.set_shader_parameter("bump", settings.bump)
	gas_mat.set_shader_parameter("zonal", settings.zonal)
	gas_mat.set_shader_parameter("strength", float(settings.exposure) * auto_exposure)

	# the star: dim stars are red, bright ones blue-white
	var lum: float = settings.lum
	var tint := Color(1.0, 0.45, 0.25).lerp(Color(1.0, 0.9, 0.66), smoothstep(0.2, 1.0, lum)).lerp(
		Color(0.75, 0.85, 1.0), smoothstep(1.0, 4.0, lum))
	(star_body.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
	var hm: ShaderMaterial = star_halo.material_override
	hm.set_shader_parameter("tint", tint)
	hm.set_shader_parameter("power", 1.0)
	hm.set_shader_parameter("size", 1.6 + 0.5 * sqrt(lum))

	var hz_out := 1.5 * sqrt(lum)
	(hz_band.mesh as PlaneMesh).size = Vector2.ONE * hz_out * 2.0
	(hz_band.material_override as ShaderMaterial).set_shader_parameter("inner", 0.85 / 1.5)
	(frost_ring.mesh as PlaneMesh).size = Vector2.ONE * (frost + 0.025) * 2.0
	(frost_ring.material_override as ShaderMaterial).set_shader_parameter("inner", (frost - 0.025) / (frost + 0.025))

	for p in planets:
		p.node.visible = p.alive
		p.halo.visible = p.alive
		if p.alive:
			classify(p)
			var vr := clampf(0.03 + 0.9 * pow(p.mass, 1.0 / 3.0), 0.03, 0.2)
			p.node.position = p.pos
			p.node.scale = Vector3.ONE * vr
			p.node.rotate_y(delta * 0.5)
			p.halo.position = p.pos
			var m: ShaderMaterial = p.halo.material_override
			m.set_shader_parameter("power", 0.5)
			m.set_shader_parameter("size", vr * 7.0)


func _log() -> void:
	var s := "t=%s yr gas=%.2f fps=%d |" % [_years_text(), settings.gas, Engine.get_frames_per_second()]
	for p in planets:
		if p.alive:
			s += " %s:%.1fE@%.1f(%s)" % [p.letter, p.mass / EARTH, p.a, p.kind]
	var peak := 0.0
	var peak_r := 0.0
	for b in NurserySim.BINS:
		var v := dust_to_gas(b)
		if v > peak and bin_radius(b) < R_OUT:
			peak = v
			peak_r = bin_radius(b)
	print(s, " | peak dust/gas %.1f at %.1f AU" % [peak, peak_r])


func _capture() -> void:
	if frame_count % capture_every == 0:
		var path := capture_dir.path_join("cap_%05d.png" % frame_count)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved %s  t=%s yr" % [path.get_file(), _years_text()])
	if capture_frames > 0 and frame_count >= capture_frames:
		sim.cleanup()
		get_tree().quit()


func _exit_tree() -> void:
	sim.cleanup()


# --------------------------------------------
#  Input
# --------------------------------------------
## Where the mouse ray meets the disc plane (y = 0), or Vector3.INF
func disc_point_under_mouse() -> Vector3:
	var screen := get_viewport().get_stretch_transform() * get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	if absf(ray.y) < 1e-4:
		return Vector3.INF
	var t := -origin.y / ray.y
	return origin + ray * t if t > 0.0 else Vector3.INF


func _unhandled_input(event: InputEvent) -> void:
	if capture_dir != "" or log_mode:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if event.pressed and event.double_click:
				var pt := disc_point_under_mouse()
				var r := pt.length() if pt != Vector3.INF else 0.0
				if r > R_IN and r < R_OUT * 1.2:
					var p := add_planet(r, atan2(pt.z, pt.x))
					if p:
						push_event("you planted %s at %.1f AU" % [p.letter, r])
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(1.5, dist * 0.92)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(120.0, dist * 1.08)
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.006, 0.05, 1.5)
	elif event is InputEventMagnifyGesture:
		dist = clampf(dist / event.factor, 1.5, 120.0)
	elif event is InputEventPanGesture:
		dist = clampf(dist * (1.0 + event.delta.y * 0.03), 1.5, 120.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_R:
				restart()
			KEY_T:
				pitch = 0.95 if pitch > 1.4 else 1.5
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
