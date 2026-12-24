# 3D assets (models phase)

All are Roblox Model assets owned by the place creator. They are made with Higgsfield (GPT Image 2.6 for a clean reference, then Hyper3D Rodin Gen-2.5 Fast, 10K tris, PBR), uploaded via Open Cloud, and normalized into `ServerStorage.Assets` (see `docs/CONTRACTS.md` → Models phase).
The source GLBs are in `../models/`. Reference PNGs are in `../concepts/15-3d/refs/`.

| Asset in place | Roblox asset id | Source GLB |
|---|---|---|
| Weapons/Sword_0 | 105136797501311 | sword-starter.glb |
| Weapons/Sword_1 | 126568162523775 | sword-iron.glb |
| Weapons/Sword_2 | 91815464696340 | sword-royal.glb (pilot) |
| Weapons/Daggers_0 | 100538861135649 | dagger-starter.glb |
| Weapons/Daggers_1 | 113155281139258 | dagger-iron.glb |
| Weapons/Daggers_2 | 80352050128942 | dagger-royal.glb |
| Weapons/Bow_0 | 102154351532360 | bow-starter.glb (v2, plain steel; v1 was 128886867275401 / bow-starter-v1.glb) |
| Weapons/Bow_1 | 105647360774807 | bow-iron.glb (v2, dark iron with runes; v1 was 73435562285055 / bow-iron-v1.glb) |
| Weapons/Bow_2 | 126463115220589 | bow-royal.glb |
| Weapons/Staff_0 | 136846008039302 | staff-starter.glb |
| Weapons/Staff_1 | 134022722978345 | staff-iron.glb |
| Weapons/Staff_2 | 123425848079778 | staff-royal.glb |
| Weapons/Shield_0 | 124502113233430 | shield-starter.glb |
| Weapons/Shield_1 | 102897657911853 | shield-iron.glb |
| Weapons/Shield_2 | 140564533197240 | shield-royal.glb |
| Weapons/Sword_3_Frost | 121556729111197 | elemental-sword-frost.glb |
| Weapons/Sword_3_Inferno | 116086737574120 | elemental-sword-inferno.glb |
| Weapons/Daggers_3_Frost | 119398604466230 | elemental-dagger-frost.glb |
| Weapons/Daggers_3_Inferno | 72339293386732 | elemental-dagger-inferno.glb |
| Weapons/Bow_3_Frost | 101987048083919 | elemental-bow-frost.glb |
| Weapons/Bow_3_Inferno | 135553705143601 | elemental-bow-inferno.glb |
| Weapons/Staff_3_Frost | 94674315560774 | elemental-staff-frost.glb |
| Weapons/Staff_3_Inferno | 135841306603297 | elemental-staff-inferno.glb |
| Weapons/Shield_3_Frost | 77102441002965 | elemental-shield-frost.glb |
| Weapons/Shield_3_Inferno | 98847418318978 | elemental-shield-inferno.glb |
| Monsters/forest_slime | 98216478614552 | slime.glb |
| Monsters/wild_wolf | 81035831782116 | `models/wolf-rig/export/wolf_rigged.fbx`: RIGGED (22 bones, `Rig = "Wolf"`, full mesh + `WolfMesh_LOD` 3.5K tris). In Greenhaven since place v87 (2026-12-23). The static pilot wolf.glb was 97964372283250. The other Places get it through the Assets package (below). |
| Monsters/wild_wolf_veteran | 129722453434333 | `models/wolf-rig/veteran/export/wolf_rigged.fbx`: RIGGED, as above. In Greenhaven since v87. The static wolf-veteran.glb was 83455729189520. |
| Monsters/thornback_boar | 123583074592878 | boar.glb |
| Monsters/thornback_boar_veteran | 135459209398610 | boar-veteran.glb |
| Monsters/cave_spider | 77784173114755 | spider.glb |
| Monsters/cave_spider_veteran | 70698992048496 | spider-veteran.glb |
| Monsters/meadow_rabbit | 138801382308242 | rabbit.glb (2026-12-15: baked 1.5x bigger to fit `Look.Size` 2.4, now 1.03 × 2.40 × 2.33; was 1.6 tall) |
| Monsters/ridge_goat | 98150889078393 | ridge-goat.glb (2026-12-16; Rodin from `concepts/07-monsters/ridge-goat-clean.png`; baked 2.45 × 3.20 × 4.03 to `Look.Size` 2.4 × 3.2 × 4.5, pivot bottom centre, head -Z; staged, not saved) |

## School crests (on the map, not in `ServerStorage.Assets`)

Each hall in `Workspace.Map.GreenhavenTown.SchoolQuarter` has a `CrestPlaque` Model (one MeshPart `Mesh`, attributes `School` and `AssetId`), mounted on the front of the hall's `Crest` panel.
- The plaque's pivot is the centre of its back face, and its LookVector (-Z) is the front, facing out of the door.
- The Shadows and Hunt roofs overhang the door gable, so those two `Crest` panels were moved from inside the roof onto the roof's outer gable triangle.

| Hall (school) | Roblox asset id | Source GLB | Plaque size (W × H × D studs) |
|---|---|---|---|
| HallOfTheShield (Sword, red lion) | 88055112839609 | crest-sword.glb | 3.49 × 4.6 × 1.02 |
| HallOfShadows (Daggers, gold panther head on violet; v2, 2026-12-16) | 137783472745459 | crest-daggers-v2.glb | 2.85 × 3.68 × 1.09 (staged: `ServerStorage.Assets.Environment.Crests.Crest_Daggers`; H swaps it in) |
| ~~HallOfShadows v1 (crescent + dagger)~~ retired: crescent banned | 135958929410147 | crest-daggers.glb | 3.53 × 4.6 × 0.61 |
| HallOfTheHunt (Bow, green stag) | 92138208268447 | crest-bow.glb | 3.17 × 4.0 × 0.94 |
| HallOfTheArcane (Staff, blue crystal) | 80236006621776 | crest-staff.glb | 3.53 × 4.6 × 0.84 |

To re-insert one: `insert_asset` by id. It arrives as a package, so delete its PackageLink. Then apply the conventions in CONTRACTS (pivot, orientation, size).

Import notes (session G, 2026-12-15):
- Upload with `open_cloud_invoke` POST `/assets/v1/assets` (assetType Model, creator userId 11144651430) from `models/`, which is an approved upload folder in Studio's MCP Permissions. Then poll `/assets/v1/operations/<id>`.
- A Rodin GLB arrives in Studio as `Model > Mesh_Node > Mesh` at 1 GLB unit = 1 stud, with no fixed facing. Find the facing by raycasting the mesh in Workspace, or with a `screen_capture` (it renders properly now).
- On all four crests the front is mesh-local -Z. Bow_0 had its string already on local +Z. Bow_1 had its string on local -X, so it was turned +90° about Y.

## Elemental tier (tier 3, slice 5c) import notes
- Refs: `../concepts/17-elemental/`. GLBs: `../models/elemental-*.glb`.
- Lengths (tier 3 is not in the CONTRACTS table; chosen one step above tier 2): Sword 4.9, Daggers 2.3, Bow 5.0, Staff 6.5, Shield height 2.9.
- Grip pivots measured on each mesh: sword and dagger at the middle of the grip, bow at the riser centre, staff at 30% from the foot (as Staff_0..2).
- Shield_3_* are built like Shield_0..2 (`SHIELD.AssetFrontIsPlusZ = true`): the emblem side is pivot +Z, the pivot sits on that front face, the straps are toward -Z.

## Environment props (`ServerStorage.Assets.Environment`, for session H; 2026-12-15)
Refs are in `../concepts/20-environment-props/`; GLBs are `../models/env-*.glb`. H places clones on the map.
- Every model: one MeshPart `Mesh` with a SurfaceAppearance, Anchored, no PackageLink.
- Pivot: WorldPivot is identity at the **bottom centre**. -Z is the front.
- Scale: the size at scale 1 is in the table. H may `ScaleTo` placed copies.
- Attributes: Kind = "Environment", AssetId.

