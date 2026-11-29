// Draws every star as one glowing point. Positions come straight from the
// compute shader's texture; colour comes from the star's type and a per-star
// random "mass" (a few stars are giants, most are faint).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D star_tex : filter_nearest, repeat_disable;
uniform int tex_w = 1024;
uniform float exposure = 1.0;
uniform float star_size = 1.0;
uniform float px_scale = 1.0;     // viewport height / 720
uniform float density_scale = 1.0; // 1M stars / star count, keeps brightness constant

varying vec3 tint;
varying float intensity;
varying float softness;

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	ivec2 cell = ivec2(VERTEX_ID % tex_w, VERTEX_ID / tex_w);
	vec4 s = texelFetch(star_tex, cell, 0);
	VERTEX = s.xyz;
	float type = floor(s.w + 0.05);
	float id = float(VERTEX_ID);
	float h1 = hash(id * 0.731 + 1.0);
	float h2 = hash(id * 1.377 + 7.0);
	float giant = pow(h2, 40.0); // rare bright stars

	float size = 1.2;
	float bright = 0.02;
	softness = 0.0;
	if (type < 0.5) {            // bulge: old, golden
		tint = mix(vec3(1.0, 0.5, 0.22), vec3(1.0, 0.8, 0.5), h1);
		bright = 0.006;
	} else if (type < 1.5) {     // old disc: warm white
		tint = mix(vec3(1.0, 0.72, 0.45), vec3(1.0, 0.92, 0.8), h1);
		bright = 0.02;
	} else if (type < 2.5) {     // young: hot blue-white
		tint = mix(vec3(0.35, 0.55, 1.0), vec3(0.7, 0.85, 1.0), h1);
		bright = 0.034;
	} else {                     // nebulae: glowing hydrogen pink, some blue reflection
		tint = h1 < 0.75 ? vec3(1.0, 0.2, 0.45) : vec3(0.25, 0.45, 1.0);
		bright = 0.0016;
		size = 8.0 + 10.0 * h2;
		softness = 1.0;
	}
	if (softness < 0.5) {
		bright *= 0.6 + 7.0 * giant;
		size += 1.3 * giant;
	}

	float dist = max(-(MODELVIEW_MATRIX * vec4(s.xyz, 1.0)).z, 0.05);
	float px = size * star_size * px_scale * 14.0 / dist;
	// a star smaller than a pixel gets dimmer instead of vanishing
	if (px < 1.2) {
		bright *= (px * px) / 1.44;
		px = 1.2;
	}
	px = min(px, 90.0 * px_scale);
	POINT_SIZE = px;
	intensity = bright * exposure * density_scale;
}

void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	float d = dot(q, q);
	float a = softness > 0.5 ? exp(-d * 3.5) * (1.0 - smoothstep(0.7, 1.0, d)) : exp(-d * 2.2) * (1.0 - smoothstep(0.8, 1.0, d));
	ALBEDO = tint * intensity * a;
	ALPHA = 1.0;
}
