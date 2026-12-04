# Gossip Pigeons 🐦💬

A night city full of pigeons who cannot keep a secret. Start a rumour and watch it spread from
wire to rooftop, getting a little more wrong every time it's retold. "Linda bought a boat"
becomes "LINDSAY apparently secretly divorced SEVEN goat" within ten pigeons.

![Pigeons on glowing telephone wires over a dark skyline, speech bubbles of mutated gossip, and the gossip desk panel with a spread chart and the top rumour versions](docs/screenshot.png)

**Run:** Godot 4.7+ → Import → this folder's `project.godot` → **F5**.

## The science (yes, really)
| Idea | In the city |
|---|---|
| **Daley–Kendall rumour model (1964)** | Every pigeon has *not heard it*, is *spreading it*, or is *bored of it*. A spreader who tells someone who already knows gets "old news" and may give up. That's why the chart rises, peaks and dies down, like an epidemic curve, except here the cure is boredom. |
| **Telephone game mutation** | Each retelling can mishear the sentence: names drift (Linda → Lindsay → Glinda), verbs escalate (bought → stole → married → *IS*), nouns become rhymes (boat → goat → ghost), and pigeons add "allegedly", CAPITALS and "AGAIN". |
| **Selection for drama** | Every mutation adds "juice". When two versions meet, the juicier one tends to win, so the stories evolve toward chaos, like natural selection but for gossip. |
| **Old news goes stale** | A rumour's appeal fades with age, so a fresh one can sweep the city and replace the old drama. |
| **Family trees in colour** | Each version's glow drifts from its parent's colour, so rival versions show up as coloured neighbourhoods. |
| **Spatial spread** | Pigeons only chat with neighbours. Gossip jumps across town when a pigeon flies off (*Wanderlust*). |

## Play
- Type a rumour in the box and press **Enter** / **Coo it!** (🎲 for a random one).
- **Click a pigeon** first to start the rumour there, and to see what it believes, who told it,
  how many retellings from the original, and its drama score.
- The leaderboard shows the most popular versions *right now* and the original they came from.
- Leave it alone and it gossips by itself: a fresh rumour about every 75 seconds.

| Input | |
|---|---|
| Click a pigeon | who said what |
| Space / R | pause / reset |
| **H** / Esc | hide the panel and cursor (projector mode) |
| **F** · **M** | fullscreen · move to the next screen (projector) |
| **[ ]** | dim / brighten |

## Recipes
- **Telephone game:** *Mishearing* 1.0. Nothing survives three pigeons.
- **Reliable town:** *Mishearing* 0, *Boredom* 0.2. One clean rumour reaches everyone.
- **Tabloid city:** *Love of drama* 2.0. Only the most unhinged version survives.
- **Small-town gossip:** *Wanderlust* 0. Rival versions form separate neighbourhoods.

## Reel mode
`-- --reel` plays a scripted **vertical** reel (9:16, 1080×1920) of the city, timed word by word
to a recorded voice-over: a rumour is typed and cooed, the camera follows it from pigeon to pigeon,
zooms into the mishearings, circles the graph, and cuts to the person talking at chosen lines.
For the science bits it can lay real sources over the city: a cut-out photo of D. G. Kendall next
to the Daley–Kendall model, and pages of the 2018 *Science* paper with highlighter sweeps.
The cue sheet is `_build_cues()` in `reel/reel.gd`; its settings are `reel/pigeons_reel.json`.

Recipe for a voice-over recorded as several phone clips (macOS 26+, tools in `../reel-tools`,
compile each `.swift` with `swiftc -swift-version 5 -O`, adding `-parse-as-library` for transcribe):
```
# 1. each clip's audio, plain and through Apple's Voice Isolation; transcribe each
voice_prep IMG_0151.mov raw/IMG_0151.wav 0 ; voice_prep IMG_0151.mov iso/IMG_0151.wav 100
transcribe iso/IMG_0151.wav tx/IMG_0151.json en-GB "moth,honey,Kendall"   # hint words optional
# 2. join the clips in order (spec.json: blend, trims, mid-clip splices), level them, transcribe
python3 combine.py spec.json vo && transcribe vo/voice.wav vo/words.json en-GB "..."
# 3. cut pauses and fluffs, fix words, captions, camera cuts; then the camera frames per clip
python3 plan.py vo/voice.wav vo/words.json vo ../GossipPigeons/reel/pigeons_reel.json
python3 camera_split.py vo/camera_frames.json vo/segments.json vo | while read v j; do camera_frames "$v" "$j" cam; done
# 4. the sources: a cut-out photo and the paper's pages with where the quotes sit
cutout kendall.jpg media/kendall.png
pdfshot paper.pdf 0 3 media/paper_p1.png media/paper_p1.json "Falsehood diffused ..." "false news was more novel ..."
pdfshot paper.pdf 2 3 media/paper_p3.png media/paper_p3.json "It took the truth about six times ..."
# 5. render, mix, encode
Godot --path . --always-on-top --resolution 540x960 --fixed-fps 30 -- --reel --reel-plan=vo/plan.json \
      --reel-camera=cam --reel-media=media --reel-frames=frames
python3 mix_track.py frames/sounds.json reel/sfx <seconds> final.wav vo/voice_cut.wav
encode frames 30 final.wav reel.mp4
```
Photo of Kendall: Konrad Jacobs, Oberwolfach (MFO), CC BY-SA 2.0 DE, credited on screen. The paper
is Vosoughi, Roy & Aral, *Science* 359, 1146 (2018); its pages aren't kept in this repo.
The mishearings shown are set to match the voice-over (`CHAIN` in `reel.gd`); the engine knows the
same sound-alikes (moth → marmot, stole → rode, honey → money), so they also happen on their own.

## Files
| File | |
|---|---|
| `rumours.gd` | the mutation engine: word lists, escalation chains, drama scoring, preset rumours |
| `main.gd` | city, pigeons, Daley–Kendall gossip, bubbles, drawing, input |
| `gossip_ui.gd` | the gossip desk: rumour box, sliders, spread chart, leaderboard |
| `sprites.gd` | pigeon sprites painted from shapes at startup |
| `vignette.gdshader` | soft black edges for the wall |
| `reel/` | reel mode: the scripted director (`reel.gd`), its settings and sound effects |

Add your own rumours and mishearings in `rumours.gd` (`PRESETS`, `SWAPS`, `VERBS`).

See how one sentence decays: `Godot --headless --path . -- --mutate-test`
Spread log: `Godot --headless --path . --quit-after 6000 -- --log --set=warp:4`
