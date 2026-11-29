# What you find when you dive into a star: an imagined planetary system.
# The galaxy sim doesn't track planets, so each system is generated on arrival,
# but the rules are real: the star's brightness sets where liquid water can
# exist, rock forms inside the frost line and giants beyond it, and every
# planet moves by Kepler's third law (period^2 = distance^3 / star mass).
class_name StarSystem
extends Node3D

const EARTH_YEAR_SECONDS := 6.0

const STAR_TYPES := [
	{"weight": 40, "name": "Red dwarf", "class": "M", "temp": 3300, "lum": 0.03, "mass": 0.3, "radius": 0.7,
		"tint": Color(1.0, 0.42, 0.22), "note": "the most common kind of star in any galaxy. It will burn for trillions of years"},
	{"weight": 22, "name": "Orange dwarf", "class": "K", "temp": 4600, "lum": 0.3, "mass": 0.75, "radius": 0.9,
		"tint": Color(1.0, 0.66, 0.36), "note": "calm and long-lived: a favourite in the search for life"},
	{"weight": 22, "name": "Yellow dwarf", "class": "G", "temp": 5800, "lum": 1.0, "mass": 1.0, "radius": 1.0,
		"tint": Color(1.0, 0.9, 0.66), "note": "a star like our Sun"},
	{"weight": 11, "name": "White star", "class": "F", "temp": 6900, "lum": 3.5, "mass": 1.4, "radius": 1.2,
		"tint": Color(1.0, 0.98, 0.92), "note": "hotter and brighter than the Sun, with a wider water zone"},
	{"weight": 5, "name": "Blue giant", "class": "B", "temp": 16000, "lum": 600.0, "mass": 6.0, "radius": 1.8,
		"tint": Color(0.6, 0.74, 1.0), "note": "rare and furious. It will burn out in about 100 million years"},
]

var star := {}
var star_name := ""
var planets: Array[Dictionary] = []
var outer_radius := 20.0
var years := 0.0
var hz_au := Vector2.ZERO

var _rng := RandomNumberGenerator.new()
var _planet_shader: Shader = preload("res://planet.gdshader")
var _star_shader: Shader = preload("res://star_surface.gdshader")
var _ring_shader: Shader = preload("res://ring.gdshader")
var _glow_shader: Shader = preload("res://core_glow.gdshader")
var _a0 := 0.1
var _log_step := 1.0


func generate(seed_value: int) -> void:
	for c in get_children():
		c.queue_free()
	planets.clear()
	years = 0.0
	_rng.seed = seed_value

	# the star
	var total := 0
	for t in STAR_TYPES:
		total += t.weight
	var pick := _rng.randi_range(1, total)
	for t in STAR_TYPES:
		pick -= t.weight
		if pick <= 0:
			star = t
			break
	star_name = "GC-%d" % _rng.randi_range(1000, 99999)
	var sr: float = star.radius
	var body := MeshInstance3D.new()
	body.mesh = _sphere(sr)
	var sm := ShaderMaterial.new()
	sm.shader = _star_shader
	sm.set_shader_parameter("tint", star.tint)
	body.material_override = sm
	add_child(body)
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	halo.mesh = q
	var hm := ShaderMaterial.new()
	hm.shader = _glow_shader
	hm.set_shader_parameter("tint", star.tint)
	hm.set_shader_parameter("power", 0.9)
	hm.set_shader_parameter("size", sr * 10.0)
	halo.material_override = hm
	halo.extra_cull_margin = 100.0
	add_child(halo)

	# where water can be liquid, and where ice can form
	var lum: float = star.lum
	hz_au = Vector2(0.85, 1.5) * sqrt(lum)
	var frost := 2.7 * sqrt(lum)

	# orbits: each roughly 1.4-2x wider than the last, like real systems
	var count := _rng.randi_range(5, 8)
	var a := hz_au.x * _rng.randf_range(0.18, 0.45)
	_a0 = a
	_log_step = 3.6
	var giants := 0
	for i in count:
		var p := {"a": a, "letter": char(98 + i)}
		_classify(p, a, frost, giants, i == 0)
		if p.kind_id == 1:
			giants += 1
		p.period = sqrt(pow(a, 3.0) / float(star.mass))
		p.phase = _rng.randf() * TAU
		p.radius = sr * 2.4 + 1.2 + _log_step * log(a / _a0) / log(1.7)
		_build_planet(p)
		planets.append(p)
		a *= _rng.randf_range(1.5, 2.1)
	outer_radius = planets[-1].radius

	# the habitable zone, as a soft green band
	var r_in := _scene_radius(hz_au.x, sr)
	var r_out := _scene_radius(hz_au.y, sr)
	var band := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * r_out * 2.0
	band.mesh = plane
	var bm := ShaderMaterial.new()
	bm.shader = _ring_shader
	bm.set_shader_parameter("tint", Color(0.3, 1.0, 0.55))
	bm.set_shader_parameter("inner", r_in / r_out)
	bm.set_shader_parameter("outer", 1.0)
	bm.set_shader_parameter("stripes", 0.0)
	bm.set_shader_parameter("strength", 0.028)
	band.material_override = bm
	band.position.y = -0.02
	add_child(band)
	advance(0.0)


