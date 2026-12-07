# Ozzie's Godot Sims 🌙🍄🐰🌸🐦🌌🪐

Little living worlds made in [Godot 4](https://godotengine.org). They're cute, a bit witchy and secretly
full of real science. Every sim is built to be **projected onto a wall at night**, so they use
true black backgrounds, soft edges and a HUD you can hide.

Each folder is its own Godot project with its own README.

<table>
<tr>
<td width="50%"><a href="MoonlitFairyRing/"><img src="MoonlitFairyRing/docs/screenshot.png" alt="Moonlit Fairy Ring"></a></td>
<td width="50%"><a href="BunnyBoop/"><img src="BunnyBoop/docs/screenshot.png" alt="Bunny Boop"></a></td>
</tr>
<tr>
<td align="center"><b>Moonlit Fairy Ring</b></td>
<td align="center"><b>Bunny Boop</b></td>
</tr>
<tr>
<td width="50%"><a href="FamiliarGarden/"><img src="FamiliarGarden/docs/screenshot.png" alt="Familiar Garden"></a></td>
<td width="50%"><a href="GossipPigeons/"><img src="GossipPigeons/docs/screenshot.png" alt="Gossip Pigeons"></a></td>
</tr>
<tr>
<td align="center"><b>Familiar Garden</b></td>
<td align="center"><b>Gossip Pigeons</b></td>
</tr>
<tr>
<td width="50%"><a href="GalaxyCollider/"><img src="GalaxyCollider/docs/screenshot.png" alt="Galaxy Collider"></a></td>
<td width="50%"><a href="SolarNursery/"><img src="SolarNursery/docs/screenshot.png" alt="Solar System Nursery"></a></td>
</tr>
<tr>
<td align="center"><b>Galaxy Collider</b></td>
<td align="center"><b>Solar System Nursery</b></td>
</tr>
</table>

| Sim | What happens | The science |
|---|---|---|
| [**Moonlit Fairy Ring**](MoonlitFairyRing/) | 800,000 glowing hyphal tips grow fairy rings on the GPU. Mushrooms fruit on the densest ring, moths come to their light, frogs eat the moths. | Physarum chemotaxis, Eden growth, nutrient depletion, phototaxis, Lotka–Volterra |
| [**Bunny Boop**](BunnyBoop/) | Pastel bunnies nibble glowing clover hearts, and kittens in bows chase them and *boop* them away in a puff of hearts. | Steering behaviours (seek / flee / wander), predator–prey population cycles |
| [**Familiar Garden**](FamiliarGarden/) | Glowing flowers with real DNA evolve to please bees and hummingbirds by day, and scent-following moths and beetles by night. Breed a silver moonflower. | Diploid genetics, meiosis, Mendelian recessives, Hardy–Weinberg, pollination syndromes, night pollination and scent, natural selection |
| [**Gossip Pigeons**](GossipPigeons/) | Pigeons pass rumours along telephone wires, and every retelling gets it a bit more wrong. "Linda bought a boat" becomes "LINDSAY secretly divorced SEVEN goat". | Daley–Kendall rumour model, telephone-game mutation, selection for drama (cultural evolution) |
| [**Galaxy Collider**](GalaxyCollider/) | A million stars in 3D. Spiral galaxies turn, collide, throw out tidal tails and merge over a billion years. Turn off the dark matter and watch one fly apart, or dive into a star to visit its planets. | Restricted N-body (Toomre & Toomre), dark-matter halos and flat rotation curves, spiral density waves, tides, dynamical friction |
| [**Solar System Nursery**](SolarNursery/) | A million dust grains circle a young star, pile into glowing rings and collapse into planets that carve dark gaps. Rocky worlds form inside, giants beyond the frost line. | Radial drift, pressure traps, streaming instability, pebble and core accretion, the frost line, gap opening |

## Run one
1. Install **Godot 4.7+** (standard version, not .NET).
2. Godot → **Import** → pick the sim's `project.godot`.
3. Press **F5**.

### Projector tips (all sims)
- Connect the projector as an **extended** display.
- Press **M** to move the sim onto it, then **H** to hide the HUD and cursor.
- Black in the sim means *no light*, so the glow looks painted on the wall.

## Repo layout
```
ozzies-godot-sims/
├── README.md            ← you are here (one row per sim)
├── MoonlitFairyRing/    ← a complete Godot project + its own README
│   └── docs/screenshot.png
├── BunnyBoop/           ← same
├── FamiliarGarden/      ← same
├── GossipPigeons/       ← same
├── GalaxyCollider/      ← same
└── SolarNursery/        ← same
```

New sims go in a new top-level folder with their own `README.md` and `docs/screenshot.png`
(`docs/` holds a `.gdignore` so Godot skips it), plus a screenshot cell and a row in the tables above.
