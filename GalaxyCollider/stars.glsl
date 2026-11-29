#[compute]
#version 450

// Every star is a test particle falling through the gravity of a few massive
// "cores" (galaxy centres). Each core carries a dark-matter halo (which gives
// the flat rotation curve real galaxies have), a visible bulge, and a rotating
// spiral density wave in its disc plane. This is the restricted N-body method
// Toomre & Toomre used in 1972 to explain tidal tails, with a million stars.

layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

struct Star {
	vec4 pos; // xyz, w = type (0 bulge, 1 old disc, 2 young blue, 3 nebula) + 0.1 * home galaxy
	vec4 vel; // xyz, w = time left to live (young stars and nebulae only)
};

layout(set = 0, binding = 0, std430) restrict buffer Stars {
	Star stars[];
};

struct Core {
	vec4 pos_v0sq;   // xyz position, w = halo strength v0^2
	vec4 vel_rc;     // xyz velocity, w = halo core radius
	vec4 u_mb;       // disc plane axis u, w = bulge mass
	vec4 v_eb;       // disc plane axis v, w = bulge size
	vec4 n_spiral;   // disc normal, w = spiral wave amplitude
	vec4 rt_om_rd_f; // halo truncation radius, pattern speed, disc radius, cumulative star fraction
};

layout(set = 0, binding = 1, std430) restrict readonly buffer Cores {
	Core cores[];
};

layout(set = 0, binding = 2, rgba32f) uniform restrict writeonly image2D out_tex;

layout(push_constant, std430) uniform Params {
	float dt; float time; float mode; float seed;
	float count; float ncores; float dark; float tex_w;
} p;

const float TAU = 6.2831853;
const float PITCH_K = 3.2; // cot(pitch angle): how tightly the arms wind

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

// Circular speed around one core on its own
float v_circ(Core c, float r) {
	float rc = c.vel_rc.w;
	float eb = c.v_eb.w;
	float halo = p.dark * c.pos_v0sq.w * r * r / (r * r + rc * rc);
	float bulge = c.u_mb.w * r * r / pow(r * r + eb * eb, 1.5);
	return sqrt(halo + bulge);
}

vec3 accel(vec3 x) {
	vec3 a = vec3(0.0);
	int n = int(p.ncores);
	for (int i = 0; i < n; i++) {
		Core c = cores[i];
		vec3 r = x - c.pos_v0sq.xyz;
		float r2 = dot(r, r);
		float v0sq = c.pos_v0sq.w;
		float rc = c.vel_rc.w;
		float rt = c.rt_om_rd_f.x;
		// dark-matter halo: flat rotation curve inside rt, point mass outside
		float halo = r2 < rt * rt
			? v0sq / (r2 + rc * rc)
			: v0sq * rt * rt * rt / ((rt * rt + rc * rc) * r2 * sqrt(r2));
		float eb = c.v_eb.w;
		float bulge = c.u_mb.w / pow(r2 + eb * eb, 1.5);
		a -= r * (halo * p.dark + bulge);

		// spiral density wave, rotating rigidly at the pattern speed
		float amp = c.n_spiral.w;
		if (amp > 0.0) {
			float px = dot(r, c.u_mb.xyz);
			float py = dot(r, c.v_eb.xyz);
			float pz = dot(r, c.n_spiral.xyz);
			float R = sqrt(px * px + py * py) + 1e-4;
			float rd = c.rt_om_rd_f.z;
			float env = smoothstep(0.12 * rd, 0.35 * rd, R) * (1.0 - smoothstep(0.85 * rd, 1.2 * rd, R))
				* exp(-pz * pz / (0.02 * rd * rd));
			float chi = 2.0 * (atan(py, px) - c.rt_om_rd_f.y * p.time) + 2.0 * PITCH_K * log(R);
			float f = -amp * v0sq * 2.0 / R * sin(chi) * env;
			vec3 rhat = (px * c.u_mb.xyz + py * c.v_eb.xyz) / R;
			vec3 phat = (-py * c.u_mb.xyz + px * c.v_eb.xyz) / R;
			a += f * (PITCH_K * rhat + phat);
		}
	}
	return a;
}

