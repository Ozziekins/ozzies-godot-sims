// One quad per moth (MultiMesh). Wings, body and a soft halo are drawn
// procedurally. INSTANCE_CUSTOM = (flap 0..1, lit 0..1, brightness, unused).
shader_type canvas_item;
render_mode blend_add;

uniform vec3 wing_color : source_color = vec3(0.93, 0.88, 1.0);

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0; // -1..1, +x = flying direction
	float flap = 0.3 + 0.7 * custom.x;
	vec2 q = vec2(p.x, abs(p.y));
	vec2 wc = vec2(-0.12, 0.05 + 0.22 * flap);
	vec2 wr = vec2(0.20, 0.06 + 0.22 * flap);
	float wing = 1.0 - smoothstep(0.85, 1.0, length((q - wc) / wr));
	float body = 1.0 - smoothstep(0.7, 1.0, length(p / vec2(0.17, 0.05)));
	float halo = exp(-dot(p, p) * 5.0) * custom.y;
	float a = (max(wing * 0.75, body) + halo * 0.45) * custom.z;
	COLOR = vec4(mix(wing_color, vec3(1.0), body), clamp(a, 0.0, 1.0));
}