func _scene_radius(a: float, sr: float) -> float:
	return maxf(sr * 1.6, sr * 2.4 + 1.2 + _log_step * log(a / _a0) / log(1.7))


func _classify(p: Dictionary, a: float, frost: float, giants: int, first: bool) -> void:
	var r := _rng.randf()
	if first and r < 0.1:
		_describe_planet(p, "hot Jupiter", 1, 0.9, [Color(0.9, 0.5, 0.3), Color(0.5, 0.25, 0.3), Color(1.0, 0.8, 0.5)],
			"a gas giant that migrated right up to its star")
	elif a < hz_au.x * 0.55:
		_describe_planet(p, "lava world", 4, _rng.randf_range(0.28, 0.4), [Color(0.25, 0.18, 0.16), Color(0.4, 0.25, 0.2), Color(1.0, 0.4, 0.1)],
			"so close its rock is molten")
	elif a < hz_au.x:
		_describe_planet(p, "hot desert world", 0, _rng.randf_range(0.3, 0.42), [Color(0.85, 0.6, 0.35), Color(0.6, 0.35, 0.22), Color(0.4, 0.25, 0.2)],
			"too hot for oceans, like Venus")
	elif a <= hz_au.y:
		if r < 0.75:
			_describe_planet(p, "ocean world", 3, _rng.randf_range(0.36, 0.48), [Color(0.08, 0.25, 0.6), Color(0.25, 0.5, 0.25), Color(1, 1, 1)],
				"in the habitable zone: liquid water is possible here")
		else:
			_describe_planet(p, "temperate rock", 0, _rng.randf_range(0.26, 0.36), [Color(0.7, 0.45, 0.3), Color(0.5, 0.3, 0.25), Color(0.3, 0.2, 0.2)],
				"in the habitable zone, but small and dry, like Mars")
	elif a < frost:
		_describe_planet(p, "cold rock", 0, _rng.randf_range(0.26, 0.36), [Color(0.55, 0.5, 0.48), Color(0.4, 0.38, 0.4), Color(0.25, 0.25, 0.3)],
			"frozen and airless")
	elif giants < 2 and r < 0.8:
		var warm := _rng.randf() < 0.5
		_describe_planet(p, "gas giant", 1, _rng.randf_range(0.95, 1.25),
			[Color(0.85, 0.7, 0.5), Color(0.6, 0.4, 0.3), Color(0.95, 0.9, 0.8)] if warm
			else [Color(0.9, 0.82, 0.6), Color(0.75, 0.62, 0.42), Color(1.0, 0.95, 0.8)],
			"past the frost line, where ice let it grow huge")
		p.rings = _rng.randf() < 0.45
		p.moons = _rng.randi_range(1, 3)
	elif r < 0.85:
		_describe_planet(p, "ice giant", 2, _rng.randf_range(0.65, 0.8), [Color(0.45, 0.75, 0.9), Color(0.3, 0.5, 0.85), Color(0.8, 0.95, 1.0)],
			"cold, blue and slow, like Neptune")
		p.rings = _rng.randf() < 0.2
		p.moons = _rng.randi_range(0, 2)
	else:
		_describe_planet(p, "icy dwarf", 0, _rng.randf_range(0.18, 0.24), [Color(0.8, 0.82, 0.9), Color(0.6, 0.62, 0.72), Color(0.5, 0.4, 0.4)],
			"a little frozen world, like Pluto")
	if p.kind_id == 3 and _rng.randf() < 0.5:
		p.moons = 1


func _describe_planet(p: Dictionary, kind: String, kind_id: int, size: float, cols: Array, note: String) -> void:
	p.kind = kind
	p.kind_id = kind_id
	p.size = size
	p.cols = cols
	p.note = note
	p.rings = false
	p.moons = 0


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 48
	m.rings = 24
	return m


