# Hand-drawn-experiment

**The Paper Valley** — a Godot 4.8 split-screen paper-craft diorama, exported for the web.

## Play it

▶ **Live: https://mccarthyah.github.io/Hand-drawn-experiment/**

The export is rebuilt and redeployed to GitHub Pages by
`.github/workflows/godot-web-export.yml` on every push to the working branch
(export → screenshot harness → Pages deploy → results committed to
`.ci-results/`).

## What's in the box

- `project/` — the Godot 4.8 project (GL Compatibility renderer, single-threaded web export).
  - **The Valley** — main 3D view: paper-scrap cottage, windmill, trees, hill panorama,
    sun and drifting clouds over a painted ground sheet, with walkers on the valley path.
  - **Pip & the cat** — close-up 3D view that follows Pip and the cat along the path.
  - **The Map** — pure 2D inked map of the path with tokens for every walker.
  - **Tomas' lane** — a second close-up (2×2 layouts only) following the old man with his stick.
  - Widescreen windows get a 3-pane split; square and portrait windows get a 2×2 split.
  - Drag to orbit the valley, scroll or pinch to zoom.
- `tools/` — Python scripts used to produce the sprites and the painted ground/hill textures.
- `art_src/` — source art for the sprites.
- `.ci-results/` — latest web build zip, screenshots of the three layouts, and build logs.

## Controls

Drag = look around · scroll / pinch = zoom · Map button = toggle the map pane.
