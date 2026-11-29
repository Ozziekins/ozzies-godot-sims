class_name Ecosystem
extends Node2D
## The living layer above the mycelium:
##   mushrooms fruit where the ring is densest and glow,
##   moths are lured to that glow, feed, breed and carry spores away,
##   frogs hop toward moth swarms and snap them out of the air.
## Everything is drawn with additive light, so "nothing" stays projector-black.

signal soil_event(world_pos: Vector2, kind: int, frames: int)

const LEAF := 1
const SPORE := 3

var world_size := Vector2(1920, 1080)
var params: Dictionary
var moon_light := 1.0
var col_deep := Color(0.18, 0.04, 0.35)
var col_mid := Color(0.10, 0.65, 0.62)
var col_hot := Color(0.85, 1.0, 0.80)
var mask_size := Vector2.ONE
var mask_shift := Vector2.ZERO
var feather := 0.15
var roundness := 0.25

var mushrooms: Array = []
var moths: Array = []
var frogs: Array = []

var _glow: Texture2D
var _moth_mm: MultiMesh
var _moth_node: MultiMeshInstance2D
var _cap_shape := PackedVector2Array()   # unit mushroom cap
var _circle16 := PackedVector2Array()    # unit circle / ellipse
const MOTH_SLOTS := 600
var _census := PackedFloat32Array()
var _cols := 80
var _rows := 45
var _cell_world := 24.0
var _time := 0.0
var _spore_cooldown := 10.0
var _immigrate_t := 0.0


class Mushroom:
	var pos: Vector2
	var age := 0.0
	var life := 60.0
	var size := 1.0
	var hue := 0.0
	var seed := 0.0
	var side := 1.0
	var light := 0.0
	var dying := false

	func cap_pos() -> Vector2:
		return pos + Vector2(0, -42.0 * size)


class Moth:
	var pos: Vector2
	var vel: Vector2
	var energy := 0.6
	var target: Mushroom = null
	var retarget := 0.0
	var spore := false
	var flap := 0.0
	var lit := 0.0
	var orbit := 1.0
	var size := 1.0
	var dead := false


class Frog:
	var pos: Vector2
	var energy := 0.8
	var sit := 1.0
	var hop_from := Vector2.ZERO
	var hop_to := Vector2.ZERO
	var hop_t := -1.0
	var facing := 1.0
	var tongue_to := Vector2.ZERO
	var tongue_t := -1.0
	var cooldown := 0.0
	var blink := 0.0
	var grow := 1.0
	var fade := 0.0
	var dying := false


func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.3, Color(1, 1, 1, 0.45))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_glow = t
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m

	for i in 15:
		var ang := PI + PI * i / 14.0
		_cap_shape.append(Vector2(cos(ang), sin(ang) * 0.85))
	_cap_shape.append(Vector2(0.75, 0.14))
	_cap_shape.append(Vector2(-0.75, 0.14))
	for i in 16:
		_circle16.append(Vector2(cos(TAU * i / 16.0), sin(TAU * i / 16.0)))

	# moths: one GPU-instanced quad each
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_moth_mm = MultiMesh.new()
	_moth_mm.transform_format = MultiMesh.TRANSFORM_2D
	_moth_mm.use_custom_data = true
	_moth_mm.mesh = quad
	_moth_mm.instance_count = MOTH_SLOTS
	_moth_mm.visible_instance_count = 0
	_moth_node = MultiMeshInstance2D.new()
	_moth_node.multimesh = _moth_mm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://creatures/moth.gdshader")
	_moth_node.material = sm
	add_child(_moth_node)


# --- census from the GPU ------------------------------------------------------------

func update_census(data: PackedFloat32Array, cols: int, rows: int) -> void:
	if data.size() < cols * rows * 4:
		return
	_census = data
	_cols = cols
	_rows = rows
	_cell_world = world_size.x / cols
	_try_fruit()


