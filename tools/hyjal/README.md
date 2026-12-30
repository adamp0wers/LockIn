# Hyjal import

The importer reads encounter data, raid markers and ability icons from the
local mirror of `Hyjal-Summit-GPT-Handoff.zip` in `source/`. The addon and
offline preview use 13 low-poly boss arenas from `../arenas/compiled/01.webp`
through `13.webp`. The original illustrations stay in the mirror for private
comparison. See `LockIn/Media/Credits.txt` for attribution.

From this directory use Node.js 22 or newer and the pinned dependencies in
`package.json`. No Node.js installation is needed to use the addon.

```powershell
npm install
node import.cjs --check
node import.cjs
```

To compare a compatible archive with the imported source files and generated
outputs, pass the ZIP with `--check`. Omit `--check` to refresh the imported
files and reference arenas. Both modes use the compiled low-poly artwork
for the addon.

```powershell
node import.cjs "$HOME\Downloads\Hyjal-Summit-GPT-Handoff.zip" --check
```

The importer writes `LockIn/Hyjal.lua` and textures under
`Media/Arenas`, `Media/Marks` and `Media/Spells`. Run `python tools/build.py --test`
from the project root to test changes. Complete the [loot review](../../README.md#review-loot-before-packaging)
before rebuilding the ZIP with `python tools/build.py`.

Lua lists are 1-based. Wing values remain 0 through 4. The board applies
the guide's crop to each 1024 × 1024 arena using texture coordinates.
The eight transparent markers keep their original 64 × 64 dimensions.

The browser preview uses the mirrored spell art and a local spell-texture
index. The importer generates 64 × 64 spell textures for local checks.
The release omits those files and requests ability icons from the game
client. The two creature entries use the Kathris portrait and a text-only
Fragmented Souls reference.
