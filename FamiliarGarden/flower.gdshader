// One quad per flower (MultiMesh), drawn top-down: petals, golden centre,
// two leaves peeking out, and a glow halo. Everything comes from the genes.
//   INSTANCE_CUSTOM = (hue, saturation, glow, petals 0..1)
//   instance COLOR  = (petal shape, bloom 0..1, moon 0/1, fade 0..1)
shader_type canvas_item;
// Premultiplied alpha: with alpha 0 this is plain additive glow on black (the
// wall look); with "daylight colours" on, petals and leaves become opaque so
// they sit on the lit ground instead of washing out.
render_mode blend_premul_alpha;

uniform float pad = 1.7;        // quad half-size in petal radii (room for halo)
uniform float brightness = 0.9;
uniform float day = 0.0;        // 0 night (the original look) .. 1 full daylight
uniform float sky = 0.0;        // 1 = daylight colours on the ground

varying vec4 genes;
varying vec4 state;

vec3 hsv(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void vertex() {
	genes = INSTANCE_CUSTOM;
	state = COLOR;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * pad;
	float r = length(p);
	float a = atan(p.y, p.x);
	float bloom = state.y;

	float n = floor(3.0 + genes.w * 6.0 + 0.5);
	float k = mix(0.5, 4.0, state.x);                 // round → pointy petals
	float lobe = pow(abs(cos(a * n * 0.5)), k);
	float pr = mix(0.3, 1.0, lobe) * mix(0.35, 1.0, bloom);
	float aa = fwidth(r) * 1.2;
	float petal = 1.0 - smoothstep(pr - aa, pr + aa, r);
	float cr = 0.2 * mix(0.6, 1.0, bloom);
	float center = 1.0 - smoothstep(cr - aa, cr + aa, r);

	// Two leaves peeking out from under the petals
	vec2 lp = vec2(p.x * 0.8 + p.y * 0.6, -p.x * 0.6 + p.y * 0.8);
	float leaf = 1.0 - smoothstep(0.85, 1.0, length(vec2((abs(lp.x) - 0.95) / 0.6, lp.y / 0.25)));

	bool moon = state.z > 0.5;
	vec3 pc = moon
		? hsv(vec3(fract(a / 6.2832 + TIME * 0.05), 0.22, 1.0))   // iridescent silver
		: hsv(vec3(genes.x, genes.y, 0.95));

	vec3 col = vec3(0.07, 0.3, 0.14) * 0.5 * leaf * (1.0 - petal);
	float vein = 0.85 + 0.15 * cos(a * n);                    // soft petal veins
	vec3 shade = pc * mix(0.55, 1.0, smoothstep(cr, pr, r)) * vein;
	col = mix(col, shade, petal);
	col = mix(col, moon ? vec3(0.85, 0.92, 1.0) : vec3(1.0, 0.78, 0.3) * 0.9, center);

	// by day: warmer and a touch brighter, and glow halos fade in the sunshine
	col *= mix(vec3(1.0), vec3(1.12, 1.07, 0.98), day);
	float halo = exp(-max(r - pr * 0.7, 0.0) * 2.5) * (0.06 + 0.6 * genes.z) * (1.0 - petal);
	halo *= mix(1.0, 0.35, day);
	float cover = max(petal, max(leaf * 0.9, center));
	col += pc * halo;

	float fade = state.w;  // wilting: dim and grey out
	col = mix(vec3(dot(col, vec3(0.33))) * 0.6, col, fade) * fade;
	COLOR = vec4(col * brightness, sky * cover * fade);
}
