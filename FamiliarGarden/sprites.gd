# Procedural sprites for the familiars (bee, moth, hummingbird, beetle), painted from
# signed-distance shapes at startup. Two frames each: wings up / wings down.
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


static func sd_band(p: Vector2, c: Vector2, r: Vector2, x0: float, w: float) -> float:
	# a stripe across an ellipse (intersection of the two)
	return maxf(sd_ellipse(p, c, r), absf(p.x - x0) - w)


static func bee(up: bool) -> ImageTexture:
	var fur := Color(1.0, 0.82, 0.3)
	var stripe := Color(0.35, 0.2, 0.08)
	var wing := Color(0.75, 0.92, 1.0, 0.55)
	var wc := Vector2(-2, -15) if up else Vector2(-3, -6)
	var wr := Vector2(7, 10) if up else Vector2(10, 5)
	var layers := [
		[func(p): return sd_triangle(p, Vector2(-14, 0), Vector2(-21, 2), Vector2(-14, 5)), Color(1.0, 0.6, 0.3)],
		[func(p): return sd_ellipse(p, Vector2(0, 2), Vector2(15, 11)), fur],
		[func(p): return sd_circle(p, Vector2(14, 0), 7.5), Color(1.0, 0.72, 0.3)],
		[func(p): return sd_capsule(p, Vector2(16, -6), Vector2(21, -14), 1.0), Color(1.0, 0.72, 0.3)],
		[func(p): return sd_band(p, Vector2(0, 2), Vector2(15, 11), -5.0, 2.2), stripe],
		[func(p): return sd_band(p, Vector2(0, 2), Vector2(15, 11), 3.0, 2.2), stripe],
		[func(p): return sd_circle(p, Vector2(17, -2), 1.9), Color(0.1, 0.05, 0.05)],
		[func(p): return sd_circle(p, Vector2(16, 3.5), 2.0), Color(1.0, 0.5, 0.6, 0.8)],
		[func(p): return sd_ellipse(p, wc, wr), wing],
		[func(p): return sd_ellipse(p, wc + Vector2(6, 2), wr * 0.75), wing],
	]
	return paint(S, layers, Color(1.0, 0.8, 0.35, 0.45), 4)


static func moth(up: bool) -> ImageTexture:
	var body := Color(0.96, 0.92, 1.0)
	var wing := Color(0.82, 0.78, 1.0, 0.9)
	var wc := Vector2(-2, -13) if up else Vector2(-4, -5)
	var wr := Vector2(10, 15) if up else Vector2(14, 9)
	var layers := [
		[func(p): return sd_ellipse(p, wc + Vector2(-5, 6), wr * 0.7), Color(0.7, 0.64, 0.95, 0.9)],
		[func(p): return sd_capsule(p, Vector2(-11, 0), Vector2(9, 0), 5.0), body],
		[func(p): return sd_capsule(p, Vector2(9, -3), Vector2(16, -13), 1.0), body],
		[func(p): return sd_circle(p, Vector2(16, -13), 2.2), body],
		[func(p): return sd_ellipse(p, wc, wr), wing],
		[func(p): return sd_circle(p, wc + Vector2(1, -1), 3.0), Color(1.0, 0.85, 0.95, 0.9)],
		[func(p): return sd_circle(p, Vector2(11, -1), 1.6), Color(0.1, 0.05, 0.15)],
	]
	return paint(S, layers, Color(0.85, 0.8, 1.0, 0.5), 5)


static func hummingbird(up: bool) -> ImageTexture:
	var green := Color(0.3, 0.95, 0.62)
	var wing := Color(0.7, 1.0, 0.9, 0.5)
	var wc := Vector2(-2, -13) if up else Vector2(-4, 9)
	var wr := Vector2(6, 13) if up else Vector2(11, 5)
	var layers := [
		[func(p): return sd_triangle(p, Vector2(-12, 0), Vector2(-27, -6), Vector2(-25, 7)), Color(0.2, 0.72, 0.6)],
		[func(p): return sd_ellipse(p, Vector2(-2, 2), Vector2(14, 8)), green],
		[func(p): return sd_circle(p, Vector2(11, -3), 7.0), green],
		[func(p): return sd_capsule(p, Vector2(17, -3), Vector2(33, -1), 1.3), Color(0.95, 0.85, 0.7)],
		[func(p): return sd_ellipse(p, Vector2(12, 3), Vector2(4.5, 3.2)), Color(1.0, 0.25, 0.45)],
		[func(p): return sd_circle(p, Vector2(13, -5), 1.7), Color(0.05, 0.05, 0.08)],
		[func(p): return sd_circle(p, Vector2(13.6, -5.6), 0.6), Color.WHITE],
		[func(p): return sd_ellipse(p, wc, wr), wing],
	]
	return paint(S, layers, Color(0.4, 1.0, 0.75, 0.45), 4)


## A chubby copper scarab, the night shift's other pollinator. In flight its
## hard wing cases stay half open and the thin hind wings beat underneath.
static func beetle(up: bool) -> ImageTexture:
	var shell := Color(0.95, 0.62, 0.32)
	var dark := Color(0.42, 0.22, 0.12)
	var wing := Color(0.95, 0.9, 0.8, 0.45)
	var wc := Vector2(-4, -13) if up else Vector2(-7, -3)
	var wr := Vector2(6, 11) if up else Vector2(12, 5)
	var layers := [
		[func(p): return sd_ellipse(p, wc, wr), wing],
		[func(p): return sd_ellipse(p, Vector2(-1, 2), Vector2(13, 10)), shell],
		[func(p): return sd_ellipse(p, Vector2(10, 2), Vector2(5.5, 7)), Color(0.82, 0.48, 0.24)],
		[func(p): return sd_circle(p, Vector2(15.5, 2), 4.0), dark],
		[func(p): return sd_capsule(p, Vector2(-13, 2), Vector2(5, 2), 0.55), dark],
		[func(p): return sd_capsule(p, Vector2(-6, 11), Vector2(-9, 15), 0.9), dark],
		[func(p): return sd_capsule(p, Vector2(2, 11), Vector2(1, 15.5), 0.9), dark],
		[func(p): return sd_capsule(p, Vector2(17, 0), Vector2(22, -6), 0.8), dark],
		[func(p): return sd_circle(p, Vector2(22.5, -6.5), 1.8), dark],
		[func(p): return sd_ellipse(p, Vector2(-4, -3), Vector2(6, 2.4)), Color(1.0, 0.9, 0.72, 0.65)],
		[func(p): return sd_circle(p, Vector2(17, 0.5), 1.2), Color(1.0, 0.85, 0.6)],
	]
	return paint(S, layers, Color(1.0, 0.65, 0.35, 0.45), 2)
