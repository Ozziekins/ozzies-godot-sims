// The gas, drawn as a faint violet haze so you can see planets carve gaps in it.
// Uses the same density formula as the compute shader.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 planets[16];   // orbit radius, gap depth, gap width, unused
uniform float gas = 1.0;
uniform float frost = 2.7;
uniform float bump = 0.6;
uniform float zonal = 0.12;
uniform float r_out = 12.0;
uniform float extent = 15.0; // half-size of the plane in AU
uniform float strength = 1.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0 * extent;
	float s = -pow(r / r_out, 6.0);
	for (int i = 0; i < 16; i++) {
		float x = (r - planets[i].x) / planets[i].z;
		s += log(max(1.0 - planets[i].y * exp(-x * x), 0.004));
	}
	float xb = (r - frost) / (0.1 * frost);
	s += log(1.0 + bump * exp(-xb * xb));
	s += zonal * sin(6.2831853 * log(max(r, 0.01)) / 0.42);
	float dens = exp(s) / sqrt(max(r, 0.3)) * smoothstep(0.25, 0.4, r);
	vec3 col = mix(vec3(0.45, 0.3, 1.0), vec3(0.25, 0.45, 1.0), smoothstep(0.0, r_out, r));
	ALBEDO = col * dens * gas * 0.07 * strength;
	ALPHA = 1.0;
}
