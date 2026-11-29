#[compute]
#version 450

// Every dust grain orbits the young star under real gravity (GM = 1, lengths
// in AU, so one year is 2*pi time units) and feels four more things:
//   1. Gas drag. The gas orbits slightly slower than the dust wants to, because
//      gas pressure holds it up. Grains feel a headwind and spiral inward.
//   2. Pressure bumps. Where gas pressure peaks, the headwind vanishes and
//      grains pile up into rings (what ALMA sees around HL Tauri).
//   3. Planets. Their gravity scatters grains, they eat whatever comes within
//      reach, and big ones carve gaps in the gas, which makes new bumps.
//   4. Turbulence: small random kicks from the churning gas.

layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

struct Grain {
	vec4 pos; // xyz, w = grain size as a Stokes number (how loosely it follows the gas); < 0 = gone
	vec4 vel; // xyz, w = unused
};

layout(set = 0, binding = 0, std430) restrict buffer Grains {
	Grain grains[];
};

struct Planet {
	vec4 pos_mass;    // xyz, mass (star = 1)
	vec4 gap;         // orbit radius, gap depth 0..1, gap width, capture radius
};

layout(set = 0, binding = 1, std430) restrict readonly buffer Planets {
	Planet planets[16];
};

layout(set = 0, binding = 2, rgba32f) uniform restrict writeonly image2D out_tex;

// [0..15] rocky grains eaten per planet, [16..31] icy grains eaten,
// [32..159] radial histogram of dust. All cumulative; the CPU takes differences.
layout(set = 0, binding = 3, std430) restrict buffer Counters {
	uint counters[160];
};

layout(push_constant, std430) uniform Params {
	float dt; float time; float mode; float seed;
	float count; float zonal; float gas; float tex_w;
	float drift; float frost; float turb; float infall;
	float r_in; float r_out; float bump; float hist;
} p;

const float TAU = 6.2831853;
const int NP = 16;
const int BINS = 128;

uint rng_state;

float rnd() {
	rng_state = rng_state * 747796405u + 2891336453u;
	uint w = ((rng_state >> ((rng_state >> 28u) + 4u)) ^ rng_state) * 277803737u;
	w = (w >> 22u) ^ w;
	return float(w) / 4294967295.0;
}

float gauss() {
	return sqrt(-2.0 * log(max(rnd(), 1e-7))) * cos(TAU * rnd());
}

// log of the gas surface density at radius r (up to a constant)
float ln_sigma(float r) {
	float s = -log(r) - pow(r / p.r_out, 6.0);
	// gaps carved by planets
	for (int i = 0; i < NP; i++) {
		float x = (r - planets[i].gap.x) / planets[i].gap.z;
		s += log(max(1.0 - planets[i].gap.y * exp(-x * x), 0.004));
	}
	// the frost line: ice changes how sticky and opaque the disc is, leaving a bump
	float xb = (r - p.frost) / (0.1 * p.frost);
	s += log(1.0 + p.bump * exp(-xb * xb));
	// zonal flows: gentle ripples in the gas from magnetic turbulence
	s += p.zonal * sin(TAU * log(r) / 0.42);
	return s;
}

Grain spawn(uint id, bool fresh) {
	Grain g;
	// a brand-new disc fills every radius; later infall arrives at the outer edge
	float r = fresh ? mix(p.r_in, p.r_out, rnd()) : mix(0.8, 1.0, rnd()) * p.r_out;
	float ph = rnd() * TAU;
	float vk = inversesqrt(r);
	vec3 rhat = vec3(cos(ph), 0.0, sin(ph));
	vec3 phat = vec3(-sin(ph), 0.0, cos(ph));
	float z = gauss() * 0.045 * r;
	g.pos = vec4(rhat * r + vec3(0.0, z, 0.0), exp(mix(log(0.02), log(0.6), rnd())));
	g.vel = vec4(phat * vk * (1.0 + gauss() * 0.01) + vec3(0.0, gauss() * 0.02 * vk, 0.0), 0.0);
	return g;
}

void main() {
	uint id = gl_GlobalInvocationID.x;
	if (id >= uint(p.count)) return;
	rng_state = id * 2654435761u + uint(p.time * 173.0) * 40503u + uint(p.seed) * 7919u + 1u;
	rnd();

	Grain g;
	if (p.mode > 0.5) {
		g = spawn(id, true);
	} else {
		g = grains[id];
		if (g.pos.w > 0.0) {
			vec3 x = g.pos.xyz;
			float r = length(x.xz);
			float d3 = length(x);
			bool gone = false;

			// the star
			vec3 a = -x / (d3 * d3 * d3 + 1e-4);

			// planets: gravity, and dinner
			for (int i = 0; i < NP; i++) {
				float m = planets[i].pos_mass.w;
				if (m <= 0.0) continue;
				vec3 dv = planets[i].pos_mass.xyz - x;
				float d2 = dot(dv, dv);
				float racc = planets[i].gap.w;
				if (d2 < racc * racc) {
					atomicAdd(counters[(r > p.frost ? 16 : 0) + i], 1u);
					gone = true;
					break;
				}
				float e = 0.5 * racc;
				a += m * dv / pow(d2 + e * e, 1.5);
			}
			if (r < p.r_in * 0.75 || d3 > 80.0) gone = true; // fell into the star, or flung out

			if (gone) {
				if (rnd() < p.infall) {
					g = spawn(id, false);
				} else {
					g.pos = vec4(1e6, 1e6, 1e6, -1.0);
				}
			} else {
				g.vel.xyz += a * p.dt;

				// gas drag toward the (slightly slow) gas orbit
				float e = 0.012;
				float slope = (ln_sigma(r * (1.0 + e)) - ln_sigma(r * (1.0 - e))) / (2.0 * e);
				float h = 0.05 * pow(r, 0.25);
				float eta = clamp(-0.5 * h * h * (slope - 1.75) * p.drift, -0.25, 0.25);
				float vk = inversesqrt(r);
				float om = vk / r;
				vec3 phat = vec3(-x.z, 0.0, x.x) / r;
				vec3 v_gas = phat * vk * sqrt(max(1.0 - 2.0 * eta, 0.05));
				float gas_here = p.gas * exp(ln_sigma(r) + log(r));
				float stokes = g.pos.w / max(gas_here, 1e-4);
				g.vel.xyz = v_gas + (g.vel.xyz - v_gas) * exp(-p.dt * om / stokes);

				// turbulence
				float kick = p.turb * 0.4 * vk * sqrt(p.dt * om) * min(gas_here, 1.0);
				g.vel.xyz += vec3(rnd() - 0.5, rnd() - 0.5, rnd() - 0.5) * kick;

				g.pos.xyz += g.vel.xyz * p.dt;

				if (p.hist > 0.5) {
					int bin = int((r - p.r_in) / (p.r_out * 1.1 - p.r_in) * float(BINS));
					if (bin >= 0 && bin < BINS) atomicAdd(counters[32 + bin], r > p.frost ? 3u : 1u);
				}
			}
		}
	}
	grains[id] = g;
	int w = int(p.tex_w);
	imageStore(out_tex, ivec2(int(id) % w, int(id) / w), g.pos);
}