func _cell(wp: Vector2) -> int:
	var cx := clampi(int(wp.x / _cell_world), 0, _cols - 1)
	var cy := clampi(int(wp.y / _cell_world), 0, _rows - 1)
	return (cy * _cols + cx) * 4


func trail_at(wp: Vector2) -> float:
	return _census[_cell(wp)] if _census.size() > 0 else 0.0


func _try_fruit() -> void:
	if mushrooms.size() >= int(params.max_mushrooms) or params.fruiting <= 0.0:
		return
	for i in 60:
		var cx := randi() % _cols
		var cy := randi() % _rows
		var k := (cy * _cols + cx) * 4
		var trail := _census[k]
		var soil := _census[k + 1]
		if trail < 0.3 or soil < 0.12:
			continue
		if randf() > params.fruiting * trail * trail:
			continue
		var wp := Vector2((cx + randf()) * _cell_world, (cy + randf()) * _cell_world)
		if mask_alpha(wp) < 0.6 or _near_mushroom(wp, 42.0):
			continue
		var m := Mushroom.new()
		m.pos = wp
		m.size = randf_range(0.7, 1.25)
		m.life = params.mushroom_life * randf_range(0.7, 1.3)
		m.hue = randf_range(-0.07, 0.07)
		m.seed = randf() * 100.0
		m.side = -1.0 if randf() < 0.5 else 1.0
		mushrooms.append(m)
		if mushrooms.size() >= int(params.max_mushrooms):
			return


func _near_mushroom(wp: Vector2, r: float) -> bool:
	for m in mushrooms:
		if m.pos.distance_squared_to(wp) < r * r:
			return true
	return false


# --- simulation --------------------------------------------------------------------

func step(dt: float) -> void:
	_time += dt
	_spore_cooldown -= dt
	_update_mushrooms(dt)
	_update_moths(dt)
	_update_frogs(dt)
	_immigration(dt)
	queue_redraw()


func _update_mushrooms(dt: float) -> void:
	for i in range(mushrooms.size() - 1, -1, -1):
		var m: Mushroom = mushrooms[i]
		m.age += dt
		var grow := smoothstep(0.0, 6.0, m.age)
		var wilt := 1.0 - smoothstep(m.life * 0.8, m.life, m.age)
		m.light = grow * wilt * (0.82 + 0.18 * sin(_time * 1.3 + m.seed))
		# when the mycelium beneath dies, the mushroom soon follows
		if not m.dying and m.age > 8.0 and trail_at(m.pos) < 0.04:
			m.dying = true
			m.life = minf(m.life, m.age / 0.8 + 6.0)
		if m.age >= m.life:
			mushrooms.remove_at(i)
			soil_event.emit(m.pos, LEAF, 10) # returns its nutrients to the soil


