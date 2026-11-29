// The clover field: one tiny glowing heart per grass cell, on true black.
// grass texture R = growth (1 = fully grown and edible).
shader_type canvas_item;

uniform sampler2D grass : filter_nearest, repeat_disable;
uniform vec2 grid = vec2(80.0, 45.0);
uniform float brightness = 0.32;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float sd_heart(vec2 p) {
	p.x = abs(p.x);
	if (p.y + p.x > 1.0) return length(p - vec2(0.25, 0.75)) - sqrt(2.0) / 4.0;
	return sqrt(min(dot(p - vec2(0.0, 1.0), p - vec2(0.0, 1.0)),
		dot(p - 0.5 * max(p.x + p.y, 0.0), p - 0.5 * max(p.x + p.y, 0.0)))) * sign(p.x - p.y);
}

void fragment() {
	vec2 g = UV * grid;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float growth = texture(grass, (cell + 0.5) / grid).r;
	float h = hash(cell);
	vec2 jit = (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.1;
	float size = 0.62 * smoothstep(0.3, 1.0, growth) + 1e-3;

	float ang = (h - 0.5) * 0.8;
	vec2 q = f - jit;
	q = mat2(vec2(cos(ang), -sin(ang)), vec2(sin(ang), cos(ang))) * q;
	vec2 p = vec2(q.x, -q.y) / size + vec2(0.0, 0.5);
	float d = sd_heart(p) * size;

	float aa = fwidth(g.x);
	float shape = 1.0 - smoothstep(-aa, aa, d);
	float glow = exp(-max(d, 0.0) * 12.0) * 0.3 * growth;

	vec3 pal = h < 0.25 ? vec3(1.0, 0.55, 0.8)    // pink
		: h < 0.5 ? vec3(0.75, 0.6, 1.0)          // lavender
		: h < 0.75 ? vec3(0.55, 1.0, 0.8)         // mint
		: vec3(1.0, 0.75, 0.55);                  // peach
	float twinkle = 0.85 + 0.15 * sin(TIME * 1.7 + h * 40.0);
	float ripe = growth >= 0.999 ? 1.0 : 0.45;
	COLOR = vec4(pal * (shape + glow) * brightness * twinkle * ripe, 1.0);
}
