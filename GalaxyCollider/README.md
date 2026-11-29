# Galaxy Collider 🌌

A million stars on the GPU, in real 3D. Watch a spiral galaxy turn, then throw another galaxy
at it: bridges of stars, tidal tails a hundred thousand light-years long, and a slow merger
over a billion years. One second is about ten million years.

![Two colliding spiral galaxies joined by a bridge of stars, with long tidal tails, on a black sky](docs/screenshot.png)

**Run:** Godot 4.7+ → Import → this folder's `project.godot` → **F5**.
Needs a GPU with compute shaders (the Forward+ renderer). Tested at 120 fps with 1 million stars on an M3 Max.

## The science
| Idea | In the sim |
|---|---|
| **Restricted N-body** (Toomre & Toomre, 1972) | Every star falls through the gravity of a few massive galaxy centres. This is the method that first showed tidal tails and bridges are made by gravity alone. |
| **Dark matter halos** | Each galaxy sits in an invisible halo that gives it a *flat rotation curve*: outer stars orbit as fast as inner ones (Vera Rubin's discovery). Turn **Dark matter** down and the outer disc flies apart, which is why astronomers think it's there. |
| **Spiral density waves** (Lin & Shu, 1964) | Arms aren't fixed groups of stars. They're a rotating wave, a traffic jam that stars pass through. |
| **Star life cycles** | Blue giants live ~100–300 million years and pink hydrogen nebulae ~30–70. They're born in the wave and die before they drift far, so arms glow blue and pink while old golden stars fill the bulge. |
| **Tides** | A passing galaxy pulls harder on the near side than the far side, drawing out a bridge toward it and a tail away from it. |
| **Dynamical friction** | Overlapping halos drag on each other, so colliding galaxies spiral together and merge instead of bouncing forever. |
| **Mergers make ellipticals** | After a merger the discs are scrambled into a featureless ball of old stars, and star formation stops. |

Units: 1 length = 3.75 kpc (~12,000 light-years), 1 speed = 220 km/s, 1 time = 16.7 million years.

## Encounters (keys 1–5)
| | |
|---|---|
| **1 Grand Spiral** | A calm galaxy. Good for the wall, and for the dark-matter experiment. |
| **2 Whirlpool Flyby** | Like M51: a small companion swings past and pulls out grand arms and a bridge. |
| **3 Antennae Merger** | Like NGC 4038/9: two spirals, long tidal tails, then a merger at ~1 billion years. |
| **4 Cartwheel Punch** | Like the Cartwheel galaxy: an intruder drops through the disc and a ring ripples outward. |
| **5 Three-Way Chaos** | Three galaxies. Three-body gravity is chaotic, so every run ends differently. |

**D** hurls a *dark dwarf*: a starless clump of dark matter (drawn as a violet glow) that stirs up whatever it passes.

## Dive into a star
Press **V** (or double-click anywhere on a galaxy) and the camera flies in through the stars to
one star's planetary system. Press **V** again to fly back out.

The system is *imagined*: the galaxy sim doesn't track planets, so one is generated on arrival.
The rules are real, though:
- **Star types** appear in realistic proportions: mostly red dwarfs, a few Sun-like stars, rare blue giants.
- **The green band is the habitable zone**, where water can be liquid. Its distance scales with the square root of the star's brightness.
- **Rock inside the frost line, giants beyond it**, where ice let planets grow huge.
- **Kepler's third law** sets every orbit: one Earth year takes 6 seconds, so inner planets whip round and outer ones crawl.

Sizes and distances are squeezed to fit on screen.

## Controls
| Input | |
|---|---|
| Drag | look around |
| Scroll / pinch | zoom (the exposure adapts as you pull back) |
| 1–5 · D | encounters · hurl a dark dwarf |
| **V** / double-click | dive into a star · fly back out |
| Sliders | time warp, dark matter, spiral waves, exposure, star size, glow, camera drift (hover for the science) |
| Stars menu | 260 thousand · 1 million · 4 million |
| Space / R | pause / restart the encounter |
| **H** / Esc | hide the panel and cursor (projector mode) |
| **F** · **M** | fullscreen · move to the next screen (projector) |
| **[ ]** | dim / brighten |

On a wall: the sky is true black and the glow is kept tight so it doesn't fog the background.
Press **3**, **M**, **H**, and let a billion years go by.

## Files
| File | |
|---|---|
| `stars.glsl` | compute shader: gravity, spiral wave, star birth and death for every star |
| `galaxy_sim.gd` | GPU setup and dispatch (RenderingDevice) |
| `main.gd` | galaxy centres (a tiny CPU N-body), encounters, camera, input |
| `stars.gdshader` | draws each star as a glowing point, coloured by type |
| `galaxy_ui.gd` | the control panel |
| `star_system.gd` | the imagined planetary system you find when you dive |
| `planet.gdshader`, `star_surface.gdshader`, `ring.gdshader` | planets, the star's boiling surface, rings and the habitable-zone band |
| `core_glow.gdshader`, `backdrop.gdshader`, `vignette.gdshader` | nucleus glow, distant stars, soft black edges |

Screenshots: `Godot --path . --always-on-top --resolution 1280x720 -- --capture=/some/dir --every=600 --frames=3600 --scenario=antennae --set=warp:3,drift:0 [--hud] [--log] [--dive=FRAME]`

## What's simplified
Stars feel the galaxies but not each other, the halos are smooth formulas, and there's no gas
physics. It's the 1972 method with a 2020s graphics card: right for tails, bridges and rings,
not for the fine details of what a merger leaves behind.
