# Hand-drawn-experiment

**TRENCH PAINT** — a hand-drawn WW1 paintball gallery on torn-out pieces of paper, in Godot 4.8, exported for the web.

## Play it

▶ **Live: https://mccarthyah.github.io/Hand-drawn-experiment/**

The export is rebuilt and redeployed to GitHub Pages by
`.github/workflows/godot-web-export.yml` on every push to the working branch
(export → screenshot harness → Pages deploy → results committed to
`.ci-results/`).

## The game

You stand in a sandbag trench looking out over no-man's-land, which is really a
sketchbook: the mud, shell craters, duckboards and poppies are drawn on the
ground sheet, every tree, bush, bunker and target is a paper cut-out, and the
sky is paper with a drawn ridge panorama wrapped round the field.

- **Paint, not ammunition** — tap / click (or SPACE) to fire the paint marker at
  a spot; the paintball arcs out and splats paint on the ground and on targets.
- **Targets to shoot at** — bullseye boards (100), tin-can stacks on stumps
  (250, they topple off), cut-out soldiers on stakes (200, they rock back).
  Fresh targets pay a +100 bonus; a streak pays a toast. `FOUND n/23` tracks
  how many you've painted.
- **Bunkers to hide in** — two dugout bunkers sit in the parapet; crouch (C)
  in a dugout mouth to be *HIDDEN IN THE DUGOUT* (the frame dims). Sandbag
  walls, a redoubt, crates, trees and barbed wire all block walking.
- **Trees and bushes** — bare shattered trees (near ones block, a far ring
  stands on the skyline) and poppy bushes dotted over the field.
- **Five paint colours** — Tab cycles red / blue / yellow / green / violet
  (keys 1–5).
- **Two cameras** — first person from behind the parapet, or over the shoulder
  with `V`.
- **Cover status** — the HUD reads IN COVER / IN THE OPEN (or HIDDEN IN THE
  DUGOUT) as you move.
- **Touch controls** — a virtual stick bottom-left and FIRE / CROUCH / PAINT /
  VIEW buttons (a row above the strip when the phone is upright, a cluster to
  the left of the gun card in landscape). The stick walks, dragging the scene
  looks around, and a tap on the scene paints there. The game reads real touch
  events itself and ignores the mouse events the engine emulates from them so
  buttons and the game don't double-handle a press.
- **Visible paint** — every shot leaves a dotted trail and a flash at the
  muzzle; paintballs splat on the ground, on the targets, and on the sandbag
  parapet and dugouts in front of you.

## Controls

- **Walk**: WASD or arrow keys, or the **on-screen stick** (bottom-left; push
  it toward the rim to run).
- **Look**: drag (touch) or drag with the mouse.
- **Fire**: tap / click where you want the paintball to land, or SPACE at the
  crosshair. On touch screens: the **FIRE** button toggles automatic fire at
  the crosshair.
- **C / CROUCH**: crouch (hide in a dugout). **Tab / PAINT**: paint colour.
  **V / VIEW**: first-person / over-the-shoulder. **R**: back to the parapet.
- **Top-right**: the **build stamp** (`v1.1.0-<commit>`) and a **⟳ RELOAD**
  button, which reloads the page with a cache-busting query so a stale
  downloaded build is replaced by the freshly deployed one.

## What's in the box

- `project/` — the Godot 4.8 project (GL Compatibility renderer, single-threaded web export).
  - `scripts/paintball.gd` — the whole game: paper world, trench movement,
    paintballs, splats, targets, HUD, intro card.
  - `screenshot.tscn` / `scripts/screenshot.gd` — CI harness that tours the
    gallery, fires a few paintballs and saves screenshots at 1280×720,
    900×900 and 540×960 plus the raw 3D view.
- `tools/` — Python scripts that produce the art:
  - `process_sprites.py` — chroma-key → torn-paper sprites from `art_src/*_raw.png`.
  - `generate_war_textures.py` — the trench ground sheet, the shattered-treeline
    panorama and the paint splats.
  - `generate_textures.py` — the earlier Paper Valley textures (the UI strip is
    still used by the HUD; the old valley textures are kept in the repo).
- `art_src/` — source drawings for the sprites.
- `.ci-results/` — latest web build zip, screenshots, and build logs.

## The effect

Every sprite is a drawing on torn paper: `tools/process_sprites.py` keys out the
green background, de-spills, crops to the drawing and scales to 512 px. In 3D
the sprites are `Sprite3D` quads, unshaded and transparent, sized by their
longer edge so the paper sheet is `world_size` across; around the field they
use `BILLBOARD_FIXED_Y` so they face whichever camera is looking. The first-
person gun is a paper card parented to the camera and anchored to the bottom-
right corner of the view.

## Earlier: The Paper Valley

The previous game in this repo — a split-screen sketchbook valley with three
3D views and a drawn map — has been replaced by Trench Paint. Its scripts and
textures are still in the repo (`scripts/main.gd`, `scripts/walker.gd`,
`scripts/map_view.gd`, `textures/ground.png`, `textures/hills_panorama.png`).