func _update_moths(dt: float) -> void:
	var born: Array = []
	var center := (Vector2(0.5, 0.5) + mask_shift) * world_size
	var crowd := {}
	for mo in moths:
		if mo.target != null:
			crowd[mo.target] = crowd.get(mo.target, 0) + 1
	for mo in moths:
		var m: Moth = mo
		m.retarget -= dt
		if m.retarget <= 0.0 or (m.target != null and not mushrooms.has(m.target)):
			m.target = _pick_light(m.pos)
			m.retarget = randf_range(4.0, 9.0)
			m.orbit = -1.0 if randf() < 0.5 else 1.0

		# flutter
		m.vel = m.vel.rotated(randf_range(-1.0, 1.0) * 4.0 * dt)
		var steer := Vector2.ZERO
		var light := 0.0
		var nearest := INF
		for mu in mushrooms:
			var d2: float = m.pos.distance_squared_to(mu.cap_pos())
			light += mu.light * exp(-d2 / (2.0 * 110.0 * 110.0))
			nearest = minf(nearest, d2)
		light = minf(light, 1.0)
		m.lit = lerpf(m.lit, light, minf(1.0, 4.0 * dt))

		if m.target != null:
			var to: Vector2 = m.target.cap_pos() - m.pos
			var d := to.length()
			var lure: float = params.moth_lure * maxf(m.target.light, 0.1)
			var dir := to / maxf(d, 0.001)
			steer += dir * lure * 140.0 * (1.0 if d > 45.0 else -0.4)
			steer += dir.orthogonal() * m.orbit * lure * 110.0 * clampf(1.0 - d / 220.0, 0.0, 1.0)
			if d < 80.0 and randf() < 0.4 * dt:
				m.spore = true

		for f in frogs:
			var away: Vector2 = m.pos - f.pos
			var dl := away.length()
			if dl < 70.0 and dl > 0.01:
				steer += away / dl * 220.0

		if mask_alpha(m.pos) < 0.7:
			steer += (center - m.pos).normalized() * 160.0

		m.vel += steer * dt
		m.vel = m.vel.limit_length(150.0)
		if m.vel.length() < 35.0:
			m.vel = m.vel.normalized() * 35.0 if m.vel.length() > 0.01 else Vector2.RIGHT.rotated(randf() * TAU) * 35.0
		m.pos += m.vel * dt
		m.flap += dt * 24.0
		# moths at the same lamp share its light (density-dependent growth)
		var share: float = 1.0 / (1.0 + crowd.get(m.target, 0) / 12.0) if m.target != null else 1.0
		m.energy += (params.moth_fertility * 0.22 * m.lit * share - 0.03) * dt

		# spore taxi: carry spores far from any mushroom and drop them
		if m.spore and _spore_cooldown <= 0.0 and nearest > 260.0 * 260.0 and randf() < 0.5 * dt:
			m.spore = false
			_spore_cooldown = 20.0
			soil_event.emit(m.pos, SPORE, 20)

		if m.energy > 1.3 and moths.size() + born.size() < int(params.max_moths):
			m.energy *= 0.5
			born.append(_new_moth(m.pos + Vector2(randf_range(-6, 6), randf_range(-6, 6)), m.energy))
		if m.energy <= 0.0:
			m.dead = true

	for i in range(moths.size() - 1, -1, -1):
		if moths[i].dead:
			moths.remove_at(i)
	moths.append_array(born)


func _pick_light(from: Vector2) -> Mushroom:
	var total := 0.0
	var weights: Array[float] = []
	for mu in mushrooms:
		var d: float = from.distance_to(mu.pos) / 320.0
		var w: float = mu.light / (1.0 + d * d)
		weights.append(w)
		total += w
	if total < 0.01:
		return null
	var r := randf() * total
	for i in mushrooms.size():
		r -= weights[i]
		if r <= 0.0:
			return mushrooms[i]
	return mushrooms.back()