| Asset | Roblox id | GLB | Size at scale 1 (x × y × z) | Collision |
|---|---|---|---|---|
| ArcheryTarget | 103177977354035 | env-archery-target.glb | 4.00 × 5.46 × 4.64 (the A-frame back leg makes it deep) | solid |
| HayBale | 113708421612539 | env-hay-bale.glb | 4.00 × 1.99 × 2.28 | solid |
| WeaponRack | 100753693644930 | env-weapon-rack.glb | 5.00 × 4.00 × 1.80 (stretched to fit around the 5 × 3.5 × 1.6 Rack) | solid |
| OakA | 112918101129078 | env-oak-broad.glb | 26.0 × 20.8 × 23.4 | invisible `TrunkCollider` cylinder only (Ø4.4, 8 tall); the mesh is non-collidable |
| OakB | 129531352312714 | env-oak-tall.glb | 16.0 × 34.0 × 16.5 | `TrunkCollider` only (Ø3.1, 12 tall) |
| BoulderA | 86668785009777 | env-boulder.glb | 6 × 4 × 5 | solid |
| BoulderB | 86668785009777 | env-boulder.glb | 9 × 5 × 7 (same mesh turned 90°) | solid |
| BoulderC | 86668785009777 | env-boulder.glb | 4 × 3 × 4 (same mesh turned 180°) | solid |
| HealingHerb | 85048749554648 | env-herb-plant.glb | 1.65 × 1.80 × 1.48 | none (decor; CanQuery off) |
| Lupin | 107622933461819 | env-lupin.glb | 1.68 × 2.50 × 1.91 | none, no shadow |
| Daisy | 94535556933497 | env-daisy.glb | 1.37 × 1.00 × 1.37 | none, no shadow |

Fitting rules:
- Uniform fit inside H's box: dummy, hay, oaks and flowers.
- Uniform fit by width and height: target.
- Exact non-uniform size: rack and boulders.

