# A diploid flower genome: two alleles for every gene, one from each parent.
#
# Continuous genes (0..1) are additive: the flower shows the average of its
# two alleles. The moon gene is classic Mendelian: "m" is recessive, so only
# m/m flowers become moonflowers, while M/m carriers look normal but can
# pass it on.
#
# Scent is a continuous gene like the rest. Night pollinators (moths, beetles)
# find flowers mostly by smell, so scent decides who gets visited after dark.
class_name Genome
extends RefCounted

enum { HUE, SAT, GLOW, PETALS, SHAPE, NECTAR, SIZE, SCENT }
const N := 8
const GENE_NAMES := ["hue", "colour", "glow", "petals", "shape", "nectar", "size", "scent"]
const HUE_NAMES := ["red", "orange", "gold", "lime", "green", "jade", "teal",
	"sky", "blue", "violet", "purple", "pink"]

var a := PackedFloat32Array()  # alleles from the mother
var b := PackedFloat32Array()  # alleles from the father (pollen)
var moon_a := false            # true = recessive moon allele "m"
var moon_b := false
var gen := 0

# Phenotype (what the flower actually looks like), filled by express()
var hue: float
var sat: float
var glow: float
var petals: int
var shape: float
var nectar: float
var size: float
var scent: float
var moon: bool


static func wild(moon_freq: float) -> Genome:
	var g := Genome.new()
	g.a.resize(N)
	g.b.resize(N)
	var base_hue := randf()
	for i in N:
		g.a[i] = randf()
		g.b[i] = randf()
	g.a[HUE] = fposmod(base_hue + randf_range(-0.04, 0.04), 1.0)
	g.b[HUE] = fposmod(base_hue + randf_range(-0.04, 0.04), 1.0)
	g.a[SAT] = randf_range(0.55, 1.0)
	g.b[SAT] = randf_range(0.55, 1.0)
	g.a[GLOW] = randf_range(0.05, 0.4)
	g.b[GLOW] = randf_range(0.05, 0.4)
	g.a[NECTAR] = randf_range(0.15, 0.55)
	g.b[NECTAR] = randf_range(0.15, 0.55)
	g.a[SCENT] = randf_range(0.0, 0.45)   # wild flowers start out faintly scented
	g.b[SCENT] = randf_range(0.0, 0.45)
	g.moon_a = randf() < moon_freq
	g.moon_b = randf() < moon_freq
	g.express()
	return g


## Meiosis: pick one allele per gene at random (independent assortment), with
## the occasional mutation.
func gamete(mutation: float) -> Dictionary:
	var g := PackedFloat32Array()
	g.resize(N)
	for i in N:
		var v: float = a[i] if randf() < 0.5 else b[i]
		if randf() < mutation:
			v += randfn(0.0, 0.08)
		g[i] = fposmod(v, 1.0) if i == HUE else clampf(v, 0.0, 1.0)
	var m: bool = moon_a if randf() < 0.5 else moon_b
	if randf() < mutation * 0.03:
		m = not m
	return {"g": g, "m": m, "gen": gen}


static func from_gametes(egg: Dictionary, pollen: Dictionary) -> Genome:
	var g := Genome.new()
	g.a = egg.g
	g.b = pollen.g
	g.moon_a = egg.m
	g.moon_b = pollen.m
	g.gen = maxi(egg.gen, pollen.gen) + 1
	g.express()
	return g


func express() -> void:
	# Hue is an angle on the colour wheel, so average it the short way round
	var ha: float = a[HUE]
	var hb: float = b[HUE]
	if absf(ha - hb) > 0.5:
		if ha < hb:
			ha += 1.0
		else:
			hb += 1.0
	hue = fposmod((ha + hb) * 0.5, 1.0)
	sat = (a[SAT] + b[SAT]) * 0.5
	glow = (a[GLOW] + b[GLOW]) * 0.5
	petals = 3 + int(round((a[PETALS] + b[PETALS]) * 0.5 * 6.0))
	shape = (a[SHAPE] + b[SHAPE]) * 0.5
	nectar = (a[NECTAR] + b[NECTAR]) * 0.5
	size = (a[SIZE] + b[SIZE]) * 0.5
	scent = (a[SCENT] + b[SCENT]) * 0.5
	moon = moon_a and moon_b
	if moon:
		# Moonflowers lose their pigment and glow silver
		sat = 0.06
		glow = maxf(glow, 0.85)
		scent = maxf(scent, 0.75)   # like the real moonflower: white and sweetly fragrant


func moon_genotype() -> String:
	var x := "m" if moon_a else "M"
	var y := "m" if moon_b else "M"
	if x == "m" and y == "M":
		return "M m"
	return x + " " + y


func moon_label() -> String:
	if moon:
		return "m m · moonflower!"
	if moon_a or moon_b:
		return "M m · secret carrier"
	return "M M"


static func hue_name(h: float) -> String:
	return HUE_NAMES[int(round(h * 12.0)) % 12]


func colour_name() -> String:
	if moon:
		return "moon silver"
	if sat < 0.35:
		return "pale " + hue_name(hue)
	return hue_name(hue)