func _update_frogs(dt: float) -> void:
	var born: Array = []
	for fr in frogs:
		var f: Frog = fr
		f.fade = minf(f.fade + dt * 0.5, 1.0)
		f.grow = minf(f.grow + dt / 40.0, 1.0)
		f.energy -= params.frog_hunger * dt
		f.cooldown -= dt
		f.blink -= dt
		if f.blink < -randf_range(2.0, 7.0):
			f.blink = 0.15

		if f.tongue_t >= 0.0:
			f.tongue_t += dt / 0.3
			if f.tongue_t >= 1.0:
				f.tongue_t = -1.0
		elif f.hop_t >= 0.0:
			f.hop_t += dt / 0.45
			var t := minf(f.hop_t, 1.0)
			f.pos = f.hop_from.lerp(f.hop_to, t)
			if f.hop_t >= 1.0:
				f.hop_t = -1.0
				f.sit = randf_range(0.8, 3.0)
		else:
			var prey: Moth = _nearest_moth(f.pos + Vector2(0, -18), params.tongue_reach)
			if prey != null and f.cooldown <= 0.0:
				f.facing = signf(prey.pos.x - f.pos.x) if prey.pos.x != f.pos.x else f.facing
				f.tongue_to = prey.pos
				f.tongue_t = 0.0
				f.cooldown = 0.8
				if randf() < 0.75:
					prey.dead = true
					f.energy += 0.3
			else:
				f.sit -= dt
				if f.sit <= 0.0:
					_plan_hop(f)

		if f.energy > 1.8 and frogs.size() + born.size() < int(params.max_frogs):
			f.energy *= 0.5
			var baby := _new_frog(f.pos + Vector2(randf_range(-110, 110), randf_range(-40, 40)))
			baby.grow = 0.55
			baby.energy = f.energy
			born.append(baby)
		if f.energy <= 0.0:
			f.dying = true

	for i in range(frogs.size() - 1, -1, -1):
		if frogs[i].dying:
			soil_event.emit(frogs[i].pos, LEAF, 12) # back to the soil
			frogs.remove_at(i)
	for i in range(moths.size() - 1, -1, -1):
		if moths[i].dead:
			moths.remove_at(i)
	frogs.append_array(born)


func _nearest_moth(from: Vector2, reach: float) -> Moth:
	var best: Moth = null
	var best_d := reach * reach
	for m in moths:
		var d: float = from.distance_squared_to(m.pos)
		if d < best_d and not m.dead:
			best_d = d
			best = m
	return best


func _plan_hop(f: Frog) -> void:
	# hop toward where the moths are thickest, else toward a mushroom, else anywhere
	var goal := Vector2.ZERO
	var n := 0
	for m in moths:
		if f.pos.distance_squared_to(m.pos) < 320.0 * 320.0:
			goal += m.pos
			n += 1
	if n > 0:
		goal /= n
		goal += Vector2(randf_range(-90, 90), 40.0)
	elif mushrooms.size() > 0:
		goal = mushrooms.pick_random().pos + Vector2(randf_range(-60, 60), 20)
	else:
		goal = f.pos + Vector2(randf_range(-150, 150), randf_range(-80, 80))
	var dir := goal - f.pos
	var step_len := clampf(dir.length(), 0.0, randf_range(60.0, 130.0))
	var to := f.pos + dir.normalized() * step_len + Vector2(randf_range(-20, 20), randf_range(-12, 12))
	# personal space: frogs are territorial
	for other in frogs:
		if other != f:
			var away: Vector2 = to - other.pos
			var dl := away.length()
			if dl < 90.0:
				to += (away / maxf(dl, 0.01) if dl > 0.01 else Vector2.RIGHT.rotated(randf() * TAU)) * (90.0 - dl)
	if mask_alpha(to) < 0.8:
		to = f.pos.lerp((Vector2(0.5, 0.5) + mask_shift) * world_size, 0.15)
	f.hop_from = f.pos
	f.hop_to = to
	f.hop_t = 0.0
	if absf(to.x - f.pos.x) > 2.0:
		f.facing = signf(to.x - f.pos.x)


func _immigration(dt: float) -> void:
	_immigrate_t -= dt
	if _immigrate_t > 0.0:
		return
	_immigrate_t = 5.0
	var lit := mushrooms.filter(func(m): return m.light > 0.4)
	if moths.size() < 6 and lit.size() > 0 and int(params.max_moths) > 0:
		summon_moths(4, _edge_point())
	if frogs.size() == 0 and moths.size() > 25 and int(params.max_frogs) > 0 and randf() < 0.4:
		summon_frog()


func _edge_point() -> Vector2:
	var a := randf() * TAU
	var c := (Vector2(0.5, 0.5) + mask_shift) * world_size
	return c + Vector2(cos(a) * mask_size.x * world_size.x * 0.42, sin(a) * mask_size.y * world_size.y * 0.42)


