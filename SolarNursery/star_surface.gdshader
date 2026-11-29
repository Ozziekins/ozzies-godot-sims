// The surface of a star: boiling granulation and a darker limb.
shader_type spatial;
render_mode unshaded;

uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.7);
varying vec3 lp;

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

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 p = normalize(lp);
	float n = noise(p * 7.0 + TIME * 0.12) * 0.6 + noise(p * 16.0 - TIME * 0.2) * 0.4;
	float limb = pow(max(dot(NORMAL, VIEW), 0.0), 0.5);
	ALBEDO = tint * (0.7 + 0.9 * n) * mix(0.4, 1.0, limb);
}
