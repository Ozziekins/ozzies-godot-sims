class_name Spells
## Every live-tweakable knob, with its witchy name and the real science behind it.

const SECTIONS := [
	{"title": "Mycelium", "spells": [
		{"key": "sensor_dist", "name": "Sense Reach", "min": 1.0, "max": 40.0, "step": 0.5, "default": 9.0,
			"lore": "How far ahead each hyphal tip smells (sensor distance, px).\nLonger reach = bolder, straighter veins."},
		{"key": "sensor_angle", "name": "Sense Angle", "min": 5.0, "max": 90.0, "step": 1.0, "default": 30.0,
			"lore": "Spread between the tip's left/right feelers (degrees).\nNarrow = fine lace, wide = blobby cells."},
		{"key": "turn_speed", "name": "Turning", "min": 5.0, "max": 90.0, "step": 1.0, "default": 30.0,
			"lore": "How sharply a tip steers toward the strongest smell (degrees per step)."},
		{"key": "move_speed", "name": "Creep Speed", "min": 0.2, "max": 3.0, "step": 0.05, "default": 1.0,
			"lore": "Pixels a tip creeps per step, and how fast the ring's edge spreads\n(x Pioneer). The moon multiplies this."},
		{"key": "deposit", "name": "Spore Ink", "min": 0.1, "max": 5.0, "step": 0.05, "default": 1.0,
			"lore": "Trail chemical laid down per step (positive feedback: trails attract tips)."},
		{"key": "explore", "name": "Pioneer", "min": 0.0, "max": 0.1, "step": 0.001, "default": 0.006,
			"lore": "Chance per step that soil touching living hyphae gets colonised (Eden growth).\nLow = a slow, round growth front: fairy rings. High = fast sprawl."},
	{"key": "wander", "name": "Wander", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.1,
			"lore": "Random heading jitter (radians). A little chaos keeps the network exploring."},
		{"key": "decay", "name": "Fading Mist", "min": 0.005, "max": 0.3, "step": 0.005, "default": 0.05,
			"lore": "Fraction of trail that evaporates each step."},
		{"key": "diffuse", "name": "Seep", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.6,
			"lore": "How much trail spreads into neighbours (3x3 diffusion blend)."},
	]},
	{"title": "Soil & Rain", "spells": [
		{"key": "nutrient_pull", "name": "Appetite", "min": 0.0, "max": 20.0, "step": 0.1, "default": 2.0,
			"lore": "How strongly tips are drawn to rich soil vs. their own trail.\nThis is what pushes the growth front outward into a ring."},
		{"key": "eat_rate", "name": "Devour", "min": 0.0, "max": 0.05, "step": 0.0005, "default": 0.002,
			"lore": "How fast dense mycelium eats the soil beneath it."},
		{"key": "hunger", "name": "Starvation", "min": 0.0, "max": 0.02, "step": 0.0005, "default": 0.002,
			"lore": "Energy a tip burns per step. Starved tips stream to well-fed ones."},
		{"key": "regrow", "name": "Rain Charm", "min": 0.0, "max": 0.003, "step": 0.00005, "default": 0.0002,
			"lore": "How fast eaten-out soil recovers. Slow rain = clean rings,\nfast rain = the centre refills and new rings bloom inside."},
		{"key": "salt_fear", "name": "Salt Ward", "min": 0.0, "max": 60.0, "step": 0.5, "default": 25.0,
			"lore": "How strongly tips avoid salt you have drawn."},
		{"key": "brush_radius", "name": "Wand Size", "min": 5.0, "max": 120.0, "step": 1.0, "default": 30.0,
			"lore": "Radius of your wand, in simulation pixels."},
	]},
	{"title": "Moon", "spells": [
		{"key": "wind", "name": "Wind Spores", "min": 0.0, "max": 6.0, "step": 0.1, "default": 1.0,
			"lore": "Spores per minute blown in from elsewhere. Each may start a new ring\nwherever the soil has recovered. 0 = only your Spore wand plants rings."},
	{"key": "lunar_pull", "name": "Lunar Pull", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.5,
			"lore": "How much the moon phase speeds growth and brightens the glow."},
		{"key": "moon_cycle", "name": "Moon Cycle (s)", "min": 30.0, "max": 1200.0, "step": 10.0, "default": 300.0,
			"lore": "Seconds for one full lunar cycle."},
		{"key": "time_warp", "name": "Time Warp", "min": 1.0, "max": 8.0, "step": 1.0, "default": 3.0,
			"lore": "Simulation speed: Time Warp x 60 steps per second."},
	]},
	{"title": "Creatures", "spells": [
		{"key": "fruiting", "name": "Fruiting", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.25,
			"lore": "How eagerly mushrooms fruit where the ring is densest and well fed.\nMushrooms are the mycelium's reproductive organs."},
		{"key": "mushroom_life", "name": "Mushroom Life (s)", "min": 10.0, "max": 240.0, "step": 5.0, "default": 70.0,
			"lore": "How long a mushroom glows before it wilts and returns its nutrients to the soil."},
		{"key": "max_mushrooms", "name": "Mushroom Cap", "min": 0.0, "max": 80.0, "step": 1.0, "default": 30.0,
			"lore": "Most mushrooms alive at once."},
		{"key": "moth_lure", "name": "Moth Whisper", "min": 0.0, "max": 3.0, "step": 0.05, "default": 1.0,
			"lore": "How strongly moths are drawn to mushroom light (positive phototaxis).\nNear a light they orbit, the way real moths spiral round a lamp."},
		{"key": "moth_fertility", "name": "Moth Fertility", "min": 0.0, "max": 3.0, "step": 0.05, "default": 1.0,
			"lore": "How fast moths feeding by a mushroom gain energy and lay eggs.\nWell-fed moths also carry spores off to start new rings."},
		{"key": "max_moths", "name": "Moth Cap", "min": 0.0, "max": 600.0, "step": 10.0, "default": 250.0,
			"lore": "Carrying capacity for moths."},
		{"key": "frog_hunger", "name": "Hunger of Frogs", "min": 0.0, "max": 0.2, "step": 0.005, "default": 0.05,
			"lore": "Energy a frog burns per second. High hunger = sharp boom-and-bust\n(Lotka-Volterra predator-prey cycles in the chart)."},
		{"key": "tongue_reach", "name": "Tongue Reach", "min": 30.0, "max": 250.0, "step": 5.0, "default": 110.0,
			"lore": "How far a frog can snap a moth out of the air (px)."},
		{"key": "max_frogs", "name": "Frog Cap", "min": 0.0, "max": 30.0, "step": 1.0, "default": 14.0,
			"lore": "Most frogs at once."},
		{"key": "creature_glow", "name": "Creature Glow", "min": 0.0, "max": 2.0, "step": 0.05, "default": 1.0,
			"lore": "Brightness of mushrooms, moths and frogs on the wall. 0 hides them."},
	]},
	{"title": "Projection", "spells": [
		{"key": "master", "name": "Lamp", "min": 0.1, "max": 1.5, "step": 0.01, "default": 1.0,
			"lore": "Overall brightness. Lower it if glossy tiles show a hotspot."},
		{"key": "exposure", "name": "Glow", "min": 0.02, "max": 1.5, "step": 0.01, "default": 0.06,
			"lore": "Exposure of the trail. Higher = faint threads become visible."},
		{"key": "halo", "name": "Halo", "min": 0.0, "max": 2.0, "step": 0.01, "default": 0.8,
			"lore": "Soft bloom around bright veins."},
		{"key": "soil_shimmer", "name": "Soil Shimmer", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.0,
			"lore": "Faintly show the nutrients (and salt). Keep at 0 for a pure-black wall."},
		{"key": "feather", "name": "Edge Feather", "min": 0.0, "max": 0.5, "step": 0.005, "default": 0.15,
			"lore": "How softly the image fades out at its edges, so no rectangle shows."},
		{"key": "roundness", "name": "Mask Roundness", "min": 0.0, "max": 1.0, "step": 0.01, "default": 0.25,
			"lore": "0 = soft rounded rectangle, 1 = oval (a moon-window)."},
		{"key": "mask_w", "name": "Mask Width", "min": 0.2, "max": 1.2, "step": 0.005, "default": 1.0,
			"lore": "Width of the visible area. Shrink to fit the tiled part of the wall."},
		{"key": "mask_h", "name": "Mask Height", "min": 0.2, "max": 1.2, "step": 0.005, "default": 1.0,
			"lore": "Height of the visible area."},
		{"key": "mask_x", "name": "Shift X", "min": -0.4, "max": 0.4, "step": 0.005, "default": 0.0,
			"lore": "Move the visible area left/right."},
		{"key": "mask_y", "name": "Shift Y", "min": -0.4, "max": 0.4, "step": 0.005, "default": 0.0,
			"lore": "Move the visible area up/down."},
	]},
]

