# Familiar Garden 🌸🐝🌙

A night garden where flowers **evolve**. Every flower carries real diploid DNA, and three kinds
of familiars (bees, moths and hummingbirds) decide who gets to have children. Summon more of
one familiar and, generation by generation, the garden changes colour to please it.
Then try to breed a **moonflower**.

![A glowing night garden of evolving flowers with bees, moths and hummingbirds, the grimoire panel with a colour spectrum, and a flower's genome card](docs/screenshot.png)

**Run:** Godot 4.7+ → Import → this folder's `project.godot` → **F5**.

## The science
| Idea | In the garden |
|---|---|
| **Diploid genetics** | Each flower has two copies (alleles) of 7 genes: hue, colour strength, glow, petals, petal shape, nectar, size. It shows the average of the two. |
| **Meiosis** | Pollen and eggs each carry one random allele per gene (independent assortment), so siblings differ. |
| **Mutation** | Each allele can copy slightly wrong. This is the raw material for evolution (*Mutation* slider). |
| **Mendelian recessive** | The **moon** gene: **M** is dominant, **m** recessive. Only **m m** flowers become silver, glowing moonflowers. **M m** flowers are secret carriers. |
| **Hardy–Weinberg** | The panel compares the real share of moonflowers to **q²**, the share the maths predicts from the m allele frequency. |
| **Pollination syndromes** | **Bees** like saturated blue-violet (they see UV, not red). **Hummingbirds** like red, nectar-rich, pointy tube-like flowers. **Moths** like pale, glowing flowers, and moonflowers most of all. |
| **Natural selection** | Only visited flowers get pollen, and only pollinated flowers set seed. Familiars' tastes *are* the selection pressure. |
| **Costly signals** | Glow and nectar shorten a flower's life, so flashiness has to pay for itself. |
| **Self-incompatibility** | A flower can't pollinate itself; pollen must come from another flower. |
| **Gene flow** | Wild seeds blow in from outside (*Wild seeds* slider), adding variety and diluting selection. |

## Experiments to try
- **Breed moonflowers:** set *Moths* high and *Bees* and *Hummingbirds* to 0. In tests, the m allele
  went from ~12% to ~97% in about 10 generations, and moonflowers tracked q² the whole way.
- **Violet garden:** *Bees* only. Blues and violets take over and the moon allele fades.
- **Two species in one garden:** bees + hummingbirds. The spectrum splits into blue-violet and red.
- **Hand-breeding:** click a flower to read its genome. Find two *M m* carriers and Shift+click to
  cross them: each seed has a 1 in 4 chance of being a moonflower (the card shows the odds for your pollen grain).

## Controls
| Input | |
|---|---|
| Click a flower | genome card (both alleles of every gene, moon genotype, pollen received) |
| Shift+click another | cross-pollinate it with the selected flower |
| Right-click | sow a wild seed |
| Sliders | familiars, mutation, wild seeds, flower life, time warp (hover for the science) |
| Space / R | pause / reset |
| **H** / Esc | hide the panel and cursor (projector mode) |
| **F** · **M** | fullscreen · move to the next screen (projector) |
| **[ ]** | dim / brighten |

## Reel mode 🎬
`-- --reel` plays a scripted 1:39 **vertical** reel (9:16, 1080×1920) of the garden, grown in a tall 720×1280 bed: the camera zooms to whatever the
voice-over is talking about, a pink marker circles it, captions run along the bottom, stickers
pop in with little sound effects, and time fast-forwards through natural selection and gene flow.
The voice-over lines live in `reel/reel.gd` (`LINES`), and the captions double as a teleprompter.

Record it and turn it into an .mp4 (macOS; no ffmpeg needed):
```
Godot --path . --always-on-top --resolution 540x960 --fixed-fps 30 -- --reel --reel-frames=/tmp/reel
python3 reel/tools/mix_track.py /tmp/reel/sounds.json reel/sfx 99 /tmp/reel.wav
swiftc -swift-version 5 -O reel/tools/encode.swift -o /tmp/encode
/tmp/encode /tmp/reel 30 /tmp/reel.wav reel.mp4
```
The sound effects are synthesized by `reel/tools/make_sfx.py` (no samples). To stage the shots,
the reel sends each pollinator to a flower it already prefers and picks a random seed for the
cross that gives the textbook 1 in 4 moonflowers; everything else is the normal simulation.

## Files
| File | |
|---|---|
| `genome.gd` | diploid genome, meiosis, mutation, phenotype, the moon gene |
| `main.gd` | flowers, familiars, pollination, seeds, drawing, input |
| `garden_ui.gd` | the grimoire: sliders, colour spectrum, trait charts, Hardy–Weinberg |
| `flower.gdshader` | each flower drawn on the GPU from its genes |
| `sprites.gd` | bee, moth and hummingbird, painted from shapes at startup |
| `vignette.gdshader` | soft black edges for the wall |
| `reel/` | reel mode: the scripted director (`reel.gd`), sound effects, mixer and encoder |

Experiments without a window: `Godot --headless --path . --quit-after 24000 -- --log --set=warp:6,moth:25,bee:0,hummingbird:0`
Screenshots: `Godot --path . --always-on-top --resolution 1280x720 -- --capture=/some/dir --every=1200 --frames=6000 [--hud]`
