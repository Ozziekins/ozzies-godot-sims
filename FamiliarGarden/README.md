# Familiar Garden 🌸🐝🌙

A garden where flowers **evolve**. Every flower carries real diploid DNA, and four kinds of
familiars decide who gets to have children: bees and hummingbirds by day, moths and beetles by
night, with fireflies blinking after dusk. Summon more of one familiar and, generation by
generation, the garden changes colour (or scent) to please it. Then try to breed a **moonflower**.

![A glowing night garden of evolving flowers with bees, moths and hummingbirds, the grimoire panel with a colour spectrum, and a flower's genome card](docs/screenshot.png)

**Run:** Godot 4.7+ → Import → this folder's `project.godot` → **F5**.

## The science
| Idea | In the garden |
|---|---|
| **Diploid genetics** | Each flower has two copies (alleles) of 8 genes: hue, colour strength, glow, petals, petal shape, nectar, size, scent. It shows the average of the two. |
| **Meiosis** | Pollen and eggs each carry one random allele per gene (independent assortment), so siblings differ. |
| **Mutation** | Each allele can copy slightly wrong. This is the raw material for evolution (*Mutation* slider). |
| **Mendelian recessive** | The **moon** gene: **M** is dominant, **m** recessive. Only **m m** flowers become silver, glowing moonflowers. **M m** flowers are secret carriers. |
| **Hardy–Weinberg** | The panel compares the real share of moonflowers to **q²**, the share the maths predicts from the m allele frequency. |
| **Pollination syndromes** | **Bees** like saturated blue-violet (they see UV, not red). **Hummingbirds** like red, nectar-rich, pointy tube-like flowers. **Moths** follow scent first, then pale, glowing flowers that catch the moonlight, and moonflowers most of all. **Beetles** want strong scent and open, bowl-shaped, pale or dull flowers. |
| **Day and night** | Bees and hummingbirds work by day; moths come out at dusk, beetles at night. Each flower meets both shifts, so day and night pull the garden in different directions (*Day length* slider, 0 = the old endless night). |
| **Scent** | Night pollinators find flowers mostly by smell. A strongly scented flower can be noticed up to four times as far away by moths and beetles; you can see scent drifting off the fragrant ones. Like the real moonflower, moonflowers are white and sweetly scented. |
| **Natural selection** | Only visited flowers get pollen, and only pollinated flowers set seed. Familiars' tastes *are* the selection pressure. |
| **Costly signals** | Glow, nectar and scent shorten a flower's life, so flashiness has to pay for itself. |
| **Self-incompatibility** | A flower can't pollinate itself; pollen must come from another flower. |
| **Gene flow** | Wild seeds blow in from outside (*Wild seeds* slider), adding variety and diluting selection. |

## Experiments to try
- **Breed moonflowers:** *Day length* 0 (endless night), *Moths* high, everyone else 0. In tests, the
  m allele went from ~12% to ~97% in about 10 generations, and moonflowers tracked q² the whole way.
  With day and night on, moths only work nights: the allele still climbs (to ~60% in 12 generations
  in a test), but with nobody about by day the garden thins out.
- **Night garden:** a few bees and hummingbirds, lots of moths and beetles (say 4, 2, 20, 15). In a
  test, scent rose from 0.23 to 0.37 and the moon allele from 15% to 45% in 15 generations.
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
| Sliders | familiars, mutation, wild seeds, flower life, time warp, day length (hover for the science) |
| Daylight colours | off (wall mode): the ground stays black for the projector · on: it lights up into a meadow by day |
| Space / R | pause / reset |
| **H** / Esc | hide the panel and cursor (projector mode) |
| **F** · **M** | fullscreen · move to the next screen (projector) |
| **[ ]** | dim / brighten |

## Reel mode 🎬
`-- --reel` plays a scripted **vertical** reel (9:16, 1080×1920) of the garden, grown in a tall
720×1280 bed and timed word by word to a recorded voice-over: the camera zooms to whatever is
being talked about, a pink marker circles it, captions run along the bottom, little stickers pop
in, time fast-forwards through natural selection and gene flow, and it cuts to the person talking
at chosen lines. The cue sheet is `_build_cues()` in `reel/reel.gd`.

Making one from a phone video of the voice-over (macOS 26+, no ffmpeg needed):
```
cd ../reel-tools        # shared by every sim's reel
swiftc -swift-version 5 -O -parse-as-library transcribe.swift -o /tmp/transcribe
swiftc -swift-version 5 -O camera_frames.swift -o /tmp/camera_frames
swiftc -swift-version 5 -O encode.swift -o /tmp/encode
# 1. audio out of the video (any tool), then on-device transcription with word timings
/tmp/transcribe /tmp/r/voice.wav /tmp/r/words.json
# 2. cut the pauses, fix misheard words, captions, camera cuts (settings in reel/garden_reel.json)
python3 plan.py /tmp/r/voice.wav /tmp/r/words.json /tmp/r ../FamiliarGarden/reel/garden_reel.json
/tmp/camera_frames video.mov /tmp/r/camera_frames.json /tmp/r/cam
# 3. render, mix, encode
Godot --path ../FamiliarGarden --always-on-top --resolution 540x960 --fixed-fps 30 -- --reel \
      --reel-plan=/tmp/r/plan.json --reel-camera=/tmp/r/cam --reel-frames=/tmp/r/frames
python3 mix_track.py /tmp/r/frames/sounds.json ../FamiliarGarden/reel/sfx <seconds> /tmp/r/final.wav /tmp/r/voice_cut.wav
/tmp/encode /tmp/r/frames 30 /tmp/r/final.wav reel.mp4
```
The sound effects are synthesized by `reel-tools/make_sfx.py` (no samples). To stage the shots,
the reel sends each pollinator to a flower it already prefers and picks a random seed for the
cross that gives the textbook 1 in 4 moonflowers; everything else is the normal simulation.
The reel predates day and night, so reel mode turns the clock off and leaves the beetles out. The
scent gene changed the order of random numbers, though, so a fresh render won't match the
published reel shot for shot; check the staged moments by eye before re-recording.

## Files
| File | |
|---|---|
| `genome.gd` | diploid genome, meiosis, mutation, phenotype, the moon gene, scent |
| `main.gd` | flowers, familiars, pollination, seeds, day and night, fireflies, scent, drawing, input |
| `garden_ui.gd` | the grimoire: sliders, colour spectrum, trait charts, Hardy–Weinberg |
| `flower.gdshader` | each flower drawn on the GPU from its genes |
| `sprites.gd` | bee, moth and hummingbird, painted from shapes at startup |
| `vignette.gdshader` | soft black edges for the wall |
| `reel/` | reel mode: the scripted director (`reel.gd`), its settings and sound effects (tools in `../reel-tools`) |

Experiments without a window: `Godot --headless --path . --quit-after 24000 -- --log --set=warp:6,moth:25,bee:0,hummingbird:0`
Screenshots: `Godot --path . --always-on-top --resolution 1280x720 -- --capture=/some/dir --every=1200 --frames=6000 [--hud]`