The barrel and crate (#11) were skipped, per H's note that plain parts are fine.

Monster: `Monsters/training_dummy`, id 113121975787181, env-training-dummy.glb.
- Size 2.50 × 4.98 × 1.51, which fits `Look.Size` 2.5 × 5 × 2.5 at scale 1.
- Pivot at the bottom centre, -Z front. Non-collidable like the other monster meshes (the hitbox is MonsterService's root).
- Straw body, burlap head, rope bindings. The arms hang down, with no crossbar and no chest emblem.
(Names follow H's convention, changed on 2026-12-15: OakA = broad, OakB = tall, BoulderA/B/C = M/L/S, HealingHerb.)

## Skill icons (Image assets; 2026-12-15)
- Format: 512×512 PNGs with the baked gold frame cropped off; SkillSlot draws its own frame.
- Sources: originals are in `../concepts/19-skill-icons/<skillId>.png`; the upload versions are in `upload/`.
- Usage: `Image = "rbxassetid://<id>"`.
- Passives aren't included; they come later.

| Skill id | Image id |
|---|---|
| sword_heavy_slash | 87094908485867 |
| sword_shield_charge | 116706955166473 |
| sword_counter_strike | 119152731230279 |
| sword_defensive_stance | 78908217151046 |
| daggers_quick_strike | 101963900495689 |
| daggers_shadow_dash | 108409635052888 |
| daggers_backstab | 83525009313241 |
| daggers_smoke_escape | 112551728243407 |
| bow_piercing_shot | 137955393604227 |
| bow_hunters_mark | 120940501958522 |
| bow_multi_shot | 82602477004728 |
| bow_explosive_arrow | 108259584060259 |
| staff_fireball | 74350738135043 |
| staff_ice_spear | 95761570131841 |
| staff_mending_light | 110545309002258 |
| staff_lightning_burst | 102613845190910 |

## Ancient Ruins dungeon (2026-12-15, Greenhaven place v31)
- Refs: `../concepts/20-ruins/`. GLBs: `../models/ruin-*.glb`, `../models/ruins-chest.glb`.
- Every model: one MeshPart `Mesh` with a SurfaceAppearance. Pivot at the **bottom centre** (under the feet for monsters), -Z front.
- Monsters: non-collidable and Massless, like the other monster meshes.
- Height matches `Look.Size.Y` at scale 1, like the other monsters. Width overflows where the weapon or shield sticks out.

| Asset | Roblox id | GLB | Size at scale 1 (x × y × z) | Notes |
|---|---|---|---|---|
| Monsters/ruin_skeleton | 98481697755141 | ruin-skeleton.glb | 4.89 × 5.50 × 2.60 | Kite shield faces -Z. Look 2.4 × 5.5 × 2; the sword out to the side makes it wider. |
| Monsters/ruin_skeleton_veteran | 82581657382110 | ruin-skeleton-veteran.glb | 3.50 × 5.50 × 2.53 | Crested helmet, breastplate, round shield. |
| Monsters/ruin_warden | 71627645221984 (v2; v1 was 121014101417028) | ruin-warden-v2.glb | 9.28 × 10.00 × 5.56 | Boss. Look 5 × 10 × 4; the mace and tower shield widen it. v2 (2026-12-15): the shield emblem is concentric rings with rune ticks (the old stem-and-crossbar read like an ankh). |
| Environment/RuinsChest | 103040691414846 | ruins-chest.glb | 4.00 × 2.34 × 2.89 | Collidable, anchored, PrimaryPart = Mesh (PivotOffset at the bottom). The lock faces -Z. Tag the placed copy `DungeonChest` (DungeonService attaches its prompt to the PrimaryPart). |

### Ancient Ruins props (Greenhaven place v35; gate slab v36, `ServerStorage.Assets.Environment`)

Every prop: pivot at bottom centre, front at -Z, anchored, Kind="Environment", AssetId attribute. Each is one MeshPart "Mesh" unless the notes say otherwise. GLBs are in `models/`. Sizes follow H's blockout spec (H → G message, 2026-12-15).

| Model | Asset id | GLB | Size (X × Y × Z) | Collide | Notes |
|---|---|---|---|---|---|
| RuinColumn | 92247685200472 | ruin-column.glb | 3.50 × 20.00 × 3.50 | yes | |
| RuinColumnBroken | 126244568280530 | ruin-column-broken.glb | 3.50 × 11.00 × 3.50 | yes | |
| RuinColumnDrum | 95526167637079 | ruin-column-drum.glb | 7.00 × 3.50 × 3.50 | yes | lies along X |
| RuinArch | 75789306193874 | ruin-arch.glb | 30.6 × 22.00 × 8.00 | colliders | Inner opening between the pier shafts is 16 wide, so the outer width is 30.6, not 24: the mesh piers are thick. The mesh doesn't collide. Invisible PierColliderL/R (x outside ±8, y 0–14.5) and LintelCollider (full width, y 14.5–22) keep a 16 × 14.5 opening. The arch is round: springline about 13.2, crown about 17.8. The pier bases and capitals jut about 0.8 into the opening visually. |
| RuinGateSlab | 101603414725245 | Blender, tools/blender/ruin_gate_slab.py; ring Rodin asset 134353104322227 (ruin-gate-slab.glb; Ring MeshId 124230844341457) | 16.00 × 14.60 × 1.50 | yes | Blender slab (Greenhaven v36, built by the coordinator): deeper grooves, a recess for the ring, chipped edges, Slate (70, 72, 74). The Rodin rune ring sits on the -Z face at z -1.0. Pivot is bottom centre, front -Z. The old parts placeholder is at `ServerStorage.RuinGateSlab_Placeholder` until the owner signs off. |
| RuinBrazier | 86633020937968 | ruin-brazier.glb | 3.00 × 4.50 × 3.00 | yes | Bowl top at about 4.5 for H's fire |
| RuinTorchSconce | 84999612683801 | ruin-torch-sconce.glb | 1.00 × 2.50 × 1.20 | no | The wall plate is at +Z (back) |
| RuinRubbleL | 134599089575943 | ruin-rubble.glb | 8.00 × 3.00 × 8.00 | no | |
| RuinRubbleS | 134599089575943 | ruin-rubble.glb | 5.00 × 2.00 × 5.00 | no | Same mesh, turned 180° |
| RuinPlinth | 83479377196409 | ruin-plinth.glb | 7.00 × 3.00 × 3.50 | yes | |

CollisionFidelity is Default for all of them.

## Whispering Forest + Forest Guardian (2026-12-15, Greenhaven place v41)
Refs are in `../concepts/22-forest-guardian/`. Every model is one MeshPart `Mesh` with a SurfaceAppearance, CanCollide false and CanQuery false, plus the helper parts listed in the notes. Pivot is at the bottom centre (under the feet for the Guardian), front -Z. Attributes are `AssetId` and `Kind`.

| Asset | Roblox id | GLB | Size (X × Y × Z) | Notes |
|---|---|---|---|---|
| Monsters/forest_guardian | 117565923625427 | forest-guardian.glb (Rodin 8K) | 18.57 × 18.00 × 8.31 | Target was 12 × 18 × 10. It's scaled evenly to 18 tall, so the outstretched arms make it wider (18.6). `Core` is a separate Neon ball (Ø1.5, (105,170,40), Transparency 0.3) with a PointLight, in the chest at (0, 10.3, -2.3), visible through the bark opening. For a glow pulse, tween `Core.Color`/`Transparency` or `PointLight.Brightness`. |
| Environment/ElderTree | 87490167873162 | elder-tree.glb (Rodin 8K) | 36.0 × 50.0 × 36.0 | The mesh doesn't collide. `TrunkCollider` is an invisible cylinder, 18 tall, Ø11, at y 9. |
| Environment/FernClump | 84617155812803 | fern-clump.glb (Rodin 2K) | 4.0 × 2.5 × 4.0 | Non-collidable |
| Environment/WitheredHeartwood | 130556727531175 | withered-heartwood.glb (Rodin 8K) | 34.0 × 45.0 × 34.0 (46 with the crown) | `TrunkCollider` is an invisible cylinder, 20 tall, Ø12. `GlowCore` is a Neon ball (Ø3.4, (120,235,90)) with a PointLight (range 18), in the front hollow at (0, 11, 0.6). `LeafCrown` is a Model of 8 Ball parts (LeafyGrass, (92,142,62)), Transparency 1, with no collision, query or shadow, and attribute `BloomHidden=true`, at y 33–46. To bloom it, set the balls' Transparency to 0. |

## NPC clothing (classic Shirt/Pants Image assets, 2026-12-15)
Templates are in `../concepts/21-npc-looks/upload/`. The generator is in `../concepts/21-npc-looks/src/`. All 24 passed moderation (Approved). They're used by the R15 NPC rigs in Greenhaven v41 (`rbxassetid://<id>`).

| NPC | Shirt | Pants |
|---|---|---|
| captain_aldric | 87078891935463 | 134260355852495 |
| elder_maren | 118579260904394 | 96500413469627 |
| guildmaster_rhea | 84106272422574 | 98485040113875 |
| smith_borin | 106293078679088 | 131474036174337 |
| merchant_lina | 124436835493885 | 123610381833180 |
| innkeeper_tom | 110452150867366 | 106750896480788 |
| hunter_kael | 112629986508903 | 113593111520619 |
| miner_greta | 118685557674015 | 121544994890104 |
| trainer_sword (Ser Bastian) | 97914449044683 | 128429413679942 |
| trainer_daggers (Nyx) | 97226037591849 | 93551634489634 |
| trainer_bow (Ilsa) | 92922656056012 | 103415414976012 |
| trainer_staff (Magister Orrin) | 75476161524715 | 133167776994875 |

## Greenhaven town kit, pass 1 (G, Task 12; owner-approved 2026-12-16)
Location: `ServerStorage.Assets.Environment.TownKit`, saved in Greenhaven v52. Blender `tools/blender/town_kit.py`, with GLBs in `models/town/`.

Each piece is a Model of white MeshParts with vertex colours, SmoothPlastic and anchored. Attributes: Kind=TownKit, AssetId, Tris.

- **Pivot:** WorldPivot is the snap point. `PivotTo(CFrame.new(p) * CFrame.Angles(0, yaw, 0))` faces the front toward -Z.
- **Snap points** (in the piece's own frame) are in `models/town/kit-manifest.json` → `snap_from_bbox_bottom_centre`.
- **Grid:**
  - bay 8;
  - stone ground floor 11 (plinth 1.2), with 1×1 quoin corners;
  - jetty 1 out;
  - timber upper floor 8 (2×2 corners);
  - roof span 20 at 57°, ridge 15.4 above the plate.
- **Separate parts:** DoorLeaf, Glass and Glow have no collision; so does the TreeTown Canopy. Trunk is the collider.

| Piece | Asset id | Parts | Size (X×Y×Z) | Tris |
|---|---|---|---|---|
| StoneWallDoor | 89477821570307 | Wall + DoorLeaf | 8×11×1.3 | 944 |
| StoneWall | 111363929928685 | Wall | 8×11×1.3 | 408 |
| StoneWallWindow | 110428062120692 | Wall + Glass | 8×11×1.35 | 560 |
| StoneCorner | 92297587438821 | Corner | 2.3×11×2.3 | 408 |
| Steps | 76795978822428 | Steps | 5.4×1.2×3 | 132 |
| JettyBeam | 83156426545233 | Jetty | 8×3.007×2.25 | 340 |
| JettyCorner | 124881091839220 | Jetty | 2.25×1×2.25 | 88 |
| TimberWall | 97538249763632 | Wall | 8×8×0.85 | 352 |
| TimberWallWindow | 78516459181595 | Wall + Glass | 8×8×1.1 | 592 |
| TimberCorner | 136387730019239 | Corner | 2.05×8×2.05 | 144 |
| GableInfill | 92249302320357 | Wall + Glass | 20×15.199×0.88 | 504 |
| Dormer | 124829365089763 | Dormer + Glass | 5.8×7.888×6.073 | 300 |
| RoofBay_Slate | 129378346967378 | Roof | 23.6×20.273×8 | 628 |
| RoofBay_Terracotta | 76241600487179 | Roof | 23.6×20.273×8 | 628 |
| RoofBay_Moss | 96369102119511 | Roof | 23.6×20.273×8 | 628 |
| RoofGableEnd_Slate | 131572814551483 | Roof | 23.6×20.773×4.15 | 652 |
| RoofGableEnd_Terracotta | 106774494587082 | Roof | 23.6×20.773×4.15 | 652 |
| RoofGableEnd_Moss | 131164772635198 | Roof | 23.6×20.773×4.15 | 652 |
| RoofHipEnd_Slate | 140365905169072 | Roof | 23.6×20.273×12.1 | 246 |
| RoofHipEnd_Terracotta | 132517196471965 | Roof | 23.6×20.273×12.1 | 246 |
| RoofHipEnd_Moss | 76314405391367 | Roof | 23.6×20.273×12.1 | 246 |
| ChimneyTall | 90631638167780 | Chimney | 3.2×10.65×3.2 | 292 |
| ChimneyShort | 102596784763449 | Chimney | 3.2×7.65×3.2 | 248 |
| WindowBox | 75203264376615 | Box | 3.648×1.787×1 | 336 |
| Awning | 90464906610762 | Awning | 6.4×2.572×3.087 | 516 |
| SignBracket | 124706375112432 | Bracket + Board | 0.7×5.068×3.6 | 372 |
| WallLamp | 135113600441249 | Lamp + Glow | 0.935×2.18×1.918 | 162 |
| StreetLamp | 138957875891332 | Lamp + Glow | 1.5×10.28×3.2 | 246 |
| Barrel | 139771853917641 | Barrel | 2.72×3.4×2.652 | 344 |
| Crate | 94831287249274 | Crate | 2.4×2.4×2.4 | 320 |
| Sacks | 108793898473368 | Sacks | 3.567×2.115×2.673 | 360 |
| Cart | 102782963747609 | Cart | 5.11×3.32×7.35 | 720 |
| Planter | 112078497628592 | Planter | 4.4×3.387×4.4 | 380 |
| Bench | 124147288586836 | Bench | 6.8×4.2×2.2 | 396 |
| TreeTown | 123009928488129 | Trunk + Canopy | 11.589×13.774×10.893 | 1790 |
| TreeTownCloud | 76634753775568 | Trunk + Canopy (smooth cloud canopy, per-vertex colour) | 12.91×15.33×13.17 | 1630 |

> TreeTown (pass 1) shows faceted in Studio because the old export flattened its shading. TreeTownCloud is the smooth version: use it instead.

## Greenhaven landmarks, pass 1 (G, 2026-12-16; owner approved «Да, утверждаем»)
- **Location:** `ServerStorage.Assets.Environment.Landmarks`. Saved in Greenhaven v54.
- **Source:**
  - Blender script `tools/blender/town_landmarks.py` (`-- <dir> forge guild tavern --export models/town/landmarks`).
  - GLBs and manifests `models/town/landmarks/Landmark_<Name>.{glb,json}`.
  - Preview sheet `concepts/25-town/landmarks/landmarks-sheet.png`.
- **Placement:** each model's origin is its world anchor at ground level, with axes already world-aligned (front = north = −Z for Forge and Tavern; east = +X for the Guild).
  - Place with `model:PivotTo(CFrame.new(X0, groundY, Z0))`, no rotation. The `AnchorWorld` attribute holds (X0, 0, Z0).
- **Part settings:**
  - Visual MeshParts: CanCollide false, CanTouch false, CollisionFidelity Box, CanQuery true (Glow false). Glass and Glow cast no shadow. Glow is Neon.
  - `Collision` folder: invisible Parts (CanCollide true, CanTouch false, CanQuery false, CastShadow false). Walls have their door gaps left open; roofs are 2 sloped slabs.
- **Gameplay parts:** separate MeshParts with **no tags**. Their PivotOffset is set to the bottom centre. H moves the tags and attributes onto them.

| Model | Asset id | Anchor X0, Z0 | Tris | MeshParts | Collision boxes | Gameplay parts (local bottom centre → world X, Z) |
|---|---|---|---|---|---|---|
| Forge | 76863682551208 | −164, 332 | 13,248 | Stone, Timber, Roof, Plaster, Trim, Glass, Glow, Anvil, ToolRack | 23 | Anvil (−6.5, 0, −2) → (−170.5, 330); ToolRack (0.4, 0, −8.6) → (−163.6, 323.4), no WeaponRack tag |
| AdventurersGuild | 90483582541289 | −328, 224 | 44,676 | Stone, Stone2, Stone3, Timber, Roof, Plaster, Trim, Glass, RegistrarDesk | 11 | RegistrarDesk (24.75, 0, −2.1) → (−303.25, 221.9), top +4.5 |
| Tavern | 89954754958611 | −160, 268 | 30,020 | Stone, Timber, Roof, Plaster, Trim, Glass, Glow, BarCounter | 23 | BarCounter (1, 0, 8.95) → (−159, 276.95), 26.6 long on X, top +4.8 |

## Greenhaven landmarks, pass 2 (G, 2026-12-16; owner approved «Да, утверждаем»)
- **Location:** `ServerStorage.Assets.Environment.Landmarks` (next to pass 1). Saved in Greenhaven **v56**.
- **Source:** `tools/blender/town_landmarks2.py` (`-- concepts/25-town/landmarks2 --export models/town/landmarks`);
  GLBs + manifests `models/town/landmarks/Landmark_<Name>.{glb,json}`; sheet `concepts/25-town/landmarks2/landmarks2-sheet.png`.
- **Placement / part settings:** same as pass 1 (`PivotTo(CFrame.new(X0, groundY, Z0))`, no rotation; visual MeshParts
  no collision; `Collision` folder of invisible Parts). Extra: names ending in `Cyl` are Cylinder colliders (Waystone
  steps, Arcane drum). Neon parts: Glow / Runes / Crystal (#6FE3FF; HallOfShadows Glow violet 190,140,255); Runes,
  Crystal, Ring, Glow have CanQuery false. Gameplay parts have no tags, PivotOffset = bottom centre.
  `CrestPlaque` is oriented so LookVector = outward from the door wall.
- All moderation Approved.

| Model | Asset id | Anchor X0, Z0 | Tris | Collision | Gameplay parts / spots (world) |
|---|---|---|---|---|---|
| GeneralStore | 88715798163858 | −168, 205 | 8,872 | 14 | Ledger (−173.9, 207.5) bottom +4.0; Counter top +4.0; Lina (−160.2, 205.2) +0.35 |
| Waystone | 136410884091093 | −230, 230 | 7,122 | 5 | WaystoneBase (−230, 230) bottom +3.0, 7×4×7; crystal static |
| NorthGate | 128291167906919 | −230, 110 | 29,288 | 7 | GateLeaves (no collision); WallEndW (−258, 110), WallEndE (−202, 110); passage 16.1 × 18 |
| MeadowGate | 74515479622861 | −50, 110 | 13,900 | 5 | opening 24, clear 15 |
| HallOfTheShield | 93952078780151 | −84, 188 | 23,222 | 16 | CrestPlaque (−66.86, +13.4, 188) look +X; Bastian (−94.5, 188); rack (−88, 175.4) |
| HallOfTheArcane | 122339839582240 | −81.8, 140 | 15,184 | 9 | CrestPlaque (−68.46, +17.2, 140) look +X; Orrin (−91.6, 140); rack (−83, 130.2) |
| HallOfShadows | 100086407887588 | −15.4, 139 | 15,266 | 8 | CrestPlaque (−30.34, +23.0, 139) look −X; Nyx (−4.5, 139); rack (−10, 131.4) |
| HallOfTheHunt | 135492387652081 | −16.4, 187 | 18,860 | 10 | CrestPlaque (−30.34, +24.2, 187) look −X; Ilsa (−5, 190.5); rack (−14, 201.8) |
| MarketStallA (kit) | 106476461484267 | — | 692 | 6 | origin = stall centre, counter faces +Z, top +3.5 |
| MarketStallB (kit) | 85820750671101 | — | 520 | 6 | same as A (lean-to roof) |

## Greenhaven town wall kit (G, 2026-12-16)

Blender kit (`frontier-legends/tools/blender/town_walls.py`), light stone to match the gates. GLBs and manifests in
`models/town/walls/Wall_<Name>.{glb,json}`; staged as Models in `ServerStorage.Assets.Environment.Walls` (visual
MeshParts CanCollide false, invisible `Collision` folder; pivot = ground on the wall centre line, LookVector = outside;
attributes Kind = WallKit / WallDecor, AssetId, Tris). Placement for the whole ring: `concepts/25-town/walls/WALL-PLACEMENT.md`.

| Piece | Asset id | Tris | Notes |
|---|---|---|---|
| Segment16 | 96255638306377 | 996 | straight wall 16, walkway 12, merlons both faces to 15 |
| Segment8 | 101355444901931 | 580 | |
| Segment4 | 81212569353878 | 440 | filler |
| Berm16 | 104876128147047 | 166 | earth bank on the outer face, same CFrame as a segment, no collision |
| Corner | 108528139287427 | 732 | corner block 5 x 5 |
| Bend | 93493495050314 | 732 | joint pier 4.4 x 4.6 (gate joins, bends) |
| EndCap | 123691363954680 | 420 | free end with buttress (+x) |
| StepDown | 126473699290410 | 764 | 12 > 9 > 6 |
| Low16 | 120397442524954 | 292 | low wall 6 tall |
| TowerSquare | 136094930926185 | 1666 | 9 x 9 x 20, low slate roof |
| TowerRound | 114863028866477 | 1206 | r 4.6 x 20, flat crenellated top, cylinder collider |
| Banner | 88928819868288 | 224 | origin top centre, hangs on -Z |
| LampBracket | 96867870542837 | 162 | Glow part = Neon |
| Ivy | 73567751771093 | 360 | origin bottom centre on the face |
| FloorPlank8 | 127567643458331 | 252 | interior floor 8 x 8, top 0.2, collision box 0.2 (owner approved) |
| FloorPlank4 | 114217924956447 | 132 | 4 x 8 filler (yaw 90 for an 8 x 4 strip) |
| StoneFlag8 | 115138989560779 | 192 | stone flags 8 x 8 (Forge smithy) |
| Threshold4 | 136146086391938 | 12 | door ramp 0 > 0.2 over 0.8, high side -Z, no collision |

## Hub portal gates (G, 2026-12-16, owner approved)

Blender (`frontier-legends/tools/blender/town_portals.py`), preview `concepts/25-town/portals/portals-sheet.png`.
GLB + manifest `models/town/portals/Portal_<Zone>.{glb,json}`; staged in `ServerStorage.Assets.Environment.Portals`
(attributes Kind = PortalGate, Zone, Side, AssetId, Tris). Pivot = ground on the wall centre line; zone side = -Z
(LookVector); 26 wide, the wall kit butts on at X +-13. Parts: Stone (vertex colours), Glow (Neon, theme colour),
PortalSurface (plain Part 12 x 14.5 x 0.2 at pivot (0, 7.25, 0), Glass, theme colour, Transparency 0.4,
CanCollide off, CanTouch on, attribute ArchTop = Round: C masks the round top), LevelPlaque (blank panel, town side, SurfaceGui
Face = Back). Collision folder incl. `PortalBack` (stops walk-through until the teleport is wired).

| Gate | Side | Asset id | Tris | Glow |
|---|---|---|---|---|
| Portal_Meadow | N | 135823613683683 | 9576 | 255, 214, 112 |
| Portal_Forest | E | 83170448839807 | 7380 | 80, 236, 150 |
| Portal_Iron | W | 85608012848101 | 7308 | 150, 214, 255 |
| Portal_Ruins | S | 93096970862396 | 7540 | 150, 100, 220 (violet, the Places value, since 2026-12-16) |

Gate models are `ModelStreamingMode = Persistent`. Each has a `PortalBeacon` Part (tag PortalBeacon, attribute Zone,
2 x 2 x 2, invisible, no collide/query/touch) at local (0, 15.5, -0.5) over the arch crown, for C's light pillar.
Revision 2 of all 4 gate ids (2026-12-16): the Glow rim band is built from quads; v1 triangulated it into a flat
fill across the opening that hid C's vortex. Gate centres: H's final set in `concepts/25-town/walls/WALL-PLACEMENT-v2.md` (not placed yet).

## Hub horizon v2 (G, 2026-12-16, test-staged, not placed)

Blender `frontier-legends/tools/blender/town_horizon.py`; sheets `concepts/25-town/portals/horizon-v2{,-fx}.png`,
Studio captures `horizon-v2-studio.jpg`. GLBs + manifest `models/town/horizon/` (`Horizon.json`: parts, centres, 19
VFX anchors). Staged in `ServerStorage.Assets.Environment.Horizon`: one Model per sector, all MeshParts placed in
world space at pivot **(-230, 2, 230)**, the obelisk (re-centred 2026-12-16, place v68: PivotTo +(-55, 0, -6) on all 10 Models; was (-175, 2, 236); anchors are pivot-relative), Anchored, CanCollide/CanTouch/CanQuery/CastShadow off, Persistent streaming.
Glow parts Neon (MoonwoodGlow, LavaGlow, RuneGlyphs), Mist 0.55 / Smoke 0.25 / Water 0.15 transparent. Islands are
their own Models tagged `HorizonBob`. VFX anchors: invisible Parts tagged `HorizonVfx` (attributes Effect, Side,
Color; Waterfall anchors have Attachments Top/Bottom; Canopy/VolcanoGlow carry a PointLight) inside their sector.

| Model | Asset id | Tris |
|---|---|---|
| Horizon_N | 93592666865246 (rev 2) | 5394 |
| Horizon_NE | 76048424103275 | 2890 |
| Horizon_E | 95994348626891 | 5810 |
| Horizon_SE | 96176884424434 | 3290 |
| Horizon_S | 122774820189991 | 4762 |
| Horizon_SW | 120760104119102 | 2850 |
| Horizon_W | 138455569337426 | 5144 |
| Horizon_NW | 88279292666949 | 2350 |
| IslandA | 135110564509123 | 504 |
| IslandB | 89148297008883 | 504 |

## VFX textures (G, 2026-12-16)

White on transparent, tint in game; sources `models/textures/vfx/`.

| Texture | Asset id | Notes |
|---|---|---|
| Swirl | rbxassetid://102161461239007 | 1024, 3 feathered spiral arms, transparent rim (portal) |
| Mote | rbxassetid://139439831728073 | 256, soft orb + faint 6-point glint |
| Spark | rbxassetid://128814421242578 | 128, 6-point spark |
| Smoke | rbxassetid://96209249526060 | 256, soft puff |
| Aurora | rbxassetid://122001390062463 | 512 x 256 Beam, U along the curtain, bright bottom |
| Aurora v2 | rbxassetid://125014813475082 | same rays; top 30% fades fully clear (none above 12% from the top), 10% soft U ends, bright bottom kept (C's panel-edge ask) |
| Waterfall | rbxassetid://127950553402297 | 512 x 128 Beam, streaks along U |

Horizon_W also carries `W_CitadelGlint` (Effect Glint) and `W_Lightning` (Effect Lightning, Attachments Top/Bottom;
a single straight vertical bolt only, never forked) - staged, in `Horizon.json`; 21 HorizonVfx anchors in all.

## Greenhaven surrounding landscape v1 (G, 2026-12-16, waiting for the owner's OK)

Blender `frontier-legends/tools/blender/town_landscape.py` (design + preview) and `town_landscape_pack.py` (files).
Sheet `concepts/25-town/landscape/landscape-sheet-v1.png`, map `landscape-map-v1.png`. Files `models/town/landscape/`:
- `band_1..5.luau`: the preferred route. Self-contained scripts (command bar / execute_luau) that write terrain voxels
  for X -880..420, Z -420..880, y -8..120 at 4 studs; columns inside r 236 of the obelisk are left alone; the river and
  lake beds fill with water up to y 0. Re-runnable, any order.
- `heightmap16.png` / `heightmap8.png` / `colormap.png`: Terrain Editor Import fallback (650 px = 2 studs/px, region
  centre (-230, 56, 230), size 1300 x 128 x 1300, top = north). This overwrites the town interior; run `fill_water.luau` after.
- `Landscape.json`: region, materials, checks, prop spots (mill, bridge, ruin arches, lake, river line, 746 trees).
- Terrain.MaterialColors **Salt = (222, 186, 92)**: Salt is the wheat.

### Landscape props (G, 2026-12-16; `tools/blender/town_outer_props.py`, GLB + JSON in `models/town/landscape/props/`)
Pivot = ground level, centre; LookVector (-Z) = front. Positions/yaws in `Landscape.json` features.

| Model | Asset id | Tris | Notes |
|---|---|---|---|
| Windmill | 139464497933313 | 740 | 5 solid cloth sails (no 4-sail cross, no lattice) on the LookVector face, terracotta cap; yaw 166 at (-120.7, y, -208.6) |
| Bridge | 105708572943567 | 2792 | segmental arch, 46 x 14, pivot on road level at the banks (y 2.5), long axis X, yaw 0 at (-514.3, 2.5, 230) |
| RuinArches | 93296083561427 | 2004 | 4 plain round bays, one gone (broken stump), no infill; yaw 7 at bearing 173, r 468 |
| RuinPillar | 103726894445580 | 200 | loose broken column, place 2-3 round the arches |
| ForestFir | 90089602895703 | 140 | 3 drooping 8-sided tiers, about 41 tall x 19.4 wide; 2 parts (MeshPart "Tree", Box fidelity, no collide/query/touch + "Trunk" box); `town_forest_trees.py`; 513 copies |
| ForestOak | 120747561104934 | 304 | 3-lobe crown, about 28.5 tall x 22.7 wide; same 2-part setup; 184 copies |
| WheatPatch | 127510871596116 | 664 | 16 x 13 patch, 4 rows of wheat (rounded body + two-sided ear fringes); MeshPart "Wheat", no collision; tilted to the ground per patch; 150 nearest patches listed in `models/town/landscape/Wheat.json` |

Staged in `ServerStorage.Assets.Environment.Landscape` (2026-12-16): Model per prop, WorldPivot = origin (ground centre),
mesh turned pi about Y (GLB import yaw), Collision boxes from the manifests, attributes AssetId / Tris / Kind = Landscape.

### Near sky islands (G, 2026-12-16; `tools/blender/town_islands.py` ISL_EXPORT, GLB + `Islands.json` in `models/town/islands/`)
Staged in `ServerStorage.Assets.Environment.Horizon` next to the far horizon islands. **MeshPart.Color must be white**
(Roblox multiplies vertex colours by Color; the default grey made the rock read near-black in game). Model tagged HorizonBob
(Amplitude / Period attributes), ModelStreamingMode Persistent, mesh no collide / query / touch / shadow, Precise
fidelity, turned pi about Y (GLB import yaw). WorldPivot = rim centre (`pivot_world`). Anchors are children of the
island (so they bob with it): invisible Parts tagged HorizonVfx (Effect, Side N, Color).

| Model | Asset id | Tris | Pivot (world) | Bob | Anchors |
|---|---|---|---|---|---|
| SkyIslandA (hero) v3 | 75488005359327 | 764 | (-39.2, 210, -75.3), top y 253, radius 60 | 3 studs / 11 s | SkyIslandA_Waterfall (10.9 wide, Top y 211 -> Bottom y 111, ends mid-air in its cloud skirt), SkyIslandA_Clouds (192 x 42 x 192, centre y 183) |
| (SkyIslandA v2, replaced) | 111810297716634 | 756 | (-39.2, 128, -75.3), top y 160 | | fall hidden behind the plaza roofs from the spawn (in-game review) |
| SkyIslandB | 130912148432657 | 396 | (255.0, 94, -50.0), radius 22 | 4 / 9 | SkyIslandB_Waterfall (4 wide, 30 long), SkyIslandB_Clouds |
| SkyIslandC | 93401816729469 | 324 | (-61.9, 66, -356.4), radius 14 | 4 / 9 | SkyIslandC_Clouds (no fall) |

### Meadow Fields, phase 1 (G, 2026-12-16; terrain + props, 0 credits; props uploaded after the owner's OK, Greenhaven v75)
Terrain: `models/meadow/landscape/band_1..5.luau` (350 x 350 cells of 4 studs, 18-bit cells with water depth, checksums
in `Meadow.json`) from `tools/blender/meadow_landscape.py` + `meadow_pack.py`. Features (429 trees, 71 prop
placements) in `models/meadow/landscape/Meadow.json`. Hand-over for H:
`concepts/25-town/portal-hub/v3-zones/meadow-phase1/G-landscape/MEADOW-G-HANDOFF.md`.

Props (`tools/blender/meadow_props.py`, GLB + manifest in `models/meadow/props/`):

| Model | Asset id | Tris | Notes |
|---|---|---|---|
| WashedOutBridge | 127632977517743 | 452 | gully closure at (20, -150); broken stubs, snapped trestle, timber vertical/horizontal only |
| Barn | 130189982891385 | 392 | Brookfarm, 24 x 36, door in the +y gable (yaw 135 faces SW); plank doors with horizontal rails only |
| RuneStone | 136987702055460 | 196 | x7 for the circle at (110, 300); ring + chevron rune |
| FieldWall | 130484106844797 | 588 | 16-stud dry-stone segment |
| Hedgerow | 105313548046318 | 320 | 16-stud segment |
| SlimeBurrow | 102048534354880 | 220 | Slime Swarm burrow, no collision |
| Haystack | 80639721670331 | 126 | |
| Beehives | 104485947029048 | 406 | 3 skeps on a shelf |
| Well | 111924638149628 | 288 | |
| Signpost | 86700714770342 | 88 | always yaw 0; one-sided fan of 3 boards at bearings 320 / 20 / 75 |
| Scarecrow | 115263467947925 | 298 | Wil's marker: sack head, drooping arms |
| FishingJetty | 87595580889353 | 288 | pivot at the shore end |

## Greenhaven compass plaza art (G, 2026-12-16; owner-approved compass v2 + drum v3; `tools/blender/town_compass.py --export`)

GLB + manifest in `models/town/compass/`. Staged in `ServerStorage.Assets.Environment.Compass`: MeshParts SmoothPlastic
Color white; `Glow_<Zone>` / `ArchGlow` Neon tinted by Color (zone colours). Model origin = ground centre, attribute
`SuggestedCFrame`. Meadow ditch/brook terrain v2 (2 deep) changes only bands 2 and 3 (checksums in MEADOW-G-HANDOFF.md).

| Model | Asset id | Tris | Suggested place | Notes |
|---|---|---|---|---|
| CompassRose | 99534384107776 | 1776 | (−230, 2, 230), yaw 0 | flush inlay r 18.5, 0.25 high, no collision; avenue bands are H's paving |
| CompassDrum | 95608096221920 | 1430 | (−243.4, 2, 243.4), yaw 0 | signpost drum r 4.9; 4 plaques (SurfaceGui zone + levels from the gate signs) face the avenues; 2 cylinder colliders |
| RuinsArch | 126681770803908 | 1444 | (−230, 2, 320), yaw 0 | S avenue arch, opening 10 x 13; 4 violet lanterns with PointLights; 3 colliders |


## Meadow fill pass (G, 2026-12-16, review section 10; Blender, 0 credits)

Scripts `tools/blender/meadow_props2.py` (props) and `tools/blender/meadow_horizon.py` (ring). GLBs + manifests
`models/meadow/fill/`, `models/meadow/horizon/` (MeadowHorizon.json). Sheets in
`concepts/25-town/portal-hub/v3-zones/meadow-phase1/G-fill/` and `G-horizon/`. All Approved. Staging target
`ServerStorage.Assets.Environment.Meadow` in Greenhaven (pending H window); H places them in the Meadow (M4).

| Model | Asset id | Tris | Notes |
|---|---|---|---|
| ReedClump | 83414086197971 | 304 | pond/stream edges, walk-through |
| MeadowBoulderA | 135725400626637 | 160 | small |
| MeadowBoulderB | 110133939155136 | 160 | large |
| MeadowBoulderC | 130587321067829 | 160 | split, no moss |
| MeadowBoulderD | 71255466454833 | 160 | flat step slab |
| FlowerPatch | 97877928188217 | 460 | walk-through, < 1.2 tall |
| BushA | 108125664232124 | 240 |  |
| BushB | 133419083586806 | 600 | berries |
| BushC | 115249956912931 | 360 | flowering |
| MarketAwning | 98428656235345 | 692 | camp stall 8 x 5, attachment Vendor |
| MeadowLampPost | 76175159841725 | 140 | timber, one arm, attachment Light |
| FenceRail | 131043042949443 | 84 | 16 long |
| FenceWattle | 125292602451266 | 720 | 16 long, solid woven |
| ThornWall | 115913481610338 | 1840 | 16 x 8.6, canes never cross |
| WashedOutBridgeV2 | 129423055019378 | 724 | two broken spans, same pivot as v1 |
| StandingStone | 132334649866103 | 172 | plain menhir ~9, ring of 7 |
| MeadowHorizon_N | 103732577483181 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_NE | 102092476270513 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_E | 140483684912106 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_SE | 126409971681781 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_S | 71880350233893 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_SW | 93722107320639 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_W | 109180688060289 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |
| MeadowHorizon_NW | 94691167147355 | 5472 | Skirt/Mid/FarA/FarB, pivot world origin |

## Windmill v2, split for the spinner (G, 2026-12-16)

`tools/blender/windmill_split.py`; GLB + manifest `models/town/props/Windmill2.{glb,json}`. Same 740 tris as Windmill
(139464497933313), as two MeshParts: Body (584, static, Collision) and Sails (156). The staged model has a child Model `Sails`
tagged `Spin` (C's Controllers/Spinner.luau), attributes Axis "Z" and RPM 4, WorldPivot on the hub (0, 25, -6.95) with
LookVector -Z along the axle.

| Model | Asset id | Tris | Notes |
|---|---|---|---|
| Windmill2 | 71548607091156 | 740 | Approved; staging + Greenhaven swap pending H window; H swaps the Meadow one |

## Bank + Alchemist landmarks (G, 2026-12-16; owner approved civic-sheet-v1)

`tools/blender/town_civic.py`; GLB + manifests `models/town/civic/Landmark_{Bank,Alchemist}.{glb,json}`. Staging target
`ServerStorage.Assets.Environment.Landmarks` (white MeshParts, Glow Neon, Collision folder, NPC-spot attachments, AnchorWorld).

| Model | Asset id | Tris | Notes |
|---|---|---|---|
| Bank | 125589906820710 | 18452 | 23.8 x 23.7 x 24.9, 13 colliders, anchor (-192.6, 335.6) |
| Alchemist | 103237046415587 | 12410 | 24.1 x 23.3 x 24.5, 9 colliders, anchor (-267.4, 335.6) |

## Wild wolf fur v2 (G, 2026-12-16; B's spec from the Meadow review: wolf vanished against dark firs)

Source maps extracted from `models/wolf.glb` / `wolf-veteran.glb` (`models/monsters-tex/src/`). `tools/blender/fur_regions.py`
bakes a back/belly mask from the mesh (fragmented Rodin atlas), `tools/fur_relight.py` lifts (highlights roll off, no clip),
warms toward light grey-tan, darkens the back saddle 17 % and lightens belly/legs; saturated cyan runes and amber eyes kept.
Compare sheet `models/monsters-tex/wolf-fur-v2-compare.png`. Normal/roughness/metal maps unchanged.

| Texture | Asset id | Replaces | Luma change |
|---|---|---|---|
| wild_wolf ColorMap v2 | 119425781513277 | 112909647611759 | +19.5 % (lift 1.30) |
| wild_wolf_veteran ColorMap v2 | 103555568788282 | 118180464839058 | +20.2 % (lift 1.17, belly 0.12) |

| WashedOutBridgeV3 | 131371677969266 | 3160 | short V3 for the real 16-stud gully: rock-colour coursed abutments, deck on the camp side, span dropped into the stream, torn stub + hanging planks at the cliff foot; place (20, 4.0, -146) yaw 0, replaces V2 |

Note: rbxassetid://86603724386143 is an auto "TexturePack" (owner account, 2026-12-16 15:42:22) created when the wolf
SurfaceAppearance ColorMaps were swapped; it causes "no asset content representation" warnings in Meadow Play, wolves
still render textured.


## Rigged wolves: how the asset is wired (session B animation, 2026-12-23)
`ServerStorage.Assets` is a package (104853456848585). Greenhaven's copy holds the rigged wolves (saved place v87);
the owner runs "Publish to Package", and the Meadow and other Places pull it through AutoUpdate. **Never hand-swap
in another Place.** A Place that has not pulled it yet keeps the static wolves and works as before: MonsterAnimator
rigs only a Visual with a `Rig` attribute. The steps below are how the Greenhaven copy was built (for the next rigged
monster):
1. `InsertService:LoadAsset(<id>)` and take the Model (the 3D Importer layout):
   - `RootPart`, which holds the 22 Bones;
   - `WolfMesh` and `WolfMesh_LOD`, skinned to that one skeleton;
   - `InitialPoses` and an `AnimationController`.
2. Resize by hand to the static asset's size (2.5 studs tall), **without ScaleTo**, which would leave a scale factor
   that MonsterService's own ScaleTo undoes. Multiply by k = 2.5 / WolfMesh.Size.Y (wolf 2.259, veteran 2.048):
   - part sizes and positions;
   - Bone CFrame positions;
   - Motor6D C0 and C1 positions.
3. Delete `InitialPoses` and `AnimationController`. MonsterAnimator poses Bone.Transform itself.
4. On both meshes, replace the SurfaceAppearance with the live v2 one (ColorMap v2 above). The FBX brought the
   older, darker maps.
5. Set `WorldPivot` to identity (feet at the origin, facing -Z). Set the attributes `Kind = "Monster"`,
   `AssetId = <id>` and **`Rig = "Wolf"`**.
6. Name it `wild_wolf` / `wild_wolf_veteran`, replacing the static one.

## Nature kit v3 — Meadow (G, 2026-12-24; coordinator: kit v3 accepted as the region look; `tools/blender/nature_export_v3.py`)

GLBs + `manifest.json` (per part: tris, size, min, collision, Roblox setup) in `models/nature-v3/kit/`. All 38 Approved.
Import test pieces (superseded): OakL 77766717801261, FirL 108244776192289, CliffWall 139163532252484, normal probe
109042067051112.

**Setup after InsertService:LoadAsset** (verified in the Meadow, 2026-12-24):
- Every part: `Color` = white (imports grey), Anchored. Model `WorldPivot = CFrame.new()` in the asset frame = the
  pivot (trunk base / bottom centre); then PivotTo. The GLB arrives yawed 180° (Blender +Y front → Roblox +Z).
- **SA alpha** (leaf / needle cards): add `SurfaceAppearance` with `ColorMap` = the part's TextureID,
  `AlphaMode = Transparency`; part `Transparency 0`, `DoubleSided` on; no collision. Tint with `SurfaceAppearance.Color`.
- **SA blend** (waterfall sheets / foam / mist): same SurfaceAppearance; part `Transparency 0.02`+ to blend.
  Sheets: scroll the texture along V for flow, or swap for a ParticleEmitter spray.
- **TextureID** (bark, rock): keep TextureID, **no** SurfaceAppearance (SA drops the vertex shading).
- **VC** (inner volumes, turf, flowers, grass, boulders, reeds): vertex colour only; grass/flowers/reeds DoubleSided.
- Custom normals survive the import (probe test). Collision only on the parts marked collide.

Size = whole model in studs (X × Y up × Z), native (before H's layout scale).

| Piece | Asset id | Tris | Size | Parts (tris, setup) |
|---|---|---|---|---|
| OakS | 111658667781629 | 1208 | 16.4 × 11.8 × 13.1 | Trunk 486 (TextureID, collide), Crown 562 (SA alpha), CrownInner 160 (VC) |
| OakM | 137571054047370 | 1212 | 23.3 × 18.1 × 24.0 | Trunk 486 (TextureID, collide), Crown 560 (SA alpha), CrownInner 166 (VC) |
| OakL | 89476914113137 | 1792 | 30.1 × 26.7 × 36.4 | Trunk 486 (TextureID, collide), Crown 1012 (SA alpha), CrownInner 294 (VC) |
| BirchS | 104614023225688 | 1166 | 10.5 × 16.4 × 7.6 | Trunk 322 (VC, collide), Crown 674 (SA alpha), CrownInner 170 (VC) |
| BirchM | 71793615614990 | 1170 | 15.3 × 24.0 × 12.5 | Trunk 322 (VC, collide), Crown 696 (SA alpha), CrownInner 152 (VC) |
| BirchL | 80623277851244 | 1712 | 20.0 × 33.0 × 16.6 | Trunk 322 (VC, collide), Crown 1090 (SA alpha), CrownInner 300 (VC) |
| FirS | 134339823770798 | 1054 | 9.4 × 16.5 × 9.5 | Trunk 108 (TextureID, collide), Crown 776 (SA alpha), CrownInner 170 (VC) |
| FirM | 114178910714537 | 1052 | 14.9 × 26.8 × 15.5 | Trunk 108 (TextureID, collide), Crown 774 (SA alpha), CrownInner 170 (VC) |
| FirL | 92430367452232 | 1756 | 22.9 × 38.6 × 22.6 | Trunk 108 (TextureID, collide), Crown 1360 (SA alpha), CrownInner 288 (VC) |
| OakL_far | 76079473048485 | 368 | 32.7 × 26.8 × 39.9 | Trunk 110 (TextureID, collide), Crown 168 (SA alpha), CrownInner 90 (VC) |
| OakM_far | 82592426025883 | 364 | 26.3 × 19.2 × 24.4 | Trunk 110 (TextureID, collide), Crown 164 (SA alpha), CrownInner 90 (VC) |
| BirchL_far | 97466538633940 | 382 | 22.2 × 36.8 × 19.1 | Trunk 110 (VC, collide), Crown 182 (SA alpha), CrownInner 90 (VC) |
| FirL_far | 123714882501498 | 418 | 23.8 × 41.4 × 24.8 | Trunk 108 (TextureID, collide), Crown 220 (SA alpha), CrownInner 90 (VC) |
| FirM_far | 110400640947146 | 418 | 17.4 × 28.3 × 16.9 | Trunk 108 (TextureID, collide), Crown 220 (SA alpha), CrownInner 90 (VC) |
| BushRound | 92961036738474 | 456 | 10.8 × 6.7 × 10.5 | BushRound 324 (SA alpha), Inner 132 (VC) |
| BushFlower | 91315322016500 | 552 | 9.3 × 5.6 × 7.8 | BushFlower 196 (SA alpha), Inner 136 (VC), Buds 220 (VC) |
| BushLow | 87943911033120 | 388 | 15.6 × 6.3 × 6.1 | BushLow 248 (SA alpha), Inner 140 (VC) |
| CliffWall | 115362138443264 | 1382 | 18.2 × 13.0 × 10.7 | CliffWall 754 (TextureID, collide), Turf 628 (VC) |
| CliffWallB | 97666311959963 | 999 | 17.4 × 13.4 × 9.9 | CliffWallb 554 (TextureID, collide), Turf 445 (VC) |
| CliffTall | 136924679601814 | 1043 | 17.6 × 26.0 × 11.4 | CliffTall 548 (TextureID, collide), Turf 495 (VC) |
| CliffCorner | 122179997030894 | 969 | 14.4 × 13.6 × 13.2 | CliffCorner 444 (TextureID, collide), Turf 525 (VC) |
| CliffSpur | 75585889540242 | 630 | 14.3 × 35.1 × 13.0 | CliffSpur 584 (TextureID, collide), Turf 46 (VC) |
| Waterfall | 94028302348999 | 1326 | 23.2 × 38.2 × 28.9 | Sheets 768 (SA blend), Foam 38 (SA blend), Mist 14 (SA blend), Rocks 506 (VC) |
| GiantOak | 93094309693297 | 18802 | 71.8 × 86.8 × 70.2 | Bark 9292 (VC, collide), Crown 7640 (SA alpha), CrownInner 1870 (VC) |
| FlowersDaisy | 124589886959944 | 159 | 1.8 × 1.5 × 1.5 | FlowersDaisy 159 (VC) |
| FlowersButtercup | 74034540207390 | 153 | 1.5 × 1.1 × 1.2 | FlowersButtercup 153 (VC) |
| FlowersLavender | 135930750705314 | 124 | 0.9 × 1.9 × 1.3 | FlowersLavender 124 (VC) |
| FlowersPoppy | 104107271280669 | 105 | 1.3 × 1.5 × 1.7 | FlowersPoppy 105 (VC) |
| FlowersPink | 90428230329651 | 144 | 1.4 × 1.5 × 1.6 | FlowersPink 144 (VC) |
| FlowersBlue | 77376235236890 | 153 | 1.6 × 1.3 × 1.2 | FlowersBlue 153 (VC) |
| BoulderA | 87076029933872 | 48 | 3.6 × 2.1 × 2.9 | BoulderA 48 (VC) |
| BoulderB | 84233478111514 | 64 | 6.6 × 3.6 × 6.0 | BoulderB 64 (VC) |
| BoulderC | 103582327362123 | 130 | 12.3 × 5.8 × 8.8 | BoulderC 130 (VC) |
| BoulderD | 83264030925654 | 140 | 18.0 × 8.5 × 11.7 | BoulderD 140 (VC) |
| GrassA | 89791836668077 | 99 | 2.6 × 1.6 × 2.3 | GrassA 99 (VC) |
| GrassB | 96145206087029 | 84 | 2.5 × 2.4 × 2.6 | GrassB 84 (VC) |
| GrassC | 106650522039679 | 99 | 2.5 × 1.2 × 2.3 | GrassC 99 (VC) |
| Reeds | 101161670020480 | 122 | 2.9 × 5.5 × 3.3 | Reeds 122 (VC) |

## Meadow props v3 (uploaded 2026-12-24)
From `models/meadow-v3/`; templates in the Meadow's `ServerStorage.NatureKit`, front -Z, no 180° yaw. Not uploaded yet: LaceFalls, Willow, GiantPumpkin, SunflowerClump.

| Model | Asset id | Triangles | Size |
|---|---|---|---|
| WorldChest | 72040071272654 | 329 | 3.1 × 2.5 × 2.2 |
| WishingWell | 78136888900039 | 577 | 8.0 × 9.3 × 7.8 |
| SpringMound | 123032228308146 | 476 | 7.2 × 1.8 × 7.2 |
| Signpost | 73075000872491 | 349 | 5.1 × 12.1 × 2.4 |
| StandingStoneA | 80456822727991 | 387 | 4.0 × 10.1 × 3.5 |
| StandingStoneB | 91342585476231 | 384 | 4.3 × 9.9 × 4.1 |
| StandingStoneC | 126902876701259 | 536 | 4.1 × 10.1 × 3.8 |
| HollowStump | 123962857907135 | 554 | 9.2 × 7.1 × 9.1 |
| MushroomLog | 138384702952578 | 586 | 12.2 × 4.0 × 4.5 |
| BrokenCart | 74800414682936 | 598 | 11.9 × 5.3 × 7.5 |
| BrokenWallA | 103570941290817 | 480 | 11.9 × 4.4 × 3.7 |
| BrokenWallB | 108519639446560 | 510 | 11.8 × 4.4 × 3.6 |
| Beehive | 104858451833279 | 559 | 3.0 × 5.0 × 3.1 |
| LilyPadsA | 74748017331199 | 145 | 7.5 × 0.4 × 7.4 |
| LilyPadsB | 129132293121074 | 158 | 7.0 × 1.0 × 6.5 |
