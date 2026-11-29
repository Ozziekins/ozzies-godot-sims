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

## Files
| File | |
|---|---|
| `rumours.gd` | the mutation engine: word lists, escalation chains, drama scoring, preset rumours |
| `main.gd` | city, pigeons, Daley–Kendall gossip, bubbles, drawing, input |
| `gossip_ui.gd` | the gossip desk: rumour box, sliders, spread chart, leaderboard |
| `sprites.gd` | pigeon sprites painted from shapes at startup |
| `vignette.gdshader` | soft black edges for the wall |

Add your own rumours and mishearings in `rumours.gd` (`PRESETS`, `SWAPS`, `VERBS`).

See how one sentence decays: `Godot --headless --path . -- --mutate-test`
Spread log: `Godot --headless --path . --quit-after 6000 -- --log --set=warp:4`
