# L — Monster models in Blender (Plan 1.0, 2026-12-23)

The monsters that had no model: `moss_golem`, `moss_golem_veteran` (also `heartbound_golem`), `blight_thornling`, `blight_brute`.
Built with scripts in headless Blender. No Rodin, no credits, no photo textures. Nothing was uploaded or put into Studio.

## Files

| Monster | GLB (`models/`) | Source `.blend` (`models/monster-src/`) | Script (`tools/blender/`) | Tris | W × H × D |
|---|---|---|---|---|---|
| Moss Golem | `moss-golem.glb` | `moss-golem.blend` | `monster_moss_golem.py -- moss` | 9 979 | 8.23 × 8.86 × 5.13 |
| Heartbound (veteran) | `moss-golem-veteran.glb` | `moss-golem-veteran.blend` | `monster_moss_golem.py -- veteran` | 8 997 | 8.23 × 9.84 × 5.05 (crystals; body same as above) |
| Blight Thornling | `blight-thornling.glb` | `blight-thornling.blend` | `monster_blight_thornling.py` | 6 144 | 2.40 × 3.50 × 2.11 |
| Blight Brute | `blight-brute.glb` | `blight-brute.blend` | `monster_blight_brute.py` | 6 702 | 4.53 × 5.25 × 3.58 |

- **Textures:** `models/monsters-tex/<id>_{color,normal,glow}.png`; also embedded in the GLBs. Golems and brute 2048, thornling 1024.
- **Renders:** `concepts/28-monsters-v2/<name>-{front,side,back,three-quarter,scale,phone-30-studs}.png`.
  The figure in `scale` is 5.2 studs. `phone-30-studs` is a crop of a real 2532 × 1170 phone screen at 100 %.
- **Shared code:** `monster_lib.py` (stones, lofts, moss, paint, bake, export), `monster_blight_lib.py`, `monster_render.py`, `monster_bend_test.py`.

## Design

- **Moss Golem:** the river-boulder knuckle-walker (GDD concept `07-monsters/moss-golem.png` + golem option B).
  The owner had not picked between A, B and C. B was taken because it matches the GDD picture and does not look like the Ruins Warden.
- **Heartbound:** the same stones, scale and skeleton. Golden light in the seams, ring runes on chest, shoulder and forearms, amber crystals on the back, less moss.
- **Thornling:** a hunched bramble predator. Twisted vine limbs, rib vines around a glowing sap sac, trap-like jaws, a crest of pale thorns.
- **Brute:** not a scaled thornling. Humped back with torn bark slabs and snapped branches, underbite with tusks, right arm grown into a root club for the slam.

## For the rigger

- Front is Blender +Y, the monster's right is +X, pivot at the bottom centre, 1 unit = 1 stud. After import, turn 180° like the other Blender models.
- **Start from the `.blend`, not the GLB.** It has vertex groups on every vertex (1-2 influences) and a starter skeleton with matching bone names. The GLB has no rig.
- **Golem:** each stone is rigid on one bone. Only the `Core` object bends, with loops at every joint. Both golems use the same bones, so one set of animations fits both.
- **Thornling, brute:** each limb is one loft with rings across the joints. Vines wound around a limb follow the same weights. `Jaw` is a separate shape.
- The bend test (`monster_bend_test.py`) raises an arm, bends the knees and opens the jaw.

## For the Studio import

- Objects per GLB: golems `Body`, `Core`, `Eyes` (+ `Crystals` on the veteran); thornling and brute `Body`, `Glow` (eyes and sap).
- All objects of a monster share one texture set. The small glowing objects can be Neon. Try the glow map for the runes and veins before making a whole `Core` Neon.
- `blight_brute` has `Asset = "blight_thornling"`, `AssetScale = 1.5` and `AssetTint` in `Data/Monsters`. Once `Assets.Monsters.blight_brute` exists these are not used: `MonsterService` applies the scale and tint only to a borrowed model.
- `moss_golem` is level 12-12, so the veteran model never appears on it by itself; `heartbound_golem` uses it through `Asset`.

## Rebuild

`MONSTER_BLEND=<out.blend> tools/blender/run_one.sh --background --factory-startup --python tools/blender/<script> -- [variant] <out.glb> [texture size]`

- Export refuses to overwrite a GLB unless `MONSTER_OVERWRITE=1`. Textures go to `models/monsters-tex` unless `MONSTER_TEXDIR` is set (they are overwritten).
- `MONSTER_CLAY=<path prefix>` renders a quick unpainted shape check instead of baking.
- **Gotchas found:** Blender's `smart_project` packs each object separately, and its bake margin paints over other objects' islands. `monster_lib` packs all objects together and pads the edges itself. Cycles on the GPU (Metal) hung for 10+ minutes on this Mac, so baking is on the CPU.

- **Known bug in the rune paint:** the mask in `rune_mask` has the wrong sign, so the runes also show on the back of their stones. It looks deliberate, so it was left; fixing it means a new bake.

## State and next steps

- **Done:** all four models, final textures, renders, source files, bend test (no torn joints).
- **Weak:**
  - The thornling is small and thin, so from 30 studs it reads by its pale thorns and green chest, not by its body. It is the first one to check on a real phone; a stronger glow is the cheap fix.
  - Dead leaves on the thornling and brute look a little like glass shards up close.
  - The golem's two mushrooms are the cutest thing on it. They are easy to drop (`cap` in the script).
  - The golem is wide (8.2) next to its 6-wide hitbox, the brute 4.5 next to 3.75.
- **Next:** rig and animate from the `.blend` files; upload and check in Studio (glow, light, size on a phone); owner's look at the renders, above all the choice of golem option B.

## Not checked

- Nothing has been seen in Roblox: lighting, the glow map, Neon parts, file size on a phone.
- The meshes have not been animated, only posed.
