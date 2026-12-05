#[compute]
#version 450

// The forest floor. Per pixel:
//   trail  (r) diffuses and evaporates,
//   soil   (g) is eaten wherever mycelium is dense and slowly regrows with rain,
//   salt   (b) slowly washes away.
// Eaten-out soil behind the growth front is what makes fairy rings.
//
// mode 0 = step, 1 = initialise soil, 2 = plain copy (ping-pong back)

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;

layout(set = 0, binding = 0, rgba16f) uniform restrict readonly image2D src;
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2D dst;

layout(push_constant, std430) uniform Params {
	float size_x; float size_y; float sensor_angle; float sensor_dist;
	float turn_speed; float move_speed; float deposit; float nutrient_pull;
	float salt_fear; float hunger; float seed; float mode;
	float agent_count; float wander; float brush_x; float brush_y;
	float brush_radius; float brush_kind; float decay; float diffuse;
	float regrow; float eat_rate; float growth; float frame;
	float explore; float pad1; float pad2; float pad3;
} p;

float hash21(vec2 q) {
	q = fract(q * vec2(123.34, 456.21));
	q += dot(q, q + 45.32);
	return fract(q.x * q.y);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), u.x),
	           mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), u.x), u.y);
}

float fbm(vec2 x) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		v += amp * vnoise(x);
		x *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	ivec2 sz = ivec2(int(p.size_x), int(p.size_y));
	if (c.x >= sz.x || c.y >= sz.y) return;

	if (p.mode > 1.5) {
		imageStore(dst, c, imageLoad(src, c));
		return;
	}

	if (p.mode > 0.5) {
		vec2 uv = vec2(c) / p.size_y;
		float n = fbm(uv * 3.5 + vec2(p.seed * 0.013, p.seed * 0.029));
		float g = mix(0.45, 1.0, smoothstep(0.25, 0.75, n));
		float spore = distance(vec2(c), vec2(sz) * 0.5) < min(p.size_x, p.size_y) * 0.03 ? 1.0 : 0.0;
		imageStore(dst, c, vec4(0.0, g, 0.0, spore));
		return;
	}

	vec4 me = imageLoad(src, c);
	vec4 sum = vec4(0.0);
	float nb_claimed = 0.0;
	float nb_trail = 0.0;
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec4 n = imageLoad(src, clamp(c + ivec2(dx, dy), ivec2(0), sz - 1));
			sum += n;
			nb_claimed = max(nb_claimed, n.a);
			nb_trail = max(nb_trail, n.r);
		}
	}
	vec4 avg = sum / 9.0;

	float r = mix(me.r, avg.r, p.diffuse) * (1.0 - p.decay);
	float g = mix(me.g, avg.g, 0.02);
	float b = me.b * 0.9997;

	g += p.regrow * p.growth * (1.0 - g);
	g -= p.eat_rate * (1.0 - exp(-r * 0.3)) * g;

	// a = "claimed by mycelium". The growth front is an Eden-style process:
	// unclaimed soil next to living, glowing hyphae is colonised with a small
	// chance per step — no matter how many tips are crowding behind it.
	// Creep Speed scales that chance too, so faster hyphae spread the ring faster.
	float claimed = me.a;
	if (claimed < 0.5) {
		uint h = uint(c.x) * 73856093u ^ uint(c.y) * 19349663u ^ uint(p.frame) * 83492791u;
		h ^= h >> 16; h *= 2246822519u; h ^= h >> 13; h *= 3266489917u; h ^= h >> 16;
		float roll = float(h) / 4294967295.0;
		if (nb_claimed > 0.5 && nb_trail > 1.0 && g > 0.15 && roll < p.explore * p.growth * p.move_speed) {
			claimed = 1.0;
		}
	} else if (r < 0.2) {
		claimed *= 0.995; // abandoned ground is slowly forgotten
	}

	if (p.brush_kind > 0.5) {
		float d = distance(vec2(c), vec2(p.brush_x, p.brush_y));
		float k = 1.0 - smoothstep(p.brush_radius * 0.6, p.brush_radius, d);
		if (p.brush_kind < 1.5) {
			g = min(g + 0.06 * k, 1.5);          // leaf litter
		} else if (p.brush_kind < 2.5) {
			b = min(b + 0.15 * k, 1.0);          // salt
		} else if (p.brush_kind < 3.5) {
			if (d < p.brush_radius * 0.4) claimed = 1.0; // spores take root
		} else {
			b = max(b - 0.2 * k, 0.0);           // broom
		}
	}
	imageStore(dst, c, vec4(min(r, 4000.0), max(g, 0.0), b, claimed));
}
