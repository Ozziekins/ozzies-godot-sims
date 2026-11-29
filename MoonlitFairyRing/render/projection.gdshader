// Turns the raw simulation field into light for the wall.
// Rule #1 for projection: empty space must be EXACTLY black (a projector emits
// nothing there), so the glowing network looks painted onto the tiles.
shader_type canvas_item;

uniform float exposure = 0.06;
uniform float halo = 0.8;
uniform float soil_shimmer = 0.0;
uniform float moon_light = 1.0;
uniform float master = 1.0;

uniform vec3 col_deep : source_color = vec3(0.18, 0.04, 0.35);
uniform vec3 col_mid  : source_color = vec3(0.10, 0.65, 0.62);
uniform vec3 col_hot  : source_color = vec3(0.85, 1.0, 0.80);

// Soft mask so the projected image has no hard rectangle edge.
uniform float feather = 0.15;
uniform float roundness = 0.25; // 0 = rounded rectangle, 1 = ellipse
uniform vec2 mask_size = vec2(1.0, 1.0);
uniform vec2 mask_shift = vec2(0.0, 0.0);

vec3 palette(float v) {
	return v < 0.5 ? mix(col_deep, col_mid, v * 2.0) : mix(col_mid, col_hot, (v - 0.5) * 2.0);
}

void fragment() {
	vec4 f = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;

	// cheap halo: two rings of taps around the pixel
	float h = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		vec2 d = vec2(cos(a), sin(a));
		h += texture(TEXTURE, UV + d * px * 3.0).r;
		h += texture(TEXTURE, UV + d * px * 8.0).r * 0.6;
	}
	h /= 12.8;

	float v = 1.0 - exp(-f.r * exposure);
	float hv = 1.0 - exp(-h * exposure * 0.7);

	vec3 col = palette(v) * pow(v, 0.8);
	col += col_mid * hv * halo * 0.35;
	col += col_deep * f.g * soil_shimmer * 0.35;
	col += vec3(0.55, 0.6, 0.7) * f.b * 0.12 * soil_shimmer; // salt, faintly
	col *= moon_light * master;

	vec2 q = (UV - 0.5 - mask_shift) / (mask_size * 0.5);
	float n = mix(10.0, 2.0, roundness);
	float d = pow(pow(abs(q.x), n) + pow(abs(q.y), n), 1.0 / n);
	col *= 1.0 - smoothstep(1.0 - max(feather, 0.001) * 2.0, 1.0, d);

	// tiny dither against banding in dark gradients, never on true black
	float lum = max(col.r, max(col.g, col.b));
	float dither = (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
	col += dither * step(0.004, lum);

	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
