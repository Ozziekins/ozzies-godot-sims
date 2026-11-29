// Fades the picture to true black at the edges so the projection has no
// visible rectangle on the wall.
shader_type canvas_item;

uniform float feather = 0.12;
uniform float roundness = 0.4;  // 0 = rounded rectangle, 1 = oval

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float n = mix(14.0, 2.0, roundness);
	float r = pow(pow(q.x, n) + pow(q.y, n), 1.0 / n);
	float m = 1.0 - smoothstep(1.0 - feather * 2.0, 1.0, r);
	COLOR = vec4(0.0, 0.0, 0.0, 1.0 - m);
}
