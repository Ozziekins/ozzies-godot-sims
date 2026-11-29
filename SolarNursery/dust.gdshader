// Draws every dust grain as a glowing point. Colour follows temperature:
// glowing-hot near the star, tan rock in the middle, blue-white ice beyond
// the frost line.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform sampler2D dust_tex : filter_nearest, repeat_disable;
uniform int tex_w = 1024;
uniform float exposure = 1.0;
uniform float grain_size = 1.0;
uniform float px_scale = 1.0;
uniform float density_scale = 1.0;
uniform float frost = 2.7;

varying vec3 tint;
varying float intensity;

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	ivec2 cell = ivec2(VERTEX_ID % tex_w, VERTEX_ID / tex_w);
	vec4 s = texelFetch(dust_tex, cell, 0);
	float id = float(VERTEX_ID);
	float h1 = hash(id * 0.731 + 1.0);
	float h2 = hash(id * 1.377 + 7.0);
	if (s.w < 0.0) {
		VERTEX = vec3(0.0, 1e6, 0.0);
		POINT_SIZE = 0.0;
		intensity = 0.0;
		tint = vec3(0.0);
	} else {
		VERTEX = s.xyz;
		float r = length(s.xz);
		vec3 hot = vec3(1.0, 0.42, 0.12);
		vec3 rock = mix(vec3(1.0, 0.72, 0.42), vec3(0.95, 0.6, 0.38), h1);
		vec3 ice = mix(vec3(0.6, 0.8, 1.0), vec3(0.88, 0.94, 1.0), h1);
		tint = mix(hot, rock, smoothstep(0.35, 1.1, r));
		tint = mix(tint, ice, smoothstep(frost * 0.92, frost * 1.08, r));
		// starlight thins out with distance
		float lit = 1.6 * pow(max(r, 0.3), -0.7);
		float bright = 0.05 * lit * (0.5 + 6.0 * pow(h2, 30.0));
		float dist = max(-(MODELVIEW_MATRIX * vec4(s.xyz, 1.0)).z, 0.05);
		float px = (1.5 + 1.5 * pow(h2, 30.0)) * grain_size * px_scale * 16.0 / dist;
		if (px < 1.2) {
			bright *= (px * px) / 1.44;
			px = 1.2;
		}
		POINT_SIZE = min(px, 40.0 * px_scale);
		intensity = bright * exposure * density_scale;
	}
}

void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	float d = dot(q, q);
	ALBEDO = tint * intensity * exp(-d * 2.2) * (1.0 - smoothstep(0.8, 1.0, d));
	ALPHA = 1.0;
}