// A disc orbit around core c at time t. Young stars and nebulae are born where
// the spiral wave currently is; old stars are spread all round.
void disc_orbit(Core c, int k, float type, float t, out vec3 lp, out vec3 lv) {
	float rd = c.rt_om_rd_f.z;
	float rs = rd * 0.3;
	float R = -rs * log(1.0 - rnd() * (1.0 - exp(-rd / rs))) + 0.02 * rd;
	float wave = c.rt_om_rd_f.y * t; // how far the pattern has turned
	float phi;
	float sigma;
	float h;
	float in_arm = smoothstep(0.1 * rd, 0.32 * rd, R);
	if (type < 1.5) {
		phi = rnd() < 0.3 * in_arm ? wave - PITCH_K * log(R) + floor(rnd() * 2.0) * 3.14159 + gauss() * 0.75 : rnd() * TAU;
		sigma = 0.1;
		h = 0.022 * rd;
	} else {
		sigma = type < 2.5 ? 0.03 : 0.018;
		h = 0.008 * rd;
		bool clustered = type > 2.5 || rnd() < 0.3;
		if (clustered) {
			// star-forming regions: a few hundred knots strung along the arms
			float cid = floor(rnd() * 260.0);
			uint keep = rng_state;
			rng_state = uint(cid) * 9781u + uint(p.seed) * 31u + uint(k) * 977u + 5u;
			rnd();
			float Rc = max(-rs * log(1.0 - rnd() * (1.0 - exp(-rd / rs))), 0.28 * rd);
			float phic = wave - PITCH_K * log(Rc) + floor(rnd() * 2.0) * 3.14159 + gauss() * 0.2;
			float spread = (0.015 + 0.035 * rnd()) * rd;
			rng_state = keep;
			R = max(Rc + gauss() * spread, 0.05 * rd);
			phi = phic + gauss() * spread / Rc;
		} else {
			phi = rnd() < 0.75 * in_arm ? wave - PITCH_K * log(R) + floor(rnd() * 2.0) * 3.14159 + gauss() * 0.38 : rnd() * TAU;
		}
	}
	float vc = v_circ(c, R);
	lp = vec3(R * cos(phi), R * sin(phi), gauss() * h);
	vec3 rhat = vec3(cos(phi), sin(phi), 0.0);
	vec3 phat = vec3(-sin(phi), cos(phi), 0.0);
	lv = phat * vc * (1.0 + gauss() * sigma * 0.7) + rhat * vc * gauss() * sigma + vec3(0.0, 0.0, vc * gauss() * sigma * 0.5);
}

// Blue giants burn out in ~100-300 million years, glowing nebulae in ~30-70.
float lifetime(float type) {
	return type < 2.5 ? 6.0 + 12.0 * rnd() : 1.8 + 2.4 * rnd();
}

Star to_world(Core c, int k, float type, vec3 lp, vec3 lv, float life) {
	Star s;
	s.pos = vec4(c.pos_v0sq.xyz + lp.x * c.u_mb.xyz + lp.y * c.v_eb.xyz + lp.z * c.n_spiral.xyz, type + 0.1 * float(k));
	s.vel = vec4(c.vel_rc.xyz + lv.x * c.u_mb.xyz + lv.y * c.v_eb.xyz + lv.z * c.n_spiral.xyz, life);
	return s;
}

Star spawn(uint id) {
	rng_state = id * 2654435761u + uint(p.seed) * 7919u + 12345u;
	rnd();
	float f = (float(id) + 0.5) / p.count;
	int k = 0;
	int n = int(p.ncores);
	for (int i = 0; i < n; i++) {
		if (f > cores[i].rt_om_rd_f.w) k = i + 1;
	}
	k = min(k, n - 1);
	Core c = cores[k];
	float rd = c.rt_om_rd_f.z;
	vec3 lp; // local position: x, y in the disc plane, z out of it
	vec3 lv;
	float type;
	float life = 1e9;

	if (rnd() < 0.13) {
		// bulge: old stars on random orbits (a Plummer sphere)
		type = 0.0;
		float eb = c.v_eb.w * 1.2;
		float r = min(eb / sqrt(pow(max(rnd(), 1e-4), -2.0 / 3.0) - 1.0), rd * 0.6);
		float cz = rnd() * 2.0 - 1.0;
		float ph = rnd() * TAU;
		float sn = sqrt(1.0 - cz * cz);
		lp = r * vec3(sn * cos(ph), sn * sin(ph), cz * 0.7);
		float cz2 = rnd() * 2.0 - 1.0;
		float ph2 = rnd() * TAU;
		float s2 = sqrt(1.0 - cz2 * cz2);
		lv = v_circ(c, r) * 0.75 * vec3(s2 * cos(ph2), s2 * sin(ph2), cz2);
		lv += v_circ(c, r) * 0.3 * vec3(-lp.y, lp.x, 0.0) / max(r, 1e-3); // a little net spin
	} else {
		float kind = rnd();
		type = kind < 0.55 ? 1.0 : (kind < 0.965 ? 2.0 : 3.0);
		disc_orbit(c, k, type, 0.0, lp, lv);
		if (type > 1.5) life = lifetime(type) * rnd(); // staggered ages
	}
	return to_world(c, k, type, lp, lv, life);
}

void main() {
	uint id = gl_GlobalInvocationID.x;
	if (id >= uint(p.count)) return;

	Star s;
	if (p.mode > 0.5) {
		s = spawn(id);
	} else {
		s = stars[id];
		float type = floor(s.pos.w + 0.05);
		bool reborn = false;
		if (type > 1.5) {
			s.vel.w -= p.dt;
			int k = int(fract(s.pos.w) * 10.0 + 0.5);
			// Star formation: when a short-lived star dies, a new one lights up in
			// its home galaxy's spiral wave (if that galaxy is still an orderly disc).
			if (s.vel.w <= 0.0 && k < int(p.ncores) && cores[k].n_spiral.w > 0.002) {
				rng_state = id * 2654435761u + uint(p.time * 997.0) * 40503u + 99u;
				rnd();
				vec3 lp;
				vec3 lv;
				disc_orbit(cores[k], k, type, p.time, lp, lv);
				s = to_world(cores[k], k, type, lp, lv, lifetime(type));
				reborn = true;
			}
		}
		if (!reborn) {
			// kick, then drift (symplectic Euler)
			s.vel.xyz += accel(s.pos.xyz) * p.dt;
			s.pos.xyz += s.vel.xyz * p.dt;
		}
	}
	stars[id] = s;
	int w = int(p.tex_w);
	imageStore(out_tex, ivec2(int(id) % w, int(id) / w), s.pos);
}
