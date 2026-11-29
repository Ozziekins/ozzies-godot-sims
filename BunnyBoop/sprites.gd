# Procedural sprites: bunny, kitten and heart, painted from signed-distance
# shapes at startup, so there are no image files to manage.
class_name Sprites
extends RefCounted

const S := 96  # bunny / kitten canvas size (px)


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
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size / 2.0
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5 - half, y + 0.5 - half)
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
				var a: float = clampf(0.5 - d, 0.0, 1.0) * c.a
				if a <= 0.0:
					continue
				var out_a := a + col.a * (1.0 - a)
				var rgb := (Vector3(c.r, c.g, c.b) * a + Vector3(col.r, col.g, col.b) * col.a * (1.0 - a)) / out_a
				col = Color(rgb.x, rgb.y, rgb.z, out_a)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func bunny() -> ImageTexture:
	var fur := Color(1.0, 0.8, 0.9)
	var fur_dark := Color(0.95, 0.62, 0.8)
	var hot := Color(1.0, 0.45, 0.7)
	var eye := Color(0.15, 0.04, 0.1)
	var layers := [
		[func(p): return sd_ellipse(p, Vector2(10, -26), Vector2(5.5, 15)), fur_dark],
		[func(p): return sd_ellipse(p, Vector2(-4, 10), Vector2(25, 19)), fur],
		[func(p): return sd_circle(p, Vector2(-28, 2), 8.0), Color.WHITE],
		[func(p): return sd_ellipse(p, Vector2(21, -27), Vector2(5.5, 15)), fur],
		[func(p): return sd_circle(p, Vector2(16, -3), 15.0), fur],
		[func(p): return sd_ellipse(p, Vector2(6, 27), Vector2(9, 4)), fur_dark],
		[func(p): return sd_ellipse(p, Vector2(21, -26), Vector2(2.5, 10)), hot],
		[func(p): return sd_circle(p, Vector2(21, -6), 2.8), eye],
		[func(p): return sd_circle(p, Vector2(22, -7), 1.0), Color.WHITE],
		[func(p): return sd_circle(p, Vector2(23, 3), 3.5), Color(hot, 0.7)],
		[func(p): return sd_circle(p, Vector2(30, -1), 1.9), hot],
	]
	return paint(S, layers, Color(1.0, 0.6, 0.85, 0.45), 6)


static func kitten() -> ImageTexture:
	var fur := Color(0.8, 0.72, 1.0)
	var fur_dark := Color(0.66, 0.56, 0.95)
	var bow := Color(1.0, 0.3, 0.62)
	var eye := Color(0.12, 0.05, 0.18)
	var blush := Color(1.0, 0.5, 0.72, 0.75)
	var b := Vector2(4, -23)  # bow centre
	var layers := [
		[func(p): return sd_capsule(p, Vector2(-26, 10), Vector2(-36, -14), 4.0), fur_dark],
		[func(p): return sd_capsule(p, Vector2(-18, 16), Vector2(-18, 28), 4.5), fur_dark],
		[func(p): return sd_ellipse(p, Vector2(-6, 12), Vector2(24, 15)), fur],
		[func(p): return sd_capsule(p, Vector2(6, 16), Vector2(6, 28), 4.5), fur],
		[func(p): return sd_triangle(p, Vector2(4, -10), Vector2(8, -33), Vector2(20, -18)), fur],
		[func(p): return sd_triangle(p, Vector2(18, -18), Vector2(30, -33), Vector2(33, -9)), fur],
		[func(p): return sd_circle(p, Vector2(18, -4), 16.0), fur],
		[func(p): return sd_triangle(p, Vector2(26, -20), Vector2(29, -28), Vector2(30, -16)), blush],
		[func(p): return sd_ellipse(p, Vector2(13, -5), Vector2(2.6, 3.8)), eye],
		[func(p): return sd_ellipse(p, Vector2(25, -5), Vector2(2.6, 3.8)), eye],
		[func(p): return sd_circle(p, Vector2(14, -6.5), 1.0), Color.WHITE],
		[func(p): return sd_circle(p, Vector2(26, -6.5), 1.0), Color.WHITE],
		[func(p): return sd_circle(p, Vector2(8, 3), 3.2), blush],
		[func(p): return sd_circle(p, Vector2(30, 3), 3.2), blush],
		[func(p): return sd_circle(p, Vector2(19.5, 1), 1.6), bow],
		[func(p): return sd_triangle(p, b, b + Vector2(-10, -7), b + Vector2(-10, 7)), bow],
		[func(p): return sd_triangle(p, b, b + Vector2(10, -7), b + Vector2(10, 7)), bow],
		[func(p): return sd_circle(p, b, 3.2), Color(1.0, 0.55, 0.78)],
	]
	return paint(S, layers, Color(0.75, 0.6, 1.0, 0.45), 7)


static func heart() -> ImageTexture:
	var layers := [
		[func(p): return sd_heart(Vector2(p.x, -p.y + 18.0) / 34.0) * 34.0, Color.WHITE],
	]
	return paint(48, layers, Color(1, 1, 1, 0.5), 1)
