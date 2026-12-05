# Moonlit Fairy Ring 🍄🌙

A live mycelium ecosystem in Godot 4.7, designed to be projected onto a wall at night.
800,000 glowing hyphal tips run on the GPU. Fairy rings form on their own: nothing
draws a circle, it comes from the rules below.

![A glowing mint fairy ring with spotted toadstools, moths, and frogs mid tongue-strike](docs/screenshot.png)

## Run it
1. Open **Godot** (in Applications) → **Import** → choose this folder's `project.godot`.
2. Press **F5** (or the ▶ Play button, top right).

## What's simulated
| Layer | Rule | Real science |
|---|---|---|
| Hyphal tips (`sim/agents.glsl`) | Smell ahead with 3 feelers, turn toward trail + rich soil, avoid salt, lay trail | *Physarum*-style chemotaxis (Jeff Jones' model) |
| Energy | Tips eat soil to stay fed; starving tips stream to a fed tip | Cytoplasmic streaming / translocation |
| Growth front (`sim/soil.glsl`) | Unclaimed soil next to living hyphae is colonised with a small chance per step | Eden growth model, which gives round, rough-edged fronts |
| Soil | Eaten where mycelium is dense, slowly regrows with rain | Nutrient depletion: why fairy rings have a dead centre |
| Moon | Phase speeds up growth and brightens the glow | Pure witchcraft |
| Census (`sim/census.glsl`) | GPU sums mycelium density into an 80×45 grid twice a second so creatures can "see" it | Field survey |
| Mushrooms | Fruit where the ring is densest and well fed, glow, wilt, and return nutrients to the soil. They die early if the mycelium beneath them dies | Fruiting bodies of the mycelium |
| Moths | Lured to mushroom light and orbit it. Feeding by light makes them breed; crowded lamps are shared. They carry spores far away, which starts new rings | Positive phototaxis, density-dependent growth, spore dispersal |
| Frogs | Hop toward nearby moth swarms, keep personal space, snap moths with their tongue, breed when fed, starve and return to the soil | Predator–prey (Lotka–Volterra) cycles |

## Controls
| Key / mouse | |
|---|---|
| Left-drag | Use the current wand: **1** Leaf (adds food) · **2** Salt (barrier) · **3** Spore (plant a new ring) · **4** Broom (sweep salt) |
| Right-drag | Broom |
| **H** / Esc | Hide grimoire + cursor (projector mode) |
| **F** | Fullscreen |
| **M** | Move to the next screen (the projector) and go fullscreen |
| **G** | Pop the grimoire out into its own window (put it on your laptop) |
| Space · R · P | Pause · Reset ring · Snapshot to `~/Pictures/Moonlit Fairy Ring/` |
| Grimoire buttons | Summon Moths · Summon Frog · Clear Creatures |

The **Census** chart in the grimoire tracks mushrooms (gold), moths (lavender) and frogs
(green). Each line is scaled to its own peak, so you can watch the frog wave trail
behind the moth wave.

Hover any slider name for its science. Your settings save automatically.

## Kitchen wall projection guide
**Setup that works best:** connect the projector as an *extended* display (not mirrored).
Start the app, press **M** to throw it onto the projector, then **G** to pop the grimoire
onto your laptop. Now you can tweak live while the wall shows only mycelium.

- **Black = no light.** Everything that isn't mycelium is pure black, so the glow looks
  painted straight onto the tiles. If you still see a faint grey rectangle, that's the
  projector's own black level. Lower the projector's brightness, or use its eco or
  dynamic-black mode, and let **Edge Feather** fade the borders.
- **Fit the tiled area:** use the projector's keystone first, then **Mask Width/Height**,
  **Shift X/Y** and **Mask Roundness** (1 = an oval moon-window) in the Projection section.
- **Glossy ceramic hotspot:** shiny tiles reflect a bright spot. Aim the projector at an
  angle (from above or the side) so the reflection doesn't bounce toward where you sit,
  and lower **Lamp**.
- **Grout lines:** thin threads can get lost in grout. Raise **Seep** and **Halo**, or
  lower **Sense Angle**, for chunkier veins.
- **Tile colour:** white tiles suit every palette. Cream or warm tiles look great with
  *Witchfire* or *Ember Spores*. Try *Ghost Orchid* on cool grey.
- **Ambient mode:** **Wind Spores** keeps new rings appearing forever. **Time Warp** 1–2
  is slow and dreamy, 4+ is a time-lapse.
- Stop your Mac's display from sleeping (System Settings → Lock Screen) for all-night runs.

## Tuning recipes
- **Classic rings:** defaults. Slower, wider rings: lower *Pioneer* or *Creep Speed*.
- **Concentric rings:** raise *Rain Charm*, so the centre recovers and new rings bloom inside.
- **Slime-mould lace:** *Pioneer* 0.1, *Appetite* 0, *Starvation* 0.
- **Root map:** *Sense Reach* 25, *Sense Angle* 15, *Seep* 0.2.

## Project map
```
main.gd                  wiring, input, wind spores, moon, save/load, test mode
sim/mycelium_sim.gd      GPU setup + per-frame compute dispatch (RenderingDevice)
sim/agents.glsl          hyphal tips (compute shader)
sim/soil.glsl            trail diffusion, soil, salt, growth front (compute shader)
sim/census.glsl          coarse density grid read back for the creatures
creatures/ecosystem.gd   mushrooms, moths, frogs: behaviour + drawing
creatures/moth.gdshader  GPU-instanced moths (wings, flap, halo)
render/projection.gdshader   field → light: palette, halo, edge mask, true black
ui/spells.gd             every slider: name, range, default, lore. Add new ones here
ui/grimoire.gd           the spellbook panel
```

### Headless-ish test mode
```
Godot --path . --always-on-top --resolution 640x360 -- \
  --capture=/some/dir --every=1800 --frames=18000 --set=explore:0.01,time_warp:4
```
Saves a PNG every N frames, ignores the saved grimoire and all input, then quits.
`--always-on-top` matters: macOS stops drawing windows it thinks are covered.

## How the creatures arrive
Nothing is placed by hand. Mushrooms appear once a ring is dense, moths fly in from the
edges when there's light, and the first frog turns up once there are about 25 moths.
If a population dies out, it re-seeds the same way. Turn **Creature Glow** to 0 for
mycelium only.

### Creature recipes
- **Boom and bust:** raise *Hunger of Frogs* and *Moth Fertility*.
- **Calm moth garden:** *Frog Cap* 0, *Moth Whisper* 1.5.
- **Mushroom fairy ring:** *Fruiting* 0.6, *Mushroom Cap* 60. Mushrooms line the ring itself.
