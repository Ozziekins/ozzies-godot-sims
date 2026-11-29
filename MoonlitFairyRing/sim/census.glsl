#[compute]
#version 450

// A coarse survey of the forest floor so the creatures can "see" the mycelium.
// One thread per cell; writes (trail density 0..1, soil, claimed, salt).

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, rgba16f) uniform restrict readonly image2D field;
layout(set = 0, binding = 1, std430) restrict writeonly buffer Census {
	vec4 cells[];
};

layout(push_constant, std430) uniform Params {
	float size_x; float size_y; float cell; float cols;
	float rows; float pad1; float pad2; float pad3;
} p;

void main() {
	ivec2 cc = ivec2(gl_GlobalInvocationID.xy);
	if (cc.x >= int(p.cols) || cc.y >= int(p.rows)) return;
	int cell = int(p.cell);
	ivec2 lim = ivec2(int(p.size_x), int(p.size_y)) - 1;
	vec4 acc = vec4(0.0);
	float n = 0.0;
	for (int y = 0; y < cell; y += 2) {
		for (int x = 0; x < cell; x += 2) {
			vec4 f = imageLoad(field, min(cc * cell + ivec2(x, y), lim));
			acc += vec4(1.0 - exp(-f.r * 0.15), f.g, f.a, f.b);
			n += 1.0;
		}
	}
	cells[cc.y * int(p.cols) + cc.x] = acc / n;
}
