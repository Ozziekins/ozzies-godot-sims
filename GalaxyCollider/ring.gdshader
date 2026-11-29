// A flat ring on a plane: planetary rings (striped) or the habitable-zone band (plain).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 tint : source_color = vec3(0.9, 0.8, 0.6);
uniform float inner = 0.55;
uniform float outer = 1.0;
uniform float stripes = 1.0;
uniform float strength = 0.5;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float edge = 0.015;
	float a = smoothstep(inner, inner + edge, r) * (1.0 - smoothstep(outer - edge, outer, r));
	float s = mix(1.0, 0.55 + 0.45 * sin(r * 95.0) * sin(r * 37.0 + 1.0), stripes);
	ALBEDO = tint * a * s * strength;
}
