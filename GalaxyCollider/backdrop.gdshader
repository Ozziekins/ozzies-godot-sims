// Faraway background stars: fixed small points, brightness in vertex alpha.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled;

uniform float px_scale = 1.0;
varying vec4 c;

void vertex() {
	c = COLOR;
	POINT_SIZE = 2.0 + 2.0 * COLOR.a;
}

void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	ALBEDO = c.rgb * c.a * exp(-dot(q, q) * 3.0);
	ALPHA = 1.0;
}