func _planet_material(kind_id: int, cols: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _planet_shader
	m.set_shader_parameter("kind", kind_id)
	m.set_shader_parameter("col_a", cols[0])
	m.set_shader_parameter("col_b", cols[1])
	m.set_shader_parameter("col_c", cols[2])
	m.set_shader_parameter("seed", _rng.randf() * 50.0)
	return m


func _build_planet(p: Dictionary) -> void:
	var pivot := Node3D.new()
	add_child(pivot)
	p.pivot = pivot
	var tilt := Node3D.new()
	tilt.rotation.z = _rng.randf_range(-0.5, 0.5)
	tilt.rotation.x = _rng.randf_range(-0.3, 0.3)
	pivot.add_child(tilt)
	var body := MeshInstance3D.new()
	body.mesh = _sphere(p.size)
	body.material_override = _planet_material(p.kind_id, p.cols)
	tilt.add_child(body)
	p.body = body
	p.spin = _rng.randf_range(0.2, 0.9)
	if p.rings:
		var ring := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * p.size * 4.6
		ring.mesh = plane
		var rm := ShaderMaterial.new()
		rm.shader = _ring_shader
		rm.set_shader_parameter("tint", (p.cols[2] as Color).lerp(Color.WHITE, 0.3))
		rm.set_shader_parameter("inner", 0.58)
		rm.set_shader_parameter("strength", 0.55)
		ring.material_override = rm
		tilt.add_child(ring)
	p.moon_nodes = []
	for i in p.moons:
		var moon := MeshInstance3D.new()
		var ms: float = p.size * _rng.randf_range(0.12, 0.22)
		moon.mesh = _sphere(maxf(ms, 0.035))
		moon.material_override = _planet_material(0, [Color(0.7, 0.7, 0.72), Color(0.5, 0.5, 0.55), Color(0.3, 0.3, 0.35)])
		pivot.add_child(moon)
		p.moon_nodes.append({"node": moon, "r": p.size * (2.6 + 1.1 * i) + (1.0 if p.rings else 0.0) * p.size,
			"speed": _rng.randf_range(0.6, 1.4) / (1.0 + i), "phase": _rng.randf() * TAU})

	# the orbit, as a faint circle
	var pts := PackedVector3Array()
	for i in 129:
		var ang := TAU * i / 128.0
		pts.append(Vector3(cos(ang), 0, sin(ang)) * p.radius)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arrays)
	var line := MeshInstance3D.new()
	line.mesh = mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lm.albedo_color = Color(0.3, 1.0, 0.55, 0.3) if p.kind_id == 3 else Color(0.55, 0.65, 1.0, 0.16)
	line.material_override = lm
	add_child(line)


## dt in real seconds (already scaled by time warp)
func advance(dt: float) -> void:
	years += dt / EARTH_YEAR_SECONDS
	for p in planets:
		var ang: float = p.phase - TAU * years / float(p.period)
		(p.pivot as Node3D).position = Vector3(cos(ang), 0, sin(ang)) * float(p.radius)
		(p.body as Node3D).rotate_y(dt * float(p.spin))
		for m in p.moon_nodes:
			m.phase += dt * float(m.speed)
			(m.node as Node3D).position = Vector3(cos(m.phase), 0.15 * sin(m.phase), sin(m.phase)) * float(m.r)


static func _period_text(years_value: float) -> String:
	if years_value < 2.0:
		return "%.0f days" % (years_value * 365.25)
	return "%.0f years" % years_value if years_value >= 10.0 else "%.1f years" % years_value


func describe() -> String:
	var s := "[font_size=17][color=#%s]★ %s[/color][/font_size]\n" % [(star.tint as Color).lerp(Color.WHITE, 0.3).to_html(false), star_name]
	s += "%s (class %s) · about %s K\n[color=#a9b0cf]%s.[/color]\n\n" % [star.name, star["class"], _thousands(star.temp), (star.note as String).left(1).to_upper() + (star.note as String).substr(1)]
	for p in planets:
		var c := "7dffa8" if p.kind_id == 3 else "dfe4ff"
		s += "[color=#%s]%s · %s[/color]  [color=#8f96b8]year = %s[/color]\n" % [c, p.letter, p.kind, _period_text(p.period)]
	var hz := 0
	for p in planets:
		if p.a >= hz_au.x and p.a <= hz_au.y:
			hz += 1
	s += "\n[color=#7dffa8]Green band: the habitable zone[/color], where water can be liquid. "
	s += "%d planet%s inside it." % [hz, " is" if hz == 1 else "s are"]
	return s


func planet_note(index: int) -> String:
	var p := planets[index]
	return "%s: %s" % [p.kind, p.note]


static func _thousands(n: int) -> String:
	var t := str(n)
	return t if t.length() <= 3 else t.left(t.length() - 3) + "," + t.right(3)
