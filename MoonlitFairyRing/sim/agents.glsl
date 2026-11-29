#[compute]
#version 450

// Hyphal tips. Each agent is one growing tip of the mycelium:
// it smells ahead with three feelers (Physarum-style chemotaxis),
// lays down trail, eats from the soil to keep its energy up,
// and when it starves it "jumps" (cytoplasm streams) to a thriving tip.

layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) restrict buffer AgentBuffer {
	vec4 agents[]; // xy = position, z = heading, w = energy
};

// r = trail, g = soil nutrients, b = salt, a = unused
layout(set = 0, binding = 1, rgba16f) uniform restrict image2D field;

layout(push_constant, std430) uniform Params {
	float size_x; float size_y; float sensor_angle; float sensor_dist;
	float turn_speed; float move_speed; float deposit; float nutrient_pull;
	float salt_fear; float hunger; float seed; float mode;
	float agent_count; float wander; float brush_x; float brush_y;
	float brush_radius; float brush_kind; float decay; float diffuse;
	float regrow; float eat_rate; float growth; float frame;
	float explore; float pad1; float pad2; float pad3;
} p;

const float TAU = 6.2831853;

uint hash(uint s) {
	s ^= 2747636419u; s *= 2654435769u;
	s ^= s >> 16;     s *= 2654435769u;
	s ^= s >> 16;     s *= 2654435769u;
	return s;
}

float rnd(inout uint s) {
	s = hash(s);
	return float(s) / 4294967295.0;
}

ivec2 field_size() { return ivec2(int(p.size_x), int(p.size_y)); }

vec4 load_at(vec2 pos) {
	ivec2 c = clamp(ivec2(pos), ivec2(0), field_size() - 1);
	return imageLoad(field, c);
}

float sense(vec2 pos, float ang) {
	vec4 f = load_at(pos + vec2(cos(ang), sin(ang)) * p.sensor_dist);
	// Trail smell saturates (0..1) so fresh soil can out-shout an old vein:
	// that turns branching tendrils into a round, outward-marching front.
	float trail = 1.0 - exp(-f.r * 0.15);
	return trail + f.g * p.nutrient_pull - f.b * p.salt_fear;
}

void main() {
	uint id = gl_GlobalInvocationID.x;
	uint count = uint(p.agent_count);
	if (id >= count) return;

	uint seed = hash(id * 1664525u + uint(p.frame) * 1013904223u + uint(p.seed));
	vec2 sz = vec2(p.size_x, p.size_y);

	// mode 1: plant the first spore in the middle of the world
	if (p.mode > 0.5) {
		float r = sqrt(rnd(seed)) * min(sz.x, sz.y) * 0.03;
		float t = rnd(seed) * TAU;
		agents[id] = vec4(sz * 0.5 + vec2(cos(t), sin(t)) * r, t, 1.0);
		return;
	}

	vec4 a = agents[id];
	vec2 pos = a.xy;
	float ang = a.z;
	float energy = a.w;

	// Spore wand: a few tips get carried to where you are planting.
	if (p.brush_kind > 2.5 && p.brush_kind < 3.5 && rnd(seed) < 0.0015) {
		float r = sqrt(rnd(seed)) * p.brush_radius * 0.5;
		float t = rnd(seed) * TAU;
		pos = vec2(p.brush_x, p.brush_y) + vec2(cos(t), sin(t)) * r;
		ang = t;
		energy = 1.0;
	}

	// Starving tip: stream over to some well-fed tip. Sampling "any fed tip"
	// (not "the best") keeps the colony evenly spread around the ring
	// instead of piling onto one spot and crawling away.
	if (energy <= 0.0) {
		vec4 best = agents[hash(seed) % count];
		for (uint i = 1u; i < 8u && best.w < 0.3; i++) {
			best = agents[hash(seed + i * 7919u) % count];
		}
		seed = hash(seed ^ 0x9E3779B9u);
		pos = clamp(best.xy + (vec2(rnd(seed), rnd(seed)) - 0.5) * 4.0, vec2(0.0), sz - 1.0);
		ang = rnd(seed) * TAU;
		energy = 0.5;
	}

	float F = sense(pos, ang);
	float L = sense(pos, ang + p.sensor_angle);
	float R = sense(pos, ang - p.sensor_angle);
	float rs = rnd(seed);
	if (F >= L && F >= R) {
		// keep going straight
	} else if (F < L && F < R) {
		ang += (rs - 0.5) * 2.0 * p.turn_speed;
	} else if (L > R) {
		ang += rs * p.turn_speed;
	} else {
		ang -= rs * p.turn_speed;
	}
	ang += (rnd(seed) - 0.5) * p.wander;

	vec2 np = pos + vec2(cos(ang), sin(ang)) * p.move_speed * p.growth;
	if (np.x < 0.0 || np.y < 0.0 || np.x >= sz.x || np.y >= sz.y) {
		np = clamp(np, vec2(0.0), sz - 1.0);
		ang = rnd(seed) * TAU;
	}

	vec4 here = load_at(np);
	if (here.a < 0.5) {
		// Unclaimed ground: the soil pass decides how fast the front advances.
		np = pos;
		ang += (rnd(seed) - 0.5) * 2.0 * p.turn_speed;
		here = load_at(np);
	}
	if (here.b > 0.3) {
		// salt: recoil
		np = pos;
		ang += 3.14159 * (0.5 + rnd(seed));
		here = load_at(np);
	}

	energy = min(energy + here.g * 0.012 - p.hunger, 1.0);
	// well-fed hyphae glow; starving ones fade (that's what darkens a ring's centre)
	here.r += p.deposit * clamp(energy * 1.5, 0.05, 1.0);
	here.a = 1.0; // claimed by mycelium
	imageStore(field, ivec2(np), here);
	agents[id] = vec4(np, mod(ang, TAU), energy);
}
