# Arena diagrams

[plans.cjs](plans.cjs) defines each encounter. [geometry.cjs](geometry.cjs) supplies the drawing primitives. Place only landmarks that can be identified in the supplied room reference. Keep the standing area quiet and leave boss tokens, raid assignments, names, arrows and the compass to the addon.

## Coordinates

Draw in the uncropped 640 × 360 reference frame. The renderer packs each scene into a square 1024 × 1024 texture. The addon applies the room crop from the guide, then displays the result on the 720 × 400 board. Keep the reference frame intact when changing the art so saved plans continue to line up.

Council and Nythus share a room. To convert points from the full Council frame to the full Nythus frame, use `x' = 0.9375x + 87.5` and `y' = 0.9375y + 11.25` before applying either crop. This aligns the two drawings. It provides no world coordinates for automatic player tracking.

## Rebuild

Run from the project root with Node and `sharp` available, using the [import setup](../hyjal/README.md). Use `python tools/build.py --test` for local tests. Complete the [loot review](../../README.md#review-loot-before-packaging) before the ZIP and preview steps.

```powershell
node tools/arenas/render.cjs
node tools/arenas/compare.cjs
node tools/hyjal/import.cjs
python tools/build.py
python tools/preview/build.py
```

Pass an encounter number to the renderer to update only that drawing. Use `--check` on the three Node commands to verify existing outputs without rewriting them.

Open `dist/LockIn-arenas.html` to compare the 13 drawings against the private local reference files. The comparison loads both layers from relative paths. Only the new arena textures go into the addon. Review the arena perimeter, entrances and landmarks at the same crop, then test a saved assignment in the [interactive preview](../../README.md#browser-preview).