func _new_moth(at: Vector2, energy: float) -> Moth:
	var m := Moth.new()
	m.pos = at
	m.vel = Vector2.RIGHT.rotated(randf() * TAU) * 60.0
	m.energy = energy
	m.size = randf_range(0.8, 1.2)
	m.flap = randf() * TAU
	return m


func _new_frog(at: Vector2) -> Frog:
	var f := Frog.new()
	f.pos = at
	f.facing = -1.0 if randf() < 0.5 else 1.0
	f.sit = randf_range(0.5, 2.0)
	return f


func summon_moths(count: int, at := Vector2.INF) -> void:
	for i in count:
		if moths.size() >= int(params.max_moths):
			return
		var p := at if at != Vector2.INF else _random_inside()
		moths.append(_new_moth(p + Vector2(randf_range(-20, 20), randf_range(-20, 20)), 0.7))


func summon_frog() -> void:
	if frogs.size() >= int(params.max_frogs):
		return
	var p := _random_inside()
	if moths.size() > 0:
		p = moths.pick_random().pos + Vector2(randf_range(-80, 80), 60)
		if mask_alpha(p) < 0.8:
			p = _random_inside()
	frogs.append(_new_frog(p))


func clear() -> void:
	mushrooms.clear()
	moths.clear()
	frogs.clear()
	queue_redraw()


func _random_inside() -> Vector2:
	var uv := Vector2(0.5, 0.5) + mask_shift + Vector2(randf_range(-0.3, 0.3) * mask_size.x, randf_range(-0.3, 0.3) * mask_size.y)
	return uv * world_size


func mask_alpha(wp: Vector2) -> float:
	var q := (wp / world_size - Vector2(0.5, 0.5) - mask_shift) / (mask_size * 0.5)
	var n := lerpf(10.0, 2.0, roundness)
	var d := pow(pow(absf(q.x), n) + pow(absf(q.y), n), 1.0 / n)
	return 1.0 - smoothstep(1.0 - maxf(feather, 0.001) * 2.0, 1.0, d)


# --- drawing -------------------------------------------------------------------------

var draw_usec := 0

func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	var g: float = params.creature_glow * moon_light
	if g <= 0.0:
		return
	for m in mushrooms:
		_draw_mushroom(m, g)
	_fill_moths(g)
	for f in frogs:
		_draw_frog(f, g)
	draw_usec = Time.get_ticks_usec() - t0


