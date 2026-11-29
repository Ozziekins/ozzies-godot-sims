# Bunny Boop 🐰🎀🐱

A silly predator–prey sim for a projector. Glowing clover hearts feed pastel bunnies,
and kittens in bows chase the bunnies and *boop* them away in a puff of hearts.
Same steering rules as the original p5.js grass → prey → predator sketch.

**Run:** Godot → Import → this folder's `project.godot` → **F5**.

| Input | |
|---|---|
| Click | 5 bunnies hop in |
| Shift+click | a kitten (mew!) |
| Space / R | pause / reset |
| **H** / Esc | hide the HUD + cursor (projector mode) |
| **F** | fullscreen |
| **M** | move to the next screen (the projector), fullscreen |
| **[ ]** | dim / brighten everything |

## On the wall
The background is true black, so only the animals and hearts give off light, and the edges
fade softly so there's no grey rectangle. Press **M**, then **H**, and let it run.
If it's too bright on glossy tiles, tap **[**.

## The waves
Bunnies boom when clover is plentiful, then kittens boom on bunnies. Bunnies crash, kittens
starve, clover regrows, and it starts again (roughly every 25 s). Stray bunnies and kittens
wander in from the edge if either one dies out, so it can run all night.
The graph (bottom left) plots kittens ×6 so both waves fit.

## Tuning
All the numbers are at the top of `main.gd`: `PREY` (bunnies), `PREDATOR` (kittens),
the caps and `GRASS_REGROW_TIME` (higher = scarcer clover = gentler bunny booms).

| File | |
|---|---|
| `main.gd` | the sim, drawing, HUD, keys |
| `sprites.gd` | bunny, kitten and heart, painted from shapes at startup |
| `food.gdshader` | the clover heart field |
| `vignette.gdshader` | soft black edges |

Headless population log: `Godot --headless --path . --quit-after 1200 -- --log --speed=8`
