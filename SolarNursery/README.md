# Solar System Nursery 🪐

A young star, wrapped in a spinning disc of dust and gas. Watch a million dust grains drift,
pile up into bright rings, and collapse into planets that carve dark gaps, the way real
telescopes see baby solar systems. Rocky worlds form near the star, giants beyond the frost line.

![A glowing disc of warm rocky rings and icy blue rings around a young star, with a gas giant in a dark gap](docs/screenshot.png)

**Run:** Godot 4.7+ → Import → this folder's `project.godot` → **F5**.
Needs a GPU with compute shaders (the Forward+ renderer). Tested at 120 fps with 1 million grains on an M3 Max.

## What happens
1. **Dust drifts inward.** Gas pressure holds the gas up a little, so it orbits slower than the dust wants to. Grains feel a headwind and spiral toward the star.
2. **Rings form.** Wherever gas pressure has a bump, the headwind vanishes and dust piles up. The biggest bump is at the **frost line** (blue ring), where water freezes.
3. **Planets are born** in the densest rings (letters b, c, d… in order of birth) and grow by eating grains.
4. **Giants appear beyond the frost line**, where ice makes each grain worth far more. A core over ~10 Earth masses starts swallowing gas.
5. **Gaps open.** A big planet pushes gas away from its orbit. The edge of that gap is a new pressure bump, so dust piles up just outside it, and the next planet may form there.
6. **The gas blows away.** After that, no new planets, no more gas giants, and nothing to calm the orbits, so planets can collide or be flung out.

![The same sim with the control panel: sliders, a list of planets with their masses and types, and an event log](docs/panel.png)

## The science
| Idea | In the sim |
|---|---|
| **Radial drift** | Grains feel gas drag toward a slightly slow gas orbit, so they spiral in. Too much drift and the dust is lost to the star before planets form (the real "drift barrier"). |
| **Pressure traps** | Dust collects at gas pressure maxima. This is the leading explanation for the rings ALMA photographed around HL Tauri in 2014. |
| **Streaming instability** | A planet seed appears only where dust is at least 3× more concentrated relative to gas than it started. |
| **Pebble accretion** | Planets grow by capturing grains that pass within reach (about their Hill radius). |
| **Frost line** | Beyond it, grains carry ice as well as rock, so cores grow much faster. Its distance scales with the square root of the star's brightness. |
| **Core accretion** | A core above ~10 Earth masses pulls in gas and becomes a giant, until its own gap starves it or the gas runs out. |
| **Gap opening** | Gap depth and width follow the Kanagawa et al. (2015–16) formulas for a planet in a viscous disc. |
| **Water delivery** | A rocky planet in the habitable zone becomes an ocean world once a giant exists beyond the frost line to scatter icy bodies inward, one idea for how Earth got its oceans. |
| **Disc lifetime** | The gas drains away over time, a deadline for making gas giants. |
| **Giant impacts** | Planets feel each other's gravity (a small N-body on the CPU) and merge if they collide. |

Units: lengths in AU, the star's mass is 1, one year is 2π time units (so a planet at 1 AU really does take one year).

## Controls
| Input | |
|---|---|
| Drag · scroll / pinch | look around · zoom |
| **Double-click the disc** | plant a planet seed there |
| **T** | top-down view, like a telescope image |
| Sliders | time warp, gas, gas lifetime, dust drift, gas ripples, turbulence, infall, star brightness (hover for the science) |
| Space / R | pause / new star |
| **H** / Esc | hide the panel and labels (projector mode) |
| **F** · **M** | fullscreen · move to the next screen (projector) |
| **[ ]** | dim / brighten |

## Experiments
- **No giants:** set *Gas lifetime* to 50 years. The gas leaves before any core is big enough.
- **Bright star:** raise *Star brightness*. The frost line and water zone move out, and so do the giants.
- **Drift barrier:** *Dust drift* to 30 and *Gas ripples* to 0. The dust rains into the star.
- **Play Jupiter:** double-click just beyond the frost line early on and watch your seed win the race.
- **Chaos:** once there are several planets, drag *Gas left* to 0. Without gas to calm them, watch for collisions.

## Files
| File | |
|---|---|
| `dust.glsl` | compute shader: gravity, gas drag, pressure traps, turbulence and being eaten, for every grain |
| `nursery_sim.gd` | GPU setup, dispatch, and reading back what each planet ate |
| `main.gd` | planets (growth, gas accretion, gaps, N-body, collisions), where seeds are born, camera, input |
| `dust.gdshader`, `gas_disc.gdshader` | the dust grains and the faint violet gas haze |
| `nursery_ui.gd` | control panel, planet list, event log, labels |
| `planet.gdshader`, `star_surface.gdshader`, `ring.gdshader`, `core_glow.gdshader`, `backdrop.gdshader`, `vignette.gdshader` | planets, star, frost line and water zone, glows, distant stars, soft black edges |

Test run with a log: `Godot --path . --always-on-top --resolution 1280x720 -- --capture=/some/dir --every=1200 --frames=6000 --set=warp:4 --log [--hud]`

## What's simplified
- **Time.** Real planet formation takes millions of years. Here growth is made enormously faster so a system forms in a few minutes, while the orbits stay true (1 AU = 1 year).
- **The gas is a formula**, not a fluid: a smooth disc with ripples, a frost-line bump and planet gaps. There are no spiral wakes and planets don't migrate.
- **Each grain stands for a huge amount of dust**, and the inner planets come out heavier than Earth ("super-Earths"), which are common around other stars but missing from our own system.
- **Water delivery is a rule**, not simulated comets.
