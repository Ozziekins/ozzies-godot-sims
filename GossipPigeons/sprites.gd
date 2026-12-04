# Procedural pigeon sprites painted from signed-distance shapes at startup:
# perched, wings up, wings down.
class_name Sprites
extends RefCounted

const S := 72  # canvas size (px)
static var res := 1  # supersampling: the reel's close-ups set this to 3


static func sd_circle(p: Vector2, c: Vector2, r: float) -> float:
	return p.distance_to(c) - r


static func sd_ellipse(p: Vector2, c: Vector2, r: Vector2) -> float:
	return (((p - c) / r).length() - 1.0) * minf(r.x, r.y)


static func sd_capsule(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r


static func sd_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> float:
	var e0 := b - a
	var e1 := c - b
	var e2 := a - c
	var v0 := p - a
	var v1 := p - b
	var v2 := p - c
	var pq0 := v0 - e0 * clampf(v0.dot(e0) / e0.dot(e0), 0.0, 1.0)
	var pq1 := v1 - e1 * clampf(v1.dot(e1) / e1.dot(e1), 0.0, 1.0)
	var pq2 := v2 - e2 * clampf(v2.dot(e2) / e2.dot(e2), 0.0, 1.0)
	var s := signf(e0.x * e2.y - e0.y * e2.x)
	var d0 := Vector2(pq0.dot(pq0), s * (v0.x * e0.y - v0.y * e0.x))
	var d1 := Vector2(pq1.dot(pq1), s * (v1.x * e1.y - v1.y * e1.x))
	var d2 := Vector2(pq2.dot(pq2), s * (v2.x * e2.y - v2.y * e2.x))
	var d := Vector2(minf(minf(d0.x, d1.x), d2.x), minf(minf(d0.y, d1.y), d2.y))
	return -sqrt(d.x) * signf(d.y)


# Heart with its bottom tip at the origin, y up, about 1 unit tall.
static func sd_heart(p: Vector2) -> float:
	p.x = absf(p.x)
	if p.y + p.x > 1.0:
		return (p - Vector2(0.25, 0.75)).length() - sqrt(2.0) / 4.0
	var a := (p - Vector2(0.0, 1.0)).length_squared()
	var b := (p - 0.5 * maxf(p.x + p.y, 0.0) * Vector2.ONE).length_squared()
	return sqrt(minf(a, b)) * signf(p.x - p.y)


## layers: Array of [Callable(p) -> sdf, Color]. glow_from: how many of the
## first layers form the silhouette that gets a soft halo.
static func paint(size: int, layers: Array, glow_color: Color, glow_from: int) -> ImageTexture:
	var px := size * res
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var half := px / 2.0
	for y in px:
		for x in px:
			var p := Vector2(x + 0.5 - half, y + 0.5 - half) / res
			var col := Color(0, 0, 0, 0)
			var sil := 1e9
			for i in layers.size():
				var d: float = layers[i][0].call(p)
				if i < glow_from:
					sil = minf(sil, d)
			if sil > 0.0:
				col = Color(glow_color, glow_color.a * exp(-sil / 4.0))
			for layer in layers:
				var d: float = layer[0].call(p)
				var c: Color = layer[1]
				var a: float = clampf(0.5 - d * res, 0.0, 1.0) * c.a
				if a <= 0.0:
					continue
				var out_a := a + col.a * (1.0 - a)
				var rgb := (Vector3(c.r, c.g, c.b) * a + Vector3(col.r, col.g, col.b) * col.a * (1.0 - a)) / out_a
				col = Color(rgb.x, rgb.y, rgb.z, out_a)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## frame 0 = perched, 1 = wings up, 2 = wings down. Facing right, feet at y = +20.
static func pigeon(frame: int) -> ImageTexture:
	var body := Color(0.72, 0.72, 0.84)
	var dark := Color(0.6, 0.6, 0.74)
	var bar := Color(0.36, 0.36, 0.48)
	var feet := Color(1.0, 0.55, 0.62)
	var layers := [
		[func(p): return sd_triangle(p, Vector2(-14, 4), Vector2(-31, 11), Vector2(-28, 0)), Color(0.52, 0.52, 0.65)],
		[func(p): return sd_ellipse(p, Vector2(-2, 4), Vector2(17, 12)), body],
		[func(p): return sd_ellipse(p, Vector2(9, -4), Vector2(6.5, 8)), Color(0.42, 0.85, 0.72)],
		[func(p): return sd_circle(p, Vector2(12, -11), 7.5), Color(0.64, 0.65, 0.8)],
		[func(p): return sd_triangle(p, Vector2(18, -13), Vector2(26, -10), Vector2(18, -8)), Color(0.95, 0.72, 0.62)],
	]
	if frame == 0:
		layers.append([func(p): return sd_capsule(p, Vector2(-3, 15), Vector2(-3, 20), 1.4), feet])
		layers.append([func(p): return sd_capsule(p, Vector2(4, 15), Vector2(4, 20), 1.4), feet])
		layers.append([func(p): return sd_ellipse(p, Vector2(-6, 2), Vector2(12, 8)), dark])
		layers.append([func(p): return sd_capsule(p, Vector2(-13, 5), Vector2(-4, 6), 1.2), bar])
		layers.append([func(p): return sd_capsule(p, Vector2(-14, 8), Vector2(-5, 9), 1.2), bar])
	elif frame == 1:
		layers.append([func(p): return sd_ellipse(p, Vector2(-4, -12), Vector2(9, 16)), dark])
		layers.append([func(p): return sd_capsule(p, Vector2(-7, -18), Vector2(-2, -8), 1.2), bar])
	else:
		layers.append([func(p): return sd_ellipse(p, Vector2(-5, 15), Vector2(13, 7)), dark])
		layers.append([func(p): return sd_capsule(p, Vector2(-12, 15), Vector2(-1, 16), 1.2), bar])
	layers.append([func(p): return sd_ellipse(p, Vector2(8, -1), Vector2(5, 4)), Color(0.75, 0.45, 0.95, 0.6)])
	layers.append([func(p): return sd_circle(p, Vector2(18.6, -11.6), 1.5), Color(0.96, 0.96, 1.0)])
	layers.append([func(p): return sd_circle(p, Vector2(14, -12), 2.5), Color(1.0, 0.55, 0.2)])
	layers.append([func(p): return sd_circle(p, Vector2(14.3, -12), 1.2), Color(0.05, 0.03, 0.05)])
	layers.append([func(p): return sd_circle(p, Vector2(12, -6.5), 2.2), Color(1.0, 0.55, 0.7, 0.5)])
	return paint(S, layers, Color(0.75, 0.75, 1.0, 0.35), 4)