func _draw_mushroom(m: Mushroom, g: float) -> void:
	var a := m.light * g * mask_alpha(m.pos)
	if a <= 0.01:
		return
	var s := m.size * (0.35 + 0.65 * smoothstep(0.0, 6.0, m.age))
	var droop := (1.0 - m.light) * 0.5 * m.side if m.age > m.life * 0.5 else 0.0
	var h := 42.0 * s
	var w := 22.0 * s
	var cap := m.pos + Vector2(sin(droop) * h, -cos(droop) * h)
	# caps take the palette's complementary hue so they pop against the mycelium
	var cap_col := Color.from_hsv(fposmod(col_mid.h + 0.5 + m.hue, 1.0), 0.65, 1.0)
	var halo_col := cap_col

	var r := 110.0 * s
	draw_texture_rect(_glow, Rect2(cap - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(halo_col, 0.35 * a))

	var stem := Color(0.95, 0.88, 0.75, 0.55 * a)
	draw_colored_polygon(PackedVector2Array([
		m.pos + Vector2(-w * 0.28, 0), m.pos + Vector2(w * 0.28, 0),
		cap + Vector2(w * 0.17, 0), cap + Vector2(-w * 0.17, 0)]), stem)

	draw_set_transform(cap, droop, Vector2(w, w))
	draw_colored_polygon(_cap_shape, Color(cap_col, 0.85 * a))
	var spot := Color(1, 0.97, 0.9, 0.9 * a)
	draw_circle(Vector2(-0.45, -0.35), 0.13, spot)
	draw_circle(Vector2(0.2, -0.6), 0.13, spot)
	draw_circle(Vector2(0.5, -0.22), 0.13, spot)
	draw_set_transform(Vector2.ZERO)


func _fill_moths(g: float) -> void:
	var n := mini(moths.size(), MOTH_SLOTS)
	var buf := PackedFloat32Array()
	buf.resize(MOTH_SLOTS * 12)
	for i in n:
		var m: Moth = moths[i]
		var b := (0.4 + 0.6 * m.lit) * g * mask_alpha(m.pos)
		var ang := m.vel.angle()
		var sc := 34.0 * m.size
		var c := cos(ang) * sc
		var sn := sin(ang) * sc
		var o := i * 12
		buf[o] = c
		buf[o + 1] = -sn
		buf[o + 3] = m.pos.x
		buf[o + 4] = sn
		buf[o + 5] = c
		buf[o + 7] = m.pos.y
		buf[o + 8] = absf(sin(m.flap))
		buf[o + 9] = m.lit
		buf[o + 10] = b
	_moth_mm.buffer = buf
	_moth_mm.visible_instance_count = n


func _draw_frog(f: Frog, g: float) -> void:
	var a := g * f.fade * mask_alpha(f.pos)
	if a <= 0.01:
		return
	var s := f.grow * 1.4
	var lift := sin(PI * clampf(f.hop_t, 0.0, 1.0)) * 32.0 if f.hop_t >= 0.0 else 0.0
	var p := f.pos + Vector2(0, -lift)
	var fill := Color(0.10, 0.32, 0.12, 0.45 * a)
	var line := Color(0.50, 0.95, 0.42, 0.7 * a)

	# body, feet
	draw_set_transform(p + Vector2(0, -10 * s), 0.0, Vector2(17, 11) * s)
	draw_colored_polygon(_circle16, fill)
	draw_set_transform(p + Vector2(-14 * s, -2 * s), 0.0, Vector2(6, 3) * s)
	draw_colored_polygon(_circle16, fill)
	draw_set_transform(p + Vector2(14 * s, -2 * s), 0.0, Vector2(6, 3) * s)
	draw_colored_polygon(_circle16, fill)
	draw_set_transform(Vector2.ZERO)
	var outline := PackedVector2Array()
	for v in _circle16:
		outline.append(p + Vector2(0, -10 * s) + v * Vector2(17, 11) * s)
	outline.append(outline[0])
	draw_polyline(outline, line, 1.5, true)
	# smile
	draw_arc(p + Vector2(f.facing * 2 * s, -13 * s), 8 * s, 0.25 * PI, 0.75 * PI, 8, Color(line, 0.7 * a), 1.2, true)

	# glowing eyes: the bit you really see in the dark
	var eye_col := Color(1.0, 0.85, 0.3)
	for side in [-1.0, 1.0]:
		var e := p + Vector2(side * 8 * s, -21 * s)
		draw_circle(e, 5.5 * s, fill)
		draw_arc(e, 5.5 * s, 0, TAU, 16, line, 1.2, true)
		draw_texture_rect(_glow, Rect2(e - Vector2(9, 9) * s, Vector2(18, 18) * s), false, Color(eye_col, 0.5 * a))
		if f.blink > 0.0:
			draw_line(e + Vector2(-3.5, 0) * s, e + Vector2(3.5, 0) * s, Color(eye_col, a), 1.5)
		else:
			draw_circle(e + Vector2(f.facing * 1.3, 0.4) * s, 2.7 * s, Color(eye_col, a))

	if f.tongue_t >= 0.0:
		var mouth := p + Vector2(f.facing * 6 * s, -12 * s)
		var tip := mouth.lerp(f.tongue_to, sin(PI * f.tongue_t))
		var pink := Color(1.0, 0.45, 0.7, a)
		draw_line(mouth, tip, pink, 2.5, true)
		draw_circle(tip, 3.0, pink)
