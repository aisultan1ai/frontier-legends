# Session G: assets (models phase, part 2): bows and school crests

Owner of: `ServerStorage.Assets.Weapons.Bow_0` / `Bow_1`, the hall `Crest` panels / new crest models, `concepts/16-bows-crests/`, this file.
Higgsfield: project "FRONTIER LEGENDS — Visual", folder **"16 Bows + School crests"** (folder id `964d42e4-4f04-42d9-bc73-5ea6b0c4fc21`).

## Step 1: reference images (2026-12-15), approved

Model: GPT Image 2.6, 1:1, 1 credit each. Balance before: 219.86.
Style matches `concepts/15-3d/refs/`: a single object, plain light-grey background, even studio light.

| File (`concepts/16-bows-crests/`) | What it shows | Job id |
|---|---|---|
| bow-starter.png | Starter: plain polished steel, one smooth D-shaped arc, slim limbs, grey cord grip, no ornament | 5516c2ae |
| bow-iron.png | Iron: blackened iron, angular segmented limbs, riveted riser block and banded grip, spiked limb tips, silver-inlaid zigzag/diamond/ring runes | c343b62b |
| crest-sword-A-lion.png | Shield, red: heater shield, crimson enamel, gold border with rivets, roaring gold lion head | d99de2b3 |
| crest-sword-B-ram.png | Shield, red: round medallion, crimson, silver ring with gold filigree, silver-and-gold ram head with spiral horns | 7c5004f2 |
| crest-daggers-A-crescent-dagger.png | Shadows, violet: heater shield, violet enamel, silver border, silver crescent moon and one wavy curved dagger (amethyst pommel), diagonal | d054b4e6 |
| crest-daggers-B-raven-moon.png | Shadows, violet: round medallion, violet, silver filigree, gold rim, silver raven in profile perched on a crescent | 3dfe9239 |
| crest-bow-A-stag.png | Hunt, green: heater shield, emerald enamel, gold border, gold stag head, gold bow arc lying under it (no arrow) | 819d3632 |
| crest-bow-B-falcon.png | Hunt, green: round medallion, emerald, silver ring with gold filigree, diving silver-and-gold falcon inside a gold bow arc (no arrow) | e7314414 |
| crest-staff-A-crystal-rings.png | Arcane, blue: heater shield, sapphire enamel, gold border, tall rhombus crystal in a gold claw setting with soft rays, inside two rune rings (spirals and dots) | 97de1362 |
| crest-staff-B-orb-orbits.png | Arcane, blue: round medallion, sapphire, silver and gold filigree, glowing blue orb with 3 engraved gold orbit rings (armillary) | dfccd6b2 |

Rejected and not saved: the first Arcane A (job 02767678) came out with a **six-pointed star** (hexagram), which reads as religious. It was replaced by the rhombus crystal, which also echoes the Waystone ring-and-diamond symbol.

Symbol notes for the owner:
- Shadows A: the dagger has a small curved guard. It lies diagonally, so it does not read as an upright cross, but a dagger always has some guard. Shadows B (raven) has no blade at all.
- Both Shadows options use a crescent moon. In this context it reads as night/stealth, but say so if it should go.
- The round medallions have small filigree ornaments at top, bottom, left and right of the rim. They are decorative scrolls, not a cross, but they can be dropped in the 3D pass if they bother the owner.

Credits for Step 1: 11 (10 images + 1 redo); balance 219.86 -> 208.86.

## Step 2 (owner: "Все A": both bows, all four A crests)

Rodin Gen-2.5 Fast image-to-3D, PBR, 10K Triangle, 3 credits each (18 in total). Every GLB has 1 mesh, 10,000 tris and 3 embedded maps.

| GLB (`models/`) | Rodin job | Raw extents (x, y, z) in GLB units |
|---|---|---|
| bow-starter.glb | e2ffe8b2 | 0.108 × 1.832 × 0.424 (bow plane is Y-Z, riser at +Z, so the string is at -Z) |
| bow-iron.glb | 0b966910 | 0.559 × 1.814 × 0.198 (bow plane is X-Y, riser at -X, so the string is at +X) |
| crest-sword.glb | 0a6bc3d5 | 1.386 × 1.825 × 0.405 |
| crest-daggers.glb | 41b086f8 | 1.447 × 1.885 × 0.252 |
| crest-bow.glb | c7c2a29b | 1.440 × 1.818 × 0.428 |
| crest-staff.glb | d3a5df4f | 1.398 × 1.821 × 0.331 |

The old bow GLBs were renamed `bow-starter-v1.glb` / `bow-iron-v1.glb`.

Hall Crest panels (all thin in X, so each faces along X):
- HallOfTheShield.Crest (-68.8, 18.4, 188), 0.3 × 5 × 4.4, door E, faces +X
- HallOfTheArcane.Crest (-68, 19.2, 140), 0.3 × 5 × 4.4, door E, faces +X
- HallOfShadows.Crest (-31.2, 18, 139), 0.3 × 5 × 4.4, door W, faces -X
- HallOfTheHunt.Crest (-31.2, 18, 187), 0.3 × 4.4 × 4, door W, faces -X

Blocker (2026-12-15), now resolved: the first upload was refused because `models/` was not an approved upload folder. The owner added it in Assistant Settings → MCP Permissions.

### Upload (Open Cloud, user 11144651430, all moderation Approved)
Bow_0 102154351532360, Bow_1 105647360774807, crest Sword 88055112839609, crest Daggers 135958929410147, crest Bow 92138208268447, crest Staff 80236006621776. There were 6 uploads and no re-uploads.

### Bows (`ServerStorage.Assets.Weapons.Bow_0` / `Bow_1`, replaced)
- Each is a Model with one MeshPart `Mesh` (SurfaceAppearance with Color, Normal, Metalness and Roughness maps) and no PackageLink. Attributes: Kind=Weapon, AssetId=<new id>.
- The WorldPivot is identity at the origin, as on the other weapons.
- The mesh is Anchored, with CanCollide, CanTouch and CanQuery off and Massless on.
- Pivot is the grip: the centre of the riser at mid-height, found by raycasting the mesh.
  - Bow_0: riser at local z -0.209..-0.154, string at +0.190.
  - Bow_1: grip at local x 0.034..0.189, string at -0.185.
- +Y points to the top limb; +Z is the string and limb-tip side.
  - Bow_0's string was already at +Z, so no turn.
  - Bow_1 was turned +90° about Y.
- Lengths are 4.4 and 4.6 (mesh Y). Sizes: Bow_0 0.26 × 4.4 × 1.02, Bow_1 1.42 × 4.6 × 0.50.
- One difference from v1: the old meshes had the pivot at the bounding-box centre, which is between the riser and the string. The new ones follow the contract (pivot = grip), so the bow now sits about 0.4 studs further toward the archer than before.

### Crests
- A `CrestPlaque` Model in each hall (see `docs/ASSETS.md`). It is mounted on the outer face of the `Crest` panel, faces out of the door, and is 4.6 tall (4.0 on Hunt).
- The coloured Crest panels stay as backing boards, the same colour as the school banners.
- **Map fix:** the Shadows roof (x -32..2) and the Hunt roof (x -33..3) overhang the door gable. That left the old panels partly (Shadows) or fully (Hunt) inside the roof, so they could not be seen.
  - Shadows panel moved from (-31.2, 18, 139) to (-32.15, 22.6, 139).
  - Hunt panel moved from (-31.2, 18, 187) to (-33.15, 18.6, 187).
  - Both now sit on the roof's outer gable triangle, above the eave. Every other property of the panels is unchanged.
- Checked with `screen_capture` from the street in front of all 4 doors: the lion, crystal, crescent and stag all read clearly with their textures.

### Play check
- A temporary server Script patched the equipped weapon definition in memory only: no player data was changed. It set the definition to Bow tier 0, then tier 1, and called `CharacterService:RefreshGear`.
- Result for each tier: 1 `WeaponBow` model built from the asset mesh, unanchored, welded to the left hand. The pivot is at the left-hand grip (offset from the hand about -0.2, 0, 0). The pivot's +Z points toward the archer's back (dot 0.74, the 50° carry tilt). Measured lengths 4.41 and 4.62.
- Screenshots of both bows in hand looked right.
- The sword was restored (WeaponSword + WeaponShield), and the test script and attributes were removed.
- Console: only "[FRONTIER] Greenhaven server started with 15 services". There were no errors and no "Weapon asset … is missing".
- Place saved as **v20**. It was not published.

### Credits
- 11 for the images and 18 for Rodin: **29 in total** (balance 219.86 → 190.86).

### Follow-ups (not done, outside this task)
- The weapon names in `src/shared/Data/Weapons.luau` still say "Oak Bow" (tier 1) and "Silkwood Bow" (tier 2). The CharacterService LOOKS comments also mention wood. That clashes with the new dark-iron bow and the no-wood rule. It is a shared-data change for the coordinator.
- The "Hall of the Hunt" name board (y 14.3) is half hidden behind the porch roof. This was already the case before this session.
- The SchoolGarden obelisk still has 4 small flat Crest_* panels. They could get small copies of the plaques later.

---

# Task 2: Elemental tier (tier 3) weapon models

Owner of: the 10 `ServerStorage.Assets.Weapons.*_3_Frost` / `*_3_Inferno` models (Step 2), `concepts/17-elemental/`, this section.
Higgsfield folder **"17 Elemental tier"** (`0ea6fb55-a865-4575-b61d-5d9c6f7935e8`). Contract: CONTRACTS "Slice 5c" (`Asset` / `ShieldAsset` fields).

## Step 1: reference images (2026-12-15), approved

GPT Image 2.6, 1:1, 1 credit each, same studio style as `concepts/15-3d/refs/`. Balance before: 190.86.

| File (`concepts/17-elemental/`) | What it shows | Job id |
|---|---|---|
| sword-frost.png | Ice-crystal blade in a frosted-silver frame; crescent-horn claw guard curving up (no straight bar), ice crystal at the guard centre | b8f2c502 |
| sword-inferno.png | Wavy flame-edged gunmetal blade with glowing lava cracks; gold crescent-horn guard curving up, amber gem; black-and-gold grip | f325c7f1 |
| shield-frost.png | Frosted-silver kite shield, ice-crystal inlays, central crystal in a ring | dcef8add |
| shield-inferno.png | Dark steel with lava cracks, gold rim, gold sunburst (16 rays) round an ember gem | 49660c07 |
| dagger-frost.png | Curved ice blade, silver crescent claw guard, small snowflake etched on the blade | 2902bb7a |
| dagger-inferno.png | Serrated lava-crack blade, gold crescent guard, ember gems | 95349371 |
| bow-frost.png | Frosted-silver recurve, translucent ice limbs with frost etching, ice-crystal tips, sapphire-like crystal on the riser, glowing blue string | e3e0e37f |
| bow-inferno.png | Dark cracked steel recurve with lava veins, gold claw ornaments and hooked gold tips, ember gem on the riser, glowing orange string | 55ddbdb8 |
| staff-frost.png | Silver shaft wrapped in an ice spiral, crown of ice crystals held by silver crescent claws, crystal-tipped foot | 89444e9d |
| staff-inferno.png | Dark lava-veined shaft with gold spiral and bands, molten fire orb held by gold-and-steel horns, gold spear-point foot | 7ee31ff8 |

Rejected: the first Inferno sword prompt (job 6b1f6703) was blocked by Higgsfield's safety filter as a false positive. It was retried with milder wording (f325c7f1). No charge for the blocked one.

Symbol notes for the owner:
- Sword guards on both are crescent horns curving upward with a V-shaped centre, the same as the approved Royal approach, not a straight bar. Seen from the front there is still a horizontal spread at the guard (every sword has one).
- Shield Frost has a vertical row of crystals above and below the central ring. It is not a cross (no horizontal arm), but it is the closest thing in the set.
- Dagger Inferno has a small fleur-like ornament on the grip; minor, Rodin will likely soften it.
- No wood or leaves anywhere; the Frost bow's limbs are ice, the Inferno bow's are steel.

Credits for Step 1: **10** (balance 190.86 → 180.86).

## Step 2 (owner: "Да, утверждаем, переделывать не надо": all 10 refs as they are)

Rodin Gen-2.5 Fast, PBR, 10K Triangle, 3 credits each (30). Every model came back on the first try.

| Asset | Rodin job | GLB (`models/`) | Roblox asset id | Size in place (x, y, z) |
|---|---|---|---|---|
| Sword_3_Frost | 9145830e | elemental-sword-frost.glb | 121556729111197 | 1.28 × 4.90 × 0.38 |
| Sword_3_Inferno | 59074c5f | elemental-sword-inferno.glb | 116086737574120 | 1.31 × 4.90 × 0.25 |
| Shield_3_Frost | 0fdec8b0 | elemental-shield-frost.glb | 77102441002965 | 2.08 × 2.90 × 0.49 |
| Shield_3_Inferno | 1cead814 | elemental-shield-inferno.glb | 98847418318978 | 2.11 × 2.90 × 0.43 |
| Daggers_3_Frost | 18d924ed | elemental-dagger-frost.glb | 119398604466230 | 0.54 × 2.30 × 0.20 |
| Daggers_3_Inferno | 74ae8d6d | elemental-dagger-inferno.glb | 72339293386732 | 0.55 × 2.30 × 0.24 |
| Bow_3_Frost | 8da16537 | elemental-bow-frost.glb | 101987048083919 | 1.51 × 5.00 × 0.34 |
| Bow_3_Inferno | f70f0314 | elemental-bow-inferno.glb | 135553705143601 | 1.71 × 5.00 × 0.53 |
| Staff_3_Frost | 887af334 | elemental-staff-frost.glb | 94674315560774 | 1.58 × 6.50 × 0.79 |
| Staff_3_Inferno | 513f291d | elemental-staff-inferno.glb | 135841306603297 | 1.49 × 6.50 × 0.74 |

All 10 uploads were moderation Approved. Open Cloud replaced the description of Daggers_3_Inferno with "###"; this is cosmetic only.