const PALETTES := [
	{"name": "Moonmoss", "deep": Color(0.18, 0.04, 0.35), "mid": Color(0.10, 0.65, 0.62), "hot": Color(0.85, 1.0, 0.80)},
	{"name": "Witchfire", "deep": Color(0.30, 0.02, 0.25), "mid": Color(0.90, 0.20, 0.55), "hot": Color(1.0, 0.85, 0.45)},
	{"name": "Ghost Orchid", "deep": Color(0.08, 0.06, 0.40), "mid": Color(0.45, 0.50, 0.95), "hot": Color(0.95, 0.93, 1.0)},
	{"name": "Ember Spores", "deep": Color(0.30, 0.03, 0.02), "mid": Color(0.95, 0.40, 0.10), "hot": Color(1.0, 0.92, 0.70)},
	{"name": "Foxfire", "deep": Color(0.02, 0.15, 0.08), "mid": Color(0.35, 0.85, 0.25), "hot": Color(0.90, 1.0, 0.60)},
]

const POPULATIONS := [150000, 400000, 800000, 1500000]

const TOOLS := ["Leaf", "Salt", "Spore", "Broom"]


static func defaults() -> Dictionary:
	var d := {}
	for section in SECTIONS:
		for spell in section.spells:
			d[spell.key] = spell.default
	return d
