// A soft glowing billboard at each galaxy's centre (gold) or dark dwarf (violet).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.6);
uniform float power = 1.0;
uniform float size = 1.0;

void vertex() {
	// face the camera
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.xy *= size;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float a = (exp(-d * d * 30.0) * 1.5 + exp(-d * 5.0) * 0.12) * (1.0 - smoothstep(0.6, 1.0, d));
	ALBEDO = tint * power * a;
	ALPHA = 1.0;
}