### Normalizing
- Each raw mesh came in long along mesh-local Y, wide along X and thin along Z. The orientation was read from raycast width profiles plus screenshots.
- **Swords:** the tip was at mesh -Y, so they were flipped. The wide axis X became +Z. The grip is the middle of the hilt between the guard top and the pommel (mesh y 0.71 for Frost, 0.735 for Inferno).
- **Daggers:** the tip was already at +Y. X became +Z. The grip is at mesh y -0.445.
- **Bows:** the string was at mesh -X, so -X became +Z (string side). The pivot is at the riser centre (mesh x 0.139 for Frost, 0.175 for Inferno; y 0).
- **Staffs:** the head was already at +Y. X became +Z. The pivot is at 30% from the foot, as on Staff_0..2.
- **Shields:**
  - Screenshots showed the emblem on mesh -Z and the straps on +Z.
  - Each shield was turned 180° about Y, the same as Shield_0..2, so the emblem is now at pivot +Z.
  - The pivot is on the front face: the mesh centre sits at z = -depth/2, matching Shield_2. This is the coordinator's instruction (CharacterService `AssetFrontIsPlusZ = true`).
  - A side-by-side screenshot of Shield_2, Frost and Inferno, all from +Z, shows all three emblems.
- Every model: one MeshPart `Mesh` with a SurfaceAppearance and no PackageLink. Anchored; CanCollide, CanTouch and CanQuery off; Massless on. WorldPivot is identity. Attributes: Kind (Weapon or Shield) and AssetId.

### Play check
- A temporary server Script used `InventoryService:CreateItem` to create the 8 `wpn_*_frost/_inferno` items. The client fired `Net.send("Equip", guid, "Primary")` for each in turn.
- A watcher script recorded what CharacterService built. All 12 models built from the new meshes: sword plus shield ×2, 2 daggers ×2, bow ×2 and staff ×2.
  - Each was unanchored and welded.
  - The pivot was at the hand, within 0.1 stud (bow 0.23–0.27 to the outside of the left hand, the same as Bow_0/1; Inferno staff 0.3 in front of the hand).
  - Lengths were 4.9, 2.3, 5.0 and 6.5.
  - The shield front pointed away from the left arm: dot with the arm's outward direction 0.94 (Frost) and 0.92 (Inferno).
- Screenshots:
  - from the left side, the Frost sword and shield, with the crystal emblem facing out;
  - the Inferno bow in the left hand, string toward the back.
- Cleanup:
  - the original weapon (itm_80c1b325) was re-equipped, and the 8 test items were removed with `RemoveItem`;
  - the temporary scripts and workspace attributes were deleted.
- Console: only "[FRONTIER] Greenhaven server started with 15 services". There were no "Weapon asset … is missing" warnings.
- Place saved as **v23**. It was not published.

### Credits
- 10 for the images and 30 for Rodin: **40 in total** (balance 190.86 → 150.86).

## Extra: meadow_rabbit 1.5x (coordinator request, owner: rabbits too small)
- The repo's `Look.Size` went from 1.6 to 2.4 (coordinator; not loaded by me).
- `ServerStorage.Assets.Monsters.meadow_rabbit` is **baked** 1.5x bigger: Mesh.Size × 1.5 and its offset from the pivot × 1.5. Model scale stays **1.0**.
  - This was deliberate instead of `Model:ScaleTo(1.5)`. MonsterService calls `visual:ScaleTo(scale)` with an absolute level scale (MonsterService.luau:425), which would reset a template scale of 1.5 back to the old size on spawn.
- New extents: 1.03 × 2.40 × 2.33. The longest side is 2.4, so it fits the `Look.Size` box at scale 1. The pivot is still the bottom centre at the origin, with LookVector -Z.
- There is no `meadow_rabbit_veteran` asset, so there was nothing else to scale.
- Place saved as **v24**.

---

# Task 3: skill icons (16, one per skill in `src/shared/Data/Skills.luau`)

Higgsfield folder **"19 Skill icons"** (`59bb9102-ad45-428c-a75a-8ce728874803`). Files are in `concepts/19-skill-icons/<skillId>.png`; `_contact-sheet.png` shows all 16 in a 4×4 grid.

Style:
- Follows the C-elegant HUD: one bold glowing emblem on a dark charcoal background with a school-colour glow, inside a thin gold beveled frame.
- There was no earlier skill-icon concept; `11-icons/` only has materials.
- Checked readable at 48 px with a downscaled sheet.
- If SkillSlot already draws its own frame, the baked gold frame can be cropped about 4% per side in Step 2.

## Step 1 (2026-12-15), waiting for owner approval
GPT Image 2.6, 1:1, 1 credit each.

| Skill id | Icon | Job id |
|---|---|---|
| sword_heavy_slash | steel blade slashing diagonally, crimson crescent trail (hilt cropped out, so no cross) | c45fe0d9 |
| sword_shield_charge | red heater shield rushing right, speed streaks, impact burst | 44aa080f |
| sword_counter_strike | round steel shield struck, red rebound arrow curving around it | e5e3e81d |
| sword_defensive_stance | steel kite shield inside a red hex-pattern dome barrier | 75d6e224 |
| daggers_quick_strike | three violet claw-like slashes plus a curved dagger | ae985c9a |
| daggers_shadow_dash | hooded figure dashing right with violet rim light and afterimages (v2) | 527fa41d |
| daggers_backstab | dagger driven into a hooded figure's back from behind, violet crit flash (v2) | 8b24795e |
| daggers_smoke_escape | swirling violet smoke with a fading hooded figure | 22f6bc5f |
| bow_piercing_shot | steel arrow through three green rings | 51bf225d |
| bow_hunters_mark | arrowhead pointing down into a green ring sigil (no crosshair) | 653938e2 |
| bow_multi_shot | five arrows fanned upward, green trails | d74480d7 |
| bow_explosive_arrow | arrow with a fiery burst at the tip, green trail | f7e8859f |
| staff_fireball | fireball inside a blue arcane ring | a03831dc |
| staff_ice_spear | ice-crystal spear with frost trail | f5fe714c |
| staff_mending_light | healing light orb above open palms (no plus or medical sign) | 82f2e454 |
| staff_lightning_burst | blue orb chaining lightning to three small orbs | e519cd34 |

Redone (v1 kept in `rejected/`):
- daggers_backstab v1 (f3225e86) was an upright dagger with a crossguard over a starburst, which read as a cross.
- daggers_shadow_dash v1 (ea6fc9f2) was too dark to read at 48 px.

Passives (sword_bulwark and so on) are not in this set: the task covered the 16 slot skills.

Credits: **18** (16 + 2 redos), balance 150.86 → 132.86.

## Task 3, Step 2: skill icon upload (DONE 2026-12-15)
- The owner approved the folder and all 16 uploaded as assetType Image; moderation approved them all. The id table is in ASSETS.md (Skill icons).

Original notes, kept for history:
- 16 cropped 512×512 PNGs are ready in `concepts/19-skill-icons/upload/<skillId>.png`, frame removed and checked on a contact sheet.
- The upload was refused because this folder is not an approved upload dir.
- Waiting for the owner to add `/Users/aisultanaikyn/Desktop/frontier-legends/concepts/19-skill-icons/upload` in Studio → Assistant Settings → MCP Permissions.
- After that: upload as assetType Image and add the table to ASSETS.md (skill id → image id).

## Task 4: environment models for H (2026-12-15), place v27
Refs are in `concepts/20-environment-props/` (10 GPT Image refs, 10 credits) and the Higgsfield folder "20 Environment props (H)".
Rodin Gen-2.5 Fast, PBR, 10 × 3 = 30 credits. Total: 40 credits. Balance is now 92.86.

| Asset | Rodin job | Faces | Roblox id |
|---|---|---|---|
| Monsters/training_dummy | 3e5553c1 | 4K | 113121975787181 |
| Environment/ArcheryTarget | 084db5ce | 4K | 103177977354035 |
| Environment/HayBale | 94455a93 | 2K | 113708421612539 |
| Environment/WeaponRack | b07238ac | 4K | 100753693644930 |
| Environment/OakA | e08d2c8a | 8K | 112918101129078 |
| Environment/OakB | 1dd48042 | 8K | 129531352312714 |
| Environment/BoulderA, BoulderB, BoulderC | 2355d7ac | 2K | 86668785009777 (one mesh) |
| Environment/HealingHerb | dc8827a4 | 2K | 85048749554648 |
| Environment/Lupin | 18b0b4c8 | 2K | 107622933461819 |
| Environment/Daisy | 66d52376 | 2K | 94535556933497 |

How they were normalized:
- Each model is a fresh Model holding a MeshPart `Mesh`, with only the SurfaceAppearance kept.
- The meshes came in upright: mesh Y is up, and the image front is at -Z.
- Pivot at the bottom centre, so the bbox bottom is at y = 0. Front at -Z. Anchored.
- Sizes and collision are in the ASSETS.md table.
- The oaks' mesh was shifted so the trunk sits on the pivot. The mesh is non-collidable; an invisible cylinder `TrunkCollider` handles collision, so players don't snag on the canopy or roots.
- The herb's "emissive petals" are not done: SurfaceAppearance has no emissive map from Rodin. H can add a PointLight or a Glow attachment if needed.
- Check: every model and the dummy were placed in a test lineup (since deleted). Textures load, fronts are correct, bottoms are at 0. No PackageLink. Staging is deleted.

