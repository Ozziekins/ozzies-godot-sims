// A planet or moon, lit by the star at the origin. Surface pattern depends on kind:
// 0 rock, 1 gas giant, 2 ice giant, 3 ocean world, 4 lava world.
shader_type spatial;
render_mode unshaded;

uniform vec3 col_a : source_color = vec3(0.6, 0.5, 0.4);
uniform vec3 col_b : source_color = vec3(0.4, 0.3, 0.3);
uniform vec3 col_c : source_color = vec3(0.2, 0.2, 0.2);
uniform int kind = 0;
uniform float seed = 0.0;

varying vec3 lp;
varying vec3 wp;
varying vec3 wn;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v / 0.9375;
}

void vertex() {
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 p = normalize(lp);
	vec3 c;
	vec3 glow = vec3(0.0);
	if (kind == 1 || kind == 2) {
		// cloud bands, wobbled by turbulence
		float wobble = fbm(p * 3.0 + seed) * (kind == 1 ? 0.3 : 0.1);
		float band = sin((p.y + wobble) * (kind == 1 ? 17.0 : 7.0) + seed);
		c = mix(col_a, col_b, smoothstep(-0.6, 0.6, band));
		c = mix(c, col_c, smoothstep(0.62, 0.8, fbm(p * vec3(2.0, 9.0, 2.0) + seed)) * 0.6);
	} else if (kind == 3) {
		float n = fbm(p * 2.2 + seed);
		c = mix(col_a, col_b, smoothstep(0.5, 0.54, n));
		c = mix(c, vec3(0.95), smoothstep(0.8, 0.9, abs(p.y) + n * 0.15));
		float clouds = fbm(p * 4.0 + seed * 1.7 + vec3(TIME * 0.02, 0.0, 0.0));
		c = mix(c, vec3(1.0), smoothstep(0.55, 0.72, clouds) * 0.85);
	} else {
		float n = fbm(p * 2.5 + seed);
		c = mix(col_a, col_b, n);
		float cracks = fbm(p * 4.0 + seed * 2.3);
		c = mix(c, kind == 4 ? vec3(0.05, 0.03, 0.03) : col_c, smoothstep(0.5, 0.62, cracks));
		if (kind == 4) {
			glow = col_c * 2.5 * smoothstep(0.42, 0.5, cracks) * (1.0 - smoothstep(0.5, 0.56, cracks));
		}
	}
	float light = max(dot(normalize(wn), normalize(-wp)), 0.0);
	ALBEDO = c * (light * 1.15 + 0.012) + glow;
}