- Rename (H's request): OakA, OakB, BoulderA/B/C, HealingHerb. The rename is done in Studio (in ServerStorage); I left saving it to H, who is editing the map.
- H confirmed (2026-12-15): the models and renames are placed on the map and saved as place v29.
  - H changed only placed copies: the rack mesh is non-collidable (the tagged Rack part keeps the collision), the herb glow is a PointLight plus sparkles, the oak canopies are tinted 196,206,176, and daisies and lupins are scaled 1.3–2×.
  - The assets in ServerStorage are unchanged.

## Task 5: Ancient Ruins dungeon, Step 1 references (2026-12-15), waiting for the owner's pick
Files are in `concepts/20-ruins/`, with `_contact-sheet.png`. Higgsfield folder: "21 Ancient Ruins dungeon" (bc15405f-…). Model: GPT Image, 1:1.
Cost: 6 credits. Balance 92.86 → 86.86.

| # | File | Job | Notes |
|---|---|---|---|
| 1 | ruin-skeleton-A-round.png | 2b6432ae | Bare skeleton with a round bronze shield (spiral emblem) and a jagged short sword. Bone-white, teal eyes. |
| 2 | ruin-skeleton-B-kite.png | 66740964 | Kite shield in verdigris with one horizontal band; leaf-bladed sword, cloak, simple helmet. |
| 3 | ruin-skeleton-veteran.png | 020dd870 | Darker bronze: crested helmet, breastplate, teal runes on the forearm, round shield with a boss. |
| 4 | ruin-warden-A-mace.png | cea27624 | Bulky stone-and-bronze golem with a mace on its shoulder and a rectangular tower shield braced forward (Shield Slam / Rush). |
| 5 | ruin-warden-B-greatsword.png | 8c9f7ae1 | Taller revenant with a crested helm, teal tabard, and a greatsword dragged low (Whirlwind). The crossguard is a disc. Tall oval shield. |
| 6 | ruins-chest.png | 73e6c85f | Stone chest with bronze bands, a round bronze lock, teal runes and glow under the lid. |

Checks:
- No gore, nothing religious. The emblems are a spiral, rings and angular meander runes.
- Caveat: Warden B's shield has a ring with four short tabs (meander) and a vertical rib. From a distance it could faintly read as a cross. If B is picked, it's safer to regenerate the shield emblem first (1 credit).
- 3D note: in Rodin, a monster is one mesh, so its shield and weapon are fused to the body. That's fine for gameplay (block from the front = the shield is on -Z).

## Task 5, Step 2: Ruins 3D (2026-12-15), Greenhaven place v31
The owner picked: skeleton B, veteran #3, Warden A, the chest as it is.
Rodin Gen-2.5 Fast, PBR. Jobs: skeleton f9a23388 (8K), veteran 050f81e2 (8K), warden 18673669 (8K), chest 2a0bd240 (4K).
Cost: 4 × 3 = 12 credits; balance 86.86 → 74.86. Ruins total (refs + 3D): 18.
- Ids and sizes are in ASSETS.md. Monsters were scaled to Look.Size.Y; the pivot sits on the foot-contact centroid (raycast slice), and the face is at -Z (checked against the shields from the front).
- Chest gotcha: setting PrimaryPart moves the pivot to the part's centre. Fixed with `mesh.PivotOffset = CFrame.new(0, -Size.Y/2, 0)`.
- Screenshots next to an R15 rig: in the side-session notes folder, `G-ruins-screens/`.
- Open question: on the 3D model, Warden A's shield emblem (a circle on top of a vertical stem with a short crossbar) can read like an ankh or keyhole. Waiting for the coordinator and owner.

## Task 6: Warden emblem redo + dungeon props, Step A (2026-12-15)
Owner approved ("Да, так и делаем"). Budget about 37, ask past 42.
- **Warden v2:** an edit of the approved Warden A ref (job cea27624). Only the emblem changed: concentric rings with rune ticks on the shield, and a plain ring on the chest. Ref job 3d99b897 (`concepts/20-ruins/ruin-warden-A2-emblem.png`), Rodin job 1dd683c4 (8K), asset id 71627645221984.
  - It replaces `Monsters.ruin_warden` at the same height (10), pivot on the foot centroid, -Z front. New size 9.28 × 10 × 5.56.
  - Cost: 4 credits.
- **Prop refs:** `concepts/20-ruins/props/01..09` plus `_contact-sheet.png`. 9 credits.

| # | File | Job | Notes |
|---|---|---|---|
| 1 | 01-column.png | 3d067aa2 | Fluted limestone column, bronze collar, moss at the base |
| 2 | 02-column-broken.png | 353153c4 | Edit of #1, snapped top |
| 3 | 03-column-drum.png | 12b49a8b | Edit of #1, lying drum |
| 4 | 04-arch.png | d7b391d2 | Two piers plus a round arch (no T or Π silhouette), teal angular runes on the voussoirs |
| 5 | 05-gate-slab.png | 40e19511 | Vertical grooves plus a bronze rune ring; no horizontals or grid. Image is 1.55:1; it gets scaled to 16 × 14 × 1.5 |
| 6 | 06-brazier.png | 3b8ef3ac | Stone bowl with a bronze rim on a stepped pedestal, coals, no fire |
| 7 | 07-torch-sconce.png | 94f9828f | Iron plate with an S-arm and an unlit torch |
| 8 | 08-rubble.png | 326830d2 | Rubble mound. Plan: L and S from one mesh (scale and rotation, like the boulders), saving 4 credits |
| 9 | 09-plinth.png | c7ff466d | Dark stone slab with a meander border, concentric rings, bronze corners |

Step B plan: 9 Rodin runs = 27 credits. Total for the task: 4 + 9 + 27 = 40 (under the 42 cap).
Proposed names in `Assets.Environment`: RuinColumn, RuinColumnBroken, RuinColumnDrum, RuinArch, RuinGateSlab, RuinBrazier, RuinTorchSconce, RuinRubbleL, RuinRubbleS, RuinPlinth (H can rename).

## Task 6 Step B: Ruins props 3D (2026-12-15)
Owner: "Да, запускай 3D". All 9 refs approved; the small rubble from the same mesh is OK.

| Asset | Rodin job | Quality |
|---|---|---|
| column | 6ecfe803 | 4K |
| broken column | 790638bd | 4K |
| drum | c007d025 | 2K |
| arch | 440a8775 | 8K |
| gate slab | 07cd8958 | 2K |
| brazier | 92939c60 | 2K |
| sconce | 0effbf73 | 2K |
| rubble | dae9ca9f | 2K |
| plinth | 4458bba9 | 2K |

- 27 credits; the task total is 40, and the balance is 34.86.
- Uploaded, normalized into `Assets.Environment`, saved Greenhaven **v34**. Ids and sizes are in ASSETS.md.
- Non-uniform scale is used to hit H's boxes where it doesn't distort: columns, drum, arch, slab. The brazier, plinth and rubble get a compromise size; the sconce is scaled uniformly.
- **Gate slab failed in Rodin:** only the ring was rebuilt (the grey slab merged with the grey background). It's a placeholder built from parts plus the Rodin ring. A proper redo would be one ref edit (contrasting background, slight 3/4 angle) plus Rodin = 4 credits, for a total of 44, over the 42 cap, so I asked the coordinator.
- Arch: the mesh is non-collidable, with 3 invisible colliders (the same approach as the oak trunks).
- Screens are in the notes folder `G-ruins-screens/`: props-all-vs-player, props-small, arch-vs-16x14, gate-slab-placeholder.
- **Refit to H's blockout spec** (H → G, after v34): the drum lies along X, brazier 3 × 4.5 × 3, sconce 1 × 2.5 × 1.2, rubble 8 × 3 × 8 and 5 × 2 × 5 (both non-collidable), plinth 7 × 3 × 3.5, slab 14.6 tall.
  - Arch is 22 tall and 8 deep. Its inner opening was measured from an orthographic screenshot with 1-stud ticks: 12.6 between the pier shafts at width 24. So X is scaled ×1.27 to make the opening 16, giving an outer width of 30.6.
  - New arch colliders: piers outside ±8 up to 14.5, lintel from 14.5 to 22.
  - Raycasts against the arch's collision geometry gave wrong numbers; Default decomposition is coarse. Use the screenshot instead.
  - Saved v35.
- **Gate slab:** replaced by the coordinator with a Blender mesh in v36 (asset 101603414725245; ring Rodin 124230844341457). ASSETS.md row updated.

## Task 7 — NPC looks, Step 1 (options only; free; no save)

**NPCs (Greenhaven, Workspace.Map):** npc_smith_borin Borin (-176,7,326) · npc_hunter_kael Kael (60,6,-85) · npc_miner_greta Greta (-133,6,-175) · npc_merchant_lina Lina (-160,7,205) · trainer_sword Ser Bastian (-94,7,188) · trainer_bow Ilsa (-5,7,190) · trainer_staff Magister Orrin (-92,7,140) · npc_captain_aldric Captain Aldric (-246,6,89) · npc_elder_maren Elder Maren (-248,6,208) · npc_innkeeper_tom Tom (-175,7,278) · trainer_daggers Nyx (-4,7,139) · npc_guildmaster_rhea Rhea (-305,7,219).
- **Placeholders:** each is a Model `NPC_<Name>` (PrimaryPart = Torso) made of anchored, collidable parts (legs, torso, arms, head), plus a SignPost and a NameSign with 2 SurfaceGuis.

**Sheets:** `concepts/21-npc-looks/npc-looks-sheet.png` (grid) plus one file per NPC, `<npcid>.png`. A is on the left, B on the right.
- **Build method:** HumanoidDescription → CreateHumanoidModelFromDescription (R15), using only catalog items that are free or made by Roblox.
- **Cleanup:** the preview was built at y=3000 and then removed. Not saved.

**Result: weak.** Free or Roblox-made medieval clothing barely exists in the catalog.
- Layered clothing is modern: leather jackets, sweaters, cargo pants, skirts, puffer coats.
- Armour bundles render as white blocky bodies.
- Classic shirts and pants all cost at least 5 R$.
- What the rigs show: bare chests under jackets, block legs and toy-like silhouettes, far from the concepts in `04-npc`.

**Items to avoid:**
- Hair 7548992599 (anime, headband).
- Apron 124673744533977 (Korean text).
- Apron 98193613455625 (brand).
- Shirt 323172403 (another game's logo, "Miner's Haven").
- Shoulder 158066350 (marshmallows on spikes).
- Classic armour suit 13820632337 (bare chest and a chain).
- Henry II set 13734108312 and related items: shiny gold.
- Forest elf hair 7209155528 (spiky, anime).

**Code constraints when a placeholder becomes a real rig** (`QuestService` rootPart/isNear/setupPrompt, `NpcMarkers` adorneeOf/topOffset):
1. Put CollectionService tag `NPC` and string attribute `NpcId` (a key of `Data/Npcs`) on **one** BasePart of the Model. This is the Torso today; the rig should use HumanoidRootPart and set it as PrimaryPart. QuestService takes the tagged part itself, or for a Model its PrimaryPart and then its first BasePart.
2. QuestService adds the ProximityPrompt `NpcPrompt` (attributes Interaction="Npc" and NpcId) to that root part. Don't add one yourself.
3. `isNear` measures distance to that root part, and the part must be a descendant of workspace.
4. NpcMarkers attaches to HumanoidRootPart, then PrimaryPart, then the first BasePart. The marker sits at the bounding box top + 0.6, so tall hats, capes and wings raise it.
5. Keep every part anchored. Keep the position and facing of the current Model pivot.
6. The Shop and Forge prompts are on separate tagged parts (GeneralStore.Ledger with ShopId=general, Forge.Anvil). They don't depend on the NPC rig.
7. SignPost and NameSign are decoration only. Keeping or removing them is a design choice; no code reads them.

## Task 8 — NPC looks, Step 2a (option b: custom classic Shirt/Pants), DONE, waiting for owner approval
- **Templates:** 24 PNGs (585×559) in `concepts/21-npc-looks/upload/<npcid>_{shirt,pants}.png`. No crosses, religious symbols or text. Generator: `concepts/21-npc-looks/src/` (`paint.py` deterministic op painter, `designs.py` 12 designs, `build.py`, `paint.luau` Luau twin, `make_sheet.py`).
- **Sheet:** `concepts/21-npc-looks/custom-sheet.png`, Studio rig screenshots (back and front) plus shirt and pants thumbnails for all 12.
- **Preview method (local only, no upload):**
  - Op strings are compressed with raw deflate and base64 (about 25 KB for all 24) and pasted into execute_luau.
  - Luau inflates and paints them into EditableImages, and the checksums match the Python PNGs exactly for all 24.
  - The images show on R6 rigs through one SurfaceGui per face, with ImageRectOffset/Size and pants under shirt on the torso.
- **What does not work:**
  - Shirt.ShirtTemplateContent with an EditableImage renders bare.
  - R15 MeshPart UVs differ from the template.
  - Localhost HTTP is blocked by the allowlist (left unchanged).
  - Layered (WrapLayer) hair and beards are sized for R15 heads, so they sink into the R6 head.
- **Accessories:** classic (non-layered) items, built on an R15 rig, then unwelded and placed onto the R6 attachments:

  | NPC | Accessories |
  |---|---|
  | Aldric | hair 376548738, beard 158066137, green cloak 102949999825319 |
  | Maren | hood 617605556 |
  | Rhea | bun 62724852 |
  | Borin | hair 77800029, beard 461491285 |
  | Lina | braids 2956239660, scarf 99860652 (the elf "backpack" 5997220564 is a toy elf doll, so dropped) |
  | Tom | 376548738, 158066137 |
  | Kael | hood 102623080, beard, quiver 4510444386 |
  | Greta | miner hat 38971581, hair 376527350, bag 4645928612 |
  | Bastian | hair 63690008, red cape 139580858416499 |
  | Nyx | ninja mask 1309911, purple cape 346678359 |
  | Ilsa | braids 2956239660, green cloak |
  | Orrin | Old Man Hair 12864800, wizard beard 461493477, wizard hat 3612251915 |

- **For Step 2b:** use R15 rigs with real Shirt/Pants (asset ids after upload), so layered hair also works natively there. The upload needs the owner's OK on the sheet and the folder `concepts/21-npc-looks/upload` added to the approved upload folders.
- **Studio state:** `_G_NpcPreview`, the EditableImages and the `_G` helpers are removed. Studio is clean and NOT saved.

## Task 9 — Forest Guardian + Whispering Forest refs (2026-12-15), waiting for owner approval
- **Refs:** `concepts/22-forest-guardian/`: `forest-guardian.png`, `elder-tree.png`, `fern-clump.png`, `withered-heartwood.png`, plus `_contact-sheet.png` (2×2).
- **Higgsfield:** folder "22 Whispering Forest + Forest Guardian" (`07a2520c-4ac0-4f96-aaf4-ff94e43f2513`), model gpt_image_2_6. Jobs: a67061a7 (guardian), 2c71e01e (elder), 7b1e9a8b (fern), 21a96d38 (heartwood).
- **Runes:** spirals, rings and chevrons only, with no crosses (checked).
- **Credits:** 4 spent; balance about 30.9.
- **Rodin:** not started. About 3 credits for the Guardian, plus about 3 each for the 3 forest props, only after owner approval.
- **Heartwood caveat:** Rodin returns one mesh, so the glow core will be a separate Neon part in Studio. The leaf crown will be either a separate Rodin model or a reused OakB canopy.

## Task 8 Step 2b + Task 9 Step 2 (owner approved both), DONE, Greenhaven place v41
- **X fix (no-cross rule):**
  - Borin's and Greta's back apron straps were crossed in an X. They are now two vertical straps (the front straps already ran straight up to the shoulders).
  - Lina's and Ilsa's X lacing is now V lacing.
  - Kael and Rhea each have a single diagonal strap that crosses a vertical seam. That's not an X of straps, so it was left as is.
  - `custom-sheet.png` predates the fix. The upload PNGs are the fixed ones.
- **Upload:** all 24 PNGs went up through Open Cloud as Image assets, and all 24 passed moderation. Ids are in `docs/ASSETS.md` → NPC clothing.
- **NPC rigs (12):**
  - Each placeholder Model (the block man) was replaced in place with an R15 rig built by `Players:CreateHumanoidModelFromDescription`. Each rig has a skin colour, classic accessories (table in Task 8) and `Shirt`/`Pants` set to the uploaded ids.
  - Each rig keeps the same Model name and parent and the placeholder's XZ position and facing, with its feet on the placeholder's leg bottom.
  - `SignPost`/`NameSign` moved over to the rig, and all Model attributes and tags were copied.
  - Constraints:
    - Tag `NPC` and attribute `NpcId` are on HumanoidRootPart, which is also the PrimaryPart; the old Torso tag is gone.
    - Every part is anchored. Rig scripts were removed (Animate etc.).
    - Humanoid name and health display are off, because NameSign does that job.
    - No NpcPrompt was added.
  - Play check: QuestService attached `NpcPrompt` to all 12 HRPs (plus HeartSeed), and the console shows no errors.
  - `HeartShrine/HeartSeed` (npc_heartwood) is H's placeholder and was left alone.
  - **Idle animation skipped:** it would need a script in the place (sessions don't load code) and unanchored limbs (which breaks constraint 5). The cheap route is in code: client-side, play an idle AnimationTrack through an Animator on each NPC's Humanoid. That works on anchored rigs because Motor6D Transform still animates. That's a task for the client session if wanted.
- **Forest models:**
  - Rodin, 12 credits: the Guardian, ElderTree and Heartwood at 8K, the fern at 2K.
  - Uploaded as Model assets, then normalized into `ServerStorage.Assets` (sizes and parts in `docs/ASSETS.md`).
  - The Guardian's `Core` and the Heartwood's `GlowCore` and `LeafCrown` are separate parts.
- **Screens:** before/after pictures are in the shared notes folder `G-npc-screens/`.
- **Save:** Greenhaven v41. H was pinged first and had no saves planned. Temp folders `_G_View` and `_G_Stage` were deleted before saving. Not published.

## Task 10 — Main quests 7-12 assets, step 1 (previews only, 2026-12-16); nothing uploaded or placed, Studio not touched
**1. Blender props (0 credits).** Built with the forest pipeline (`tools/blender/_forest_lib.py`, checked with `_forest_verify.py`).
- **Paths:** scripts in `tools/blender/nest_*.py` and `ruin_rune_tablet.py`; GLBs in `models/quests/`; previews in `concepts/24-main-quests/props/` (`props-sheet.png` plus `previews/`).
- **Convention:** pivot at the bottom centre, front Blender +Y (becomes -Z), colours baked as sRGB in COLOR_0. The Blender renders look washed out; that is expected.

| Model (planned name) | GLB | Size W×H×D | Tris | Notes |
|---|---|---|---|---|
| NestEggSacsL | nest_egg_sacs_l.glb | 4.0 × 3.2 × 4.0 | 3788 | 7 sacs on a silk mat, silk strands draped down each sac. Separate `Glow` object: amber embryo spots, which can be made faint neon. |
| NestEggSacsS | nest_egg_sacs_s.glb | 2.2 × 1.6 × 2.2 | 1566 | 3 sacs |
| NestWebWall | nest_web_wall.glb | 8.0 × 7.0 × 1.4 | 7564 | Sagging silk curtain. The back is flat against the wall. Ragged holes and silk ropes run across it, all roughly parallel; threads hang from it. Use Transparency about 0.2. |
| NestWebCorner | nest_web_corner.glb | 6.0 × 6.1 × 3.8 | 4826 | Hammock in a 90° corner. The corner line is at the back (+Z after import), about 1.9 behind the pivot. |
| NestBones | nest_bones.glb | 5.0 × 0.9 × 4.0 | 1564 | Boar-like skull, 4 long bones, 3 ribs, silk. No two bones cross. |
| RuinRuneTablet | ruin_rune_tablet.glb | 4.4 × 7.6 × 1.3 | 3871 | Weathered leaning slab with carvings: a ring with dots, 3 cups, 5 dots and 2 nested arches. The carvings have no straight strokes at all. Separate `Rune` object (the ring and the centre dot) for neon. |

- **No crosses or X shapes anywhere.** The webs are sheets, not radial orb webs (spokes could read as a star or X), and the bones are laid side by side.

**2. Golem concepts (3 credits; balance 15.86).**
- Higgsfield folder "24 Main quests — Golem" (`278a83e9-b84e-4a3b-9661-400da046870b`), model gpt_image_2_6, 3:2.
- Files: `concepts/24-main-quests/golem/golem-{a-ancient-construct,b-boulder,c-warden-wrought}.png` plus `_contact-sheet.png`.
- Each image shows the same body twice: Moss Golem on the left, Heartbound on the right.

| Option | Job | Design |
|---|---|---|
| A, Ancient Construct | 8df84978 | Masonry blocks, spiral and ring carvings, a round chest disc |
| B, Boulder Golem | 871f510d | River boulders, knuckle-walker, glowing cracks |
| C, Warden-Wrought | c022653e | Carved armour plates, visor helm, ring bands; echoes the Ruins Warden |

- **3D plan after the owner picks:**
  - Make a single-figure ref (Moss variant, plain background), about 1 credit.
  - Run Rodin at 8K, about 3 credits.
  - In Studio, Heartbound is the same mesh with a different SurfaceAppearance tint and separate Neon seam or rune parts, the same approach as the Guardian `Core`.
- There is also an old GDD concept, `concepts/07-monsters/moss-golem.png`.

**3. blight_thornling.**
- No model was planned. Task 9 covered only the Guardian and the forest props. Today it shows as a Block, `Look` 2.5×3.5×2.5.
- **Option 1, Blender, 0 credits (recommended):** a thorny bramble walker on the `guardian_sprout.py` base. Grey-purple bramble with pale bone thorns, from the `guardian_thorn_wall` palette, and a separate `Eyes` object.
- **Option 2, Rodin:** about 4 credits (1 ref + 3 Rodin).

## Task 11 — Greenhaven town visual pass, 3 direction concepts (H's request, coordinator-approved credits; 2026-12-16)
- **Model and refs:** GPT Image 2.6, 16:9. Style refs (uploaded to Higgsfield): `concepts/01-style/v2-1-square-day.png` (media 38cdf59a) and `concepts/02-town/guild-hall.png` (media 8cab8150).
  - The prompts copy only the render style from these refs, because both contain forbidden motifs: Gothic pointed windows, hooded statues and X-braced half-timbering.
- **Higgsfield folder:** "25 Greenhaven town pass" (`ae72d7ef-0063-4f4c-9019-958ea5488961`).
- **Files** in `concepts/25-town/`:

  | File | Job | Notes |
  |---|---|---|
  | `1-plaza-arrival.png` | 23868b61 | Redo of 2f7b6d55: the gate portcullis grid (vertical + horizontal bars) was replaced by an open arch with open wooden doors. |
  | `1-plaza-arrival-v1-portcullis.png` | 2f7b6d55 | Kept for reference |
  | `2-tavern.png` | 757ec579 | |
  | `3-street.png` | e7345ec5 | |
  | `_contact-sheet.png` | | All three |

- **Check:**
  - The half-timbering is vertical posts, horizontal rails and curved braces only.
  - Windows have vertical mullions.
  - The tavern sign is a single tankard.
  - No religious symbols or spires.
  - Small risk: the far gate in the street image still shows a portcullis of mostly vertical bars with a top rail.
- **Credits:** 4 (3 images + 1 redo). Balance 11.86.

## Task 12 — Greenhaven modular house kit, Blender (coordinator; art direction "Stylized Heroic Fantasy"; 2026-12-16)
- **Status:** owner approved the sheet (2026-12-16).
  - All 35 pieces were uploaded through Open Cloud as Models, and every one passed moderation.
  - They were normalized into `ServerStorage.Assets.Environment.TownKit` and saved as Greenhaven **v52**; H was pinged first. Ids are in ASSETS.md.
  - The Task 11 town concepts are now layout references only.
- **Studio import gotcha:** the uploaded GLB arrives yawed 180° (Blender +Y front → +Z, x → -x).
  - WorldPivot is set to CFrame(-sx, sy, -sz) * Angles(0, π, 0), using the manifest snap, so PivotTo faces the front toward -Z.
  - A test 2×2 house assembled perfectly with PivotTo in `_G_View`; it was deleted before saving.
- **Scripts** (in `frontier-legends/tools/blender/`):
  - `town_kit.py -- models/town [Piece ...]` builds every piece plus `models/town/kit-manifest.json`.
  - `town_kit_sample.py -- models/town concepts/25-town/kit/sample-house` imports the GLBs, snaps a 2×2-bay house together from the manifest, and renders it in EEVEE (vertex colours gamma-corrected for the render only).
- **Pipeline:** same as the forest props. COLOR_0 holds sRGB values as-is, white MeshPart, bottom-centre pivot. Front is Blender +Y, which is Roblox -Z.
- **Snap points:** each piece's snap point is in the manifest as `snap_from_bbox_bottom_centre`, in Roblox axes (X, Y up, Z back). In-game, the pivot is snap_target - R·snap.
- **Snap point per piece type:**

  | Piece type | Snap point |
  |---|---|
  | Walls and jetty | Bottom of the outer face, at bay centre |
  | Corners | Outer corner. As built it is the front-right corner; rotate it for the others. |
  | Roofs | Ridge line at wall-plate height. Bay: start of the piece. Gable end: on the gable wall face. Hip end: at the ridge end. |
  | Wall fittings | On the wall face |

- **Grid:**
  - Bay 8.
  - Ground floor: stone, 11 tall, wall thickness 1, plinth 1.2 (0.3 proud). Corners are 1×1 quoins, so a 2-bay house is 18 wide.
  - Jetty: 1 tall, projecting 1 on all sides.
  - Upper floor: timber and plaster, 8 tall; the corner block is 2×2, so the upper floor is 20 wide.
  - Roof: span 20, 57°, eaves 1.8, ridge 15.4 above the plate, which is about 45% of the house height.
  - Door opening: 4.4 × ~8.2 (1.5× avatar).
  - Roof length for an n-bay house: 2 gable ends + n bays (8 each). Hip ends instead cover 10 each.
- **H approved the v1 grid as it stands** (H's own spec, ground 10 and span 16, was dropped). For the plaza slice, H moved Planter, Bench and TreeTown into pass 1.
- **Pieces (35 GLBs in `models/town/`):**
  - **Ground floor:** StoneWall, StoneWallDoor (separate object `DoorLeaf`), StoneWallWindow (Glass), StoneCorner, Steps.
  - **Jetty:** JettyBeam, JettyCorner.
  - **Upper floor:** TimberWall, TimberWallWindow (Glass, open shutters), TimberCorner.
  - **Gable and roof fittings:** GableInfill (round window), Dormer, ChimneyTall, ChimneyShort.
  - **Roofs:** RoofBay, RoofGableEnd and RoofHipEnd, each in Slate, Terracotta and Moss.
  - **Wall fittings:** Awning, SignBracket (blank Board for an icon), WallLamp (Glow), StreetLamp (Glow), WindowBox.
  - **Clutter:** Barrel, Crate, Sacks, Cart.
  - **Plaza props:** Planter (stone, flowers), Bench, TreeTown (~14 tall, 5 smooth cloud-puff lobes; `Canopy` has no collision, `Trunk` is the collider; 1790 tris).
  - **Size:** 88–1284 tris each. The sample house is 48 pieces (62 MeshParts, ~19k tris) plus 7 props.
- **Rule checks:**
  - Timber is only posts, plates and single short curved knee braces. A first version used long facing braces, which read as Gothic pointed arches, so they were shortened to one brace per panel.
  - Windows are arched, round or square, with ONE vertical mullion.
  - Door and crate straps are horizontal.
  - The cart wheels are solid planks with no spokes.
  - No symbols.
- **Previews:** `concepts/25-town/kit/kit-sheet.png` (the sheet), `sample-house-front.png`, `sample-house-back.png` and `previews/*.png`.
- **Pass 2, waiting on H and the owner:**
  - Remaining props: woodpile, market stall, washing line, well, tool rack, notice-board roof, balcony rail.
  - Roof spans 12 and 16.
  - Ground and upper lean or tilt variants for livelier silhouettes.
  - Rune obelisk Waystone.
  - Tri trim if the 25–35 houses go over the phone budget.

## Task 13: Greenhaven landmarks, preview v1 (forge, Adventurers' Guild, tavern), 2026-12-16
- **Status:** preview sheet done. **Not uploaded**: waiting for the owner's OK. Blender only, 0 credits.
- **Files:**
  - Sheet: `concepts/25-town/landmarks/landmarks-sheet.png` (2100×4097).
  - Renders: `{forge,guild,tavern}-{front,back}.png`.
  - Plan data: `plans.json`.
  - Scripts: `tools/blender/town_landmarks.py` (`-- <out_dir> [forge guild tavern]`) and `tools/blender/town_landmarks_sheet.py` (Pillow).
  - `town_kit.py` now builds only when run as a script (`main()`), so other scripts can import it as a library.
- **Layout follows H's `FOOTPRINTS.md`.** Each building has a world anchor. Local axes: x = X − X0, y = −(Z − Z0) (so +y = north = −Z).

| Building | Anchor (X, Z) | Gameplay spots kept |
|---|---|---|
| Forge | (−164, 332) | Anvil (−171, 330); Borin (−176, 326) |
| Guild | (−328, 224) | door z 224..236, 12 wide; desk (−303.2, 221.9); Rhea (−305, 219) |
| Tavern | (−160, 268) | door x −163.5..−154.5, 9 wide; bar along z 277; Tom (−175, 277.5) |

- **Forge** (~13k tris):
  - Tall open-front stone hall with a slate gable and a gold anvil emblem.
  - Exterior west chimney 36 tall with an ember mouth; hearth inside with glowing coals.
  - Terracotta anvil canopy toward the street.
  - East store wing with a slate lean-to roof.
  - Props: quench trough, coal bin, grindstone, weapon rack, hanging anvil sign.
- **Guild** (~45k tris):
  - Stone hall 16 tall, timber upper floor 10, attic gable with a round window.
  - Arched east door, 12 wide; balcony over it; dot-ring emblem.
  - 2 emerald banners: ring, diamond and chevrons.
  - NW tower 50 tall with an open timber lookout, squat 36° roof and pennant.
  - Balusters are many small parts, so bake them on export.
- **Tavern** (~30k tris):
  - Stone ground floor 13, jetty, timber upper floor 9.
  - Terracotta roof with a front cross-gable.
  - Covered porch with keg tables.
  - Big hanging tankard sign on an iron scroll bracket.
- **Doorways** are open walk-throughs with the threshold at street level. Interiors have clear height ≥ 12 (13 or 16).
- **Rules:**
  - Only single curved braces.
  - Windows are arched or round with one mullion.
  - No X shapes, crosses or spires (the tower roof is a squat pyramid).
- **After OK:**
  - Split each building into MeshParts: walls, roof, glass, glow, props and a separate Collision part.
  - Export GLBs to `models/town/landmarks/`, upload, then send H a pivot and spot list.
  - Then: General Store and stalls, obelisk Waystone, gates, School quarter.
- **TreeTownCloud** (coordinator request, 2026-12-16):
  - New kit piece `models/town/TreeTownCloud.glb`, 1630 tris, about 15 tall and 13 across.
  - Same trunk as TreeTown, with a canopy of 9 soft round clumps:
    - a crown dome, a ring of six (subdiv 2) and two top puffs (subdiv 3);
    - roughness 0, smooth normals;
    - colour blended **per vertex**: sun-lit top, cool underside, no face steps.
  - Preview: `concepts/25-town/kit/previews/TreeTownCloud-vs-TreeTown.png`, also row 4 of `landmarks-sheet.png`.
  - Same upload batch as the landmarks, after the owner's OK.
- **Export bug found and fixed:**
  - `_forest_lib.triangulate()` set every face flat, so the uploaded TreeTown (pass 1, 123009928488129) is faceted in Studio, even though the build smooth-shaded it.
  - `L.export(..., smooth=("Canopy",))` now keeps smooth normals for the named objects. The default is unchanged, so the forest scripts are not affected.
  - To fix the pass-1 TreeTown, re-export and re-upload it. Note that its random jitter will differ slightly.
- **Greenhaven save:** the save with TownKit was made **before** H's "hold the save" message arrived. It is v52, and it includes H's in-progress slice. The coordinator has OK'd that.
- **H's export spec for the landmarks (2026-12-16, apply at export after the owner's OK):**
  - **H approved the sheet:** envelopes, doors, spots and headroom all fit. Tri budget about 88k for all three is OK; guild ≤ 40k if balusters are baked, but optional.
  - **Visual MeshParts:** CanCollide false, CanTouch false, CollisionFidelity Box, CanQuery true.
  - **A `Collision` folder per building,** 10–25 invisible Parts (Transparency 1, CanCollide true, CanTouch false, CastShadow false):
    - each wall as a box with the door gap left open;
    - a floor slab if the floor is raised;
    - the roof as 2 sloped boxes;
    - chimney, thin porch posts, hearth.
  - **Box collision** on the big interior pieces: bar, tables, hearth, trough. Small props CanCollide false.
  - **Separate named MeshParts, no tags, pivot at bottom centre:** `Anvil` (forge), `RegistrarDesk` (guild), `BarCounter` (tavern). H moves the tags and attributes onto them at placement.
  - **Forge rack:** name `ToolRack`, never `WeaponRack`, no tag. The script function is renamed to `tool_rack`.
  - **Checks done:**
    - the guild keystone's 8 dots sit at 22.5° + k·45°, so none line up into a cross;
    - the tavern porch opening is about 10 clear (at least 6 required).
  - **Guild balcony:** CanCollide false for now. H would welcome a walkable version (floor box plus interior stair) as a later extra.
  - **After upload:** send H the list of pivots and spots.
- **Uploaded (2026-12-16, owner OK «Да, утверждаем»):**

  | Asset | Asset id |
  |---|---|
  | Forge | 76863682551208 |
  | AdventurersGuild | 90483582541289 |
  | Tavern | 89954754958611 |
  | TreeTownCloud | 76634753775568 |

  - All four are moderation Approved.
  - The landmarks are in `ServerStorage.Assets.Environment.Landmarks`; TreeTownCloud is in TownKit. Greenhaven **v54** saved after pinging H.
- **How the GLB comes in:** LoadAsset keeps the absolute layout, yawed 180°. One `CFrame.Angles(0, π, 0) *` about the origin gives the local frame exactly (part centres within 0.001 of the manifest).
- **Checks:**
  - Avatar-box walk tests through each door hit nothing but the desk edge and the porch deck.
  - Headroom inside the Guild and Tavern is clear at 10–12.
  - The Studio viewport screenshot timed out (the window is probably hidden), so the checks were geometric only.
- **Spot list sent to H.** H also has the same table in ASSETS.md.

## Task 14 — Landmarks preview v2 (2026-12-16): Store + stalls, Waystone, gates, School quarter
- Script `tools/blender/town_landmarks2.py` (imports `town_landmarks` as a library; its main loop is now behind
  `if __name__ == "__main__"`). Sheet composer `tools/blender/town_landmarks2_sheet.py`.
  `town_landmarks.timber_wall()` gained `plaster_tag=` (infill colour: plaster / planks_h / dusk); `stage()` handles
  street sides S and W. Batch-1 output unchanged.
- Output: `concepts/25-town/landmarks2/` — `<item>-<view>.png`, `plans2.json`, `landmarks2-sheet.png` (2100×7915).
- Built on H's FOOTPRINTS.md coordinates (local x = X − X0, y = −(Z − Z0)):
  - Store anchor (−168, 205): open south stall, back wall Z 198, counter on Z 207.5, separate `Ledger` part at
    (−173.9, 207.5), Lina (−160.2, 205.2); strip Z 211–216 clear. ~9k tris. Stalls A (cloth canopy) / B (lean-to),
    6×4, ~1.1k tris each.
  - Waystone (−230, 230): 3 steps of 1.0, dia 17; `WaystoneBase` 6.5×4×6.5 (H tags it); shaft to 34, cap 37;
    `Runes` (#6FE3FF rings/diamonds/chevrons/spirals) and `Crystal` (39–43.4) parts. ~7k tris.
  - North Gate (−230, 110): arch 18×18, twin towers 26, open plank leaves with horizontal straps (no portcullis);
    wall segments 12 + merlons to ~15. Meadow Gate (−50, 110): pylons 19, timber bridge with moss roof, opening
    24 × 15 clear.
  - School halls in H's boxes and door sides: Shield (gate-keep + round shield), Arcane (domed drum + rune band),
    Shadows (dusk timber, lantern cupola), Hunt (plank upper floor, antlers, target). WeaponRack / trainer spots
    marked on the plans; blank plaque over each door for the crest. Terrace not modelled (optional).
- Status: waiting for the owner's OK. Nothing exported or uploaded; Studio not touched.
- H (2026-12-16): landmarks + TreeTownCloud placed via AnchorWorld, **Greenhaven v55** (on top of v54), Play test
  passed (doors, Forge / GuildCreate / Talk prompts). Rhea moved to (−306.5, 219) (NameSign clipped the east wall);
  NPCs lowered to street level. Old interior furniture was parked with the old models — interiors are empty apart
  from desk, bar and lights. Backlog (kit pass 2): tavern table + stools, long guild table + benches, floor planks.
- H checked v2 against FOOTPRINTS: all fits. Export notes for v2 (apply when the owner approves):
  1. Waystone ring + Crystal: CanCollide false, CanQuery false; crystal static (spin = client code, coordinator).
  2. Rune studs: CanCollide false. WaystoneBase exported untagged (H adds Waystone + WaystoneId=ws_town).
  3. Arcane dome flattened (hz 0.55), orb rests low on a gold ring, no finial — done in preview.
  4. Hall floors at street level (z 0); no intermediate floor slab, clear height to the plate (14 / 19+).
  5. CrestPlaque = separate MeshPart named CrestPlaque, front = LookVector (H sets School, AssetId, decal).
  6. Gate leaves CanCollide false (or collision box = open leaf against the passage wall); wall-end segments are
     decorative, H trims the existing Annex wall when placing.
  Tris ≈135k for all v2 pieces — H OK.
- **v2 approved by the owner** («Да, утверждаем», via coordinator). Export done with H's notes
  (`town_landmarks2.py -- concepts/25-town/landmarks2 --export models/town/landmarks`):
  GeneralStore 8,872 · MarketStallA 692 · MarketStallB 520 (kit pieces, origin = stall centre, counter faces +Z) ·
  Waystone 7,122 · NorthGate 29,288 · MeadowGate 13,900 · HallOfTheShield 23,222 · HallOfTheArcane 15,184 ·
  HallOfShadows 15,266 · HallOfTheHunt 18,860 (≈133k). Named parts: Ledger, Counter, WaystoneBase, Runes, Crystal,
  Ring, GateLeaves, WallEndW/E, CrestPlaque (mesh pre-turned so that after the setup turn LookVector = outward).
  Collision: 5–16 boxes each; Waystone steps and the Arcane drum are Cylinder parts (names end in "Cyl").
  Roads and planters are preview-only (not exported).
- **Upload blocked (2026-12-16):** Open Cloud now refuses scopes `asset:read` / `asset:write` for Greenhaven Studio
  ("has not been granted"); they worked for v1. Needs the owner to re-grant them in Studio → Assistant → MCP
  Permissions. Studio not touched. Setup Luau generator ready: scratchpad `lm2_luau.py ids.json` (same steps as v1 +
  Neon/CanQuery rules, CrestPlaque lookAt, Cylinder colliders).
- **Uploaded (2026-12-16)** after the owner re-granted the asset scopes: ids in ASSETS.md ("Greenhaven landmarks,
  pass 2"), all Approved. Set up in `ServerStorage.Assets.Environment.Landmarks` (part centres within 0.001 of the
  manifests). Checks on temporary clones (removed): store lanes + path to Lina, street → trainer in all 4 halls, 12-high
  headroom in each hall, 14-high probes through both gates — all clear; Waystone bottom step 5.39 from the base;
  CrestPlaque LookVector outward (Shield/Arcane +X, Shadows/Hunt −X). H pinged with the pivot/spot list;
  **Greenhaven v56** saved. Setup Luau: scratchpad `lm2_luau.py` + `ids_v2.json`.

## Task 15 — Hall of Shadows crest replacement (2026-12-16)
- Coordinator: the Shadows crest (asset 135958929410147, `crest-daggers.glb`) shows a crescent moon + dagger, banned
  by the owner's rule. Remake: violet #7A4FB5, same style as the other 3, no crescent / cross / X, daggers only uncrossed.
- Higgsfield GPT Image 2.6, 1:1, folder "16 Bows + School crests", 3 credits (balance 11.86 → ~8.86):
  | File (`concepts/16-bows-crests/`) | Design | Job | Verdict |
  |---|---|---|---|
  | crest-daggers-D-panther.png | gold panther head, amethyst eyes, violet enamel, gold border | 15e92541 | **recommended** |
  | crest-daggers-C-diamond-smoke.png | amethyst rhombus in gold claws, spiral smoke | 6d192a0c | OK, but repeats the Arcane rhombus crystal |
  | crest-daggers-E-dagger-smoke.png | one diagonal dagger + smoke | 601dc1c5 | rejected: straight guard across the blade reads as a tilted cross |
  Preview: `crest-daggers-replacement-preview.png`. Skipped ideas: eye-in-diamond (all-seeing-eye association), hooded
  mask (owner's no-hooded-figure rule for statues).
- Other crests re-checked: Sword lion, Staff rhombus crystal with spiral rings and 12 rays, Bow stag — no crescent,
  cross or X. Minor: the stag crest's bow lies flat with tips up and could read as a crescent from far away.
- Where the daggers crest is used: only `Workspace.Map.GreenhavenTown.SchoolQuarter.HallOfShadows.Crest` (Model, mesh
  114648272308569) and the `AssetId` attribute on that hall's `CrestPlaque`. Not used elsewhere: SchoolGarden
  `Crest_Daggers` is a plain coloured Part; the 4 dagger skill icons have no moon; the Shadows hall banners are
  ring + diamond. (FYI: `CombatVfx.Slash` is a crescent-shaped swing arc, a motion trail, not an emblem.)
- After the owner picks: Rodin Gen-2.5 Fast (3 credits) → `models/crest-daggers-v2.glb` → upload → H swaps it.
- **Owner picked D (panther).** Rodin Gen-2.5 Fast image-to-3D, PBR, 10K tris (job aca79ac3, 3 credits) →
  `models/crest-daggers-v2.glb` (1.402 × 1.808 × 0.537 raw; front = mesh-local −Z in Studio, checked by raycast:
  the head bulges toward −Z). Uploaded **137783472745459** (Approved). Staged as
  `ServerStorage.Assets.Environment.Crests.Crest_Daggers` (Model + MeshPart `Mesh`, scaled to the old height 3.68,
  pivot = back-face centre, LookVector = front, attributes School / AssetId). H asked to swap it onto
  `HallOfShadows.Crest` and set the CrestPlaque AssetId; not saved by G (H's save carries it). ASSETS.md updated.
- H swapped it in (Greenhaven **v59**, includes the staged Crests folder): ScaleTo(0.8) like the other halls' crests,
  back face on the plaque front + 0.02, facing −X; CrestPlaque.AssetId = 137783472745459. Old crescent crest parked
  in `ServerStorage.H_TownSliceHidden.OldLandmarks2` (not destroyed). Screenshot:
  `concepts/25-town/landmarks2/in-game/11-shadows-panther-crest.jpg` — panther reads clearly on the gable plaque.

## Task 16 — Town wall kit, preview (2026-12-16)
- Coordinator: owner picked new town walls (light stone to match the North / Meadow gates; the old wall is dark grey
  Cobblestone Parts). Blender kit, 0 credits. Script: `frontier-legends/tools/blender/town_walls.py` (imports
  town_landmarks2 for the gate, banner and painter). Preview: `concepts/25-town/walls/walls-sheet.png` (+ single renders,
  `walls.json` with tris).
- Current wall in Studio (`Workspace.Map.GreenhavenTown.TownWalls`): Wall Parts 12 tall × 3 thick, top y 14, WallCap
  slate; main ring N z=110 (x −360..−266, −194..−118 around the NorthGate), W x=−360 (z 110..360), S z=360
  (x −360..−110), E x=−110 (z 266..360); Annex (attr `Annex`) N z=110 round the MeadowGate, S z=262, E x=10;
  6 CornerTowers 8×20, 2 WallTowers 7×17. About 1,100 studs of wall.
- Pieces (tris): Segment16 732, Segment8 448, Corner 732, Bend 732, EndCap 420, StepDown 720, Low16 292,
  TowerSquare 1666, TowerRound 1206, Banner 224, LampBracket 162, Ivy 360. Whole ring ≈ 70k tris.
- Same profile as the gate WallEnds (12 + parapet 1.1 + merlons 1.9 = 15, merlon pitch 16/6), so segments butt onto
  them; a Bend pier covers the seam. 3-stud footing under every wall piece for slopes. Pivot: ground, wall centre line,
  middle; outside = LookVector (−Z). Collision boxes per piece (round tower = cylinder).
- Asked H: hill ranges and ground heights, tower count, Annex treatment, other joins, segment length 16. Awaiting answer;
  owner approval needed before export (`--export models/town/walls`) and upload.
- H's survey (`concepts/25-town/landmarks/WALLS-SURVEY.md`): closed loop, flat y 2, 6 corners (1 concave at
  (−110,262)), ~1,090 of wall, joins at NorthGate WallEnds, MeadowGate pylons and the Viewpoint (x −166 / −102);
  15 towers wanted (6 corners, 2 existing mid-run, 7 new). Kit updated to match: merlons on BOTH faces (walkway
  between), Segment4 filler, Berm16 (earth bank on the outer face for East main / South annex; visual only).
  Clearances: inner face 1.5 (plinth 1.8); north outer face 1.5 (plinth 1.8, parapet 1.75; old cap was 1.9).
- Coordinator added interior floors: FloorPlank8 (252), FloorPlank4 (132), StoneFlag8 (192), Threshold4 (12); top 0.2,
  one 0.2-high collision box per tile, threshold ramp has none. Tiled by H per room (not fitted slabs).
- Tris now: Segment16 996, Segment8 580, Segment4 440, Berm16 166, Corner/Bend 732, EndCap 420, StepDown 764,
  Low16 292, TowerSquare 1666, TowerRound 1206. Sheet re-rendered: `concepts/25-town/walls/walls-sheet.png`.
- **Owner approved the wall kit.** Exported 14 pieces (floors held back) to `models/town/walls/`, uploaded (all
  Approved; ids in ASSETS.md), staged in `ServerStorage.Assets.Environment.Walls` (centre error 0.000-0.001).
- Placement plan from H's survey: `concepts/25-town/walls/WALL-PLACEMENT.md` + `wall_plan.json` (planner in the
  scratchpad, `wall_plan.py`): 111 pieces = 7 TowerSquare, 8 TowerRound, 2 Bend, 55 Segment16, 16 Segment8,
  14 Segment4, 9 Berm16. Found in Studio: the Viewpoint is a 16-wide TowerBody (x −118..−102) plus an open stair along
  the wall's inner face from x −166, so the wall runs on to −118. Ray check on a temporary copy (removed): no
  collision gaps on any run; north run with gates + Viewpoint solid except the two passages. Not saved by G.
- Floors small preview for the coordinator: `concepts/25-town/walls/floors-preview.png` (tiles close-up + sample room).
  Not exported or uploaded until approved (`town_walls.py -- concepts/25-town/walls --export models/town/walls
  FloorPlank8 FloorPlank4 StoneFlag8 Threshold4`).
- Queued next (coordinator): GuildHouse_1..3 (player-guild halls: open loggia front, sign board, banner pole, claim
  banner/colours) and PetStable (hay loft, vertical-plank stall doors, trough, hay cart); preview in
  `concepts/25-town/landmarks3/`. Asked H for footprints and gameplay spots.
- **Floors approved** (owner): FloorPlank8/4, StoneFlag8, Threshold4 exported, uploaded (ids in ASSETS.md), staged in
  `ServerStorage.Assets.Environment.Walls` (Kind = Floor; threshold high side checked at -Z). Per-building layout
  (`floor_plan.json` + world rows in WALL-PLACEMENT.md, 123 tiles in 7 buildings; planner `floor_plan.py` in the
  scratchpad): overhang into walls <= t - 0.2, clamped overlap tiles 0.02 lower, Tavern lifted 0.4 to its porch,
  General Store skipped. Studio check: every tile corner under its building's roof. H told; not saved by G.
- **Task 17: hub portal gates + backdrops** (owner: zones behind 4 portals). `tools/blender/town_portals.py`:
  4 gates (Meadow N, Forest E, Iron W, Ruins S; 26 x 8, opening 12 x 14.5, parts Stone/Glow/PortalSurface/LevelPlaque,
  collision incl. PortalBack) and 4 backdrops (3 arc layers each at 720/1050/1450, halves). Preview sheet
  `concepts/25-town/portals/portals-sheet.png` sent to the coordinator; waiting for approval before export/upload.
- **Portal gates approved** («Порталы норм»): exported, uploaded (ids in ASSETS.md), staged in
  `ServerStorage.Assets.Environment.Portals` (centre error 0.000-0.001). Asked H for the 4 gate centres so the wall
  plan gets 26-stud gaps before H places the ring. Backdrops v1 rejected («не совсем эпично») -> horizon v2.
- **Horizon v2** (owner: v1 «не совсем эпично»). New `tools/blender/town_horizon.py`: one 360° ring in town-centre
  coordinates (pivot (-175, 2, 236), yaw 0) — 3 rings (620-980 / 950-1500 / 1600-2500) whose profile and colours
  blend by side, mist bands, distance haze #7D8FB0 -> sky; heroes: W 1300 peak + citadel + waterfall, E 5 giant trees
  + glowing Moonwood, N 2 floating islands, S colossal towers + aqueduct + volcano with lava and plume. 30.3k tris
  total. Exported to `models/town/horizon/Horizon_<sector>.glb` + `Horizon.json` (8 sectors, MeshParts Land / Far /
  Hero / Glow / Mist / Smoke / Water, all < 2048). Sheet `concepts/25-town/portals/horizon-v2.png`. Studio test
  pending (Studio not connected); not uploaded. Wall-gap re-plan waits on H's 4 gate centres.
- **Horizon VFX pass** (coordinator brief + C's anchor contract): N hero peak at bearing 20° (in front of the
  skybox's own peak), islands as own GLBs, 19 `HorizonVfx` anchors (Aurora x2, SnowPlume, Canopy, Spores, Fireflies,
  LightShaft x2, Waterfall x2, Clouds x2, Birds, Runes x4, VolcanoGlow, Smoke) listed in `Horizon.json` and on
  `concepts/25-town/portals/horizon-v2-fx.png` (stills with the effects mocked up in Blender only; nothing FX is
  exported). Textures generated (`models/textures/vfx/`, scratchpad `vfx_tex.py`) and uploaded; ids in ASSETS.md.
- **Studio test** (place 133593704297365): 10 horizon models uploaded, staged in
  `ServerStorage.Assets.Environment.Horizon` (centre error <= 0.005), clone in Workspace for captures only (removed).
  Fix found: N hill trees floated on the coarse ring facets -> `ground_z()` ray-casts the built ring mesh; N re-uploaded
  as revision 2. Finding for H: Atmosphere Density 0.33 washes the far ring to lilac; 0.20 brings the colours back
  (tested and reverted, `horizon-v2-studio.jpg`). PortalSurface on the 4 staged gates rebuilt to C's spec
  (rectangle Part + ArchTop) and gates set Persistent. Nothing saved by G; positions for gates/horizon on hold.
- **Hub plan (owner-approved reviewer plan + variant B):**
  - Wall re-plan for H's final gate centres: `concepts/25-town/walls/WALL-PLACEMENT-v2.md` + `wall_plan_v2.json`
    (107 pieces; the MeadowGate is retired; largest pylon tuck 1.3).
  - GH3 moved to (-290, 271), yaw 180, in landmarks3/FOOTPRINTS.md.
  - Studio (unsaved staging): a PortalBeacon on each gate (1 above its top). Ruins are now violet (150, 100, 220)
    on the gate Glow/PortalSurface, the horizon RuneGlyphs and the S_Runes anchors; also in the scripts and
    `Horizon.json`.
  - Compass plaza sketch: `tools/blender/town_compass.py` -> `concepts/25-town/compass/compass-sheet.png` (rose
    inlay, Waystone with 4 zone belts, signpost, school pole/over-door banners with the existing crests, S arch with
    violet lanterns). Waiting for the owner's OK. Asked H whether variant B moves the gate centres and which comes
    first: compass art or the Meadow heightmap.
- **Fixes for C (2026-12-16):** the gate Glow rim was one U-polygon that triangulated across the opening (flat neon
  fill over the vortex) -> `arch_band_quads` in town_portals.py; all 4 gates re-uploaded as revision 2. The VFX
  textures are AssetTypeId 1 (Image) and preload Success in Edit. PortalBeacon back at local (0, 15.5, -0.5).
  Glint + single-bolt lightning anchors added on Horizon_W (script, manifest, Studio).
- **Round town (v4, waiting for H's plan):** proposed a 20-gon, circumradius about 231 (72.4 edges = Bend pier + 68),
  Bend piers at the joints (the 18-degree wedge is about 0.8), TowerRound at the diagonals, gates on the N/E/S/W edge
  midpoints. Then: wall re-plan, horizon pivot on the obelisk, surrounding heightmap, close floating islands.
- **ridge_goat concept:** `concepts/07-monsters/ridge-goat.png` (GPT Image 2.6, 1:1, Higgsfield job 23302471, ~1 credit;
  balance ~4.9). 3/4 view on plain grey: slate/cream frosty coat, beard, curled spiral horns (no crossing), lowered
  head mid-paw. Waiting for the owner's OK -> Rodin Gen-2.5 Fast (3 credits; crop the rock base off first) ->
  `models/ridge-goat.glb`, height 3.2 to match Look.Size (2.4 x 3.2 x 4.5), pivot bottom centre, -Z front.
- **Compass v2 (owner approved the art with the coordinator's no-cross fix):** rose = pale ring + 4 rim arcs (60 deg,
  gaps) with a diamond and an outward chevron each; avenue bands detached from r 20; arms on the axes (0/90/180/270).
  Signpost on the SW diagonal (-11.3, -11.3), boards Meadow/Forest/Ruins/Iron at 11.6/9.6/7.6/5.6 (opposites 4 apart).
  Pole banners dropped (over-door banners only). Sheet: `concepts/25-town/compass/compass-sheet-v2.png`. Open point:
  the top-down plus of 4 boards (alternative: a stone drum with plaques). Model + stage after H's round-town v4.
- **Signpost v3 (coordinator: any plus from above counts):** `signpost_drum` replaces the post + boards: round stone
  drum r 3.4 x 7 on a foot r 4.9 at (-13.4, -13.4), 4 flat plaques (3.9 x 2.35, centre z 5.0) facing the avenues,
  zone diamond above, zone chevron in the foot step. Sheet `concepts/25-town/compass/compass-sheet-v3.png`.
- **ridge_goat model (owner approved the concept):** clean ref without the rock base (GPT Image edit, job bafa066c,
  `concepts/07-monsters/ridge-goat-clean.png`) -> Rodin Gen-2.5 Fast, PBR, 10K (job 95a42846, 3 credits; balance
  ~0.9) -> `models/ridge-goat-raw.glb` -> baked in Blender (scratchpad goat_bake.py: 180 deg turn, scale 2.163 to
  height 3.2, bottom centre) -> `models/ridge-goat.glb` -> asset 98150889078393 (Approved).
  Staged `ServerStorage.Assets.Monsters.ridge_goat` like wild_wolf: Model (Kind Monster, AssetId), MeshPart `Mesh`
  + SurfaceAppearance, Anchored, CanCollide/CanQuery/CanTouch false, Massless, pivot origin. The GLB still arrived
  yawed 180, so the MeshPart is turned pi about Y (raycast + capture confirm the head is at -Z).
  No rig: MonsterAnimator gives it the default trot (no `ridge_goat` gait entry) and the head-down brace on its
  Charge wind-up. In-game shot: `concepts/07-monsters/ridge-goat-ingame.jpg`. Not saved.
- **Auroras moved (C's night capture: small dim band):** W_Aurora1 bearing 302, r 2300, y 1150 -> Horizon_NW;
  W_Aurora2 bearing 236, r 2450, y 1180 -> Horizon_SW; both 2048 x 1000 x 20 (part size cap), elevation ~15-35 deg,
  flanking the W peak (it hides 255-280 up to 33 deg). Script, Horizon.json, Studio (unsaved).
- **Round town v4 (H, waiting for owner OK):** 20-gon R 230 round the obelisk (-230, 230); 72 sides fit the kit
  (4 x 16 + 4 between Bend piers; gate sides 16 + 4). Queue: wall plan v3, horizon pivot -> (-230, 2, 230),
  landscape heightmap r 230-620+, then house lots / Bank / Alchemist.
- **Owner rule:** Higgsfield credits only for monsters and bosses; Meadow and all environment concepts as Blender renders.


- **Wall plan v3 (2026-12-16):** `concepts/25-town/walls/WALL-PLACEMENT-v3.md` + `wall_plan_v3.json` (+ planner
  `wall_plan_v3.py`). 116 pieces: TowerRound 11, Bend 9, Segment16 72, Segment4 24, plus 4 gates; no Berm16. Gate
  sides end 3.47 inside the flanking round tower. That corrects my earlier "16+4 with 0.8 tucked". Sent to H.
- **Landscape v1:** `town_landscape.py` / `town_landscape_pack.py`, files in `models/town/landscape/` (see ASSETS.md).
  - Checks: ground within 60 of each gate is at most 1.25; the wall foot is 0..0.42; the river edge is 266 from the
    obelisk; the bridge is 56 past the W gate.
  - The edge targets the horizon ring height at r 690 and only goes under the ring where the ring's surface is above
    2. Clamping where the ring's lip is buried dug a trench.
  - Hedgerows are staggered (T-junctions, never +); S dirt is kept 16 off the roads (it made a + at the S gate).
  - The mill has 5 sails (4 would be a cross).
  - Sheet sent for the owner's OK.
- **Horizon re-centre:** the script now uses (-230, 230); re-export identical except the violet rune colours
  (S/SE/SW GLBs, already violet in Studio). `Horizon.json` pivot is -230, 2, 230. The Studio move (+(-55, 0, -6)) waits
  for H's go; Studio was in Play.
- **Near sky islands v1 (preview):** `tools/blender/town_islands.py` -> `concepts/25-town/islands/islands-sheet-v1.png`.
  - A: bearing 32, r 445, rim y 86, top y 107, rad 40, fall 50.
  - B: bearing 60, r 560, rim y 94, rad 22, fall 30.
  - C: bearing 16, r 610, rim y 66, rad 14, no fall.
  - All 12+ degrees off the gate lines and under y 120. Waiting for the owner's OK before export and Studio staging.
- **C (2026-12-16):** the aurora move needed no code change (the client reads size/position). The ridge_goat GAITS
  line is in MonsterAnimator (Stride 0.9, Bob 0.07, Pitch 4.5 deg, Roll 1.5 deg, Breath 0.014); tuning by eye in Play.
  Night capture waits for an H Play slot.
- **Horizon re-centred in Studio** (H's go, place v68 saved, no publish). All 10 Horizon Models: PivotTo +(-55, 0, -6),
  now pivoted at (-230, 2, 230).
- **Viewpoint side 36:** H's deck (64 x 50 at (-100, 51.1)) spans the side, so its 5 wall pieces carry `skip` in
  wall_plan_v3.json. 111 wall pieces are placed.
- **Sky islands v2** (coordinator): hero A at bearing 32, r 360, rad 60, top y 160, fall 104; seen in full above the
  wall from the plaza / N avenue. Sheet `concepts/25-town/islands/islands-sheet-v2.png`.
- **Landscape props modelled** (`town_outer_props.py`): Windmill, Bridge, RuinArches, RuinPillar exported to
  `models/town/landscape/props/` and uploaded (ids in ASSETS.md). The landscape preview now imports them instead of
  the stand-ins. Volcano lava: the two ribbons start about 10 studs apart at the crater rim and diverge, so they never
  meet (no Y or X).
- **Aurora v2 texture** (C's ask): asset 125014813475082. v1 backup in the scratchpad.
- **Side 36 closed** (H's call, better than a 64-stud hole): the Viewpoint TowerBody stands in for one Segment16, one
  Segment16 swapped for a Segment4. wall_plan_v3.json / md updated from the workspace read-back (116 pieces: S16 71, S4 25).
- **Landscape props staged** in `ServerStorage.Assets.Environment.Landscape` (H's go; Windmill, Bridge, RuinArches,
  RuinPillar): MeshPart "Stone" (CanCollide off) + Collision folder from the manifests, WorldPivot origin. The meshes are
  turned pi about Y (GLB import yaw); raycast height grid confirms the mill sails are at -Z. Not saved (H owns the save).
  Default-fidelity mesh hulls leave holes in raycasts on the bridge deck, which is why walking uses the collision boxes.
- **Next:** ForestFir / ForestOak (1 MeshPart each, about 700 copies; H is using OakA/OakB stand-ins), then island export
  and staging (HorizonBob + HorizonVfx waterfall/spray anchors, anchor names to C), then the compass art.
- **ForestFir / ForestOak** (H's ask; ~700 copies): `tools/blender/town_forest_trees.py` (reuses town_outer_props'
  export), sizes of the approved stand-ins. Fir 140 tris, oak 304; 2 parts each; staged in Environment.Landscape.
  Renders in `concepts/25-town/landscape/trees/`.
- **Near sky islands exported + staged** (coordinator: islands v2 provisionally OK). `town_islands.py` gained an
  ISL_EXPORT mode (GLB per island + Islands.json with world anchors). Staged in Environment.Horizon in H's ServerStorage
  window (not saved). Anchor names sent to C (the Waterfall effect builds its own near-range spray / mist / cloud).
- **Wheat** (coordinator): WheatPatch (664 tris, 16 x 13, 4 rows) uploaded as 127510871596116 and staged in
  Environment.Landscape. 150 patch positions (fields nearest the N road and the Viewpoint) in
  `models/town/landscape/Wheat.json`; laying them, the horizon kit placement and the strip clean-up wait for H's window
  (script ready in the scratchpad).
- **Meadow phase 1 terrain** (coordinator: critical path): `meadow_landscape.py` (numpy) + `meadow_pack.py` give 5 band
  scripts in `models/meadow/landscape/` (H's 18-bit cell format with water depth, SUM/WSUM checksums asserted in each
  script). Bowl floor -6; all 30 point markers within 0.25 of their y and dry; event sites not flattened (H to set
  part y from the ground: Bowl -6.0, Ruin 1.3, Bridge -0.2). Water beds on voxel lines (stream pools 27..-1, pond -5).
  Edges: the 700 square is hidden from inside (renders in `meadow-phase1/G-landscape/`).
- **Meadow props:** 12 Blender pieces in `models/meadow/props/` (`meadow_props.py`), sheet in `meadow-phase1/G-props/`.
  Placements in Meadow.json (yaw = -bearing). Stone bridge goes E-W across the bottom of the stream hairpin (yaw 0,
  y 1.5). Not uploaded: waiting for the owner's OK on the renders.
- **Island A v3** (coordinator, from C's in-game captures): the rock read near-black because every G MeshPart still had
  the default Color (163, 162, 165), which multiplies the vertex colours to 64%. A v3 sets Color white, uses a lighter
  grey-brown rock with strata and a lifted underside, a thicker green lip, and 13 bigger trees (more on the rim). Raycasts
  from the spawn show clear sky above 13-18 deg toward A (y 100-130 at 370 studs), so the rim is now y 210 (top 253)
  and the fall runs 211 -> 111 into its cloud skirt. Uploaded 75488005359327; restage script ready, waiting for
  Greenhaven to leave Play. Props, trees and wheat also have the grey Color: flagged, not changed.
- **Greenhaven window done** (owner stopped their Play; coordinator's go): horizon kit placed in `workspace.Map.Horizon`
  (10 models + 3 islands), both old terrain strips cleared, 150 wheat patches laid in `Map.Landscape.Wheat`
  (4-corner plane fit, CastShadow only within 450 of the spawn), island A v3 restaged in workspace and storage
  (fall 211 -> 111), and MeshPart Color set white on 860 landscape meshes (firs, oaks, wheat, mill, bridge, ruins;
  TreeTown kit untouched) plus all horizon meshes. Captures in `concepts/25-town/landscape/ingame-g/` (01-10, incl.
  east gate before/after). H saves.
- **Meadow props uploaded** (owner OK, signpost v2): 12 ids in ASSETS.md and MEADOW-G-HANDOFF.md, staged in
  `Environment.Meadow` (so they go into the Package) for H's M3 placement.
- **Saved:** H saved Greenhaven as v75 (no _G_ folders, gameplay tags unchanged); the Meadow props are in the save for the Package. H places them in M3 from Meadow.json.

## 2026-12-16 (after v75): coordinator queue
- **Meadow water v2 (2 deep):** `tools/blender/meadow_landscape.py` now makes the ditch and the gully brook 2 deep with the
  bed on a voxel line (1 deep read as dry in Studio); the marsh stays 1 deep. Only bands 2 and 3 change:
  band_2 SUM 2507635504 / WSUM 778867200, band_3 SUM 1918724864 / WSUM 757513843 (bands 1, 4, 5 byte-identical).
  Markers 30/30 OK, event sites unchanged, placements (71) and trees (429) unchanged. MEADOW-G-HANDOFF.md updated.
  H wrote bands 2 and 3 (checksums matched) and saved **Meadow v6**. The lower ditch is only 1 cell wide down to about
  (60, 85); from (20, 75) on it is the dry bowl floor by design.
- **Compass plaza art:** `tools/blender/town_compass.py --export models/town/compass` gives CompassRose (99534384107776),
  CompassDrum (95608096221920) and RuinsArch (126681770803908), all Approved; see ASSETS.md. Staging script ready
  (`stage_compass.luau` in G scratch: Assets.Environment.Compass + plaques from the gate-sign levels + arch lantern lights).
  **Staged** in Greenhaven (H window; H saves). Preview captures in `concepts/25-town/compass/ingame/` 01–05; the preview
  is removed, 0 `_G_` left. Arch spot: (−230, 320) on the avenue vs (−230, 420) at the S gate; H places it.
  - Banners: not added. Every hall already has flanking school banners and a CrestPlaque over the door, so an over-door
    banner would cover the plaque. Waystone zone belts are not in this pass.
- **House lots:** `fill_lots.luau` (G scratch) clones 8 kit houses (A, F, C, E variants) onto lots 1, 2, 3, 4, 5, 9, 11, 12,
  yaw = 180 - rot. Lot_10 is skipped (the archery range overlaps it). Run in H's window: 8 houses at bottom y 2.00, each door facing the obelisk (0°),
  no overlaps, 1 sign bracket dropped each, no tags/prompts/scripts. H adds door paths and saves. Capture:
  `concepts/25-town/portal-hub/v4-round/ingame-g/lots-east.jpg`.
- **Bank / Alchemist previews:** new `tools/blender/town_civic.py`; renders in `concepts/25-town/civic/`
  (sheet `civic-sheet-v1.png`). Bank: ashlar 2-storey block, 4-column portico on a podium, plain pediment with a gold
  coin (ring + diamond), iron-banded vault door (horizontal bands), slate-blue gable roof with stone gable ends, 18.5k tris.
  Alchemist: stone shop floor with an arched potion window and outside bottle shelves, timber upper floor, moss roof,
  round still-tower with a green rune band and a squat copper dome (no spire), flask sign, 12.4k tris. Both 25 x 25,
  under the 24 cap (Bank top 23.7 at the chimney caps, Alchemist top 23.3). Export after the owner's OK only.
- **FOOTPRINTS v4:** `concepts/25-town/landmarks3/FOOTPRINTS.md` has a new v4 table at the top (Guild Houses, PetStable,
  Paddock, Adventurers' Guild, Bank, Alchemist: centres, plan rot, live yaw, footprints, caps). The v62 text stays below.
- **Greenhaven v76 (H):** compass placed. Rose and drum are at the SuggestedCFrames; the RuinsArch is at the S gate
  (−230, 2, 420). Pet Stable stalls face the Paddock (coordinator). The 8 lot houses are in the open session (placed under
  H's second go); H's v76 note crossed with them, so H checks them and adds door paths.

## 2026-12-16: Meadow fill pass (review section 10)
- New `tools/blender/meadow_props2.py`: 16 props (reeds, 4 boulders, flower patch, 3 bushes, camp market stall, timber lamp
  post, rail + wattle fences, thorn wall, washed-out bridge v2, plain standing stone). Shape checks done in render:
  thorn canes are hooks curling one way (no crossings); wattle is a solid woven panel (no grid); bridge planks dangle,
  the dropped stringer has nothing crossing it.
- New `tools/blender/meadow_horizon.py`: 8-sector ring (skirt from 16 inside the square edge, 3 below the terrain edge
  height, then hills; mid hills r 1400-2300; snow range r 2400-3400), 5.5k tris a sector.
- All 24 uploaded and Approved; ids in ASSETS.md and `models/meadow/{fill,horizon}/ids.json`. Staging script
  `stage_meadow_fill.luau` (G scratch) waits for H's Greenhaven window.
- Lots closed: H checked the 8 lot houses, added cobblestone door paths and saved **Greenhaven v77**.
- **Windmill2 for C's Spin contract** (confirmed, no changes): `tools/blender/windmill_split.py` splits the town windmill
  into Body + Sails (asset 71548607091156, Approved). Script `stage_windmill2.luau` (G scratch) stages it and can swap the
  placed Greenhaven windmill (−120.7, 18.75, −208.6); the Meadow one is H's. Waiting for H's window with the fill staging.
- **Bank + Alchemist approved by the owner** (relayed by the coordinator): exported (`models/town/civic/`), uploaded and
  Approved (Bank 125589906820710, Alchemist 103237046415587). Staging script `stage_civic.luau` (G scratch) joins the
  same Greenhaven window as the Meadow fill, MeadowHorizon and Windmill2 (H's "go" pending; stage only, H places).
- **Greenhaven staging window done** (H's go): Meadow fill ×16 + MeadowHorizon in Assets.Environment.Meadow, Windmill2 in
  Landscape, Bank + Alchemist in Landmarks; sizes match manifests, 0 `_G_`, not saved (H swaps the windmill, places the
  civic pair and saves).
- **Wolf fur v2** for B (lighter, warmer, darker saddle): ColorMaps 119425781513277 / 103555568788282, both Approved;
  new `tools/blender/fur_regions.py` + `tools/fur_relight.py`. ColorMap swap in Assets.Monsters waits for H's go.
- **Greenhaven v79** (H): wolf fur v2 checked and saved; everything staged for the owner's Package publish.
- **WashedOutBridgeV3** (coordinator, M5 review: V2 read as a white slab): V2 was 34 long in a ~16-wide gully, so the
  pier/planks sat inside the cliff and only the pale abutment top showed. V3 (`piece_washed_out_bridge_v3` in
  meadow_props2.py) is sized from a Meadow raycast profile at x = 20; asset 131371677969266 Approved; sheet
  `G-fill/bridge-v3-sheet.png`; staging script `stage_bridge_v3.luau` waits for H's Greenhaven window.
- 86603724386143 = TexturePack generated by the wolf ColorMap swap (see ASSETS.md note).
- V3 staged; H checked it and saved **Greenhaven v83**. Waiting on the owner's Package publish, then H places V3 in the Meadow (shot 06 to follow).

## 2026-12-23 — Plan 1.0 Stage 1: nature kit v2 + Meadow benchmark slice (Blender only, 0 credits)
- **Kit** `tools/blender/nature_kit.py` (31 models): Oak/Birch/Fir × S/M/L (1258–1406 tris), BushRound/Flower/Low
  (380–390), BoulderA–D (48–140), CliffWall/Tall/Corner/Ledge/Spur (370–896, staggered hull strata + upright columns,
  turf painted on top facets), GrassA–C (84–99), Daisy/Buttercup/Lavender/Poppy (145–191), Reeds (122), Waterfall
  (3 rounded strands + foam + wet rocks, 1150), GiantOak 86.5 tall with a root opening (10,972). All inside budget.
  Vertex colour "Col" (sRGB), metaball crowns decimated, faceted stone flat shaded. Run:
  `blender --background --factory-startup --python tools/blender/nature_kit.py -- <outdir>` → kit-trees/small/rocks/giantoak.png.
- **Slice** `tools/blender/nature_slice.py`: 150×150 piece (plateau 26 high with cliffs, waterfall, pool, stream,
  stepping-stone ford, path, giant oak on top; kit models as linked duplicates; 5 slimes from models/slime.glb for
  scale). Layout is mine (H sent none). Views: arrival, ford, oak (player height) + high. Stats in
  `concepts/26-nature-kit-v2/slice-stats.txt`: unique kit tris 27,256; scene instances 233,297 (grass ~104K of it,
  1,100 clumps); ground mesh 46,208 (render only; in game it is Roblox terrain).
- Giant oak limbs rise in a fan (no level side arms → no cross silhouette from below).
- Renders in `concepts/26-nature-kit-v2/` (wip/ = earlier iterations). Nothing exported or uploaded; waits for the owner's look approval.
- **H's layout v2** (concepts/25-town/portal-hub/v4-slice: 604 pieces, heightmap, 5 views) built in Blender with
  `tools/blender/nature_slice_h.py` → `concepts/26-nature-kit-v2/h-layout/` (V1–V5, above, top, slice-h-stats.txt).
  Kit name map H → G: TreeOak/Birch/Pine S/M/L → Oak/Birch/Fir S/M/L; BushBerry → BushFlower; BoulderA/B/C/D →
  BoulderC/B/A/D (fitted per axis); GrassShort/Tall/Seed → GrassC/A/B; FlowerWhite/Yellow/Blue/Pink → Daisy /
  Buttercup / new FlowersBlue / new FlowersPink; CliffWallA/B → CliffWall / new CliffWallB; CliffSpur rebuilt as
  H's 12 × 43 × 12 viewpoint pillar (840 tris). Pieces fitted to H's target sizes; cliffs z-fitted to the level above.
- G changes to H's layout (told H): TreeOakL_001 → (-226, -21) and TreePineL_003 → (-284, -138) (view framing);
  GiantOak yaw -104 → -80 (a buttress root hid the opening from view 5); CliffTall_004 behind the falls lowered to
  y 34.9 so the brook spills over it; waterfall 5.5 in front of the lip point; 6 grass/flower clumps added on the
  spur top; warm PointLight in the hollow; outer banks rendered as 12-stud grass slopes (render only).
- Tris at H's counts: 241.6K for 610 pieces vs H's 174.7K target (trees are 131K). Meets the coordinator's per-model
  budgets; H's tighter per-size targets would need lighter S/M tree, flower and grass LODs.
- H asked for trunk and crown as separate meshes for sway: fine at export (trees are built trunk + crown, then joined).

## 2026-12-23 — Stage 1 quality round (kit v3)

- Coordinator's verdict on v2: plasticine (balloon crowns, weak giant oak, block-row cliffs, plastic waterfall, flat
  light). v3 lives in `tools/blender/nature_v3.py` (builders + painted textures + tests) and
  `tools/blender/nature_slice_v3.py` (H's layout v4 recompose, reuses nature_slice_h).
- **Foliage test A vs B** (`concepts/26-nature-kit-v2/v3/v3-foliage-*.png`): A = dark inner volume + leaf-cluster
  cards (own painted 512² RGBA atlas, 4 tone tiles chosen by position, card normals from the ball field);
  B = solid chunky pads. Picked **A** (reads as leaves; B reads as faceted paper). Oak M A 1,426 vs B 1,566 tris.
- Every tree = 3 meshes, same pivot at the trunk base: `<Tree>_Trunk` (collision), `_Crown` (cards, no collision),
  `_CrownInner` (no collision). LODs: full (L), light (S/M), far (backdrop trees). Bushes: cards + inner (+ buds).
- Roblox docs checked 2026-12-23: AlphaMode.Transparency + MeshPart.Transparency 0 = foliage cut-out with depth
  occlusion (confirmed); SurfaceAppearance.Color tints the ColorMap as a multiplier (confirmed; one leaf atlas for
  oak and birch); importer reads vertex colours, docs show vertex paint with a SurfaceAppearance (blend mode not
  stated); custom split normals surviving import: **not verified** (needs a Studio test import); mesh cap 20K tris.
- Giant oak v3: one seamless bark body (trunk + 6 curving roots sinking into the ground + 5 forking limbs,
  voxel-remeshed and smoothed), twisting bark ridges displaced in, moss on up faces and the root line, tall opening
  with dark hollow and worn rim, layered card crown (11 masses, sky between). ~18K tris (bark 9.3K, crown 6.9K,
  inner 1.9K).
- Cliff v3: 2–3 big vertical masses per piece (rounded-box hulls, one strong fracture sometimes, bevelled), soft
  painted rock texture (box UV, no cells), vertex AO, separate turf cap with a jagged skirt over the lip.
- Waterfall v3: 4 thin streak-textured sheets with gaps and jittered edges, churn cards, two broken foam rings,
  mist puffs, wet rocks. Spray in game is better as a ParticleEmitter (C).
- Light v3: warm low sun (ESE, ~25°), deeper blue sky with soft clouds, haze on every material.
- **Recompose on H's layout v4** → `concepts/26-nature-kit-v2/v3-slice/` (slice-v3-V1…V5, above, top, stats,
  parts). Render-side changes (told H): grass thinned to 70 accent clumps (Roblox grass covers the ground in game);
  the 42 backdrop trees use far versions (~290–390 tris); spur_seat clumps ×0.6; edge banks get height ×0.7–1.35,
  yaw ±8°, scale ±, and rubble at every join (boulder C + boulder A + a low bush: 108 extra pieces); far plane gets
  a ring of low wooded hills at 300–420 plus the tree belt. Light: sun (0.72, -0.40, 0.42), warm, deeper sky.
- Slice tris ~216K for 551 pieces (target ~200K). Over: cliff walls (~920/710 vs 700), bushes (330–520 vs 200–300),
  flowers (145–191 vs 110), L trees ~1.2–1.6K. Easiest further cuts: half the rubble bushes (−6K), flowers to 110
  (−8K), wall hulls n 26 → 20 (−5K).
- Bug fixed on the way: joining parts lost the card UVs (trunk had no UV layer) → every part gets one "UVMap".

## 2026-12-24 — Kit v3 accepted; Roblox import test; coordinator's fixes

- **Import test** (coordinator's go-ahead, free, all Approved): OakL 77766717801261, FirL 108244776192289,
  CliffWall 139163532252484, normal probe 109042067051112. Done in the Meadow window (59574b17) in Edit;
  test Model deleted, place not saved.
  - **Custom normals survive** (probe: three equal quads with normals up / unchanged / down; only "up" is sunlit).
  - The GLB importer makes plain MeshParts with **TextureID**: alpha is ignored there (cards render as squares).
    Leaf/needle cards need a **SurfaceAppearance** (ColorMap = the TextureID, AlphaMode Transparency, part
    Transparency 0): cutout works, settable from Edit script.
  - **SurfaceAppearance drops vertex colour**; TextureID keeps texture x vertex colour; VC-only meshes render VC.
    So: leaves SA (shading painted in the atlas), bark + rock TextureID only, inner volumes + turf VC only.
  - SA.Color tints the leaves. Parts import grey (set Color white). Model pivot: set WorldPivot to the asset
    origin (trunk base / bottom centre). Part names come from the mesh data → the export renames mesh data.
- **Fixes** (`nature_v3.py`):
  - **Oak crown:** one wide mass with 2–3 lobes, saddles between, small rim clumps for sky gaps.
    Limbs run into the lobe centres, and their forks taper to ~0 inside.
  - **Inner volume:** 0.43 scale (was 0.64), firs 0.5. Extra cards underneath and at the lobe ends.
  - **Bark:** long soft vertical ridges, low contrast. Cylindrical UVs on the trunk (trunks had none before),
    projected UVs on the limbs. Vertex colour darkens the roots.
  - **Rock:** one short, wide crack per 14-stud tile, with a shadow side and a lit lip.
    The texture's NaN black band is fixed (`sin**0.8` clamp).
  - **Turf:** ragged two-ring fringe over the lip, toned to the meadow green.
    Copied custom normals are cleared on the turf.
  - **Birch:** fuller crown, a tall oval of clumps up the stem.
  - **Flowers:** `flower_v3`, real petals (5+), small natural clumps, 110–170 tris.
- **Export:** `nature_export_v3.py -- <outdir> [Piece ...]`, one GLB per piece with separate part meshes,
  plus a manifest (tris, size, min, collision, Roblox setup per part).
- **Full kit uploaded (2026-12-24):**
  - 38 Models, all Approved; ids in ASSETS.md ("Nature kit v3 — Meadow") and `models/nature-v3/kit/ids-table.md`.
  - GLBs and manifest (with assetId) are in `models/nature-v3/kit/`. H has the list and the setup and places it.
  - Draft slice with all fixes: `concepts/26-nature-kit-v2/v3b-slice/` (V1, V3, V5).
    About 260K tris for H's 603 pieces; trims are on hold until a phone measurement.
  - Drafts run through `run_one.sh` with `G_DRAFT=1` (half size, 16 samples).

### Stop for the night (2026-12-24) — done / open / next
- **Done:**
  - Import test in the Meadow: test ids above; the test Model is deleted and nothing was saved.
  - Fixes: oak crown, limbs, inner volume and bark; cliff cracks and turf fringe; birch crowns; fir inner
    volume; petal flowers.
  - Full kit v3 uploaded: 38 Models, all Approved. Ids, sizes, parts and setup are in ASSETS.md
    ("Nature kit v3 — Meadow"), `models/nature-v3/kit/ids-table.md` and `manifest.json`.
  - H has the list and the setup.
- **SurfaceAppearance import recipe:**
  - Leaf and needle cards: SA with ColorMap = the part's TextureID, AlphaMode Transparency, Transparency 0,
    DoubleSided on.
  - Bark and rock: TextureID only. A SurfaceAppearance drops the vertex colour.
  - Vertex-colour parts: leave as imported.
  - All parts: Color white. WorldPivot = the asset origin. The GLB arrives yawed 180°.
  - Custom normals survive the import.
- **Open:**
  - The placement file H asked for: final position, yaw and per-axis size of every mesh on layout v5.
  - Slice tris: about 260K in my render (603 pieces); H counts about 206K on layout v5. Trims are on hold until
    a phone measurement.
  - Giant oak root buttresses; the flat fields east of the slice; whether the waterfall Mist part doubles
    C's spray effect (H will compare).
- **Next, in order:**
  1. In `nature_slice_v3.py`, switch off what layout v5 now carries: the grass thinning, the random bank
     height / yaw / scale (`hmul`) and the G rubble in `tweak_layout`. Keep the far trees.
  2. In `H.build`, write a placement JSON from the scene (piece, asset id, position in Roblox axes, yaw,
     per-axis size). Run it once without renders and send it to H.
  3. Ask H before any work in the Meadow window (it holds H's chunk 2, saved as v22).
  4. After the slice: H's next props — the well (~8×9×8), the spring mounds and the WorldChest with its Lid.
- Scripts run as they are: `nature_v3.py`, `nature_slice_v3.py`, `nature_export_v3.py`, through `run_one.sh`.

## 2026-12-24: Meadow props for chunk 2 (Blender only, 0 credits, nothing uploaded)

19 models, all within their triangle limits. Files (repo root): GLBs, `manifest.json` and `tex/` in `models/meadow-v3/`; pictures in
`concepts/30-meadow-models/` (one per model, `WorldChest-open.png`, line-up with a 5.2-stud figure `_lineup.png`).

| Model | Tris / limit | Size W × H × D | Parts |
|---|---|---|---|
| WishingWell | 577 / 600 | 8.02 × 9.35 × 7.84 | Body (collides), Water |
| SpringMound | 476 / 600 | 7.18 × 1.81 × 7.16 | Stones (collides), Water |
| WorldChest | 329 / 600 | 3.08 × 2.51 × 2.19 | Body (collides), Lid |
| Signpost | 349 / 600 | 5.11 × 12.06 × 2.43 | Body (collides) |
| StandingStoneA | 387 / 600 | 4.04 × 10.06 × 3.54 | Stone (collides), Rune |
| StandingStoneB | 384 / 600 | 4.34 × 9.93 × 4.14 | Stone (collides), Rune |
| StandingStoneC | 536 / 600 | 4.11 × 10.14 × 3.75 | Stone (collides), Rune |
| HollowStump | 554 / 600 | 9.18 × 7.11 × 9.06 | Body (collides) |
| MushroomLog | 586 / 600 | 12.15 × 3.99 × 4.51 | Body (collides) |
| BrokenCart | 598 / 600 | 11.9 × 5.35 × 7.49 | Body (collides) |
| BrokenWallA | 480 / 600 | 11.89 × 4.43 × 3.68 | Body (collides) |
| BrokenWallB | 510 / 600 | 11.85 × 4.41 × 3.61 | Body (collides) |
| Beehive | 559 / 600 | 3.05 × 5.01 × 3.13 | Body (collides) |
| LaceFalls | 464 / 700 | 7.32 × 28.81 × 5.39 | Sheets, Foam, Mist, Rocks |
| Willow | 1092 / 1400 | 24.65 × 34.82 × 23.55 | Trunk (collides), Crown, CrownInner |
| LilyPadsA | 145 / 160 | 7.55 × 0.44 × 7.37 | Pad (collides), Small |
| LilyPadsB | 158 / 160 | 6.96 × 0.99 × 6.54 | Pad (collides), Flower |
| GiantPumpkin | 678 / 700 | 17.39 × 16.77 × 18.18 | Body (collides) |
| SunflowerClump | 204 / 240 | 4.2 × 8.26 × 2.43 | Body |

Size notes: heights include 0.1–0.6 studs below ground, so the feet sink in. Lace Falls is wider and deeper than the brief (7.3 × 5.4
instead of 6 × 3) because of the foam and rocks; its water is 6.1 wide. The cart is 5.4 high (brief: 6). The sunflowers are 2.4 deep (brief: 4).

**Scripts:** `tools/blender/meadow_v3_props.py` (models, export, renders) and `meadow_v3_lib.py` (atlas, mesh helpers, painted light).
From `frontier-legends/`: `blender --background --factory-startup --python tools/blender/meadow_v3_props.py -- <glb dir> <picture dir> <mode> [names] [view=tag,azimuth,elevation]`,
mode = `export`, `render`, `sheet`, joined with `+`. `G_DRAFT=1` = small fast renders, `G_OPEN=1` = chest with the lid open.
Export takes seconds. Do not run two exports into one folder at once (both write the manifest).

**Import (coordinator / H):**
- **Front:** faces local −Z after the import. The nature kit faces +Z and is placed with yaw + 180. **These models need no + 180.**
- `size` and `min` in the manifest are in Roblox axes after the import. Pivot = ground centre = the asset origin.
- **Material `props`:** TextureID only, no SurfaceAppearance (it drops the vertex colour). Every GLB carries the same 512² atlas
  `meadow_props_tex`; after the upload, point all `props` parts at one TextureID to save memory.
- **`lace`, `foam`, `mist`, `willow`:** SurfaceAppearance with ColorMap = the part's TextureID, AlphaMode Transparency, DoubleSided.
- **`vc`** (Water, Rune, CrownInner): vertex colour only, leave as imported.
- `doubleSided: true` in the manifest: switch on MeshPart.DoubleSided (LilyPadsB flower, sunflowers).
- **Collision:** PreciseConvexDecomposition for HollowStump, GiantPumpkin (doors stay open), Signpost, BrokenCart, both walls and
  the willow trunk (its hull is 14 wide). The default hull is enough for the rest.
- **WorldChest `Lid`:** hinge = bottom back edge of the part's box (local +Z). Inside is lined and visible when open.
- **Standing stones `Rune`:** a separate part, can be set to Neon while the stone hums.
- **LaceFalls:** scroll `Sheets` along V for the flow. Drop `Mist` if C's spray effect is used.

**Checked:** each GLB read back (triangles, sizes, part names, vertex colours against the manifest; 0 problems); renders are made from the
GLBs with back faces hidden. **Not checked:** nothing has been imported into Roblox yet.

## START HERE next session (updated 2026-12-24)

1. The Meadow props above wait for the coordinator's check and upload. Start with **one** import test (WorldChest: front, `Lid` axes,
   colours), then the rest. After that: ids into ASSETS.md and the manifest, as for the nature kit.
2. **For session I, not fixed by me:** `ActivityController.setLid` turns the lid by `math.rad(-100)` round the back edge. By calculation
   (lock side at −Z) that swings the front DOWN into the chest; it should be `+100`. Not tested in Studio.
3. Left in `MEADOW-MODELS.md`: Lamb (skipped, needs B's animation), rope bridge, old watchtower, tall cliff blocks, giant acorn,
   giant's chair, shepherd's hut, barn and windmill. `CHUNK1-MODELS.md` is not started.
4. From the kit round, still open: see "Stop for the night (2026-12-24)" above; its step 4 (well, springs, chest) is done.

**Coordinator, 2026-12-24:** the lid angle in `ActivityController.setLid` is fixed (`math.rad(100)`) and seen open in Play. 15 Meadow props are uploaded and placed; ids in `docs/ASSETS.md`.
