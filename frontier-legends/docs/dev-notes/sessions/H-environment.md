# Session H: landscape and locations (map art pass)

Owner of: the map's look in `Workspace.Map` (terrain, props, materials), zone by zone, plus `concepts/18-environment/`.
Never touches: the code roots, `ServerStorage.Assets`, files under `src/`, or any tag, attribute, name or parent folder that code reads.
The owner approves each zone's look before it is built. Lighting is global: proposed here, changed only after approval.

## Step 1: survey (2026-12-15, Studio in Edit, nothing changed)

### What code reads from these two zones
Code finds map parts only by **CollectionService tag** (never by name or path), so props can be restyled freely as long as each tagged part keeps its tag, attributes, size and position.

| Tag | Part | Position | Notes |
|---|---|---|---|
| MonsterSpawn | TrainingGround.Spawn_TrainingDummy | (-230, 3, 80) | training_dummy, Count 4, Radius 8, RespawnTime 5 |
| WeaponRack | WeaponRacks.WeaponRack_<School>.Rack (5 × 3.5 × 1.6) | Sword (-251, 3.8, 96), Daggers (-242, 3.8, 96), Bow (-218, 3.8, 96), Staff (-209, 3.8, 96) | `School` attribute; CharacterService parents `WeaponRackPrompt` to this part |
| NPC | TrainingGround.NPC_CaptainAldric.Torso | (-246, 5.6, 89) | NPC looks are G's later job; H leaves it alone |
| QuestArea | QuestAreas.area_training | (-230, 10, 80), 40 × 30 × 52 | invisible |
| MonsterSpawn | MeadowFields.Spawn_Slime_West / East / North | (-62, 64) R16, (28, 72) R16, (10, -10) R14 | forest_slime |
| MonsterSpawn | MeadowFields.Spawn_Rabbit_South / North | (-35, 15) R14, (45, 100) R14 | meadow_rabbit |
| ResourceNode | MeadowFields.Herbs.HealingHerb_1..9.Bush (2.6 × 1.6 × 2.6) | (-80, 95), (-45, 30), (-14, 94), (5, 40), (45, 100), (55, 35), (-30, -5), (35, -25), (-95, 45) | `herb_healing`; GatheringService parents the prompt to the Bush |
| QuestArea | QuestAreas.area_meadow | x -102..85, z -28..106 | invisible |

**Monster movement depends on the ground.** MonsterService ray-casts down for the ground and forward for walls, and its RaycastParams respect CanCollide and do not ignore water. So, inside spawn radii (+4 studs):
- every decorative prop (flowers, grass tufts, small stones) must be CanCollide **false**, or monsters will stand on it or stop at it;
- terrain must stay gentle (≤ 1-stud bumps) and there must be no water, or slimes would "walk" on the water surface.

**Training dummy model.** MonsterService already looks for `ServerStorage.Assets.Monsters.training_dummy` and uses it if it exists (otherwise the brown block). A G model at that name (pivot bottom centre, fits `Look.Size` 2.5 × 5 × 2.5) turns the dummies into straw dummies with **no code change**. MonsterAnimator already skips training_dummy, so a static model is right.

### Current state (screenshots in `concepts/18-environment/current/`)
- `tg-1-north-gate.jpg`, `tg-2-inside-yard.jpg`, `tg-3-north-toward-town.jpg`, `tg-4-aerial.jpg`
- `meadow-1-from-gate.jpg`, `meadow-2-centre-north.jpg`, `meadow-3-east-toward-town.jpg`, `meadow-4-aerial.jpg`

**Training Ground today vs `concepts/03-locations/training-ground.png`:**
- The yard floor is Grass terrain with tall grass blades (GrassLength 0.7): the grass is knee-high and hides the low props. The concept is a packed, sunlit dirt-and-sand yard.
- The rail fence is thin and low. The concept has thick round posts with rope swags.
- The weapon racks are plain brown boxes with a backboard. The concept has an armory stall under a canvas awning, with lanterns, weapons on display, shields, chests and barrels.
- The archery targets are flat painted discs. The concept has straw butts on wooden stands.
- No sparring ring, no banners, no clutter. The dummies are brown blocks.
- A leftover dirt patch sits outside the east fence (x -220..-180, z 80..90), from an older TG position.
- The west hill is a smooth green mound with no rocks or trees.
- 125 parts.

**Meadow Fields today vs `concepts/03-locations/meadow-fields.png`:**
- A flat rectangle of LeafyGrass, which draws no grass blades and so looks like a flat texture. It has a hard straight edge against the tall Grass around it, very visible from the air and the gate.
- The two dirt roads (gate → Iron Cave, gate → Forest) are about 4 studs wide and dead straight.
- No trees in the meadow itself, no water, no flowers. The 4 "boulders" are grey boxes.
- The herb nodes are a green ball with 3 pink balls on top.
- The concept has rolling lush grass, big oaks, a stream with rocks and a small waterfall, rail fences along a winding path, purple lupins and daisies, mossy boulders and glowing pale-blue herb flowers.
- 56 parts.

**Global look today vs the concepts (lighting board and style sheet 1):**
- Today: a plain blue midday sky, no clouds, pale low-contrast colours (ColorCorrection Saturation -0.12), and little haze, so the far hills don't recede.
- Concepts: warm golden afternoon light, long soft shadows, puffy clouds, layered aerial haze, and snowy mountains on the horizon.

## Step 1 plan (awaiting approval)

### Training Ground (x -256..-204, z 60..100; entrance at the North Gate, (-230, 104))
Footprint, gate alignment and every tagged position stay as they are.

**Terrain**
- Yard floor inside the fence: re-paint from Grass to a **packed sandy dirt** (a custom terrain material slot: Ground or Sand plus a MaterialVariant, see Tools). It stays flat, so no grass blades and the props read clearly.
- **Sparring ring**: a cobblestone ring about 1.5 studs wide at radius ~11 around the dummy spawn (-230, 80), painted into the terrain and flush, so nothing to trip on. Dummies spawn inside it (Radius 8).
- Edges: a 2–3-stud band of trampled dirt-and-grass mix outside the fence, so the yard fades into the meadow.
- Clean up the leftover dirt patch east of the fence (back to Grass).
- West hill: add 2–3 rock outcrops (terrain Rock or Slate plus a few boulder meshes) and 2 trees on the slope as a backdrop.

**Props** (replace or restyle)
- **Fence** (41 parts) → a rope fence: thick round posts (Wood, about 0.9 wide, 4 tall) every ~6 studs, with rope swags between them made from Beams (non-collidable, cheap) and one invisible collision rail per run. Built as a **ProceduralModel** so the runs can be retuned later. About 40 parts.
- **Armory stalls** along the inside of the south fence, either side of the entrance: West covers Sword and Daggers, East covers Bow and Staff.
  - Each is a timber frame with a canvas awning, a lantern (PointLight, no shadows) and a chest or barrel or two.
  - Each school's rack gets a school-coloured banner: red, violet, green, blue (the crest colours). They use simple ring or diamond trim, **no emblems that read as religious**, and no tree motif.
  - The tagged `Rack` parts **stay exactly where they are**. Each is restyled as a proper weapon cabinet (Wood, sized as now) or made invisible inside a mesh rack of the same footprint. Either way the tag, attributes, size, position and prompt stay.
  - Display weapons: clones of the existing `Assets.Weapons.<School>_0` models, read-only copies into the map, so the racks show the real starter weapons. Anchored, CanCollide, CanQuery and CanTouch all off.
- **Archery targets** (4) → straw butts on A-frame stands (G mesh) at the same 4 positions. The shooting line becomes a low plank strip, plus a quiver barrel at the line.
- **Straw bales** (3) → hay bale mesh (G), same positions.
- **Entrance**: two banner poles and two lantern posts either side of the North Gate opening, outside the wall.
- **Sign_TrainingGround**: keep the text, restyle to a hanging board on an iron-bracket post.
- **Clutter** (keep it sparse): 3–4 barrels, 2 crates, a water trough and a weapon grindstone by the stalls. All out of the dummy ring and walk lanes.
- **Dummies**: the G model `Monsters/training_dummy` (see the asset list). Until it exists they stay brown blocks.
- Captain Aldric: not touched (NPC looks are G's later work). His stand spot stays clear.

**Budget**: about 160–200 parts plus meshes (today 125).

### Meadow Fields (x -102..85, z -28..106; from the MeadowGate at (-50, 110))
**Terrain**
- Turn the LeafyGrass rectangle into Grass (with blades), mottled with patches of LeafyGrass and a few small Ground patches. Blend the edges so the **rectangle disappears**.
- **Gentle rolling ground**, 1–3 studs, outside the spawn circles and roads. **Flat** (≤ 1 stud) inside every spawn radius + 4 studs and within 4 studs of every herb node.
- **Roads**: widen both dirt roads to ~8 studs with soft Mud and Ground edges and a gentle curve (the end points don't move: the MeadowGate (-50, 110), the forest Waystone side and the Iron Cave camp). Wheel ruts are done with a darker slot material.
- **Creek** (from the concept): enters from the eastern hills, runs down the meadow's east side (about x 70..105), and leaves to the south-east.
  - A small waterfall where it leaves the hill, and rocks along the banks.
  - It crosses the forest road once, under a small stone bridge so the road stays walkable. No stepping stones on the main path.
  - Water stays **at least 10 studs** outside every spawn radius and herb node. Today's nearest are Rabbit North (45, 100) R14, Slime East (28, 72) R16 and the herb at (55, 35). The exact route is fixed at build time and recorded here.
- A few more low hills on the far edges, to frame the meadow and break up the skyline.

**Props**
- **Trees**: 8–10 large oaks (G mesh, 2 variants), plus 1 hero oak near the gate to frame the first view (as in the concept).
  - They go only on the margins and between zones, never inside spawn circles.
  - The canopy is non-collidable. Each trunk gets an invisible cylinder collider.
- **Boulders**: replace the 4 grey boxes with mossy boulder meshes (G, 3 variants) at the same spots, and add ~10 more in small clusters, mainly along the creek and the roads.
- **Flowers**: purple lupin clumps and daisy clumps (G, low-poly), about 40–60 instances in drifts. CanCollide, CanQuery and CanTouch all **off**, so they never affect monster ground rays or prompts.
- **Herb nodes** (9): the tagged `Bush` part stays at its spot and size, made invisible (Transparency 1). Its prompt still works, since a prompt does not need a visible part.
  - The new visual is a G **healing herb** mesh: a leafy clump with glowing pale-blue flowers (like the concept's), plus a faint PointLight (range 6, no shadows).
  - The empty state is unchanged: the code only disables the prompt.
- **Fences**: wooden rail fence runs (ProceduralModel) along parts of both roads, as in the concept, never across a spawn circle.
- **Signs**: Sign_Meadow and Signpost_Crossroads keep their text and get the same iron-bracket style as the TG sign.
- No Waystone in the meadow (the concept shows one, but adding a tagged Waystone changes gameplay; ask design first if wanted).

**Budget**: about 150–250 parts plus meshes (today 56). The meadow is open, so trees and flowers are the triangle cost (see the asset list).

### Lighting and atmosphere (global, proposal only; nothing changed)
Goal: the warm golden afternoon of the concepts, with aerial depth, on top of today's Realistic lighting.

| Setting | Now | Proposed |
|---|---|---|
| Lighting.ClockTime | 16.3 | 15.0 (warm, long soft shadows, still daylight) |
| Atmosphere Density / Offset | 0.30 / 0.10 | 0.33 / 0.25 (far hills fade into haze, near field stays clear) |
| Atmosphere Color / Decay | (196,188,168) / (104,110,122) | (205,190,160) warm / (110,120,140) |
| Atmosphere Glare / Haze | 0.25 / 1.1 | 0.45 / 1.8 |
| Clouds (Workspace.Terrain) | none | add: Cover 0.45, Density 0.6, Color white |
| SunRays Intensity / Spread | 0.06 / 0.10 | 0.08 / 0.35 |
| ColorCorrection Saturation / Contrast / Tint | -0.12 / 0.06 / (255,246,232) | 0.0 / 0.10 / (255,242,222) |
| Bloom | 0.6 / 24 / 1.6 | keep |
| EnvironmentDiffuse / Specular | 0.6 / 0.5 | 0.8 / 0.7 (PBR models pick up the sky) |
| Terrain grass colour (Grass) | (92,112,62) | (98,124,58): a touch warmer and lusher, closer to the concept |
| Terrain.GrassLength | 0.7 | keep; TG no longer has grass in the yard |

- Later (not part of these two zones): a **far snowy-mountain backdrop** ring outside the play area (terrain Rock and Snow, or 2–3 big low-poly G meshes) to match the concepts' horizon. Proposed as its own item.
- Each Lighting change is a single property write, so each can be reverted the same way. Old values are recorded above.

### 3D models needed from G (Higgsfield → Rodin Gen-2.5 Fast → Open Cloud)
Placed in the map as clones from a library folder H keeps under `Workspace.Map._EnvLibrary` (hidden, outside the play area), or in a folder G picks. The dummy is the exception: it goes to `ServerStorage.Assets.Monsters`, which is G's. Sizes are in studs.

| # | Asset | Size (W × H × D) | Tris target | Copies | Notes |
|---|---|---|---|---|---|
| 1 | Straw training dummy | 2.5 × 5 × 2.5 | 3K | 4 (spawned) | `Assets.Monsters.training_dummy`, pivot bottom centre, -Z = front. Straw body on a post, burlap head, rope bindings, **no emblem on the chest** (the concept's tree emblem is out). |
| 2 | Archery target on A-frame stand | 4 × 6 × 2.5 | 3K | 4 | straw butt with a painted ring face |
| 3 | Hay bale | 4 × 2.4 × 2.4 | 1.5K | 3–6 | |
| 4 | Weapon rack (empty, school-neutral) | 5 × 4 × 1.8 | 3K | 4 | must fit around the 5 × 3.5 × 1.6 tagged Rack |
| 5 | Oak tree, variant A (broad) | 26 × 30 × 26 | 8K | 5–6 | large canopy, stylized-realistic bark |
| 6 | Oak tree, variant B (tall) | 20 × 34 × 20 | 8K | 4–5 | |
| 7 | Mossy boulder set (3 shapes) | 6×4×5, 9×5×7, 4×3×4 | 2K each | ~14 | grey granite with moss tops |
| 8 | Healing herb plant | 2.6 × 1.8 × 2.6 | 1.5K | 9 | leafy clump, pale-blue glowing flowers, emissive petals |
| 9 | Lupin clump (purple) | 2 × 2.5 × 2 | 1K | ~30 | |
| 10 | Daisy clump (white and yellow) | 2 × 1 × 2 | 1K | ~30 | |
| 11 | Barrel plus crate pair | 2 × 3 × 2 / 2.5 cube | 1.5K | 4–6 | optional; plain parts are OK |

- Cost at today's rates: 11 references × 1 + 11 Rodin × 3 = **about 44 credits**, or about 33 if G skips #11 and makes the boulder set from one reference.
- The heaviest instancing is the oaks (~10 × 8K = 80K tris), but those are only seen in the meadow; the flowers (~60 × 1K) are small and get culled by distance.
- Ask Rodin for the stated face counts: 10K is too heavy for the scatter props.
- Built in Studio, not by G: fences, stalls and awnings, banners, the stone bridge, signs, lantern posts (parts and ProceduralModels), the ring and roads (terrain).

### Tools
- **Terrain API** (`ReadVoxels` / `WriteVoxels`, `FillBlock`, `FillBall`): shaping, roads, creek and the sparring ring. All writes go in chunks with `task.wait()`.
- **Custom terrain material slots** (`Terrain:SetMaterialSlot`, the current replacement for global `SetMaterialColor`): a sandy "training yard" Ground, a darker "rut" Mud and a "moss" Grass variant, so these areas look different from the town's Ground without changing the town. Slots are painted through `WriteVoxelChannels`.
- **`generate_material`** (Studio AI): 2 MaterialVariants, packed training-yard dirt with small pebbles and a meadow dirt path. Studio's AI generation tools have no Higgsfield cost; I'll confirm on the first call that they show no Robux or credit charge before relying on them.
- **ProceduralModel**: rope fence runs, rail fence runs and the stall frames, so their length and spacing can be retuned later.
- **`generate_procedural_model`**: only as a fallback for small wooden props (crates, trough) if plain parts look too boxy.
- **G's Rodin models** for everything in the asset list.
- **Creator Store**: none proposed. If budget gets tight for flowers or grass tufts, I'll list candidates with id and creator for approval first.
- **Performance**:
  - Static prop groups go in Models with `LevelOfDetail = SLIM` where the beta works. The place has StreamingEnabled on, with a target radius of 1024.
  - Meshes use `RenderFidelity Automatic`. Props cast no shadows if they are smaller than ~1 stud. The herb PointLights cast no shadows.

### Gameplay parts that would move
**None.** Every tagged part (4 WeaponRack Racks, 6 MonsterSpawns, 9 herb Bushes, Aldric's Torso, both QuestAreas) keeps its name, tag, attributes, size, position and parent.
- What changes is only the herb Bushes' and possibly the Racks' Transparency (they get a mesh visual around them).
- Non-tagged decoration that will be replaced: Fence (Posts and Rails), the 3 StrawBales, the 4 ArcheryTargets (same spots), the 4 Meadow Boulders (same spots), and the Bloom balls on the herb models.

### Checks after each build
- Every tag and attribute is present, and each tagged part has its old position (diff against the table above).
- Each tagged part is reachable: a walk path from the entrance, and the prompt within range with no wall between.
- Nothing floats or is buried more than 0.5 studs. No collidable prop sits inside a spawn radius + 4.
- Part and triangle counts per zone.
- A Play smoke check, only when the coordinator is not using Studio: dummies spawn in the ring, the racks give weapons, slimes and rabbits wander normally, herbs can be gathered.
- Before and after screenshots from the same camera spots (`concepts/18-environment/`), then `save_place` (never publish).

## Step 2: build (2026-12-15, approved by the owner; saved as place v26 and v28, not published)

Screenshots after the build: `concepts/18-environment/after/` (tg-1..6, meadow-1..6), shot from the same cameras as `current/`.

### Lighting applied (old values, for a revert)

| Setting | Old | New |
|---|---|---|
| ClockTime | 16.3 | 15.0 |
| EnvironmentDiffuseScale / SpecularScale | 0.6 / 0.5 | 0.8 / 0.7 |
| Atmosphere Density / Offset | 0.30 / 0.10 | 0.33 / 0.25 |
| Atmosphere Color / Decay | (196,188,168) / (104,110,122) | (205,190,160) / (110,120,140) |
| Atmosphere Glare / Haze | 0.25 / 1.1 | 0.45 / 1.8 |
| SunRays Intensity / Spread | 0.06 / 0.10 | 0.08 / 0.35 |
| GreenhavenGrade Saturation / Contrast / Tint | -0.12 / 0.06 / (255,246,232) | 0 / 0.10 / (255,242,222) |
| Terrain.Clouds | none | Cover 0.45, Density 0.6, white |
| Terrain colour Grass / LeafyGrass | (92,112,62) / (104,122,66) | both (98,124,58) |
| Terrain colour Sand | default | (150,126,94), now the TG yard soil |

### Training Ground (v26), 125 → 247 parts

- **Terrain:** yard and entrance path are Sand (packed earth colour); the band around them is a Ground/LeafyGrass mix; the leftover dirt patch east of the yard is now Grass; 4 rock outcrops on the west hill.
- **Removed:** the old untagged `Fence` (41 parts); the placeholder weapon parts inside each WeaponRack model.
- **`Dressing`:** a sparring ring of stone (plain rings, no symbol, non-collidable); a rope fence (32 posts, rope Beams, 5 invisible `CollisionRail` parts, south opening); two armory awnings with 4 school banners and lanterns; 2 entrance lamps; crates, barrels, a quiver barrel and a trough.
- **Racks:** `Display_*` clones of `ServerStorage.Assets.Weapons` (anchored, non-collidable). The tagged `Rack` part, its prompt and attributes are untouched.
- **`Sign_TrainingGround`:** iron frame, darker board; same text.
- 247 parts is over the planned 160–200 budget; post caps and fletching were already cut.

### Meadow Fields (v28), 56 → 216 parts

- **Terrain:** gentle rolls up to ~3 studs, kept flat around every spawn, herb, road, the gate, ws_forest and the signs; a rocky knoll in the east (top y ≈ 14.7).
- **Roads** repainted along the same end points: Ground core, Mud/LeafyGrass edges.
- **Grass:** spawns and herb spots are LeafyGrass (no blades, so slimes, rabbits and herbs stay visible); the rest is Grass with LeafyGrass patches.
- **Creek:** from the knoll down to a pond at (107,148), with 3 small falls and `FallsMist` particles. It is at least 31 studs from every spawn radius and herb, and it crosses no road, so there is no bridge.
- **Herbs (10, including #10 at (15,130)):** the tagged `Bush` keeps its size and position and is now Transparency 1; the Bloom balls were removed; a placeholder `HerbVisual` (leaves and 4 glowing pale-blue flowers) carries SwapFor = `Environment/HealingHerb`.
- **`RailFences`:** 3 short runs along the roads, every post at least 7 studs from a road centreline.
- **`Sign_Meadow`:** iron frame, darker board.

### Nothing tagged moved

Every MonsterSpawn, ResourceNode, WeaponRack Rack, NPC, QuestArea, Waystone and the training dummy spawn keeps its name, parent, tags, attributes and position. The only change to a tagged part is the herb `Bush` Transparency (0 → 1). No collidable part is within spawn radius + 4. The quiver barrel was moved from x -219.7 to -221.8 so it doesn't block the Bow rack approach (it's decor, not tagged).

### Waiting on G's models (done in Step 3 below)

Everything that awaits a model carries a `SwapFor` attribute or sits in a `_ModelSpots` folder.

- ArcheryTarget_1..4 → `ArcheryTarget`; the StrawBales → `HayBale`; each WeaponRack model → `WeaponRack` (visual only; keep the tagged Rack part, hide the old visual parts).
- `training_dummy` → `Assets.Monsters.training_dummy`; picked up automatically.
- Herbs: replace `HerbVisual` with `HealingHerb`.
- `TrainingGround._ModelSpots`: Spot_OakA_Hill1, Spot_OakB_Hill2, Spot_BoulderB_Hill.
- `MeadowFields._ModelSpots`: 8 oak spots (Hero, W1, W2, N1, N2, E1, E2, Falls), 10 boulder spots, 10 `Spot_FlowerDrift_n` (with Radius, Lupin and Daisy attributes); the 4 old box boulders → `BoulderA`.
- Trees go in with a non-collidable canopy and an invisible trunk collider; flowers are non-collidable.

### Deviations from the plan

- Plain parts and Beams, no ProceduralModel (no scripts in the map); no `generate_material` (default materials were enough).
- The TG yard uses the default Sand slot recoloured, because custom material slots need "Expanded Terrain", which a script can't check.
- No bridge: the creek doesn't cross a road.
- 10 herbs, not 9.
- G's #11 (barrel and crate) was skipped; part-built clutter covers it.

### Gotcha: terrain water

Water is a separate liquid channel. `Fill*` with Water fills only air, and `WriteVoxels` with Water is ignored in any cell holding solid. To make a pond or creek, use `ReadVoxelChannels` / `WriteVoxelChannels` with `SolidMaterial`, `SolidOccupancy` and `LiquidOccupancy`. Water renders about 1 stud lower than its occupancy suggests.

## Step 3: G's models swapped in (2026-12-15, saved as place v29, not published)

G delivered 11 models to `ServerStorage.Assets.Environment` (ArcheryTarget, HayBale, WeaponRack, OakA, OakB, BoulderA/B/C, HealingHerb, Lupin, Daisy) and `Assets.Monsters.training_dummy`. G's renames were unsaved in Studio; v29 includes them. Screenshots in `concepts/18-environment/after/` were retaken with the models (tg-1..7, meadow-1..6).

- **Training Ground:** ArcheryTarget_1..4 are now G's model at the old ring positions, facing +Z toward the ShootingLine. The 3 StrawBale parts are HayBale. Each WeaponRack model has a `RackVisual` (G's WeaponRack; non-collidable, CanQuery off). The old Backboard and TopTrim are Transparency 1 and non-collidable. The tagged `Rack` part is Transparency 1 but keeps its collision, position, tags and attributes. The `Display_*` weapons, quiver and spellbook were lowered (by 0.25–1.4) into the rack's slots. `TrainingGround.Dressing.Nature` holds OakA_Hill1, OakB_Hill2 and BoulderB_Hill; `_ModelSpots` is gone.
- **Meadow:** `MeadowFields.Dressing.Nature` holds 8 oaks, 10 boulders and the 4 `Boulder_Old` replacements (old box parts removed). `Nature.Flowers` holds 60 lupin and daisy clumps (scaled up so they read above the grass; never on road, rock or water, never within 4 of a herb). Each herb's `HerbVisual` is G's HealingHerb at scale 1.3, with a pale-blue PointLight and a slow sparkle ParticleEmitter (`Motes`), because Rodin made no emissive map. `_ModelSpots` is gone.
- **Oak tint:** the canopies read lime against the terrain, so each placed oak's SurfaceAppearance.Color is (196,206,176). The ServerStorage originals are untouched.
- **Spots that moved** (all untagged decor; my spots sat on the road or too close to a spawn): BoulderB_6 (-40,96) → (-27,95); BoulderC_7 (-36,64) → (-16,82); BoulderC_9 (64,-30) → (72.4,-22.6); BoulderA_8 (20,52) → (18.3,47.9) to clear Slime_East R+4; old boulder (-70,-10) → (-74.9,-8.4), which had been 4.4 from the road centreline.
- **Checks:** all tagged parts keep their positions (racks (-251/-242/-218/-209, 3.75, 96); herbs at y 2.60; spawns and Aldric unchanged). No collidable prop of mine is inside any spawn R+4. Both prompt types set `RequiresLineOfSight = false` in code, so the rack and herb visuals can't block them.
- **Part counts** (MeshParts included): TG 229 (was 247 before the swap), Meadow 174 (was 216).
- **Not mine, noticed:** Whispering Forest trunks and Iron Cave props sit inside some spawn radius + 4 boxes (Boar_West, Boar_Hollow, Wolf_South, Spider_Tunnel). This was untouched by H.

---

# Ancient Ruins: step 1 plan (2026-12-15, proposal only; no Studio edits)

Sources: I-dungeon.md §2.1, §2.6, §4.1–4.4 and its step 2 notes; CONTRACTS "Slice 6"; GDD 2.1/2.2 and 9.3; the code of `DungeonService` and `TravelService` (what each tag and attribute is used for). Read-only checks in both Studios.

Images in `concepts/19-ruins/`:
- `ruins-layout.png` (and `.svg`): top-down blockout of the dungeon, to scale;
- `greenhaven-south-aerial.jpg`: the south of Greenhaven, with the Iron Cave mound, the forest and the hills;
- `greenhaven-site-before.jpg`: the entrance site today.

## 1. Greenhaven entrance

### Where
The GDD gives no compass direction. It says only that the Ruins have a Waystone at the entrance and are for levels 12–16; I's note says "past the Iron Cave, toward the deep forest". On today's map:
- town is north (z 94..360);
- the Meadow is in the middle;
- the Iron Cave mound is south-west (x -220..-110, z -200..-280);
- the Whispering Forest is south-east (x 52..286, z -284..-40);
- the playable ground ends at z ≈ -275 in a ring of hills (height 10–25).

**Proposal: the south edge, between the cave and the forest.**
- The ruins arch is set into the saddle of the southern hills at about **x -15, z -272**, facing north toward the meadow.
- The flat ground in front (x -110..50, z -190..-275) is empty today. No spawns, nodes, quest areas or props are there; the nearest spawn, Boar_West, is about 105 studs away.
- Progression reads well: you reach it after the cave (levels 7–13), and the forest stays on the right.

### Path
- Existing roads: the Meadow's NW road runs toward the Iron Cave (it ends at (-76,-52), with dirt marks on to the cave mouth and the Mining Camp at (-122,-176)).
- New spur, painted the same way as the Meadow roads (Ground core, Mud/LeafyGrass edges, about 9 studs wide): Mining Camp (-112,-190) → (-90,-206) → (-66,-222) → (-44,-236) → (-26,-248) → forecourt (-16,-262), about 125 studs.
- It stays on flat ground (y 2), outside the cave mound and away from both spider spawns.

### What gets built (all inside `Workspace.Map.AncientRuinsEntrance`)

| Piece | Position / size | Tags and attributes | Notes |
|---|---|---|---|
| Waystone `Waystone_ws_ruins` | (-26, 2, -240) | the `Pillar` part: tag `Waystone`, `WaystoneId = "ws_ruins"` | A clone of `Waystone_ws_cave` (same parts, runes, light), name plate "Ancient Ruins". It is on the path, about 34 studs from the door, so walking past it sets `Waystones.Last` (I's note) and a return spawns players here. |
| Sealed door `RuinsDoor` | in the arch at (-15, 2–16, -273), 12 × 14 × 1.5 | tag `DungeonEntrance`, `DungeonId = "ancient_ruins"` | A carved stone slab, visible and collidable. TravelService puts its "Enter Ancient Ruins" prompt on it. The carving is vertical grooves around a ring, with no cross or grid. Placeholder: parts (Limestone) until G's gate slab arrives. |
| Ruined arch | around the door, 24 wide × 20 tall, set back into the hill | none | Two weathered piers and a broken lintel. The broken end must not form a T or cross over a post. Placeholder parts until G's arch. |
| Forecourt | x -32..2, z -246..-268, sunk 1 stud | none | Broken Limestone paving with moss (terrain Limestone and Cobblestone, plus LeafyGrass). Holds a party of 4 easily; everyone stands well inside `GatherRadius` 40 of the door. |
| Hillside | the saddle around the arch | none | Terrain carve: a 14-deep recess for the doorway, with Rock and Slate faces either side, so the arch reads as leading underground. |
| Dressing | along the last 40 studs | none | 4 broken columns, 2 fallen drums, rubble, 2 lit braziers flanking the door (PointLight, warm, visible from the meadow as a landmark), moss. All decor near the path is non-collidable or set back from it. |
| Sign `Sign_AncientRuins` | beside the Waystone | none | Same style as the Meadow and Training Ground signs (iron frame, dark board): "Ancient Ruins", "Levels 12–16 · Party 1–4". |

Look: older and paler than the town. Weathered Limestone (unused on the map so far, so it reads as different) with moss, against the town's grey Cobblestone and Slate. Warm fire at the door. Runes are geometric only (rings, spirals, chevrons). Budget: about 60–80 parts with placeholders, fewer once G's meshes replace them.

## 2. Dungeon place "Ancient Ruins" (82154494921947)

Today (read-only check): Workspace has only `Baseplate` and `SpawnLocation`; there is no terrain; **ServerStorage, ReplicatedStorage, ServerScriptService and StarterPlayerScripts are empty** (no code roots); Lighting is the template's (Sky, SunRays, Atmosphere, Bloom, DepthOfField, ClockTime 14.5). Both places are open at the same time in two Studio windows (two studio ids), so I can work on the dungeon without closing Greenhaven.

### Layout and flow (`concepts/19-ruins/ruins-layout.png`)

The run goes in a straight line along -Z, centred on x = 0, with the floor at y 0. Sizes are in studs.

| Room | x range | z range | Contents |
|---|---|---|---|
| Antechamber | -20..20 | 0..-36 | `SpawnLocation` (Neutral) and `DungeonSpawnPoint` at (0,-12); `DungeonCheckpoint` Hall 1 at (0,-30), facing -Z. A collapsed stair behind, as the way the players came down. |
| Corridor | -8..8 | -36..-60 | |
| **Hall 1** | -30..30 | -60..-160 | Packs P1.1 (-8,-92), P1.2 (8,-136). Columns along both long walls. `DungeonGate` 1 in the north wall (opening 16 wide × 14 tall). |
| Vestibule 1 | -10..10 | -160..-192 | `DungeonCheckpoint` Hall 2 at (0,-170) |
| **Hall 2** (wide) | -50..50 | -192..-292 | Packs P2.1 (-26,-222), P2.2 (26,-222), P2.3 (0,-266). Collapsed colonnades split it into three lanes, so packs can be pulled one at a time. Gate 2. |
| Vestibule 2 | -10..10 | -292..-324 | `DungeonCheckpoint` Hall 3 at (0,-302) |
| **Hall 3** (veterans) | -40..40 | -324..-444 | Packs P3.1 (-18,-358), P3.2 (18,-392), P3.3 (-10,-428). The grandest hall: a processional with tall columns and broken roof beams. Gate 3. |
| Boss antechamber | -16..16 | -444..-484 | `DungeonCheckpoint` Hall 4 at (0,-456); an open arch to the arena, with no door (owner decision: an open arena). |
| **Warden arena** | circle centre (0,-530), r 44 | -486..-574 | `BossArena` part 88 × 40 × 88 at (0,20,-530); `BossSpawn` (0,-556) facing +Z; 6 `BossAdds` on a ring of r 30 (at 50°, 100°, 140°, 220°, 260°, 310°, keeping the entrance lane clear), each on a stone plinth; `DungeonChest` on a dais at (0,-566). |
| Exit alcove | -10..10 | -574..-592 | `DungeonExit` portal at (0,-584), behind the boss |

How the numbers were picked:
- **Separate packs:** skeleton AggroRange is 30 and pack Radius is 8, so pack centres are at least 46 apart (Hall 2: 51–52), and fighting one pack doesn't wake the next.
- **Safe respawns:** checkpoint N is in use while hall N's packs are alive (`run.Checkpoint = hall` on activation). So every checkpoint is at least 48 studs from the nearest pack edge in its hall, out of aggro range, and respawns don't land in a fight.
- **Boss:** AggroRange is 60, so BossSpawn is 100 studs from checkpoint 4. The arena (r 44) fits Whirlwind r 14, Rush length 30 and the adds ring with room to dodge.
- **Monster pathing:** MonsterService casts rays for walls and ground. No collidable decor goes within a pack's Radius + 4 (12 studs), and the floor inside it is flat. Columns stand along the walls, never in the middle of a fight area.
- **Run length:** about 600 studs of walking, roughly 75 s at walk speed, so most of the 15–20 min target is fighting.

### Every tag and attribute DungeonService reads (I §4.1, checked against the code)

| Tag | Instance | Attributes (exact) | How the code uses it | My placement |
|---|---|---|---|---|
| `DungeonSpawnPoint` | Part 4×1×4, invisible, no collide/query | `Hall = 0` (number; the code doesn't read it for this tag, kept for I's table) | Fallback respawn when no checkpoint fits (`cframeOf`) | (0, 0.5, -12), facing -Z |
| `DungeonCheckpoint` | Part 4×1×4, invisible, no collide/query | `Hall = 1, 2, 3, 4` (number) | Respawn at the highest `Hall` ≤ `run.Checkpoint`; the LookVector sets the facing | CP1 (0,-30), CP2 (0,-170), CP3 (0,-302), CP4 (0,-456), all facing -Z |
| `DungeonPack` | Part 1×1×1, invisible, no collide/query/touch | `Hall = 1..3`; `MonsterId = "ruin_skeleton"`; `Radius = 8` | Spawns `size` monsters at random within Radius of its position; each marker is its own aggro group | 8 markers, positions above, at y 0.5 |
| `DungeonGate` | **Model** holding only the moving slab (the arch frame is a separate, untagged model) | `Hall = 1..3` | On clear: every part goes CanCollide false and sinks by the model's height over 2 s | In each hall's north wall, filling the opening. The floor under it is solid terrain, so the sunk slab disappears. |
| `BossArena` | one Part, Transparency 1, CanCollide/CanQuery/CanTouch false | none | `insidePart` test for engage, wipe and reset | 88 × 40 × 88 at (0, 20, -530) |
| `BossSpawn` | Part 4×1×4, invisible | `MonsterId = "ruin_warden"` (the code reads the id from `Data/Dungeons`; the attribute is kept for I's table) | The boss's home CFrame; it faces the entrance | (0, 0.5, -556), LookVector +Z |
| `BossAdds` | 6 Parts 2×1×2, invisible | none | Fallback summon points (B's Brain summons on its own when `BrainSpawnsAdds`) | ring r 30 around (0,-530) |
| `DungeonChest` | G's chest **Model with a PrimaryPart** | none | Hidden until the clear (Transparency and CanCollide saved and restored); the "Open" prompt goes on the PrimaryPart | dais at (0, 1, -566), facing +Z |
| `DungeonExit` | Model with a PrimaryPart: arch plus a glowing portal plane | none | The "Return to Greenhaven" prompt is enabled after the clear | (0, 0, -584) |

Not tags but needed: one `SpawnLocation` (Neutral, Duration 0) in the antechamber until A's respawn provider lands. The template's `Baseplate` is removed.

### Building method
- **Terrain** for the base: floors in Slate and Cobblestone with LeafyGrass moss patches; Rock cliffs and earth outside the walls, so no room ever looks onto void; rubble mounds.
- **Parts** (Limestone, Slate) for built walls, steps, daises and broken roof beams.
- **MeshParts from G** for the hero pieces (list below).
- **Mostly roofless.** The ruins are open to a dusk sky, with broken beams and arches overhead only in Hall 3 and the antechambers. Full ceilings fight the third-person camera, worst on phones. **Superseded 2026-12-16:** the owner asked for a closed dungeon; see "Ruins roofed" at the end.
- **Budget:** about 1,200–1,600 parts in the whole place; at most 24 PointLights, with Shadows on at most 4 (gate arches and the boss).

### Lighting (this place only; Greenhaven is not touched)

| Setting | Value |
|---|---|
| ClockTime | 19.0 (deep dusk, the sky still blue-violet) |
| Brightness | 1.5 |
| Ambient / OutdoorAmbient | (34,32,40) / (78,74,92) |
| ColorShift_Top | (255,190,140) |
| EnvironmentDiffuseScale / SpecularScale | 0.3 / 0.5 |
| ShadowSoftness | 0.3 |
| ExposureCompensation | +0.1 (phones go dark fast) |
| Atmosphere | Density 0.45, Offset 0.05, Color (96,90,110), Decay (52,44,58), Glare 0, Haze 2.5 |
| ColorCorrection `RuinsGrade` | Brightness 0.02, Contrast 0.14, Saturation -0.18, Tint (255,236,214) |
| Bloom | Intensity 0.7, Size 28, Threshold 1.4 (so fire glows) |
| SunRays | Intensity 0.02 |
| DepthOfField | disabled (cost on phones, and it blurs telegraphs) |
| Clouds | Cover 0.6, Density 0.4, Color (70,64,84) |
| Brazier light | PointLight (255,150,70), Brightness 2.5, Range 24; fire and ember ParticleEmitters |
| Terrain colours (this place) | Slate (84,86,82), Cobblestone (120,114,104), LeafyGrass/moss (70,88,48), Rock (92,90,86), Limestone (170,160,140), Ground (74,64,52) |
| **Technology** | **Future** (warm point-light shadows). Scripts can't read or set it (the capability error came up), so the owner sets it by hand in Properties. |

Telegraph discs and lines must stay readable: they're drawn bright on the floor, and the floor stays mid-grey, not black.

### Models needed from G (beyond the monsters and the chest)

All are pivot bottom centre, -Z front, anchored, one MeshPart, as before. Colliders as noted.

| # | Asset | Size (W × H × D) | Tris | Copies | Notes |
|---|---|---|---|---|---|
| 1 | Column, intact (fluted, weathered limestone, moss at the base) | 3.5 × 20 × 3.5 | 3K | ~24 | solid |
| 2 | Column, broken top | 3.5 × 11 × 3.5 | 2.5K | ~16 | solid; same reference as #1 |
| 3 | Fallen column drum (lying) | 3.5 × 3.5 × 7 | 1.5K | ~20 | solid; same reference as #1 |
| 4 | Ruined arch frame (two piers and a lintel; opening 16 × 14) | 24 × 20 × 5 | 5K | 6 | 3 hall gates, the boss arch, the exit, and the Greenhaven entrance (scale 1.1). No cross or T silhouette. |
| 5 | Gate slab (carved stone: vertical grooves and a ring; no grid, because a grid makes crosses) | 16 × 14 × 1.5 | 2K | 4 | 3 hall gates plus the Greenhaven sealed door |
| 6 | Brazier (stone bowl on a short pedestal) | 3 × 4.5 × 3 | 1.5K | ~24 | solid; I add the fire and light |
| 7 | Wall torch sconce (iron) | 1 × 2.5 × 1.2 | 0.8K | ~16 | non-collidable |
| 8 | Rubble piles, 2 variants | 8 × 3 × 8 and 5 × 2 × 5 | 2K each | ~30 | non-collidable inside fight areas, otherwise solid |
| 9 | Stone plinth (low slab, geometric carving) for the add points | 7 × 3 × 3.5 | 2K | 6 | solid |
| 10 | Headless guardian statue on a pedestal (armour and shield, no emblem) | 6 × 16 × 6 | 5K | 2 | optional; flanks the arena arch |

Skipped on purpose: bone piles. Crossed bones are too close to a cross.

Cost at the earlier rates (1 reference plus 3 for Rodin per model): #1–3 share one reference, so about **9 references and 10 Rodin runs ≈ 39 credits**, or about 33 without the statue.

## 3. Copying `ServerStorage.Assets` (owner decision Q6: by hand, once)

Findings:
- Studio MCP opens one place per Studio window, but **both places are open now in two windows**, so close/open isn't needed.
- No Luau call can move an instance from one place's DataModel to another, so the copy goes through Studio's clipboard.
- Greenhaven `Assets` today has 45 models (Weapons 25, Monsters 9, Environment 11); G adds the dungeon monsters, the chest and the models above.

How:
1. In the Greenhaven window, select `ServerStorage.Assets` (I can set the selection by script, `Selection:Set`) and press Ctrl+C.
2. In the Ruins window, select `ServerStorage` and press Ctrl+V.
3. Run a check in both windows: same folders, same model names, same MeshPart `MeshId`s and SurfaceAppearance maps.

I'll try steps 1–2 with the Studio input tools. If keyboard input can't reach the right window, the owner does them by hand (about a minute) and I run the check.

When: **once**, after G's dungeon models are in Greenhaven's `Assets` and before my art pass in the Ruins. The blockout doesn't need it, because monsters fall back to their block `Look` without a model. Any later change to `Assets` means copying again (the drift the owner accepted); I'll note it in ASSETS.md.

## 4. Build order (step 2, after approval)

1. **Greenhaven entrance** (Greenhaven window): terrain carve, forecourt, road spur, placeholder arch and door, Waystone, sign, braziers. Check the tags, then save. Moves nothing that exists.
2. **Ruins blockout** (Ruins window): remove Baseplate; terrain shell; rooms as parts; every tag and attribute in the table above; SpawnLocation; Lighting. Run a tag check script (counts and attributes per tag, distances from checkpoints to packs, no collidable parts inside a pack's Radius + 4), then save.
3. Coordinator or I playtest the run with the dev hooks, once the code is in that place (see Q2).
4. G's models → copy Assets → art pass in both places (arches, gates, columns, braziers, statues) → screenshots → save.

## 5. Open questions
1. **Entrance site:** the south saddle between the Iron Cave and the forest, with a new path from the Mining Camp. OK?
2. **Code in the dungeon place:** it has no `Shared` / `Server` / `Client` / `Data` yet. Who loads them (D's MCP method), and when? Nothing in the run can be tested until they're there.
3. **Lighting.Technology = Future** in the Ruins place has to be set by hand (scripts can't). Owner?
4. **Roofless ruins at dusk** instead of a true underground roof (because of the camera and phones). OK?
5. **G credits** for the dungeon set: about 39 (about 33 without the statue). Approve? Also, does G make the gate slab as one shared mesh for the Greenhaven door and the hall gates?
6. **Concept art:** I'd ask G for 2 references before modelling, (a) Hall 3 at dusk and (b) the Greenhaven entrance arch, if the owner wants to see the look first (about 2 credits).

### Update: G's dungeon monsters and chest are in Greenhaven `ServerStorage.Assets` (2026-12-15)
- `Monsters.ruin_skeleton` (4.89 × 5.5 × 2.6, the sword widens it), `Monsters.ruin_skeleton_veteran` (3.5 × 5.5 × 2.5), `Monsters.ruin_warden` (9.5 × 10 × 5.8). All are non-collidable, pivot at the bottom centre, -Z front.
- `Environment.RuinsChest` (4 × 2.34 × 2.89): collidable, PrimaryPart = Mesh, lock at -Z. I'll place one copy on the arena dais at (0, 1, -566), facing the entrance, and tag it `DungeonChest`. The service hides and shows it.
- These come over in the one Assets copy (§3), together with the dungeon props once G makes them. The Warden is 9.5 wide, which still leaves the arena (r 44) plenty of room. Pack radius 8 stays: skeletons 4.9 wide fit up to 4 per pack without stacking.

---

# Ancient Ruins: build steps 1–2 done (2026-12-15)

The owner approved the plan ("Да, так и делаем"). The road, Waystone and props are placeholders; G's dungeon props replace them later (each placeholder carries a `SwapFor` attribute naming the G model). Screenshots are in `concepts/19-ruins/blockout/`.

## Step 1: Greenhaven entrance (saved as place **v33**)
Everything new is in `Workspace.Map.AncientRuinsEntrance` (56 parts), plus `Workspace.Map.Waystones.Waystone_ws_ruins`. **Nothing that already existed was moved.**

- **Terrain:**
  - Rock and Slate cliff at x -32..4, z -278..-294, with the doorway niche carved out and the floor flattened to y ≈ 1.8.
  - Forecourt at x -32..2, z -246..-272: Cobblestone and Limestone paving with moss.
  - New road from the Mining Camp (-120,-182) to the forecourt (-14,-268), about 125 studs: a Ground core with Mud and moss edges.
- **`RuinsDoor`:** tag `DungeonEntrance`, `DungeonId = "ancient_ruins"`. It is collidable, 14×15×1.6 at (-14, 9.5, -277.4).
  - Carving: vertical grooves and a glowing ring. No cross or grid shapes.
  - Reach: it's 4.6 studs from where a player stands in the niche, inside `Interact.Distance` 12.
  - Gather: the forecourt centre is 16 studs from the door, so a party of 4 stands well inside the 40-stud `GatherRadius`.
- **`Waystone_ws_ruins`:** a clone of `ws_cave`. The `Pillar` is tagged `Waystone` with `WaystoneId = "ws_ruins"`. It sits at (-20, -240), on the road 10.5 studs off its centre line and 37.9 studs from the door. The name plate reads "Ancient Ruins".
- **Arch** (placeholder): two piers, with a lintel resting on the left pier that is broken off above the doorway, so there's no T or cross shape. A fallen lintel block lies at the edge of the forecourt.
- **Dressing:**
  - 2 braziers with fire and a PointLight (range 22, brightness 1.6);
  - 4 broken columns and 2 fallen column drums, each at least 7 studs from the road centre line;
  - rubble, which doesn't block movement.
- **`Sign_AncientRuins`:** a clone of the Meadow sign at (-58, -216), 9.4 studs from the road. It reads "Ancient Ruins / Levels 12–16 · Party 1–4".
- **Tag check:** `DungeonEntrance` ×1. Waystones are now ws_cave, ws_forest, ws_ruins and ws_town. The only tagged parts in this area are the new door and the new Waystone pillar.

## Step 2: Ruins blockout (place 82154494921947, saved as **v2**)
- **Baseplate removed.**
- **Terrain massif** at x -80..80, z +24..-612, with rock walls 28–40 tall and a mossy top. The rooms are carved out and open to the sky. The floor is at y ≈ 1.8: Slate and Cobblestone, with moss near the walls.
- **The rock walls between rooms are 8 studs thick.** The three gate doorways are tunnels through them, roofed with terrain above y ≈ 22.
- **`Workspace.Ruins`:**
  - Markers: invisible parts with CanCollide, CanQuery and CanTouch off.
  - Gates.
  - Architecture: 53 columns, arches, and beams in Hall 3.
  - Lights: 22 braziers, 2 sconce glows and the portal.
  - Decor: rubble that doesn't block movement.
  - Arena: dais, placeholder chest, 6 plinths, exit portal.
- **Totals:** 384 parts and 25 lights (3 braziers cast shadows).

### Tag-check output (run against the place before saving)
```
DungeonSpawnPoint x1   SpawnPoint (0,2.2,-14) Hall=0 look -Z
DungeonCheckpoint x4   CP1 (0,-30) CP2 (0,-174) CP3 (0,-306) CP4 (0,-458), Hall=1..4, look -Z, all on the floor
DungeonPack x8         H1 (-8,-92) (8,-136) | H2 (-26,-222) (26,-222) (0,-266) | H3 (-18,-358) (18,-392) (-10,-428)
                       all MonsterId=ruin_skeleton, Radius=8, on the floor
DungeonGate x3         Gate1 z-164, Gate2 z-296, Gate3 z-448; Hall=1..3; model = slab + carving (8 parts), height 14.6,
                       sinks to top y ~1.1 (under the floor at 1.8)
BossArena x1           88x40x88 at (0,20,-530); BossSpawn, all 6 adds and the chest are inside it; CP4 is outside it
BossSpawn x1           (0,2.3,-556) MonsterId=ruin_warden, look +Z
BossAdds x6            ring r30 around (0,-530), entrance lane left clear
DungeonChest x1        WardenChest (placeholder Model, PrimaryPart=Body) on the dais at (0,-566)
DungeonExit x1         ExitPortal (Model, PrimaryPart=Portal) at (0,-586)
SpawnLocation          Neutral, Duration 0, at (0,1.7,-8) in the antechamber
CP -> nearest pack edge of its hall: 54.5 / 46.6 / 47.0 (aggro 30); CP4 -> boss 98 (aggro 60)
Closest same-hall packs: 45.6 apart. Closest collidable part to a pack centre: 13.5 (limit Radius+4 = 12)
```

Two differences from the plan:
- **Gate walls:** each is a real 8-stud rock wall. So the gates sit at z -164, -296 and -448, and CP2, CP3 and CP4 moved to z -174, -306 and -458.
- **Hall 2 lane columns:** these rows moved off the pack lines, so they now stand at z -204, -234, -252 and -278.

### Lighting (Ruins place only)
Brighter than the plan: at ClockTime 19 the halls were near-black on screen.
- ClockTime 17.7, Brightness 2.2, ExposureCompensation 0.35.
- Ambient (92,84,98), OutdoorAmbient (128,118,136).
- Atmosphere density 0.38, haze 2.
- ColorCorrection `RuinsGrade` (contrast 0.14, saturation -0.18, warm tint).
- Bloom 0.7 / 28 / 1.4; SunRays 0.02; DepthOfField off.
- Brazier range 30 (34 in the arena).
- **Technology:** set Future by hand (scripts can't). Until it's set, the braziers' warm light barely shows on the arena floor.

### Still to do (later steps)
- **Code roots** in this place: the coordinator loads them. Then do a playtest run with the dev hooks.
- **Copy `ServerStorage.Assets`** once G's props exist; replace `WardenChest` with `RuinsChest` (tag `DungeonChest`, lock facing +Z).
- **Art pass:** swap every `SwapFor` placeholder for G's mesh; wall facings; sconces in the vestibules; moss and vines.

### G prop names (agreed with G for Step B) → the placeholders they replace
| G model (Environment) | Replaces `SwapFor` | Size |
|---|---|---|
| RuinColumn / RuinColumnBroken / RuinColumnDrum | Column_Full / Column_Broken / Column_Drum | 3.5×20×3.5 / 3.5×11×3.5 / 7×3.5×3.5 |
| RuinArch | RuinedArch (gate arches, arena arch, Greenhaven arch ×1.1) | 24×22×8, inner opening 16×14.5 |
| RuinGateSlab | GateSlab (3 hall gates + Greenhaven RuinsDoor) | 16×14.6×1.5 |
| RuinBrazier | Brazier | 3×4.5×3 |
| RuinTorchSconce | WallSconce | 1×2.5×1.2 |
| RuinRubbleL / RuinRubbleS | Rubble parts | 8×3×8 / 5×2×5 |
| RuinPlinth | StonePlinth | 7×3×3.5 |
| Monsters.ruin_warden v2 (ring emblem on the shield) | (in Assets) | 9.28×10×5.56 |

When swapping: tags and attributes stay on the existing parent (the gate `Model` with `Hall`, `RuinsDoor` with `DungeonEntrance`). The mesh goes inside, and the placeholder parts are removed.

### G props final (Greenhaven v35): notes for the art pass
- **RuinArch** is 30.6 wide (not 24), 22 tall, 8 deep, with exactly 16 clear between the piers.
  - The gate doorways are carved x -12..12 in 8-deep rock walls, so the outer piers (about 3.3 each side) sink into the terrain wall. That's fine, and the wall depth matches.
  - It has its own invisible colliders (PierColliderL/R, LintelCollider) and the mesh doesn't collide. The swap removes my placeholder piers and lintel.
  - The round arch leaves a half-moon gap above the slab (14.6 up to the 17.8 crown). Close it with a Slate fill part inside the arch model (not in the gate model, which must stay slab-only).
- **RuinGateSlab** (16 × 14.6 × 1.5) is still a placeholder, with only the ring rebuilt by Rodin. If G redoes it, re-copy that one model.
- **Copy status:** blocked on the owner's Cmd+C / Cmd+V (MCP keyboard input is Play-only; Studio's Copy menu is refused for background control). Both selections are set. Greenhaven `Assets` = 217 objects, 96 parts, 59 MeshParts.

## Ruins art pass (place 82154494921947, saved as **v3**)
- **Assets copy:** the owner pasted `Assets` and the coordinator moved it into `ServerStorage.Assets`, then checked it: 186 objects and 60 MeshParts, MeshIds identical to Greenhaven v36. That move is included in this save.
- **Every placeholder is swapped** (0 `SwapFor` left):
  - 46 columns → `RuinColumn` / `RuinColumnBroken`, scaled to each slot's height (Hall 3 is about 1.3×), with random yaw.
  - 7 drums → `RuinColumnDrum`.
  - 22 braziers: the `RuinBrazier` mesh inside the existing models; Coals, Fire and PointLight kept.
  - 6 `RuinPlinth`; 31 `RuinRubbleS` / `RuinRubbleL` meshes (non-collidable).
  - 6 `RuinTorchSconce` on the corridor and vestibule walls (Flame + Fire; one PointLight per vestibule).
- **Gate arches:** `RuinArch` faces +Z, toward the approach. I carved the doorway tunnels up to about y 22, so the arch shows under the rock (the arch top embeds about 2 studs in rock). `CrownFill` (Slate 16 × 4.6 × 1.2) inside each arch model closes the half-moon gap above the slab.
- **Gates:** each `Gate1..3` model keeps its tag and `Hall` attribute and now holds only `RuinGateSlab` (Slab*, Ring), with the ring facing +Z. It is 14.6 tall; after opening, its top sits at y 1.2, under the floor at about 1.9.
- **Arena arch:** `RuinArch` at 1.1×, open.
- **Exit:** `RuinArch` at 0.8× inside `ExitPortal` (tagged). The portal plane is 11.6 × 10.2, with a round neon crown so it fits the arch.
- **Chest:** the placeholder is replaced by `Assets.Environment.RuinsChest` (named `WardenChest`, tag `DungeonChest`, PrimaryPart `Mesh`, lock facing +Z) on the dais.
- **Hall 3 roof beams** lowered onto the new column tops.
- **Tag check after the swap:**
  - all 9 tags at the same counts; no attribute problems; 0 markers off the floor;
  - checkpoint → pack edge: 54.5 / 46.6 / 47.0;
  - closest collidable part to a pack centre: 13.7 (limit 12).
- **Totals:** 211 parts (130 MeshParts), 25 lights.
- Screenshots: `concepts/19-ruins/art/`.
- **Still open:**
  - Lighting.Technology = Future (owner, by hand). Until then the arena floor reads dark.
  - Greenhaven entrance art pass (arch, door slab, braziers, columns) still to do. It needs a Greenhaven save, coordinated with G and the coordinator.

## Greenhaven entrance art pass (in `Workspace.Map.AncientRuinsEntrance`), saved as Greenhaven **v37**
- **Arch:** the placeholder (11 parts) is replaced by `RuinArch` at 1.1×. It sits at (-14, floor, -275) facing the forecourt, with an opening 17.6 wide. A `CrownFill` Slate part closes the half-moon above the door.
- **`RuinsDoor` stays the tagged part:** `DungeonEntrance`, `DungeonId = "ancient_ruins"`, collidable, and TravelService's prompt host. It is now invisible and resized to fill the opening.
  - **Moved:** size 14×15×1.6 → 17.6×16×1.6; centre (-14, 9.5, -277.4) → (-14, 9.8, -277.4).
  - The visual is `RuinsDoorSlab`: `RuinGateSlab` at 1.1×, non-collidable and non-queryable, with a warm PointLight on the ring.
  - The old `DoorCarving` model is removed.
- **Braziers:** the `RuinBrazier` mesh sits inside the existing models, with fire and light kept. They moved from z -269.5 to z -266.5, in front of the wider arch piers.
- **Columns, drums and rubble:** 4 `RuinColumnBroken`, 2 `RuinColumnDrum` (6/7×), and 3 `RuinRubbleS` + 1 `RuinRubbleL`, all non-collidable. The rubble replaces the 7 stones and the fallen-lintel block.
- **Check:**
  - `DungeonEntrance` ×1. Rays from the forecourt at x -20/-14/-8, heights 3 and 6, all hit `RuinsDoor` first, so nothing blocks the way to it.
  - A player standing in the doorway is 7.2 studs from the door centre (prompt reach 12). The forecourt centre is 20 from the door (`GatherRadius` 40).
  - The `ws_ruins` Waystone and the sign are unchanged. 30 parts in the entrance folder, down from 56.
- Screenshots: `concepts/19-ruins/art/gh-entrance-*.jpg`.

## Ruins playtest (coordinator, Ruins place v4 with code roots): passed
- All 3 halls spawn and clear. The gates sink and block (Slab collides, Ring doesn't).
- The Warden engages inside `BossArena`, and phase 2 summons adds.
- The chest appears on the dais and opens. The exit shows "Return to Greenhaven".
- Open: Lighting.Technology = Future (owner, by hand). The halls read dark until then.
- Rule from here on: never touch the `Shared` / `Server` / `Data` / `Client` roots in the Ruins place; the coordinator reloads them.

---

# Whispering Forest: step 1 plan (2026-12-15, awaiting approval; nothing changed)

Greenhaven place, `Workspace.Map.WhisperingForest`. Survey screenshots: `concepts/20-forest/current/` (aerial, edge sign, deep forest, south ridge).

## Survey

### What code reads in or next to the forest (all stays where it is, unless listed under "would move")

| Tag | Instance | Position | Attributes |
|---|---|---|---|
| MonsterSpawn | Spawn_Wolf_Edge | (140, -120) | wild_wolf, R12, ×3 |
| MonsterSpawn | Spawn_Wolf_Clearing | (200, -200) | wild_wolf, R16, ×3 |
| MonsterSpawn | Spawn_Wolf_South | (150, -240) | wild_wolf, R12, ×3 |
| MonsterSpawn | Spawn_Boar_West | (90, -220) | thornback_boar, R12, ×2 |
| MonsterSpawn | Spawn_Boar_Hollow | (110, -175) | thornback_boar, R10, ×2 |
| MonsterSpawn | Spawn_Boar_East | (255, -250) | thornback_boar, R12, ×2 |
| ResourceNode | OakNodes.OakTree_1..10 `.Trunk` | (108,-132) (157,-149) (178,-162) (166,-228) (238,-222) (230,-138) (179,-223) (121,-223) (237,-258) (235,-80) | `ResourceId = wood_oak`; gather reach 10 |
| QuestArea | area_forest_edge | (170, -90), 260 × 70 × 120 | mq_04, ws quest, bounties |
| QuestArea | area_forest_deep | (170, -222), 260 × 70 × 145 | boar quests and bounties |
| Waystone | Waystone_ws_forest.Pillar | (92, -46) | ws_forest |
| NPC | Camps.HunterCamp.NPC_Kael | (60, -85) | npc_hunter_kael |

- **No cave spiders in the forest.** Both spider spawns are in the Iron Cave (west), so this plan doesn't touch them.
- **No herb nodes and no water** in the forest today (0 water samples on an 8-stud grid).
- **The resource node prompt only toggles `Enabled`** (client `InteractionController`); nothing hides or recolours the node. So a node can get a mesh visual while its tagged `Trunk` part stays as it is.

### Current state
- **Extent:** x 52..286, z -284..-40, on flat terrain at y 2 (Grass, with a dirt ring path of Ground). Hills rise east of x 290 (to about y 45) and south of z -300 (a ridge, y 37–56 around z -340..-380, falling to a plain at z -440).
- **105 trees, 459 parts:** 66 "Tree" (a cylinder trunk and 3–4 sphere canopies) and 39 "Pine" (stacked cylinders). Trees are evenly sprinkled, with the same size and spacing everywhere.
- **Props:** 3 FallenLog boxes (Wood, collidable), 4 MossRock boxes (collidable), and the `Sign_Forest` board. **525 parts** in the folder.
- **Path:** a dirt ring around a central grass clearing, then straight spurs. It reads as a racetrack from above.
- **Already noted before, not mine:** trunks inside spawn radius + 4.
  - **Boar_West:** Tree.Trunk at 8.9 (inside the radius itself), Pine.Trunk at 11.8 and 14.1.
  - **Boar_Hollow:** Pine.Trunk at 13.2 and Tree.Trunk at 13.3.
  - Wolf and Boar_East spawns are clear.

## Look (target)

A dense, stylised, old forest that gets darker and older the deeper you go: bright and open at the edge (levels 4–6), mossy and shadowy in the deep part (8–10), and ancient at the Guardian's glade.

- **Three bands**
  1. **Edge** (z -40..-120): mixed OakA and OakB, lupins and daisies spilling in from the meadow, light grass, Kael's camp and the Waystone open to the sky.
  2. **Middle** (z -120..-200): denser trees, ferns, mushrooms and fallen logs; the path narrows.
  3. **Deep** (z -200..-290): 2–3 giant elder trees with mossy buttress roots, the darkest ground, and light shafts through gaps.
- **Path:** replace the ring with one **winding main trail**, about 8 wide, of terrain Ground with Mud edges. It runs from the Waystone and Kael's camp south through the forest to the deep part, then on to the boss glade.
  - Two side spurs lead to the boar hollow and the wolf clearing. Every end point that quests or spawns rely on stays reachable.
  - Root steps and moss boulders edge the trail; nothing collidable goes **on** the trail.
- **Trees:** about 70–85 in all (down from 105, but bigger and placed in clumps with gaps). The canopy is non-collidable and each trunk gets one invisible cylinder collider, as in the meadow. Clumps leave lanes, so monsters chasing players don't snag.
- **Ground cover:** fern clumps, mushroom clusters, stumps, moss logs and rocks; most are non-collidable. Small LeafyGrass and Mud patches under the canopy.
- **Stream:** today there's none. **Proposed, optional:** a small stream rising at the hidden shrine spring in the east hills, running west through the middle band to a small pool by the deep trail.
  - It stays **≥ 10 studs** outside every spawn radius + 4 and every oak node, as with the meadow creek rule (monsters must never walk on water).
  - It crosses the trail once, under a low stone-and-root bridge so the trail stays walkable.
  - Route fixed at build time; I skip it if the owner prefers fewer moving parts.

## Spawn and node rules (unchanged)

- Inside every spawn radius + 4: flat ground (≤ 1-stud bumps), no water, **no collidable decor**. Non-collidable ferns and mushrooms are fine.
- **Fix the 5 trunks flagged above** by moving those trees out (Boar_West ×3, Boar_Hollow ×2). The new forest is checked with the same AABB script (closest collidable to each spawn, below y 10).
- **Oak nodes (10):** the tagged `Trunk` keeps its name, tag, attributes, size and position, and stays the collider and prompt host (made Transparency 1).
  - The visual is an OakA or OakB mesh centred on it (non-collidable, CanQuery off).
  - I keep 4 studs of clear ground around each node, so the 10-stud gather reach isn't blocked.
- Waystone, sign, Kael's camp, both quest areas and the forest-road side of the meadow stay as they are.

## Reserved: Forest Guardian glade (world boss, level 20) — position updated in "Update after E" below

GDD 9.4: a world boss deep in the forest. It spawns every 45 minutes once someone on the server has finished «Сердце леса», with a 5-minute announcement, and is meant for 10+ players.

- **Where:** a **sunken glade carved into the south ridge**, centred at about **(200, y 2, -340)**. The ridge is 37–46 high there, so the glade sits in a bowl with steep mossy walls. That makes it secluded, keeps the camera clear, and players can't stumble into it from the side.
- **Size:** flat open floor **r 44** (a little over the Warden's r 40, since it's for 10+ players), plus a 6-stud margin before the walls start.
  - **No collidable decor inside r 50.**
  - Decor sits on the rim and walls: an old broken stone ring (reused `RuinColumnBroken` and `RuinRubbleS`, a nod to the Ruins), one giant elder tree behind the boss spawn, and glowing mushrooms.
- **Entry:** one gorge, about 16 wide, from the deep trail at (200, -290) south into the glade, with the floor flat into the bowl. A world boss can be reached from one side; walls and the gorge are terrain, with no part colliders to snag on.
- **Distances** (glade edge r 44 to the nearest spawn edge):
  - Boar_East: 49;
  - Wolf_South: 55;
  - Wolf_Clearing: 80.
  - All are far beyond wolf and boar aggro, so forest mobs won't wander into the fight.
  - The glade sits just outside `area_forest_deep` (which ends at z -294.5), so it doesn't trigger the boar quests.
- **Markers:** after B confirms, I place only **empty markers**. They'll be an arena box, a boss spawn CFrame, add points and anything else B names, using B's tag and attribute names; code stays B's.
  - **Asked B** (message sent): radius, leash type, tags and attributes, Guardian bbox and height clearance, adds, and cover.
  - **Waiting for B's reply.** The numbers above will change to match it.

## Reserved: hidden heart shrine («Сердце леса») — superseded by "Update after E" below

- **Where:** a small hidden grove cut into the **east hills** at about **(318, y ≈ 20, -150)**. It is off every path, behind a moss-boulder cleft about 6 wide, which you only spot from close by. Distance from the nearest spawn edge (Boar_East) is about 106.
- **Contents:** a spring pool (the optional stream's source) and the **heart shrine**: a mossy stone ring holding a root-wrapped, softly glowing seed. No religious symbols, no cross or X shapes.
  - A faint pulse light. Glowing mushrooms lead the last few metres as a clue.
- **Clue trail (optional):** 3–4 small carved standing stones with a leaf-and-ring motif through the middle band, each a possible quest step.
- **Markers:** after E confirms, I place only empty markers (interact or area points) with E's tag and attribute names. Whether it's hidden or visible-but-locked before the chain is E's call.
  - **Asked E** (message sent).
  - **Waiting for E's reply.**

## Models (credits about 35; earlier rate about 4 credits per Rodin model: 1 reference + 3 Rodin)

| # | Model | Size (W × H × D) | Copies | Source | Notes |
|---|---|---|---|---|---|
| 1 | OakA, OakB | 26 × 21 × 23, 16 × 34 × 16 | ~55 | **reuse** | the bulk of the forest; scale 0.8–1.4, random yaw |
| 2 | BoulderA, B, C | as in the meadow | ~20 | **reuse** | replaces the 4 MossRock boxes, plus trail edges and the shrine cleft |
| 3 | Lupin, Daisy | | ~25 | **reuse** | edge band only, non-collidable |
| 4 | RuinColumnBroken, RuinRubbleS | | ~8 | **reuse** | the old stone ring on the glade rim |
| 5 | **Elder tree**: a huge gnarled trunk with mossy buttress roots and a broad canopy | ~30 × 50 × 30 | 3–4 | **Rodin** (≈4) | the forest's hero piece; trunk collider only |
| 6 | **Fern clump** (stylised, 3 sizes by scale) | 4 × 2.5 × 4 | ~60 | **Rodin** (≈4) | organic leaves are hard to do well in Blender; non-collidable |
| 7 | **Heart shrine**: mossy stone ring with a root-wrapped seed; separate seed part so it can glow | 8 × 6 × 8 | 1 | **Rodin** (≈4) | after E confirms the design |
| 8 | Pine/fir, stylised, to replace the 39 stacked-cylinder pines | 10 × 30 × 10 | ~20 | **Rodin, optional** (≈4) | without it, the forest is all oaks and elders. That's fine for an oak forest called "Whispering", so I'd skip it if credits are tight |
| 9 | Tree stump with roots, 2 sizes | 4 × 2.5 × 4 | ~12 | **Blender OK** | |
| 10 | Fallen log with a moss top and a broken end | 14 × 2.5 × 3 | ~8 | **Blender OK** | replaces the 3 Wood boxes; collidable only outside spawn radius + 4 |
| 11 | Mushroom cluster (3 caps), plus a glowing variant (the cap as its own part for Neon) | 2 × 1.5 × 2 | ~40 | **Blender OK** | non-collidable; the glowing ones mark the shrine trail and the glade rim |
| 12 | Carved standing stone (leaf-and-ring motif) | 2 × 5 × 1.2 | 3–4 | **Blender OK** | clue stones, if E wants them |
| 13 | Root step / arched root over the trail | 10 × 4 × 3 | ~4 | **Blender OK** | high enough to walk under, or low and non-collidable |

- **Rodin total:** 3 models ≈ **12 credits** (#5, #6, #7), or **16** with the pine. That leaves about 19–23 for B's and E's needs and the Guardian itself, which isn't on this list.
- **Plain parts and terrain:**
  - the trail, the glade bowl, the gorge, the shrine cleft, the pool and the stream (terrain);
  - trunk colliders (invisible cylinders);
  - light shafts and mist (below).
- **Budget:** about 525 parts today → **~350–450 parts plus ~300 MeshParts**. The old trees are 4–5 parts each and the new ones are 1 MeshPart plus 1 collider; ferns and mushrooms are single meshes. I check the totals at build time against the meadow's level of detail.

## Lighting and atmosphere (Lighting is global, so these are local tricks only)

1. **Real shade from the canopy.** Dense big OakA and Elder canopies cast large shadows; that alone makes the deep band read darker. Shadow casting stays on for canopies, and off for ferns and mushrooms, for performance.
2. **Darker ground materials in the forest.**
   - Terrain colours are global per material, so the forest floor uses materials the meadow barely uses: **Ground** for dark loam, **Mud** for the trail edges and **LeafyGrass** for mossy patches.
   - Then I set **LeafyGrass to a deeper, mossier green**, after checking the meadow and town use only a few LeafyGrass patches; if they use more, I repaint those as Grass first.
   - This is one colour write and revertible; the old value gets recorded.
3. **Light shafts:** thin, tall, slanted **Beams** (or Neon wedges at Transparency 0.85, CastShadow off), warm-white and fading at both ends, in 8–12 canopy gaps in the middle and deep bands. Each is 1 part with 2 attachments. Non-collidable, CanQuery off, so they never touch monster rays or prompts.
4. **Ground mist:**
   - low, slow **ParticleEmitters** (big soft particles, rate 2–4, lifetime 8–12, transparency 0.85+) in hollows of the deep band, the glade and the shrine pool;
   - a few large, flat, very transparent mist planes in the gorge.
   - No mist inside spawn circles, so monsters stay readable.
5. **Small glows:**
   - glowing mushrooms (Neon caps, plus a short-range PointLight on 1 in 4);
   - fireflies (ParticleEmitter, LightEmission 1) in the deep band and the glade.
   - **Light count** under about 25 in the whole forest.
6. **Optional, needs code (not mine): a client-side zone mood.**
   - When the local player is inside `area_forest_deep`, a client script tweens `Atmosphere.Density` and a forest `ColorCorrection` (a slightly cooler tint, -0.05 brightness) over 2 s, then back out at the edge.
   - Everyone sees their own lighting, so this is safe. It's a small C (client) task if the coordinator wants it.

## Gameplay parts that would move (for approval)
- **None of the tagged parts move.** Spawns, oak nodes, quest areas, the Waystone, the sign and Kael's camp stay as they are.
- **Untagged parts change or go:**
  - the 105 old trees, the 3 FallenLog and 4 MossRock boxes, and the ring path;
  - 5 trunks move out of the Boar_West and Boar_Hollow spawn boxes.
- **New tagged markers** (glade, shrine): only once B and E confirm names and needs. Each will be listed with its position in the build notes.

## Checks after each build chunk
- Collidable AABB distance to every spawn radius + 4 (target: 0 hits). Every oak node trunk is unchanged and its prompt reachable (≥ 4 clear).
- Every spawn centre is on flat ground with no water in R + 14. The trail is walkable end to end: ray walks at knee and chest height from the Waystone to the glade.
- Part, MeshPart and light totals; screenshots of the edge, middle, deep band, glade and shrine.

## Build order (after approval)
1. Terrain: the trail, ground materials, the glade bowl and gorge, the shrine cleft and pool, then the optional stream.
2. Trees, with reused oaks first so the forest is never empty, and the 5 trunk fixes. Oak node visuals.
3. Ground cover and reused props; lighting tricks.
4. G's and the coordinator's new models as they arrive.
5. Glade and shrine markers after B and E confirm.
6. Tag check, then ping G and the coordinator, then save Greenhaven.

## Open questions for the owner and coordinator
1. Glade in the south ridge at (200, -340), and the shrine in the east hills at (318, -150): OK?
2. Optional stream from the shrine spring: build it or skip it?
3. Rodin: Elder tree, fern and shrine (≈12 credits). Pine as well (+4), or skip it?
4. Darker LeafyGrass colour (global): OK, after I check that the meadow and town use little of it?
5. Client-side forest mood tween (C's task): wanted?

## Update after E's reply: the «Сердце леса» map needs (2026-12-15, still a plan)

E's chain (levels 15–19) needs more than one shrine, so the layout is reworked around it. Every spot was checked against the 6 spawns (wolf aggro 30, boar aggro 28) and the 10 oak nodes.

| E's need | Proposed spot (centre) | Nearest spawn edge | Notes |
|---|---|---|---|
| **Withered Heartwood**: huge dead grey oak, green glow in a hollow at its base. Tag `NPC`, `NpcId = "npc_heartwood"` on one part. Glow and leaves are separate parts, for the later bloom. | **(200, -280)**, on a levelled shelf at the foot of the south ridge | Boar_East 50, Wolf_South 55 | **Moved from E's suggested x 240..270, z -240..-265**: that spot sits right on **Spawn_Boar_East (255, -250)** and oak nodes 5 and 9. The new spot is deep and off the main trail; only a faint overgrown track leads to it. |
| QuestArea `area_heartwood`, 40 × 30 × 40 | around the Heartwood | | Overlaps the south edge of `area_forest_deep`, which is harmless. |
| **Guardian's Glade**, r 45–50 | **(200, -355)**, floor r 48 and no collidable decor within r 54, carved into the south ridge (walls 30–45 high) | Boar_East 50 | Entered by one gorge, about 16 wide, that opens **behind the Heartwood** (z -300..-307). E's "wall of roots that can open" goes across the gorge at about (200, -303). B and the coordinator decide the access rule and the tags. |
| **Ward circle north** `area_ward_north`, ring 12–16, area 24 × 20 × 24 | **(255, -55)**, NE forest edge | Wolf_Edge 112 | 24 from oak node 10, outside its gather reach. |
| **Ward circle east** `area_ward_east` | **(300, -130)**, a rocky shoulder of the east hills | Wolf_Clearing 98 | "The rocky knoll in the east" is in the meadow, outside the forest, so I used the forest's own east hills. E, say if you meant the meadow knoll. |
| **Ward circle south** `area_ward_south` | **(60, -275)**, deep south-west, toward the Ruins saddle | Boar_West 43 | Still inside the forest; the Ruins entrance is about 50 further west. |
| **Blighted Grove**: grey moss, dead undergrowth, 2 `MonsterSpawn` for `blight_thornling` | spawns at **(110, -295)** and **(140, -305)**, R 10 each, on a shelf cut into the ridge foot | Wolf_South 44 | About 65–90 west of the Heartwood, so close but not on top of it. Its ground is terrain Basalt and dark Mud plus dead stumps and branches. The ridge wall separates it from the glade. |
| **Golem hollow**: mossy rock basin, 1 `MonsterSpawn` `heartbound_golem`, r ≈ 25 | **(325, -200)**, a basin carved into the east hills, floor y ≈ 3, with one ramp from the forest at about (292, -200) | Boar_East 49 | A rock-walled bowl with reused boulders on the rim and nothing collidable in r 29. |

**Changes to the plan above:**
- **The east-hill shrine is dropped.** The Heartwood takes its role.
- **The optional stream** now rises at a small spring beside the golem hollow and runs west through the middle band.
- **Glade numbers:** centre (200, -355), r 48, nothing collidable inside r 54 (it was (200, -340), r 44).

**Models (replaces #7, adds #14–15):**
- **#7 Withered Heartwood:** huge dead grey oak with cracked bark, a hollow at the base and geometric runes only. Separate parts: glow core, and a leaf crown hidden until the bloom. About 30 × 45 × 30. **Rodin** (≈4).
- **#14 Ward standing stones:** 2–3 shapes carved with rings, spirals and chevrons only, about 2 × 5 × 1.2. Five to seven of them make each 12–16 ring. **Blender OK.** This replaces #12's clue stones.
- **#15 Dead branches and a blighted stump:** for the Blighted Grove. **Blender OK.**
- **Rodin is still 3 models, ≈12 credits:** elder tree, fern and Heartwood. The pine stays optional.
- **Thornling and golem models** are B's and G's, not on this list.

**Markers:** I place empty tagged parts only after approval, and after B confirms names for the glade, the spawn attributes and the root wall. The list is:
- 1 `NPC` part (Heartwood);
- 4 `QuestArea`s;
- 3 `MonsterSpawn`s;
- the glade markers.

## Whispering Forest: step 2 build (2026-12-15; owner approved: «Да, утверждаем»)

Final layout. It supersedes the two "Reserved" sections and the "Update after E" table above. E later aligned to these sites, and B's numbers fit them.

| Site | Centre | Built |
|---|---|---|
| Forest Guardian glade | **(200, y 2, -346)** | Terrain bowl in the south ridge: flat floor r 58, terraced rock walls (Rock/Slate, mossy rims), and a 28-wide opening north to the trail. It was moved 6 south of the approved (200, -340) so that B's r 50 stays outside `area_forest_deep` (which ends at z -294.5). Ring of 8 big elders (OakB ×1.5–1.8) at r 53–56, plus old stones (`RuinColumnBroken` ×4, `RuinRubbleS` ×5) between them. **Nothing collidable inside r 48.7**, so the r 40 fight circle is clear. Every MonsterSpawn is ≥ 110 from the centre (B asks for ≥ 95). No markers yet. |
| Heart shrine (E: `npc_heartwood`) | **(315, y 14, -150)** | A grove carved into the east hills: floor r 16, rock walls, LeafyGrass/Ground floor without tall blades. The hidden **cleft ramp** runs from the forest at (264, -165) up to the grove, behind boulders, under a root arch. Placeholder `HeartShrine` with a separate **`HeartSeed`** part (grey and withered, faint green light). Spring pool at (331, -145). `ShrineElder` (OakB ×1.7) behind it. No NPC tag or QuestArea yet. |
| Ward stones (E: `area_ward_north/south/east`) | **North (200, -90)**, **South (122, -276)**, **East (265, -175)**, at the cleft mouth | Placeholder standing stones with a faint ring rune. No QuestAreas yet. |
| Blighted Grove (E: `blight_thornling` ×2) | spawns planned at **(305, -212)** and **(318, -243)**, R 10 | Two rounded hollows cut into the east foothills, opening west. Floor Basalt/Mud/Ground, 7 grey `BlightStump` placeholders, grey mist. R + 4 is flat (1.3..2.4); the nearest collidable is 31. The Boar_East edge is ≥ 40 away. No MonsterSpawns yet. |
| Golem hollow (E: `heartbound_golem`, arena r 25) | **(80, y 2, -340)** | Basin in the south ridge: floor r 33, rock walls, reached by a 12-wide gorge from (96, -278), with boulders on the rim (≥ 43 from the centre). No MonsterSpawn yet. |

### Terrain
- **Forest floor** in three bands:
  - edge: Grass with LeafyGrass patches;
  - middle: LeafyGrass, Grass and Ground;
  - deep: LeafyGrass, Ground and Mud.
- **Trail:** the old dirt ring is painted out. A new winding trail of Ground with Mud edges, 8 wide, runs Waystone → middle → deep → glade opening. Spurs go to the boar spawns (west), Boar_East, the golem gorge and the east band, where glowing mushrooms lead on to the cleft.
- **Stream:** spring pool in the shrine grove, then 3 stepped falls down a Slate notch, then a flat stream along z ≈ -126, then a pool at (255, -120).
  - Water samples within R + 14 of every spawn: **0**. It crosses no trail.
  - **Gotcha:** `ReadVoxels`/`WriteVoxels` drops the liquid channel, so a paint pass after laying water erases it. Lay water **last**, using `WriteVoxelChannels`, with water cells at SolidOccupancy 0 / LiquidOccupancy 1 and a full solid cell under them. A shared cell (solid 0.3 + liquid 0.7) doesn't render water.
- **LeafyGrass colour** (global): (98,124,58) → **(72,96,44)**. The meadow uses LeafyGrass in 1.6 % of samples.

### Trees and props
- **Old decor removed:** 105 old trees (459 parts), 3 FallenLog and 4 MossRock boxes, and the 10 node `Canopy` parts.
- **80 trees** in `Dressing.Trees`: OakA/OakB clones of the meadow trees, each a Mesh plus an invisible `TrunkCollider`.
  - Spacing 21 / 17 / 15.5 by band; none within 10 of the main trail.
  - The deep band has bigger OakB (×1.25–1.7).
  - Canopies are tinted with `SurfaceAppearance.Color`: edge white, middle (205,218,192), deep (158,180,146). This makes the deep forest read darker, with no global lighting change.
- **The 5 trunks in spawn boxes are gone.** Closest collidable to each spawn (limit R + 4):

  | Spawn | Closest | Limit |
  |---|---|---|
  | Wolf_Clearing | 23.7 | 20 |
  | Wolf_Edge | 19.3 | 16 |
  | Wolf_South | 17.1 | 16 |
  | Boar_East | 16.2 | 16 |
  | Boar_West | 17.4 | 16 |
  | Boar_Hollow | 15.7 | 14 |

  Every spawn's ground is 1.9–2.0, flat.
- **Oak nodes (10):** the tagged `Trunk` is untouched (tag, attributes, size, position, collision) and is now Transparency 1. `NodeVisual` is an OakA ×0.9 mesh only (no collider).
- **Reused models:**
  - 16 boulders: old MossRock spots, the cleft mouth, trail edges and the golem rim;
  - 26 lupin/daisy clumps at the edge (non-collidable);
  - glade ruin stones.
- **Placeholders** (`Dressing.Placeholders`, attribute `SwapFor`), all non-collidable except the logs:
  - 6 `ForestMossLog`;
  - 10 `ForestStump` and 7 `BlightStump`;
  - 16 `ForestMushroomGlow` (shrine trail and glade rim) and 10 `ForestMushroom`;
  - 3 `WardStone`;
  - 2 `ForestRootArch` (cleft entry and deep trail);
  - 1 `HeartShrine`.
- **No crosses:** the shrine's first root sticks crossed over the seed and were removed.

### Atmosphere (`Dressing.Atmosphere`; non-collidable, CanQuery off)
- 13 light shafts: Beams slanted along the sun, in canopy gaps, plus 2 in the glade and 1 at the shrine.
- 13 mist emitters: deep-band hollows outside spawns, glade, gorge, golem basin, spring, falls, and grey mist in the blight.
- 5 firefly emitters: deep band, glade, shrine, east band.
- **Lights:** 7 in the forest folder (6 glowing mushrooms and the seed).

### Totals
- Forest folder: 525 → **427 parts** (141 MeshParts).
- Tag totals unchanged: MonsterSpawn 14, ResourceNode 30, QuestArea 7, Waystone 4, NPC 12, DungeonEntrance 1.

### Screenshots
- Before: `concepts/20-forest/current/`.
- After: `concepts/20-forest/after/`.

### Not done (waiting)
- **Markers:**
  - B's `WorldBossSpawn`, `WorldBossArena`, `GuardianSproutPoint` ×6 and `GuardianThornWall` ×12–16;
  - E's `NPC npc_heartwood`, `area_heartwood` and `area_ward_*`;
  - the thornling and golem `MonsterSpawn`s.
  - These go in once the owner approves B's and E's designs.
- **Model swaps:** the Rodin models (Elder tree, fern, heart shrine) once G delivers. Ferns aren't placed yet. The Blender items replace the placeholders.

## Final as-built layout (coordinator, 2026-12-15): the single final layout

The coordinator cancelled the rebuild: **the as-built forest is final**. It replaces "Update after E's reply" and the "Reserved" sections above. E-quests.md §5 and B §5 match it.

| Site | Position | Markers (H places them) |
|---|---|---|
| Withered Heartwood (quest NPC) | the grove at **(315, y 14, -150)**, behind the hidden cleft | `NPC`, `NpcId = "npc_heartwood"` on `HeartSeed`; QuestArea `area_heartwood` 40 × 30 × 40 over the grove |
| Guardian glade | centre **(200, 2, -346)**, floor r 58, one 28-wide opening north to the trail | `WorldBossArena` r 48 × 40; `WorldBossSpawn` (200, 2, -360) facing north; 6 `GuardianSproutPoint`; `GuardianThornWall` ring at r 28–30; `GuardianGate` across the opening; invisible `GladeBounds` (coordinator, v50) |
| Blighted Grove | thornling spawns **(305, -212)** and **(318, -243)**, R 10 | 2 × `MonsterSpawn` `blight_thornling` |
| Golem hollow | **(80, 2, -340)**, reached by the 12-wide gorge from (96, -278) | `MonsterSpawn` `heartbound_golem`, Radius 8, Count 1, RespawnTime 600 |
| Wards | N **(200, -90)**, E **(265, -175)**, S **(122, -276)** | QuestAreas `area_ward_north/east/south`, 24 × 20 × 24 |

The rebuild's first step had already deleted decor in Studio before it was cancelled (nothing was saved). That decor is being put back as part of the marker pass.

### Markers placed, saved as Greenhaven **v40**
- **Decor put back:** the cancelled rebuild had deleted it before v39 was saved.
  - Elders: 9 glade elders and the ShrineElder.
    - They now stand on the **rim terraces** (r 64–76, ground y 15–28), so their canopies stay out of the y < 32 air column over r 50.
    - `GladeElder_Heart` (×2.0) is due south, behind the boss spawn.
  - Placeholders: `HeartShrine` (Plinth, `HeartSeed`, 4 slabs), the 3 `WardStone_*`, 16 `GlowMushrooms` (6 lit) and 7 `BlightStump`.
  - Props: 4 `GladeRuinColumn` (r 60.5) and 5 non-collidable `GladeRubble` (r 56); 4 boulders on the golem rim (r 38).
  - Atmosphere: 3 light shafts, 6 mist emitters (2 of them grey `BlightMist`) and 3 firefly emitters.
- **Glade:** folder `Map.WhisperingForest.GuardianGlade`.
  - `WorldBossArena`: Cylinder, **r 50** (B's final number; the coordinator had r 48), 40 tall, bottom at y 2, at (200, 22, -346). `BossId = "forest_guardian"`.
  - `WorldBossSpawn`: (200, 2, -360), LookVector +Z toward the opening. `BossId = "forest_guardian"`.
  - 6 × `GuardianSproutPoint` at r 19–28, angles 55–305 (none on the opening axis).
  - 14 × `GuardianThornWall`: 11 × 10 × 2.2 Wood slabs at r 29, built raised (top y 12.1). Sunk 14 studs, their tops sit at y -1.9, below the floor.
  - 3 × `GuardianGate`: 11.5 × 14 × 3 at z -288, x 189 / 200 / 211, the narrowest point (open x 186..216). CanCollide true, built closed, `OpenOffset = (0, -16, 0)`.
- **Heartwood:** `NPC` tag and `NpcId = "npc_heartwood"` on `HeartSeed` at (315, 17, -150).
- **QuestAreas** (in `Map.QuestAreas`):
  - `area_heartwood`: 40 × 30 × 40 at (318, -150);
  - `area_ward_north` (200, -90), `area_ward_east` (265, -175) and `area_ward_south` (122, -276): 24 × 20 × 24 each.
- **MonsterSpawns** (in `Map.WhisperingForest`, cloned from Spawn_Wolf_Edge):
  - `Spawn_Thornling_A` (305, -212) and `Spawn_Thornling_B` (318, -243): `blight_thornling`, Radius 10, Count 3, RespawnTime 60;
  - `Spawn_Golem` (80, -340): `heartbound_golem`, Radius 8, Count 1, RespawnTime 600.
- **Checks:**
  - Glade floor flat at y 2.0 out to r 52. No collidable within r 54 except the gate (r 58). No canopy in the air column.
  - All 9 forest spawns have no collidable inside R + 4, ground within 1.3..2.6, and no water.
  - Tag totals: MonsterSpawn 17, QuestArea 11, NPC 13.
- **Known:**
  - The rim beside the opening is low (10–12 high on the west side, 7–8 on the east), and the south rim has a low notch. Players can walk around the closed gate into the empty glade. B is fine with this: outside an appearance there is nothing there, and during one the gate is open.
  - **Fixed by the coordinator (Greenhaven v50, at the owner's request):** the gate could be jumped from the side banks. Folder `GuardianGlade.GladeBounds` (invisible) holds a ring at r 65 around (200, -346), open only on the north corridor; wings at z -288 out to the ring; and `GateCap_1..3` (invisible, tagged `GuardianGate` with `OpenOffset`, so they sink with the gate). Tested and saved by the coordinator. `GuardianGate` is now ×6 (3 slabs + 3 caps).
  - The thorn wall and the gate are visible in Edit mode as plain Wood slabs, waiting for meshes. The thorn wall only looks right once the server sinks it at startup.

### Blender props swapped in (Greenhaven saved after G's NPC-rig save)
- Every placeholder except `HeartShrine` (which carries the NPC tag) is replaced by the coordinator's Blender models from `ServerStorage.Assets.Environment`. They now live in `Dressing.ForestProps` (62 models):
  - 10 ForestStumpL/S, with the deep-band ones tinted (225,225,225);
  - 7 BlightStump;
  - 6 ForestMossLog (collidable), each lying along its old axis;
  - 10 ForestMushroom;
  - 16 ForestMushroomGlow, scaled ×1.5 so the clue trail reads from the path, 6 of them with a PointLight on `Caps`;
  - the 3 WardStone (collidable);
  - 2 ForestRootArch, spanning the trail;
  - **8 DeadBranches** (new), at r 18 around the two thornling spawns.
- The `WardStone` asset's rune is on the **+Z** face, not -Z as stated. It is rotated 180° so the rune faces the approach. The Grass blades within r 8 of each ward were repainted to LeafyGrass/Ground so the stones aren't hidden. The stream water was checked afterwards: still present.
- Checks: all 9 forest spawns have no collidable inside R + 4, and the nearest collidable to the glade centre is 72.5.
- Not swapped yet: G's `ElderTree`, `FernClump` and `WitheredHeartwood`. The Heartwood swap moves the NPC tag from `HeartSeed` to the model's part.

### G's Rodin models placed
- **WitheredHeartwood** at (319, y ≈ 12, -151) in the east-hill grove, facing west toward the cleft. It replaces `HeartShrine` (deleted) and the `ShrineElder` oak.
  - `NPC` tag and `NpcId = "npc_heartwood"` are on its **GlowCore** (319.6, 22.9, -151): the only npc_heartwood tag in the map.
  - A player standing in front of the trunk collider is 8.6 studs from the core (talk reach 12).
  - The core is inside `area_heartwood`.
  - The `LeafCrown` stays hidden (`BloomHidden`).
- **ElderTree** ×9 on the glade rim, replacing the scaled oaks.
  - Each stands on the rim at r 70–82, on ground y 13–44.
  - Where a canopy box overlaps r 50, the tree's base is at y ≥ 26, so the canopy (which starts about 18 up) is above y 44: clear of the y < 32 air column.
  - One was first pushed out to r 96 and landed in the golem hollow. It is moved back to the west rim (126, -340); the golem hollow's nearest collidable is now 31.8.
- **ElderTree** ×4 deep-band giants (`DeepElder`) at (57, -216), (75, -251), (254, -205) and (99, -255), each replacing a big OakB_deep.
  - Rules: ≥ 13 from the trail centrelines, the collider ≥ R + 7 from every spawn, ≥ 10 from oak nodes, footprint slope ≤ 4.
- **FernClump** ×91 (folder `Dressing.Ferns`, ×0.85–1.35, non-collidable), 2.5–7 studs from the trunks of middle- and deep-band trees.
  - Only on LeafyGrass or Grass, never within 6.5 of a trail, never within r 62 of the glade.
- **Checks:**
  - All 9 forest spawns have no collidable inside R + 4.
  - The glade is clear: nothing collidable within r 54 and nothing in the air column.
  - Oak nodes: the nearest other collidable is 5.8.
  - Forest folder: 475 parts (309 MeshParts).
- Screenshots: `concepts/20-forest/after/wf-withered-heartwood.jpg`, `wf-glade-elder-trees.jpg`, `wf-deep-elder-ferns.jpg`.

# Guild Quarter forecourt (Slice 8; sheet concepts/23-social/guild-quarter.png, approved 2026-12-15)

Everything new is in `Map.GreenhavenTown.GuildQuarter.Forecourt`.

| Piece | Where | Notes for J and C |
|---|---|---|
| **Registry desk** `GuildRegistryDesk` | (-303.2, floor 3.2, 221.9), inside the hall 3.4 in front of Rhea, along her facing | Tag `GuildRegistrar` on the slanted top part **`Desk`**. Lectern with an open ledger and an ink pot (no quill). The reader stands at (-302.0, 223.7): 2.2 from the desk and 5.6 from Rhea's HumanoidRootPart, so both prompts are in reach (both prompts use RequiresLineOfSight = false). **Both prompts are visible at once there**, so C or J may want different keys or a HoldDuration on one. |
| **Guild Board** `GuildBoard` | x -286, z 202.5, north edge, raised (face y 11.5–16.5, so it shows above the banner row) | Tag `GuildBoard` on the part **`BoardFace`**: 9 × 5 × 0.2, LookVector +Z (south), so the SurfaceGui uses **Face = Front**. Dark backing, cap and rail around it. |
| **Banner stands** `GuildBanner_1..6` | north row z 207.5 facing south, x -293 / -286 / -279 = slots 1 / 2 / 3; south row z 252.5 facing north, same x = slots 4 / 5 / 6. Slots 1 and 4 are nearest the hall door. | Tag `GuildBanner` and attribute `Slot` are on the **Model**. Children: `Base`, `PostL`, `PostR`, `Beam` (PrimaryPart), **`Cloth`** (one UnionOperation: a 3.2 × 4.6 rectangle with a 1.4-tall point; `UsePartColor = true`, so setting `.Color` recolours it; ivory (232,224,204), non-collidable) and **`Plate`** (2.2 × 0.8 brass plate on the cloth front for the `[TAG]` text; LookVector is the front). The shape is two posts and a top beam, with no single pole or crossbar. |
| Paving | x -296..-272, z 200..260 | Terrain: Pavement field with a Cobblestone border; the east strip is Cobblestone, joining the plaza. |
| Benches ×2 | (-277.4, 223.5), (-277.4, 236.5) facing west, near the plaza | Clones of the plaza bench. The walk to the door (z 227..233) is open. The 2 benches at the door, (-293.4, 223.5) and (-293.4, 236.5), were removed by the coordinator at the owner's request (Greenhaven v48). |
| Lamps ×4 | (-295, 214), (-295, 246), (-277, 214), (-277, 246) | **Moved 2 existing StreetLamps**: (-295, 210) → (-295, 214) and (-295, 250) → (-295, 246), so they clear the banner rows. Added 2 clones in the Forecourt folder. |

- **Removed:** `GuildQuarter.BannerSpots` (4 old single-pole banners at (-288.5/-278.5, 208/252)); the new stands take their rows. `HallBanner_N/S` beside the door are kept.
- **Checks:**
  - All new parts are inside the town `SafeZone`.
  - No collidable overlaps (the door benches that touched the HallBanner bases are gone since v48).
  - Nothing blocks the walk at z 230 from the plaza to the hall steps.
- Saved as Greenhaven **v47**; the coordinator's **v48** removed the 2 door benches. Screenshots (taken before v48, so they still show those benches): `concepts/23-social/built/`.

# Ruins roofed (2026-12-16, owner request: "it's a dungeon, close the sky"): approved; saved by the coordinator as Ruins v5 with CameraMaxZoomDistance 45

Optional later: in Play the boss hall is darker than in the Edit screenshots, though still readable (`concepts/19-ruins/roofed/9-boss-hall-in-play.jpg`). A small OutdoorAmbient or exposure bump would fix it if the owner wants.
Place 82154494921947, edited in Studio and **waiting for the owner's approval before the save**. Screenshots: `concepts/19-ruins/roofed/` (1 boss hall, 2 boss-hall ceiling, 3 Hall 3, 4 Hall 2, 5 vestibule 1, 6 corridor, 7–8 from above).

## Ceiling (terrain only, no parts)
- **Method:** one voxel pass over the massif (x -96..96, z -624..32, res 4).
  - A column is "room" if it is air at y 12–20 with a floor under it.
  - Room columns get a Rock vault starting at C(x, z) = min(Hmax, Hedge + distance-to-wall × slope), plus noise, smoothed 3×. C is also kept at least 4 above any part's top (Hall 3 columns and beams, arena columns and arch).
  - Every other massif column is solid from y 8 up to the new top. The top is a plateau at y ≈ 66 ± 4 with a LeafyGrass skin.
  - Nothing below the old surfaces was touched: floors, walls, tunnels, the gates' sink pits.
- **Heights** (Hedge → Hmax, y; floor ≈ 1.8):

  | Room | Hedge → Hmax (y) |
  |---|---|
  | Arena | 40 → 56 (measured 41–52 above the floor) |
  | Hall 3 | 34 → 44 |
  | Halls 1–2 | 32 → 40 |
  | Boss antechamber | 29 → 35 |
  | Antechamber, corridor, vestibules | 27 → 32 |

  The old gate tunnels (roof y ≈ 22) are unchanged. Hall 3's roof beams (top y 30.9) now hang under the vault as dressing.
- **Sealed:**
  - 3,836 test points in open air (no terrain within 6 studs), 96 rays each (12 yaws × 4 pitches 10–85°, 1,000 studs) → 0 rays reach the sky.
  - Seen from above: one closed plateau.
  - A camera pushed *inside* a wall still sees sky; terrain has no back faces, same as any terrain wall.
- **Unchanged:** every tag at the same count (SpawnPoint 1, Checkpoint 4, Pack 8, Gate 3, BossArena 1, BossSpawn 1, BossAdds 6, Chest 1, Exit 1). No marker, gate, arch, portal or SpawnLocation moved. Centre-lane headroom ≥ 16 from the antechamber to the exit alcove (7.8 only behind the portal, at the end wall).

## Camera
- **Play test blocked:** the Ruins server kicks the test player with "older version of the game". Its code roots predate PlayerData SchemaVersion 5 ("SchemaVersion 5, newer than 4"). The coordinator needs to reload the code roots into this place.
- **Edit-mode boom test instead:** rays from head height (floor + 5) at every 6 studs, 12 yaws × pitches 10/25/40/55/70°, 128 studs (StarterPlayer `CameraMaxZoomDistance` = 128 here; `DevCameraOcclusionMode` = Zoom).
  - Average free boom: arena 41–43 at every pitch; halls 29–46; vestibules and corridors 20–35.
  - The ceiling only shortens the boom at steep pitches, and never below about 20 in the arena or halls.
  - Booms under 10 come from wall-adjacent spots (they appear at 10° too), not from the roof.
- **Suggestion for C or the coordinator (not changed):** set this place's `StarterPlayer.CameraMaxZoomDistance` to about 45. The 128 can't be used underground, and a lower cap stops the occlusion popper from pulling the camera in and out at steep angles.

## Lighting (Ruins only; old values in "Lighting (Ruins place only)" above)

| Setting | Value |
|---|---|
| Ambient = OutdoorAmbient | (114,110,130) (was (92,84,98) / (128,118,136)) |
| ExposureCompensation | 0.6 (was 0.35) |
| EnvironmentDiffuse / Specular | 0.15 / 0.35 |
| Atmosphere | Density 0.3, Offset 0, Color (58,50,58), Decay (34,26,28), Haze 0, Glare 0 (dark depth fade) |
| SunRays | disabled |
| `RuinsGrade` | Brightness 0.04, Contrast 0.12, Saturation -0.1, Tint (255,234,210) |
| Braziers | halls B 2.6, R 38; arena B 1.3, R 38 (brighter washed the arena out); the 2 antechamber braziers B 1.6, R 30 |
| Sconces | B 2.6, R 30; added a PointLight to the west corridor sconce |
| **New** | 6 wall braziers (clones) at (±26, -114), (±46, -244), (±36, -384) to light the dark middles of Halls 1–3. Distance to the nearest pack centre: 28.4 / 29.7 / 19.7 (limit 12). |

- Lights: 25 → **32** (4 shadow casters unchanged), above the 24 I had budgeted. On phones, check FPS in the arena.
- ClockTime and Brightness are left as they were; the sun no longer reaches inside.
- Telegraph read: the floor stays mid-grey to warm under every brazier pool. The darkest spots are mid-Hall 2 and mid-Hall 1, still grey, not black.


# Main quests 7–12 markers (Greenhaven, 2026-12-16): saved by the coordinator as Greenhaven v51

The coordinator tested it in Play and everything spawns in place. The Ancient Spider at first spawned on the hill above the nest, because the ground ray in MonsterService found the surface; the coordinator fixed that ray in code. G's nest and rune-tablet props are waiting on the owner's verdict.

Requested by the coordinator for E's main 7–12 design and B's marker specs. Screenshots are in `concepts/24-main-quests/markers/`.

## Iron Cave lower tier (new terrain)
- **Ramp:** leaves the end chamber's south wall (z -270) and runs down to z -324. x drifts from -157 to -160, and the floor drops from about 2 to -6.
  - Carved in segments 6 long, then roughened with FillBall Air on both walls.
  - Max slope 29°; headroom ≥ 9.8.
  - The roof at z -282..-290 was thickened with Rock balls, leaving about 12 studs of rock to the surface.
- **Nest dome:** floor centre (-160, -6, -340).
  - Flat at y -6 for r ≤ 16, with a gutter of -7..-8 at the wall base and a Mud patch r 9 in the centre.
  - Air dome r about 22; roof ≥ 11 above the floor.
- Underground Grass/LeafyGrass faces were swapped to Ground in x -192..-128, z -368..-256.
- `Map.IronCave.SpiderNest`: 5 Torch clones.
  - 4 on the dome wall at 30/150/230/310°, r 21.2, y -1.5.
  - 1 on the ramp at (-153.6, 2.5, -300).
- Nothing existing was moved.

## Markers
| Marker | Parent | Position | Attributes | Checks |
|---|---|---|---|---|
| Spawn_AncientSpider | Map.IronCave | (-160, -5, -343) | ancient_spider, Count 1, R 3, Respawn 300 | No collidable within 18; 89 from the Spider_Alcove edge |
| area_spider_nest | Map.QuestAreas | (-160, 2, -340), 46×22×46 | AreaId area_spider_nest | Covers the dome only |
| area_ruins_approach | Map.QuestAreas | (-15, 12, -251), 50×30×58 | AreaId area_ruins_approach | x -40..10, z -280..-222: forecourt, Waystone, last 30 of road |
| Spawn_RuinSkeleton_West | Map.AncientRuinsEntrance | (-62, 3, -194) | ruin_skeleton, Count 3, R 10, Respawn 45, Lv 12–13 | 61 from the Waystone, 58 from the forecourt, collidable gap 15 (sign), flat |
| Spawn_RuinSkeleton_East | Map.AncientRuinsEntrance | (50, 3, -244) | same | 70 from the Waystone, 48 from the forecourt, gap 14.3 (OakB_deep), flat; 26 from the Boar_West edge |
| Spawn_MossGolem | Map.WhisperingForest | (46, 3, -176) | moss_golem, Count 1, R 4, Respawn 600 | Option B, picked by the coordinator. Nearest collidable 15.9 (clearing boulder). Wolf/boar edges 46+. Flat |

All QuestAreas and spawns are clones of existing ones: invisible, CanCollide/CanQuery/CanTouch false, tag kept.

**Moss Golem siting:** only two spots in the deep band meet B's rule of 40+ from boar and wolf spawn edges.
- **A (200, -266):** on the glade trail 22 studs in front of the Guardian gate.
- **B (46, -176):** the forest's west edge, wolf/boar edges 46. I'd dress it with moss paint and logs.
- Otherwise B would need to move a spawn.

**Moss clearing dressing:** `Map.WhisperingForest.Dressing.MossClearing`.
- Clones from `Assets.Environment`: 3 ForestMossLog (tangential at r 19–20), 3 stumps (ForestStumpL ×2, ForestStumpS), and BoulderA/B/C at r 18–23.
- 2 ForestMushroomGlow, non-collidable, at r 16.3.
- Every collidable is ≥ 15.9 from the spawn centre.
- Surface terrain painted LeafyGrass with Ground mottling, inside a noisy r 14 ± 3.

**Cave spider leash check (MonsterService, read only):**
- Wandering stays inside the spawn Radius (4 for the cave spiders).
- Chase gives up 45 flat studs from home (Balance.Monster.Leash).
- Spawn_Spider_Alcove (-171, -247) can follow a player at most to about z -292, mid-ramp. The nest dome starts at about z -318, so it never reaches the nest.
- The Ancient Spider likewise turns back at about z -298, well below the end chamber.
- The ramp is walkable both ways: ≤ 29°, no step over 1.1 per 2 studs, headroom ≥ 9.8.

Counts: MonsterSpawn 17 → 21, QuestArea 11 → 13. Screenshots 10–11 show the golem clearing.

**Later:** place G's nest and rune-tablet props once the owner approves them.


# Greenhaven art direction: "Stylized Heroic Fantasy" (owner-approved 2026-12-16)

Source: `docs/reviews/2026-12-game-review.md` §5 (style) and §6 (the town). This section is the town-specific short version. Where they differ, the review wins.
- G's v2-realism concepts (`concepts/25-town/1–3`) are layout and composition references only, not the style.
- The owner approves **in-game slices**, not paintings.

## 1. Audit: why the town looks cheap
1. **Single-storey boxes.** Every house, the tavern, the store and the Guild are one flat plaster slab with a thin two-plane roof:
   - no eave thickness, no overhang, no foundation, no second storey;
   - the tavern front (`audit/3`) is a beige wall with a door hole and a sign.
2. **Glowing windows in daylight.** Windows are flat Neon squares (215 Neon parts in town), and lamps are Neon cubes on black posts. They read as stickers.
3. **Empty, oversized plaza.** About 80×80 of bare herringbone with a mushroom-shaped fountain in the middle (`audit/1`, `audit/2`).
   - Nothing frames it: between buildings you see grass, gaps and the far wall.
   - There's no continuous street front anywhere.
4. **A meadow inside town.** Tall terrain grass fills every gap and yard (`audit/3`, `7`, `8`), so buildings look dropped onto a field and doorsteps are hidden.
5. **Toy trees.** Sphere-blob trees on cylinders in stone tubs. They clash with the Rodin forest trees right outside the walls.
6. **Signs do the work.** "Market Stall: Coming soon" boards, the forge shed in a dirt yard (`audit/4`), stalls that are planks and a roof (`audit/6`). The text explains what the architecture should show.
7. **No clutter or wear.** No barrels, crates, carts, flower boxes, ivy, awnings or washing lines; no grime, moss or worn edges. Colour is beige + brown + red roof everywhere.
8. **Mixed styles.** The School halls are meshes with a blue dome and a cyan neon ring. Everything else is part boxes.
9. **Flat midday light.** ClockTime is fixed at 15 under a strong blue sky, with no warm grade, so the flat walls get no modelling.
10. **What works, and stays:**
    - the town layout (plaza, quarters, wall ring, wide streets);
    - every NPC and tagged spot;
    - the cobble texture on the roads;
    - the scale of the wall ring.

## 2. Mood
"A frontier outpost by the Whispering Forest": warm, lived-in, built on a rise around a glowing rune obelisk.
- Stylized: big simple shapes, slightly exaggerated proportions, painted materials with no photo noise.
- Light, colour and silhouette do the work, not detail. The reference points are Arcane Odyssey's towns, with Deepwoken-style light.

## 3. Palette and materials (review §5)
| Role | Colour |
|---|---|
| Walls | sandstone #C9B79C, plaster #E8DCC4, plinth #8C8273 |
| Roofs (3 only) | slate #4A5A78 (most), terracotta #B0573A (market/craft row), moss #5E7A3A (a few) |
| Timber | dark walnut #5A3E2B, light oak #9A6E45 |
| Greens | grass #6E9E3F, highlight #9BC255, dark leaf #3F6B2E |
| Shadow / AO tint | #3B3F5C (blue-violet, never black) |
| Runes, magic | turquoise #6FE3FF; emerald #3DDC97 and gold #D4A84B for crest and UI accents |
| Schools | Sword #C8413A, Daggers #7A4FB5, Bow #4E9A4A, Staff #3C78C8 (roofs and banners on the School terrace) |

**Materials:**
- **No photo textures.** Cobblestone, rubble stone and herringbone in town become soft painted `MaterialVariant`s, or plain materials, with big low-detail forms.
- All buildings and props are **Blender meshes with vertex colours** (G's forest-prop pipeline), Material SmoothPlastic.
- Rodin only for 1–2 heroes (fountain or forge sign), if ever.

## 4. Building rules
- **Proportions:**
  - roofs steep (about 55°), 40–50% of house height, with big eaves (2.5);
  - thick beams and frames;
  - **doors 1.5× avatar height** (7.5);
  - big warm windows;
  - a slight lean and an uneven roofline; chimneys.
- **Storeys:** stone ground floor 10 studs; jettied plaster-and-timber upper floor 8. Houses stand **wall to wall** along streets.
- **Owner limits:**
  - Timber is vertical posts, horizontal beams and single curved corner brackets. **No X, crossed or diagonal braces.**
  - Windows are round, arched, or have a single vertical mullion. **No cross or diamond panes.**
  - Banners carry rings, diamonds and school crests. No religious symbols, no Gothic or church cues.
- **Props:** 1.2–1.5× real size so they read on a phone.
- **Trees:** big cloud-like canopies, not flat leaf cards. The town's blob trees and the plinth tubs go.

## 5. Hub layout (review §6, the ideas I'm adopting)
- **Obelisk Plaza:**
  - A rune **obelisk 34–40 studs** tall replaces the fountain at the centre. It has turquoise rune rings and diamonds and a light beam to the sky, visible from the meadow and the forest.
  - It becomes the town **Waystone**: ws_town moves onto it in the full build, after checking WaystoneService's interaction range.
  - Around it, the functions ring: quest board, Elder Maren, the Guild Quarter entrance, and a "Hero of the week" statue spot.
  - **The "Leaderboard — coming soon" board leaves the view.** It gets hidden in the slice and comes back as a real board when the feature exists.
- **Compact and dense:** close the empty lawns with wall-to-wall frontage, so everything important is 20–30 s apart.
- **Height:**
  - the School terrace raised 6–10 studs, with wide stairs from the plaza;
  - a walkable wall stretch and a lookout over the cliff with a view of the meadow, forest and **snowy mountains on the horizon** (a backdrop is needed; today it's grey);
  - stairs and terraces.
- **Quarters:**
  - a Craft row from the plaza to the Meadow Gate: Borin's forge with fire, smoke, sparks and a hammer sound, Lina's shop, the market with awnings;
  - the Guild Quarter re-styled, with a guild-banner wall;
  - the Tavern and a small stage square.
- **Life:** chimney smoke, cloth banners on wind, water, birds, ambient sound per quarter. Walking townsfolk are a code task (the coordinator decides).
- **Gates:** big arches (no cross), a level sign ("Meadow Fields · Lv 1–5"), lamps along the main road leading to the obelisk.
- **Spawn frame:** the player spawns facing the obelisk.

## 6. Lighting
- Golden hour, ClockTime 15.5–16.
- Compare `LightingStyle` Soft vs Realistic on the slice.
- Atmosphere for depth with warm haze #D9C9A8.
- ColorCorrection: saturation +0.1, contrast +0.1.
- Bloom only on magic and fire.
- Lighting is global, so the meadow, forest and cave get checked after any change.

## 7. Gameplay that must survive the rebuild
- Everything is found by **tag**, never by name. Code-search confirms no code reads GreenhavenTown names.
- Keep every tagged part's tag, attributes and spot, and keep each one within interaction range and not walled in:
  - **NPCs:** Borin (-176, 326), Lina (-160, 205), Elder Maren (-248, 208), Tom (-175, 278), Guildmaster Rhea (-305, 219), and the 4 school trainers.
  - **QuestBoard** (Plaza), **Shop** Ledger (-174, 208), **Forge** Anvil (-171, 330).
  - **Guild Quarter:** GuildRegistrar, GuildBoard, GuildBanner_1..6 with Slot.
  - **WeaponRack** ×4.
  - **SafeZone** (resized only if the footprint grows), **SpawnLocation** (-230, 2.5, 256) facing -Z, **Waystone** ws_town (-246, 262), the LeaderboardSpot.
- Keep walk-in interiors walk-in: the Tavern seats, the Guild meeting hall.
- Keep street widths ≥ 12 and both gates (North, Meadow) open.

## 8. Build order
1. **Kit (G, free Blender, vertex colours):** walls, roofs, windows, doors, beams, brackets, chimneys, awnings, lamps, clutter; then the obelisk. The spec is agreed with G by message (H → G, 2026-12-16).
2. **Slice (H):**
   - the plaza's north-east corner around (-215, 185), in the arrival view;
   - 2–3 kit houses, the painted ground variant, the obelisk (blockout until G's mesh arrives), lighting Soft vs Realistic;
   - screenshots from player height on desktop and phone go to `concepts/25-town/slice/`. **No save until the owner approves.**
3. **Whole town:** blockout the compacted layout (terrace, Craft row, lookout); G paints over screenshots; owner approves; then the kit build quarter by quarter. Order: plaza → Craft row → Tavern and stage → Guild Quarter → School terrace → gates and walls.
4. **Unique landmarks (owner, 2026-12-16):** these are not kit houses. G makes one preview sheet per landmark from the gameplay footprints in `concepts/25-town/landmarks/FOOTPRINTS.md`; the owner approves; then H places them and moves the tagged parts in.
   - Order: **Forge → Adventurers' Guild hall → Tavern** → General Store → obelisk/Waystone (plaza) → gates (North, Meadow) → School halls (terrace, lowest priority).
   - Each landmark is placed in its quarter's build step (point 3). The ordinary streets around them are built from the kit.
   - Hard rules for each landmark: tags and attributes stay; NPC spots and interaction ranges (12 / registrar 6 / Waystone 10) stay reachable; doors ≥ 4.5×7.5 (halls ≥ 8); interiors stay enterable with clear height ≥ 12.
5. **Phone budget:** today the town is about 1,900 parts. The target is ≤ 2,200 instances, mostly repeated kit MeshParts (instanced). No shadows from small lights. CollisionFidelity Box on props.

## Slice: work in progress (Greenhaven, Edit mode, NOT SAVED)
- **Ground:** custom terrain slots, painted over x -280..-156, z 144..288 only (plaza plus its surroundings). The rest of the town is untouched, as the "before".
  - Slot 23: Pavement + `GH_PaintedFlagstone` (StudsPerTile 7), tint 236,230,220.
  - Slot 24: Cobblestone + `GH_PaintedCobble`, tint 222,200,176.
  - Slot 25: LeafyGrass, tint 150,196,96. No tall blades.
  - Variants come from Studio's Material Generator (under `MaterialService.AssistantMaterials`). The unused variations (Flagstone1–3, Cobble1–3, CrazyPaving*) get deleted once the owner picks.
  - The diagonal-grid flagstone was rejected, because it reads as a lattice of crossing lines.
- **Obelisk blockout:** `Map.GreenhavenTown.TownSlice.Obelisk_Blockout` at the plaza centre (-230, 230), 42.6 tall to the gem.
  - Neon turquoise #6FE3FF bands, diamonds and single vertical strokes; a PointLight; a Beam to the sky.
  - Not tagged; the Waystone stays at ws_town (-246, 262) for now.
- **Parked, not deleted:** `ServerStorage.H_TownSliceHidden` holds Plaza.Fountain and Plaza.LeaderboardSpot, each with an ObjectValue pointing to its original parent.
- **SpawnLocation restyled only:**
  - Material Pavement + GH_PaintedFlagstone, colour #8C8273, decal Transparency 1.
  - Originals in attributes H_OrigMaterial and H_OrigColor.
  - `TownSlice.SpawnRuneRing`: 16 non-collidable Neon segments.
  - Position, size and spawn properties unchanged.
- **Lighting (global):**
  - ClockTime 15 → 16.2.
  - GreenhavenGrade: saturation 0 → 0.1, contrast 0.1, tint (255, 242, 222) → (255, 240, 220).
  - Atmosphere colour → #D9C9A8.
  - LightingStyle being compared, Realistic vs Soft. The original was Realistic with PrioritizeLightingQuality true.
- **Waiting on:** G's house kit and Tree_Town, then the 2–3 houses at the NE corner, lamps and clutter.
- **G's kit v1 (2026-12-16):**
  - 32 GLBs in `models/town/` plus `kit-manifest.json` (snap points); sheet in `concepts/25-town/kit/`. H approved it for the slice: the rules check passed, with single short braces and one mullion.
  - Asked G to upload pass 1 to `Assets.Environment.TownKit`, cut Sacks from 1,284 to about 300 tris, and split DoorLeaf and Glass into their own parts.
  - Also asked for the planter, bench and Tree_Town ahead of pass 2.
  - Full-town budget is undecided: modular at about 19k tris per house, or baked archetypes of 4–6 MeshParts each. Decide from the slice perf measurement.
- **Kit v2 (replaces v1):**
  - G is moving to H's grid: bay 8 on the 4-grid, ground floor 10, upper floor 8, walls 1.2, jetty 1.2 on the gables only, door 7.5×4.5 arched, pitch 55°, eaves 2.5, Roof_16/12.
  - Plinth and ridge are built in; corners stand proud by 0.15; one mesh per roof colour; PivotOffset = snap point.
  - Upload goes to TownKit only after the owner approves the v2 sheet. G's ETA is about an hour.
- **Grid, final: v1** (the v2 entry above is cancelled; the messages crossed). Bay 8, ground floor 11, jetty 1.0, upper floor 8 with a 2×2 corner block, roof span 20 at 57°, eaves 1.8.
  - Pass 1 adds Planter, Bench, Tree_Town (Canopy has no collision, Trunk is the collider), and DoorLeaf/Glass inside the walls.
  - Upload to TownKit after the owner approves the sheet.
- **Slice houses (2026-12-16, NOT SAVED):** `TownSlice.Houses`: three houses on G's v1 grid, assembled from TownKit with the same arithmetic as G's sample script. Front edge at z 188 (plaza edge 190), ground y 2.
  - `KitHouse_A`: gable to the plaza, slate roof, centre (-206, 179).
  - `KitHouse_B`: 3 bays, long side to the plaza, terracotta, 2 dormers, centre (-180, 179).
  - `KitHouse_C`: gable, moss roof, centre (-152, 179).
  - Between the upper floors: 2-stud gaps (the eaves don't intersect). Between the ground floors: 4–6-stud alleys.
- **Slice dressing:** `TownSlice.Dressing` uses kit TreeTown, Bench, 2 Planters, 3 StreetLamps (PointLight 16, no shadows), and barrels, crates, sacks and a cart.
- **Parked in `ServerStorage.H_TownSliceHidden`** (ObjectValue + `H_OrigPos` attribute on each):
  - Market.Tree (-207, 177), Market.Tree (-178, 186);
  - StreetLamps.Lamp (-197, 174), (-217, 191), (-191, 216), (-182, 217);
  - Plaza: Planter+Tree (-193, 193), Bench (-191, 205), Planter+Shrub (-191, 199), Planter+Shrub (-191, 211).
- **Ground tints re-tuned:**
  - Slot 23 flagstone tint 196,200,204 (it read orange).
  - Slot 24 cobble tint 176,170,160 (it read pink).
- **Lighting:** LightingStyle left on **Realistic** (the original). Soft has been compared in screenshots.
- **Perf (slice):**
  - Per house: A 65 MeshParts / 19.7k tris; B 78 / 23.8k; C 62 / 18.9k.
  - Slice total: 282 parts, 41 unique meshes, 0 shadow lights.
  - Town total now 2,132 parts.
  - **Finding:** the old town has **62 PointLights with Shadows = true** (StreetLamps, range 24). That's expensive on phones; turn them off in the full build.
- **Screenshots:** `concepts/25-town/slice/`: 1-arrival-spawn (Realistic/Soft), 2-corner-street (Realistic/Soft), 3-aerial, plus `*-phone.jpg`.
  - The phone images are 844×431 downscales (iPhone landscape size) of the desktop captures. Studio's viewport can't be resized from the tools.

## Plaza ring: saved as Greenhaven v53 (2026-12-16, by H on the coordinator's go)
The owner approved the slice and chose **Realistic** lighting; v53 contains everything below plus the slice above.
- **Houses** (`TownSlice.Houses`; G's v1 grid; ground y 2):
  - `KitHouse_D`: NW, 3 bays, gable to the plaza right behind the QuestBoard, door on the east long side (north street). Terracotta. Centre (-254, 174). **Replaces House_4** (parked).
  - `KitHouse_E`: SW, gable to the plaza, moss, centre (-256, 280).
  - `KitHouse_F`: SE, gable to the plaza, slate, centre (-204, 280).
  - E and F: front z 270 = plaza edge, back z 290 = edge of the E–W street (cobble z ~289–300). Between them, the N–S street to the amphitheatre (x -243..-217) stays open.
- **Lamps, whole town:** all 50 remaining old `StreetLamps` models were replaced with kit StreetLamps at the same base and arm direction (attribute `H_ReplacedLampAt`; PointLight 16, Shadows off).
  - The old ones are in `ServerStorage.H_TownSliceHidden.OldStreetLamps` (ObjectValue `OriginalParent`).
  - Lamp (-200, 291) was parked, not replaced: it stood in house F.
  - Shadows turned off on 8 Guild and 3 Tavern lights (attribute `H_OrigShadows`).
  - **Shadow-casting lights in the town: 62 → 0.** The IronCave ones are left alone, since the cave needs them.
- **Plaza furniture:** all 31 old Bench/Planter/Shrub/Tree items are in `H_TownSliceHidden.OldPlazaFurniture`. `Plaza` now holds only the **QuestBoard**.
  - Kit replacements in `TownSlice.Dressing`:
    - TreeTown at (-273, 192), (-273, 268), (-187, 268) (+ the slice one at (-194, 194));
    - benches at the old west/east spots, plus south benches at (-251, 266) and (-209, 266);
    - 6 planters at the old shrub spots;
    - a few barrels, crates and sacks.
- **Left for G's landmarks:** General Store (Market.GeneralStore), the Adventurers' Guild front and forecourt, the obelisk (blockout in place; the Waystone is still the old pillar at (-246, 262)). The Tavern is unchanged too.
- **MaterialVariants cleanup:** the 10 unused generator variations are deleted. Only `GH_PaintedFlagstone` and `GH_PaintedCobble` remain (slots 23/24; slot 25 is lawn with no variant).
- **Perf, measured in Play:**
  - FPS reads 15 with or without the houses. That's Studio's background throttle (the window isn't focused), not real load, so **real phone FPS needs a device test** on the saved place.
  - Client memory: GraphicsMeshParts 47 MB, GraphicsTexture 286 MB, GraphicsTerrain 66 MB. Textures dominate; the house meshes are a small share.
  - The ring adds 6 houses ≈ 125k tris, ~430 MeshParts, 41 unique meshes (instanced).
  - **Verdict:** whole-house baking isn't needed for the plaza. Decide for the full town (~30 houses ≈ 600k tris) after the device test.
- **Console in Play:** "[FRONTIER] Greenhaven server started with 21 services", no warnings.
- **Screenshots:** `concepts/25-town/ring/` 1-arrival-spawn, 2-south-street, 3-questboard-nw, 4-aerial (+ `*-phone.jpg` 844 px downscales).

## Landmarks placed: Greenhaven v55 (2026-12-16, by H; the owner approved G's models)
- **Placed** from `Assets.Environment.Landmarks` at each model's `AnchorWorld`, ground y 2, yaw 0:
  - `CraftQuarter.Forge` at (-164, 2, 332)
  - `GuildQuarter.AdventurersGuild` at (-328, 2, 224)
  - `TavernQuarter.Tavern` at (-160, 2, 268)
  - Each has the attribute `H_PlacedFrom`.
- **Tags moved** (no attributes were needed):
  - `Forge` → `Forge.Anvil` at (-170.5, 4.1, 330); old (-171, 6.1, 330).
  - `GuildRegistrar` → `AdventurersGuild.RegistrarDesk` at (-303.2, 4.4, 221.9); same xz as the old one.
  - Old parts keep the attribute `H_HadTag`.
- **Parked** in `ServerStorage.H_TownSliceHidden.OldLandmarks` (ObjectValue `_OriginalParent`, `H_OrigPos`):
  - the old Forge, AdventurersGuild, Tavern and Forecourt.GuildRegistryDesk;
  - HallBanner_N/S (no tags; they clashed with the facade's own banners).
  - The 4 TreeTown went to `H_TownSliceHidden.OldTreeTown`. TreeTownCloud is at the same pivots.
- **NPCs moved** (the old raised floors are gone; feet now at ground y 2; old pivot in `H_OrigPivotPos`):
  - Borin (-176, 6.0, 326) → (-176, 5.0, 326)
  - Tom (-175, 6.2, 277.5) → (-175, 5.0, 277.5)
  - Rhea (-305, 6.2, 219) → (-306.5, 5.0, 219): 1.5 west, because her NameSign was inside the east wall.
- **Added:**
  - `H_InteriorLights` in each building, no shadows: guild 2, tavern 2, forge hearth 1 (orange).
  - Tavern forecourt terrain z 240..248: Grass → Ground, plus a Cobblestone path to the door (x -164..-152).
- **Play test passed:**
  - walked through every door: forge canopy, guild east arch to the desk and on to the west end, tavern porch to Tom;
  - prompts all open their UI: Use Forge → Forge UI, Found a Guild (reach 6) → GuildCreate, Talk Borin/Rhea/Tom → QuestDialog;
  - console clean.
- Interior floors are terrain (no floor mesh). It's fine for now; G could add floor planks later.
- Screens: `concepts/25-town/landmarks/in-game/` (+ `*-phone.jpg`).

## Landmarks v2 placed: Greenhaven v57 (2026-12-16, by H; the owner approved)
- **Placed** at AnchorWorld, ground y 2, no rotation; each has the attribute `H_PlacedFrom`:
  - `Market.GeneralStore`
  - `Waystones.Waystone_ws_town` (G's Waystone)
  - `TownWalls.NorthGate`, `TownWalls.MeadowGate`
  - `SchoolQuarter.HallOfTheShield/Arcane/Shadows/Hunt` (Model attribute `School` copied)
  - 6 kit stalls `Market.MarketStalls.MarketStall_1..6` at the old centres. The z 142 row faces +Z and the z 166 row faces -Z (A/B alternating).
- **Tags moved** (old parts have `H_HadTag`):
  - `Shop` + ShopId=general → new `GeneralStore.Ledger`.
  - `Waystone` + WaystoneId=ws_town → `Waystone_ws_town.WaystoneBase` at (-230, 230). Its `Arrival` attachment is at (-230, 2, 242), facing south toward spawn.
    - **The Waystone moved** from the old pillar (-246, 7.5, 262) to the plaza centre (planned in FOOTPRINTS §7).
  - WeaponRack: the old `WeaponRack_*` models (tagged Rack + School) moved into the new halls and dropped to the floor (bottom 3 → 2).
    - Arcane rack also moved 0.5 +Z (130.2 → 130.7) and Hunt rack 2.5 -Z (201.8 → 199.3), because both were in G's walls.
  - Crests: the old CrestPlaque crest-mesh Model, renamed `Crest`, at 0.8 scale, is mounted on G's blank `CrestPlaque`. The plaque has the `School` and `AssetId` attributes.
- **NPCs moved** (feet to the floor; `H_OrigPivotPos`):
  - Lina 6.0 → feet 2.35 (on the store plinth);
  - Bastian, Orrin, Nyx, Ilsa: y 6.2 → 5.0, xz unchanged.
- **Walls:** the town wall and cap west of the North Gate now end at x -265.8 (was -241), and east of it start at -194.2 (was -219), meeting G's WallEndW/E (`H_OrigSizeX` / `H_OrigPosX`). The Meadow walls already end inside the pylons and are unchanged. TrainingGround `Clutter.Trough` moved 1.2 north (it touched the NorthGate west tower).
- **Parked** in `H_TownSliceHidden.OldLandmarks2`: the old GeneralStore, 6 old stalls, the old Waystone_ws_town model, `TownSlice.Obelisk_Blockout`, the old NorthGate and MeadowGate, and the 4 old halls (`*_Old`, with their braziers, benches, NameBoard and blockout Crest part).
- **Play test passed:**
  - Trade → Shop UI.
  - Travel at the Waystone (10 from the base) → Travel UI.
  - Talk with all 4 trainers → QuestDialog.
  - All 4 racks give the starter (Training Staff/Daggers/Bow added; Sword "already have").
  - Both gates walked through both ways.
  - Console clean.
  - **Note:** in each hall the rack and trainer are both in range, so only the prompt the camera faces shows (OnePerButton). That's normal Roblox behaviour and was the same before.
- **Town parts:** 2,106 → 1,727.
- **Open:**
  - The Shadows crest (G's earlier crest asset) has a crescent moon. The owner's rule is no crescents, so flag it to G/coordinator.
  - The new gate stone is lighter than the old grey town wall. Fine until the wall kit lands.
  - The School terrace isn't built; there's tall grass up to the hall doors.
- Screens: `concepts/25-town/landmarks2/in-game/` (+ phone).

## School quarter paving: Greenhaven v58 (2026-12-16, by H on the coordinator's go)
- Terrain material only (occupancy and heights unchanged), using the plaza slots:
  - **Painted cobble (slot 24)** on the N–S school street (x -60..-40, z 116..240) and on the E–W street (x -112..-36, z 220..240).
  - **Flagstone forecourts (slot 23)** at each door:
    - Shield and Arcane: x -72..-60, z 176..200 and 128..152.
    - Shadows and Hunt: x -40..-28, the same z ranges.
  - **Lawn without tall blades (slot 25)** replaces the remaining Grass in x -104..4, z < 220, so grass no longer stands at the entrances.
- Hall interiors stay packed Ground. The terrace was not raised, so no hall, rack or NPC moved.
- Screens: `landmarks2/in-game/8..10` (+ phone).
- **Shadows crest swapped** (the crescent broke the owner's rule): G's `Crests.Crest_Daggers` (panther, asset 137783472745459) is at 0.8 scale like the other halls, with its back face on the plaque and facing -X. `CrestPlaque.AssetId` is updated. The old crescent crest is parked as `OldLandmarks2.Crest_Daggers_OldCrescent`. Screen: `landmarks2/in-game/11-shadows-panther-crest`.

## Full-town pass: Greenhaven v60–v62 (2026-12-16)
Kit houses are cloned from `TownSlice.Houses.KitHouse_A..F` into the same folder. Attributes: `H_Template`, `H_Roof` and `H_Cottage`. A cottage is the stone ground floor only: the timber storey is removed and the roof lowered 9.
- **v60 Market + Tavern:**
  - KitHouse_Market1 (E, slate) replaces House_5 (-124,200), facing +Z.
  - KitHouse_Tavern1 (C, terracotta cottage) replaces House_6, at (-127,272) facing +Z. The 2 tavern benches are parked.
  - 3 Part trees became TreeTownCloud.
- **v61 South:**
  - South1 (F, moss) at (-302,320) replaces House_1.
  - South2 (A, terracotta cottage) at (-277,320) is new. The SouthWest tree moved to a cloud tree at (-258,316).
  - South3 (E, slate) at (-276,345) replaces House_2, facing -X.
  - Craft1 (E, moss) replaces the Workshop, at (-125.5,334) facing -Z (rotated so its door doesn't face the Forge wall).
  - SouthWest1 (B 3-bay, slate) at (-340,318) replaces the Warehouse.
  - 2 more SouthWest trees became cloud trees.
- **v62 North/Guild/Park:**
  - North1 (C, moss) at (-258,128) replaces House_3, facing +X.
  - The 12 park trees became TreeTown/Cloud (1 in 3 TreeTown); the 6 park benches became the kit Bench.
- **Parked:** everything old is in `ServerStorage.H_TownSliceHidden.OldTownPass`, with `_OriginalParent` + `H_OrigPos`.
- **Kept:** GuildHouse_1..3 (open-front "Unclaimed · for player guilds" interiors; they need their own design) and the PetStable (no kit stable).
- **Ground** (`_G.H_paint` remap within each quarter's bounds):
  - Ground 14 / Cobblestone 17 → slot 24;
  - Pavement 22 → 23;
  - Grass 2 → lawn 25, except the park (x -358..-280, z 112..192), which keeps its tall grass.
- **Lamps:** all 50 StreetLamps were already the kit lamp; nothing to restyle.
- **Counts:** town 2,021 parts (1,311 MeshParts, 162 unique meshes); 14 kit houses × ~63 parts; 0 house lights. The only shadow-casting lights are 11 IronCave torches (not town).
- **Play:** walks on the Tavern lane, South street, Craft yard, Workshop door and North edge all reached their targets. No tagged part or NPC is within 3 studs of a new house. Console clean.
- **Screenshots:** `concepts/25-town/fulltown/in-game/1..6` (+ `-phone`).

## Town wall kit: Greenhaven v63 (2026-12-16)
- G's 111-piece plan (`concepts/25-town/walls/wall_plan.json`) is placed into a new `GreenhavenTown.TownWalls` (Models named `<Piece>_<n>`, attribute `H_PlacedFrom`). `Annex` = North/East/South on 34 pieces of the annex runs.
- **The old TownWalls** (9 Wall, 9 WallCap, 6 CornerTower, 2 WallTower) are parked in `ServerStorage.H_TownSliceHidden.OldTownWalls`, with `TownWalls_OriginalParent`. NorthGate and MeadowGate lived in the old folder; I moved them back into the new TownWalls (no tags on either).
- **Decor:** `TownWalls.Decor`, 30 pieces, all CanCollide false:
  - 8 Banners on the outer face (gate flanks, the N corner towers, E annex, S main);
  - 10 LampBrackets on the inner face (gate flanks, street ends);
  - 12 Ivy.
- **Gap scan** (thin-box occupancy every 0.5 at y 3 / 8 / 13.5 on all 6 runs): only the gate passages are open (North x -238.5..-221.5, Meadow -61.5..-38.5).
- **Bounds fix:** the Viewpoint stair (step tops 13–18) and deck let a player onto the wall top and out. The old wall had the same leak. Fixed with `TownWalls.BoundsGuards`: 4 invisible parts, CanQuery false.
  - H_Guard_Stair: x -166..-118, z 111.65, y 10..35.
  - H_Guard_DeckN/E/W: on the deck parapets, y 21.6..35.
  - Walking up the stair to the deck still works.
- **Play:**
  - Walk+jump outward attempts from 19 points around the loop held, and 6 attempts from the stair and 5 from the deck held.
  - Both gates walk in and out.
  - Console clean.
- **IronCave:** torch shadows stay on the entrance (-147, 7, -199), the ore chamber (-147, 12, -256) and the SpiderNest boss (-142, -1, -330). The other 8 are off (attribute `H_ShadowsOff`).
- **Screenshots:** `concepts/25-town/walls/in-game/1..5` (+ `-phone`).
- **Floors:** not staged by G yet. The plan is in `concepts/25-town/walls/INTERIOR-FLOORS-PLAN.md`.

## Street variants + sky options (unsaved, 2026-12-16)
- Terrain slots added: 26 = Pavement + GH_BigFlag (clone of GH_PaintedFlagstone, 12 studs/tile, tint 240,222,190); 27 = Pavement + GH_SoftCobble (generated, 16 studs/tile, tint 236,226,206); 28 = Sand, tint 214,196,166 (GH_PackedEarth was generated too but looked orange, so it's unused).
- Studio Material Generator: async mode failed every time with "MaterialGenTool:232 assert"; Cobblestone base fails even when run blocking. Pavement/Ground bases work when run blocking.
- Test paint: (a) x -356..-276, z 290..306, 24→26; (b) x -276..-196, z 290..306, 24→27; (c) lane x -300..-280, z 258..294 → 28 with edge columns 26.
- Sky: original parked in ServerStorage.H_TownSliceHidden.SkyPass.Sky_Original. Test skies are in ServerStorage: _H_SkyTest_JapaneseMountains (126559251795381) and _H_SkyTest_HillyGreen (14665403907, live now).
- Atmosphere Decay set to #7D8FB0; SunRays 0.12/0.4; Bloom 0.4/28/1.8; Clouds 0.55/0.5, warm white.
- Shots: concepts/25-town/street-sky/. Waiting for the owner's pick before town-wide paint + save.

## v64: owner picks applied (street b + sky 1)
- Slot 24 re-pointed: Pavement + GH_SoftCobble, tint 236,226,206, 16 studs/tile. All of the old pink cobble (1,891 cells in town) became the soft cobble in one step; the 45 stray standard-Cobblestone cells (17) in town were remapped to 24 too. The test strips (26/27/28) were repainted to 24.
- Slots 26–28 now hold plain Pavement with no variant and are unused. Custom slots can't be cleared to Air.
- Deleted MaterialVariants: GH_BigFlag, GH_SandFlag(+1..3), GH_PackedEarth(+1..3), GH_SoftCobble1..3, GH_PaintedCobble. Kept: GH_PaintedFlagstone (slot 23), GH_SoftCobble (slot 24).
- Sky = Japanese Stylized Mountain Skybox (126559251795381). The Fuji-like peak sits at a bearing of ~20° (NNE, toward −Z/+X). Original sky in H_TownSliceHidden.SkyPass. Test skies removed from ServerStorage.
- Atmosphere Decay #7D8FB0; SunRays 0.12/0.4; Bloom 0.4/28/1.8; Clouds 0.55/0.5 warm.
- Portal gate centres sent to G: N (-180,110), E (10,224), W (-360,266), S (-196,360); retire the MeadowGate.

## v65: interior floors (G's 123 tiles)
- Placed from WALL-PLACEMENT.md "Interior floors": 6 StoneFlag8, 68 FloorPlank8, 34 FloorPlank4, 15 Threshold4. Each building's tiles are in a Folder `H_Floor` inside that building model; each tile has attribute `H_PlacedFrom`.
- Lifted onto the boards (attribute `H_FloorLift`): Nyx, Rhea, Bastian, Orrin, Ilsa +0.2 (Ilsa +0.18); Tom +0.6 (Tavern); racks Sword/Staff/Daggers/Bow +0.2; RegistrarDesk +0.2; Anvil +0.18.
- Play check: every NPC Talk prompt plus Use Forge, Found a Guild and Take Training Bow/Sword/Staff appear from the floor. Daggers rack: shows when facing it. Both it and Nyx's Talk are E with OnePerButton exclusivity, so whichever is nearer the screen centre wins (this was already so before the floors).
- Console: only an unrelated "rbxassetid://203785492 Asset type does not match" ×3 (not referenced by the map).
- Town parts 2,482. Shots: concepts/25-town/walls/in-game/6..8.

## Plans v2 (reviewer plan, owner-approved) — paper only, nothing built
Files: `concepts/25-town/portal-hub/v2/` — hub-rose-v2, zone-meadow-v2, zone-forest-v2, zone-ironhills-v2 (.svg/.png/-phone.jpg), checklist.json, generators hub_v2.py / zones_v2.py.

Hub ("rose of roads"):
- Gate centres: N Meadow (-50,110) (replaces MeadowGate, x -63..-37) · E Forest (10,228) (z 215..241) · W Iron Hills (-360,136) (z 123..149) · S Ruins (-196,360) (x -209..-183). NorthGate (-230,110) stays → Training Ground.
- Avenues: emerald z 228 obelisk→E; ice diagonal (-236,226)→(-356,139) through the Park corner; violet (-228,236)→(-196,312)→(-196,356) with arch at (-196,312); gold School Lane x -50 from z 224 → 114. 8 wide, 4-stud colour band (slots 26–29), coloured lamps every 24.
- House ⑥ = GH3 moves (-290,189) → (-290,271), faces −Z (mirrors GH2). GH1 corner 8.5 studs off the ice line.
- School Yard x -66..-34, z 207..247, 4 flagpoles at the corners. No hall rotated (doors already face the lane).
- Obelisk: rose arms at gold 56°, emerald 90°, violet 165°, ice 305°; signpost; 4 school banners; rune belts.

Zones (Place-local, −Z north), paper checklist all 5 ✔ for each:
- Meadow 520²: bowl y−6 / west hills y+24 / mill ridge y+45; mill beacon (40,-150); fork (0,170) → 3 routes to the mill; secrets: falls grotto, Rabbit Kingdom (oak (-175,-150) → hole (-212,-196) → pocket (-228,-238)).
- Forest 640²: Heartwood (0,0) beacon; ravine W; Guardian Glade (0,-262) with root wall 3 gaps (S road, E via cliff, W via ravine/Golem Hollow); Forest Guardian (0,-270); Heartbound Golem own hollow (-235,-200), 245 from glade; Moss Golem (110,-40) nearest boar 207 / wolf 286; wards N (85,-165) E (250,10) S (-25,170); shrine secret.
- Iron Hills 560×600: tiers y+8/+45/+90; Iron Spire (0,-160) beacon; cave entrances low (-20,120) / mid (-115,-60) / nest; Ancient Spider (-175,-225), nearest cave spider 225; pass lookout (90,-140); mana grotto behind frozen falls.
Checklist method: terrain-only line of sight from ellipse tier heights (trees must keep sightline gaps); routes = edge-disjoint paths from the first junction; crossing = size×1.25/16.

## Hub v3: variant B "compass plaza" (owner pick) — plan only, waiting for OK
Sheet: `concepts/25-town/portal-hub/v3-compass/hub-compass-plaza-b.png` (+ svg, phone jpg, hub_b.py). Studio is now `ab6f9c9a-61d2-4506-afce-f5d916e3afe0` (Rojo live; never edit Sources).
- Fit verdict: B fits. Plaza 94×72 face to face, 60×60 centre free (obelisk + Maren only). N and E avenues already clear; W blocked by AdventurersGuild + TowerRound_9; S by Amphitheater + TowerRound_12.
- Moves (PivotTo): Shadows → NE (-203,176.5); Hunt → NW (-261.5,174.5); Shield → SW (-261.5,284); Arcane → SE (-201,284.5); doors face the plaza (N halls door S, S halls door N). Guild (-323.9,227.2) → (-326,267.5) turned 90° so its E door faces N onto the W avenue (+ NPC_GuildmasterRhea same transform). Amphitheater → (-267.5,332.4). Kit A→(-76,140), B→(-100,140), D→(-100,192), E→(-76,192), F→(-20,136), South2→(-20,170), South3→(-20,202); South1 → (-307,320); GH2 → (-347,208); QuestBoard → (-266,205).
- Gates: N Meadow (-230,40) freestanding past the Training Ground (wings), E (10,230), W (-360,230), S (-230,360). North Gate stays an open arch; MeadowGate stays a plain gate. Earlier GH3 move is cancelled.
- Staged for C: `workspace.Map.H_PortalStaging.ZonePortal_Forest_STAGED` (clone of Portal_Forest, tag ZonePortal, Place=WhisperingForest, PortalBeacon child at y 28.7), pivot (34,2,230) facing +X. Temporary: remove when the real E gate goes in.

## Zone plans v3 — big zones (owner 16.12) — paper only

Files: `concepts/25-town/portal-hub/v3-zones/` (zone-{meadow,forest,ironhills}-v3 .svg/.png/-phone.jpg, checklist-v3.json, zones_v3.py).
Place-local studs, −Z north. Solid region = phase 1, dashed = phase 2 (closed in-world, no "Opens soon").

| Zone | Size | Sub-regions (lv) | Phase 1 | Places | Monsters | Across by route (walk/sprint) | Portal → boss |
|---|---|---|---|---|---|---|---|
| Meadow | 800² | A Portal Green 1–2 · B Slime Bowl 2–3 · C Brookfarm 1–3 · D Mill Ridge 4–5 · E West Hills 3–5 | A B C | 18 | 49 + Slime King | 1094 st, 68/42 s | 754 st, 47/29 s |
| Forest | 1100² | A Sunlit Glades 4–6 · B Boar Hollows 6–9 · C Heartwood Ring 8–10 · D Mossy Ravine 10–12 · E Blight 16–18 · F Guardian's Reach 18–20 | A B C | 20 | 60 + 3 elites | 1635 st, 102/63 s | 1330 st, 83/51 s |
| Iron Hills | 1000×1100 + caves | A Greta's Camp 7–8 · B Pine Vale 8–9 · C Ore Ledges/Watchtower 9–11 · D Gorge/West Ledges 9–11 · E Caves 8–12 · F Snowy Pass/Spire 11–13 | A C E | 20 | 51 + Ancient Spider | 1710 st, 107/66 s | 1313 st, 82/51 s |

Checker v3: per-zone seed (crc32), 20 stratified points with the worst reported, woods block sight after 60 studs, road threshold 30, longest empty run on a route measured against content (places/spawns 70 st, small dressing 50 st). All pass: beacon 85/100/80 %, empty runs ≤ 86 st (≤ 6.2 s walk), ≥2 entries per sub-region, 3 routes to each boss, nearest spawn to a road 45/61/49 st.
Kept: golden bowl, ring around the Heartwood (now a real ring road), 3 tiers; §5 fixes 1–5; B's spawn types (×~2); E's magnets (Wil, ward_east + ws_forest_east, Brann + ws_watchtower, areas).
Open for B: no forest monster for lv 10–12 (Mossy Ravine uses boars Lmin 9 as placeholder); Guardian's Reach has only the Guardian. Iron Hills is ×1.9 of B's 27, not ×2.
Relative positions: the Glade is still due N of the Heartwood, the Golem Hollow still in the W ravine (both ×1.6 further out).

## Hub v4: round town (owner rejected v3, 16.12) — plan only, waiting for OK
Plan, massing view, footprint json, move table and time estimate: `concepts/25-town/portal-hub/v4-round/README-v4.md`.
- Centre is the obelisk (−230, 230), unchanged.
- Wall: 20 sides, circumradius 230 (side 72.0). Gates at 227.2 on the axes: N Meadow, E Forest, W Iron (ZonePortal); S Ruins (DungeonEntrance ancient_ruins).
- Halls on the diagonals at the plaza (facade r 60); 8 civic buildings at the avenue mouths; Training Ground in the NW quadrant.
- Paper checks pass: no overlaps, avenues clear, everything inside the wall.
- Bank and Alchemist are new lots with no code behind them. 11 new house lots.
- Ruins gate facts from the code: TravelService puts the DungeonPrompt on the Model's PrimaryPart (else the first BasePart), so set PrimaryPart = PortalSurface. GatherRadius 40. ZoneArrival From = AncientRuins. Waystones.luau has ws_ruins "at the South gate".

## Hub v4 build — slot A done (2026-12-16, not saved yet; saves come after slot B)

- **Archive:** `ServerStorage.Archive_OldHubZones` ← MeadowFields, WhisperingForest (incl. Guardian arena), IronCave, Camps (Kael, Greta), QuestAreas (rest), AncientRuinsEntrance (RuinsDoor + 2 spawns), ws_forest, ws_cave. Tags stripped and kept in attribute `ArchivedTags` (94 instances).
  - Kept in the map: `Map.HubQuestAreas` (area_viewpoint, area_training, area_ruins_approach), Waystone_ws_ruins.
  - **DungeonEntrance is currently 0 in the map**: the RuinsDoor went into the archive with its tag stripped. Slot B re-tags the new S-gate portal (DungeonId=ancient_ruins, PrimaryPart=PortalSurface).
- **Backup:** `ServerStorage.H_Backup_v3` ← TownWalls (all), StreetLamps (50), DressingLamps, KitHouse_North1, KitHouse_SouthWest1 (no lot in v4), Sign_TownNorth, Sign_TownEast.
- **Terrain:** a disc of radius 240 around (−230, 230) rewritten flat (solid to y 0, surface y 2, grass). The TG hill is gone. Paving is Pavement: plaza + ring (r < 58), 4 avenues ±10 to r 240, wall path r 206–214 (only where free), 8 bent quarter lanes (BFS), the plaza→TG path at ~296°, door paths for every building, and the Guild forecourt plus its path.
- **Moves:** 30 items by the T transform (front turned toward the obelisk); the table is in the scratchpad move script. Attachments moved with them: Tom, Borin, Lina, Rhea, CraftYardProps, Sign_Forge/Market/PetStable/GuildQuarter, Forecourt, area_training.
  - Viewpoint: on the 36° wall side (old wall point (−134, 110) → (−95.9, 45.4), yaw 36°); BoundsGuards → `Viewpoint.ViewpointGuards`; area_viewpoint moved with it.
  - QuestBoard + GuildBoard → kiosk at (−318.9, 202.8), 10 studs left of the W avenue.
  - ws_ruins (−20, −240) → (−206, 482), outside the S gate. area_ruins_approach → (−230, 438).
  - Park and SchoolGarden regrouped tighter (65% / 60%) to fit.
  - 38 dressing props nudged off the avenues, ring street and footprints. None parked.
- **Checks:** NPCs 10, WeaponRacks 8, Shop 1, Forge 1, Waystone 2, MonsterSpawn 1 (TG dummy), QuestArea 3. All on ground y 2; nothing floating (two TG hill oaks dropped).

### Zone build notes (queued after hub slots)
- Readability: in zone Places lower `Terrain.GrassLength` per Place and/or paint Ground/Mud/short-grass patches where packs spawn and roam; tall grass only on decorative edges (ref concepts/07-monsters/wolves-goat-x125-ingame-low.jpg). Hub keeps its grass.
- From the coordinator / E: blight border strip + 2 thornlings in phase 1 (by ws_forest_east); the Guardian root wall opens via B's GuardianGate on `heart_planting`; ward_east 60+ studs from the border; Spawn_Stalker_A (−380, −90) + the upper ravine dell in phase 1; new areas area_mine_rails (~160, 300, + a 4-boar spawn), area_lift_top (~230, 160), area_farm_fields (Meadow, Brookfarm); area_forest_deep dropped; area_pass_lookout and area_cave_mid only in phase 2. NPC and area spots: E-quests.md ("Archived hub zones: quest-to-Place map", "Decisions on F1–F7").

## Hub v4 build: slot B done (2026-12-16, saved as cloud v69 + v70, not published)
- **Wall:** `GreenhavenTown.TownWall` from G's wall_plan_v3.json: 72 Segment16, 24 Segment4, 11 TowerRound, 9 Bend, plus `TownWall.Gates` with the 4 portals (Persistent streaming).
  - Viewpoint side (36°): the Viewpoint TowerBody stands on the wall line. Segment16 @along+2 (across the deck) went to H_Backup_v3 and was replaced by a Segment4 flush at +10. The −14 Segment16 shifted to −16 and the −24 Segment4 to −25, so no merlon pokes through the deck.
- **Gates wired:** ZonePortal + Place attribute (MeadowFields N, WhisperingForest E, IronHills W) and DungeonEntrance with DungeonId=ancient_ruins (S). All 4 have PrimaryPart = PortalSurface.
- **GateDressing:**
  - ZoneArrival pads with attribute From = MeadowFields / WhisperingForest / AncientRuins / IronHills. Each is invisible and non-colliding, on the town side about 22 off the avenue, facing the obelisk.
  - A gate sign per avenue (a clone of the old town sign) with the zone name and levels.
  - ZoneBand_*: a 3-wide Cobblestone strip down each avenue centre in a muted zone colour.
- **AvenueLamps:** 56 kit StreetLamps at ±13 every 24 from r 66 to 210, each with a non-shadow PointLight (range 16) tinted toward the zone colour.
- **SafeZone:** the old box went to backup. Three 404×80×404 boxes, rotated 0/30/60°, centred on the obelisk, cover the round town (reach ≥ 232 in every direction).
- **Play pass (server):** prompts ZonePortal 3 (all Open), DungeonEntrance 1, Npc 10, WeaponRack 8, Shop 1, Waystone 2, QuestBoard 1, Forge 1, GuildRegistrar 1. All are within reach of the floor. No game errors in the console.
- Screenshots: concepts/25-town/portal-hub/v4-round/build-slotB/.
- G re-centred the horizon on the obelisk (ServerStorage only).

## Hub v4 build: slot C + town feel (2026-12-16, saved as cloud v71 and v72, not published)
- **Landscape:** G's 5 bands, written exactly; the town inside r 236 is untouched.
  - Pasting 42 KB base64 through a tool call proved unreliable. Instead I packed the DATA values into a lossless PNG and uploaded it as an image asset (rbxassetid://125254651387162). In Studio I read it with AssetService:CreateEditableImageAsync + ReadPixelsBuffer. All 5 band checksums matched G's files, then I ran G's write loop. Terrain.MaterialColors Salt = (222, 186, 92).
  - Trees used the same trick (rbxassetid://125121708420304, checksum verified): 746 trees in `Map.Landscape.Trees`. Stand-ins: OakB ×1.15 for ForestFir, OakA for ForestOak, TreeTown for clumps.
- **G's models placed in `Map.Landscape`:**
  - Windmill (−120.7, ground, −208.6) yaw 166, Persistent;
  - Bridge (−514.3, 2.5, 230) yaw 0;
  - RuinArches at bearing 173, r 468, yaw 7, Persistent, plus 3 RuinPillars.
- **Town feel:**
  - Yards are LeafyGrass, with no tall blades. The Park, the SchoolGarden and 7-stud beds round the town trees stay Grass. The TG ring is Ground.
  - Lanes, door paths, the TG path and the wall path are Cobblestone, widened to about 12 studs. Avenues, plaza and ring stay Pavement.
  - `GreenhavenTown.StreetDressing`: 19 lane props (barrels, crates, planters, sacks, benches, a cart), 13 door planters and 1 hedge. All are kept 10+ studs from any prompt.
  - Pet Stable: the brown box went to H_Backup_v3 (PetStable_Box). In its place is a kit-house stand-in named PetStable (attribute StandInFor=PetStable), and its sign now faces the centre.
- **FPS** (Studio desktop client, Play): plaza 59, east forest 60, north fields 60; worst frame 27–62 ms. Client streamed parts 4281; place total 4244 parts (landscape 1511, town 2432). This is not a phone measurement.
- Screenshots: concepts/25-town/portal-hub/v4-round/build-slotC/.
- **v73:** swapped the forest stand-ins for G's real models: 513 ForestFir and 184 ForestOak (the 49 TreeTown clumps stay).
  - Trunk collision boxes removed, so each fir and oak is 1 part. Landscape trees went from about 1500 parts to 795.
  - CastShadow is off for trees beyond r 450 from the town centre.
  - Screenshots 07 and 09 updated.
- **v74:** placed G's 3 sky islands (SkyIslandA/B/C) in `Map.Horizon`.
  - G's far horizon set (Horizon_N…NW, IslandA/B) is still only in Assets. I asked G whether it should go into workspace.

## Zone Places v3: Meadow phase 1 prep (2026-12-16, paper only, no Studio)
- Files are in `concepts/25-town/portal-hub/v3-zones/meadow-phase1/`:
  - `MEADOW-PHASE1-BUILD.md`: regions, travel and camp, 11 spawns (41 monsters), areas, NPC, herbs, event sites, phase walls and closures, landmarks, prerequisites, slot plan M1–M3;
  - `meadow_phase1.json`: every marker with exact coordinates and attributes;
  - `MEADOW-HEIGHTMAP-SPEC.md`: for G.
- **Phase-1 check:** 17 nodes are reachable, with 3 loops. The routes now meet in the bowl, not at the phase-2 mill.
- **Moved:** Spawn_Wolf_Fence (320, 20) → (370, −60), with LevelMin 3 and LevelMax 4. At v3's spot it sat 45 studs from Wil's level-2 rabbit field.
- **Bug fixed:** v3's `ground_y` never sank the bowl. The bowl floor is now −6.
- **Blocked on:**
  - the owner: open the Place, connect Rojo, and add the Assets Package;
  - Data entries for ws_bowl, ws_farm, npc_farmer_wil and area_farm_fields;
  - B's Meadow ZoneEvent id;
  - G's heightmap.

## Meadow M1 (Meadow Place 139481899045341, Studio 10fcb0cc, saved as cloud v2, not published)
- **Lighting, Atmosphere, Sky, post effects, Clouds, water and material colours:** copied by value from Greenhaven. Atmosphere Density 0.20; the grade is named GreenhavenGrade.
- **First-pass terrain:** ±700, 4-stud cells, generated in Studio from the v3 shapes and the spec.
  - The bowl floor is −6; the farm plateau 8; West Hills 30 with a rock scarp at x −205; the ridge 52 with its front scarp at z −160…−190 and a road gully at z −150.
  - Also: stream, ditch, pond, roads and trails (Ground and Mud), Salt fields, and LeafyGrass in spawn rings + 25.
  - Rendered ground reads about 2 higher than the spec datum (for example 4 at the portal). Markers snap to the ground by raycast, so this doesn't matter.
  - G's bands will replace this terrain.
- **GrassLength 0.5.** The default Baseplate was deleted, and the SpawnLocation moved to the camp (0, 330).
- **`Map.PhaseWalls`:** invisible, CanQuery off, 90 tall. x −206 from z 420 to −150, then z −150 to x 430. Delete the folder for phase 2.
- **`Map.BoundaryWalls`:** S edge at z 420 and E edge at x 430. Permanent; W and N edges get added in phase 2.
- **`Map.Camp.SafeZone_Camp`:** tag SafeZone, 150×40×110 at (−10, 20, 320). No spawn inside.
- Screenshots: concepts/25-town/portal-hub/v3-zones/meadow-phase1/M1/.
- **Meadow v5:** G's bands replace my first pass.
  - Same PNG trick: packed image rbxassetid://131766282027267 (350×350 RGBA, one 18-bit code per pixel). All 5 SUM/WSUM match.
  - G's write loop ran unchanged; it covers y −16..104.
  - Event sites and the camp spawn pad were snapped to the new ground. Rendered ground reads about 2 above G's numbers (the same voxel offset as the hub).
- Earlier saves: v3 placed the event sites, v4 the invisible spawn pad.

## Meadow M2 (Meadow Place, saved as cloud v7, not published)
- **Assets Package** rbxassetid://104853456848585 v1 inserted as ServerStorage.Assets. It's complete: Environment (incl. Meadow, Landscape, Portals, TownKit, Landmarks.Waystone), Monsters, Weapons.
- **`Map.Travel`:**
  - Portal_Greenhaven, a clone of Portal_Meadow, at (0, ground, 365). Attributes Place=Greenhaven, Side=S, Zone=Greenhaven. PrimaryPart = PortalSurface, Persistent. LookVector is +Z (out of the zone), matching the hub's convention.
  - ZoneArrival_Greenhaven (18, 340) and ZoneArrival_Any (−18, 340), both facing N.
- **`Map.Waystones`:** Landmarks.Waystone clones, each with WaystoneId and the tag on WaystoneBase and an Arrival attachment 12 in front. ws_meadow (45, 330), ws_bowl (40, 110), ws_farm (190, 210).
- **`Map.Camp`:**
  - PeddlerCart (TownKit.Cart, plus an invisible ShopCounter: Shop, ShopId=general);
  - a campfire (Fire + PointLight, no shadows);
  - CampBench;
  - SafeZone_Camp and SpawnLocation_Camp (from M1).
- **`Map.Spawns`:** 11 MonsterSpawn markers, as in meadow_phase1.json (Wolf_Fence LevelMin/Max 3–4).
- **`Map.QuestAreas`:** area_meadow, 240×40×240 at the bowl; area_farm_fields, 110×40×110.
- **`Map.Herbs`:** 10 × (Bush tagged ResourceNode herb_healing + HerbVisual).
- **`Map.Brookfarm`:** G's Barn at (250, ground, 150) yaw 135, door SW, Persistent. NPC_FarmerWil is an R15 placeholder rig 6 in front of the door at (232, 168), anchored, with the NPC tag and NpcId on its HumanoidRootPart.
- **Play check (server):**
  - Every tag was found and every prompt built: portal 1 (Travel, dist 14), Waystones 3, NPC 1, Shop 1, herbs 10.
  - Monsters: slimes 25 (lv 1–3), rabbits 12, wolves 3 (lv 3–4), Slime King 1 (lv 5). CurrentKey = MeadowFields.
  - The player spawned on ZoneArrival_Any.
  - Console: no map errors. "rbxassetid://203785492 type mismatch" ×3 isn't referenced anywhere in src or the place, so it's likely a Studio default.
- **Not done yet (M3):** trees, G's props (bridge, washed-out bridge, rune circle, signpost, hedgerow line, etc.), closure dressing, the FPS check, screenshots. Wil still needs a real look (an outfit or G's NPC model).

## Meadow M3 (Meadow Place, saved as cloud v8, not published)
- **Wil, dressed like the hub NPCs:**
  - linen shirt, brown trousers and boots, leather suspenders and a belt (parts);
  - a wide straw hat (brim, crown and red band; parts, no hood);
  - a SignPost and NameSign "Wil" with the hub's offsets, Guru font and colours;
  - NPC tag + NpcId on the HumanoidRootPart, Persistent.
  - Catalog hair wouldn't load in Edit (InsertService:LoadAsset returned empty), so no hair; the hat covers it.
- **`Map.Dressing.Props`:** 69 of G's placements from Meadow.json (the Barn and Bench were already placed in M2).
  - Every height came out exactly json y + 2, the voxel offset. Ground props are raycast-snapped; the bridges and jetty use json + 2.
  - Windmill ×1.5 with 5 sails; Bridge, WashedOutBridge and Windmill are Persistent.
  - SouthHedgeLine has 46 pieces, with shadows off.
- **`Map.Dressing.Trees`:** 424 trees (G's 429, minus 5 removed for the wolf clearing).
  - One TreeTown moved from (290, 116.8) to (304, 120), off a haystack.
  - Shadows are off outside the play box, and on 10 trees west of the wolf ring; 220 trees still cast shadows.
- **`Map.Dressing.Closures`:**
  - FloodedFord_LogJam: at the gorge mouth (−203, 146), seen from the stone bridge, rather than (−230, 120), which sits in a 25-deep slot.
  - Rockslide: at the cliff foot (−200…−185, −46…−14).
  - ThornHedge: 3 thorn walls, dead branches and a broken fence at z −147.
  - Landslide_CartTrack: terrain FillBalls of Ground and Mud at (160, −152), plus an overturned cart, boulders, sacks and a barrel.
  - MillerDecor: untagged, waving, flour-white, at (24, 28.9, −170) behind the gully.
- **Wolf visibility:** Wolf_Fence sits in a pocket of the E wood, and at ClockTime 16.2 the low western sun shaded it. Removed 5 trees within 46 on the W side and turned shadows off on 10 more; the clearing now reads sunlit. Slimes read clearly on LeafyGrass.
- **FPS, client Play in Studio** (the M-series Mac also had the Greenhaven, Iron Hills and Ancient Ruins Studios open): 40 fps at arrival, 43 at the bowl rim looking at the E wood, 52 looking at the W forest; worst frames 150–650 ms, during teleports and streaming.
  - 1177 workspace parts, 0 scripts in workspace, 0 shadow lights.
- **Shots:** meadow-phase1/M3/01–11.

## Greenhaven v76: compass pieces placed
- `Map.GreenhavenTown.Compass`:
  - CompassRose at (−230, 2, 230): a flush inlay, top y 2.3, no collision.
  - CompassDrum at (−243.4, 2, 243.4): about 19 from the obelisk; the plaza spawn is at (−230, 256).
  - RuinsArch at (−230, 2, 420), yaw 0, the coordinator's call: it frames the Ruins portal inside the S gate. The collision gap is x −235…−225 (10 wide), 13 tall, and the ZoneBand stripe runs through it.
- Tags are unchanged: ZonePortal 3, DungeonEntrance 1, ZoneArrival 4, Waystone 2, NPC 10, SafeZone 3, QuestArea 3. No `_G_` folders, no workspace attributes.
- G's fill_lots (houses on lots 1–5, 9, 11 and 12) is deferred to a later G window.
- The compass assets need the owner's "Publish Changes to Package" to reach the zones.
- Shots: concepts/25-town/compass/placed/01–02.

## Greenhaven v77: G's lot houses checked, door paths added
- G's fill_lots added 8 houses in `TownSlice.Houses`: KitHouse_Lot_1, 2, 3, 4, 5, 9, 11 and 12. Lot_10 is skipped because of the archery range.
- **Check:** no tagged part, prompt or SpawnLocation within 8 of any house box. No house is near an avenue (13 or more from x −230 and z 230). Every house is at radius 150–205 from O, inside the wall.
- **The door is on the −LookVector side** (staging π turn), facing the obelisk.
- **Door paths:** terrain Cobblestone strips (ReplaceMaterial of LeafyGrass/Grass, about 4–8 wide) from each door to the nearest paved cell in front, with a clear line at y 1.5 and 4:
  - Lot_1: 19; Lot_2: 6; Lot_12: 15; Lot_3: 21; Lot_4: 21; Lot_5: 24; Lot_9: 30; Lot_11: 28.
- Tags are unchanged. No `_G_` folders.
- Shots: concepts/25-town/portal-hub/v4-round/lots/01–02.

## Meadow M4 "fill slot" (Meadow v9, 2026-12-16)

Review §10 pass. Save v9, not published, not committed. Shots: `concepts/25-town/portal-hub/v3-zones/meadow-phase1/M4/01–18`.

- **Colour:** MaterialColors warmed and lightened — LeafyGrass (108,142,60), Grass (172,164,74) golden tall grass, Ground (156,128,88), Mud (142,118,84), Rock (140,130,112), Sand (196,170,120). Atmosphere Density 0.26 (was 0.20).
- **Wheat:** the flat Salt paint became Grass (golden tall-grass decoration); leftovers near spawn rings became LeafyGrass. Plus 14 WheatPatch rows, haystacks and bales.
- **Trails:** census showed most were already 4–8 studs, so no narrowing. The rockslide trail was extended straight into the pile.
- **Cliffs:** Rock → LeafyGrass on most of the N and W walls (whole segments, plus the upper brow y ≥ 18 everywhere, y ≥ 9 in the gully, and grass tongues at x −44…−24, −12…2, 34…44, 48…72). The gorge's S wall above y 0 is grassed too. Rock is kept low at the thorn hedge, the bridge abutments, the landslide, the rockslide and behind the waterfall.
- **Waterfall_W** (Map.Dressing): at z 64, from the W scarp top (−214.5, 31) down to the pond (−189, −4.6). Glass sheet, foam strip, lip, foam disc on the pool, a Spray ParticleEmitter, and a 36-stud water brook on top. Non-collide, no scripts.
- **Map.Dressing.Fill** (~330 placements):
  - Camp: fences, 3 StreetLamps (no lights), planters, cargo, boulders, logs, trees, flowers.
  - Bowl: reeds (part clusters), ferns, stumps with mushrooms, boulders, rim tree groups, flowers.
  - SunkenRuin at (70, 20): RuinArch ×0.8 sunk 4, 3 columns, rubble, plinth.
  - EastFields: Hedgerow line at x 352 with a gap at the wolf clearing (z −86…−34), windbreak oaks, wheat, haystacks, cart.
  - SouthWest: 12-tree orchard, fence, picnic bench, flowers, boulders, ferns.
  - All placements keep 8 studs from tagged parts and stay clear of spawn rings and paths.
- **Closures:**
  - Thorn hedge rebuilt as 5 GuardianThornWall pieces (14.3×13.5×3.3) across the mud trail end at z −144, x −185…−117. The old 3 sat east of the trail.
  - Rockslide: trail painted into the pile, 3 TrailBoulders, BrokenSignpost at (−182, 2, −9).
  - Landslide: cart and 5 boulders had sunk into the fill; lifted 5–8 studs onto the surface.
  - MillerDecor moved (24, 32, −170) → (20, 30, −165) on the rim, scale 1.25, with a waving white cloth.
- **Rune circle:** the 7 RuneStones scaled 1.6 on radius 17 round (110, 301), plus RuneCircleRing (28 slabs and a centre dais).
- **Slime rings:** irregular Mud patches under all 6 slime spawns. Slimes read clearly against them in Play.
- **Wolves:** the clearing was left lit (M3 work); the pack reads at 30 studs.
- **Peddler:** PeddlerDecor at (−66, 4, 303) next to the cart counter. Untagged R15, part-built hat with feather, scarf, satchel, "Peddler" sign.
- **Windmill:** WindmillFlag (pole, red pennant, gold finial) on the cap. Light walls, red sails and turning sails still need G or C (the sails are baked into G's mesh).
- **Edge:** Trees.EdgeBelt holds 383 ForestFir/ForestOak ×1.3–1.9 in two rows at ±630/±660, with no shadow and no collision. No horizon ring yet (G).
- **Checks:**
  - Tags unchanged: ZonePortal 1, ZoneArrival 2, Waystone 3, NPC 1, Shop 1, ResourceNode 10, QuestArea 2, MonsterSpawn 11, SafeZone 1, ZoneEventSite 3.
  - Play: 16 prompts; monsters slime 25, wolf 3, rabbit 12, King 1; console only shows the known 203785492 warning.
  - 2474 parts (455 cast shadow), 0 scripts, 0 shadow lights, no `_G_`.

## Greenhaven v78: Windmill2, Bank, Alchemist (2026-12-16)

- G staged into Assets (no workspace changes):
  - Meadow: 16 fill props + MeadowHorizon.
  - Landscape: Windmill2 (Sails tagged Spin, Axis Z, RPM 4).
  - Landmarks: Bank, Alchemist.
- Map.Landscape.Windmill is now a Windmill2 clone at the old pivot (−120.7, 18.75, −208.6), same yaw, Persistent.
  - Attributes Turned/Kind kept; ReplacedAssetId = 139464497933313.
  - The old windmill was deleted; it is recoverable via undo or v77.
- Bank at (−192.6, 2, 335.6), yaw −160.5; Alchemist at (−267.4, 2, 335.6), yaw 160.5. Both in Map.GreenhavenTown, Persistent.
  - The door is on local +Z (−LookVector, same as kit houses), and both face the obelisk (dot 1.00).
  - Stand-ins KitHouse_South2 and KitHouse_Tavern1 are parked in ServerStorage.H_TownSliceHidden (attribute H_StandInFor). They had no tags or prompts.
- Tags: ZonePortal 3, DungeonEntrance 1, ZoneArrival 4, Waystone 2, NPC 10, Shop 1, SafeZone 3, QuestArea 3, Spin 2 (workspace windmill + Assets Windmill2).
  - 0 `_G_`, 0 scripts in workspace.
- **v79:** G swapped the wolf fur ColorMaps in Assets.Monsters, for B. Old ids are kept in the OldColorMap attribute.
  - wild_wolf → 119425781513277
  - wild_wolf_veteran → 103555568788282
  - Verified, then saved. Ready for "Publish Changes to Package".

## Meadow M5 swap pass (Meadow v11, 2026-12-16)

- **Package:** AutoUpdate didn't pull v2. With the coordinator's OK I re-inserted package 104853456848585 (v2, new wolf ColorMaps) and swapped it in as ServerStorage.Assets.
  - All 883 v1 descendant paths are present in v2; code only uses Assets.Monsters and Assets.Weapons.
  - The v1 copy was parked as Assets_v1_old and deleted after Play.
- **Bridge:** WashedOutBridgeV2 at the v1 pivot (20, 3.03, −150).
  - Carved terrain under the deck (x 11…29, z −156…−136, y −1…3) and gave it a mud floor and shallow water, so the broken spans read and a fallen player can jump out.
  - The north stub sits inside the north cliff (that bank is about y 26, not road level).
- **ThornHedge:** 5 ThornWall at x −179…−119, z −144, alternating 180° (they replace the scaled GuardianThornWall).
- **Ring:** 4 StandingStone (×1.15–1.45, varied yaw) alternate with 3 RuneStone; the slab ring and dais are kept.
- **Horizon:** Dressing.MeadowHorizon at the origin, Persistent, no collide/query/shadow.
- **Windmill:** Props.Windmill is Windmill2 ×1.5 at (60, 54, −250); Sails tagged Spin; WindmillFlag kept.
  - Verified in client Play: 48° in 2 s, as long as the camera is within the Spinner's SPIN_RANGE of 600.
- **Fill stand-ins → G's props:**
  - Reeds → ReedClump (5), plus 28 ReedClumps along water edges in Fill.Reeds.
  - Boulders → MeadowBoulderA–C (14, size-matched).
  - Half of the non-camp ferns → BushA–C (10).
  - StreetLamps → MeadowLampPost (3), each with a PointLight (shadows off) on the Light attachment.
  - MarketAwning behind the peddler cart at (−76, 308), 10 from the counter.
- **Play:**
  - Monsters: wild_wolf 3, now with ColorMap 119425781513277, reads light at 30 studs; slimes 25, rabbits 12, King 1.
  - 16 prompts. No frost_wolf or ravine_stalker spawn in the Meadow.
- **Console:** new "86603724386143 no asset content representation" ×9. It isn't referenced anywhere in the place or the repo, so it's likely runtime or tooling; flagged to the coordinator.
- **Checks:** tags unchanged (+ Spin 2); 2538 parts, 0 scripts, 4 lights with 0 shadows, no `_G_`.
- **Shots:** `meadow-phase1/M5/`.

### Bridge V3 + SpinRange (Meadow v12–v14, Greenhaven v82–v83)
- SpinRange = 1000 on the windmill Sails in both places (Meadow v12, Greenhaven v82).
- Greenhaven v83 stages G's WashedOutBridgeV3 (131371677969266). The owner published the package as v3, and the Meadow AutoUpdate pulled it.
- In the Meadow, V2 is replaced by V3 at (20, 4, −147.5), yaw 0. G's spec was (20, 4, −146); nudged 1.5 north so the north abutment sits flush on the cliff foot, where there had been a 1–2.3 stud gap. ReplacedAssetId 129423055019378.
- Play walk test passed: camp side → deck, down the span into the stream and back up, and out of the stream on the west and east banks.
- Shots 06 and 06b retaken; the V2 shot moved to M5/superseded.

## Meadow M6: visible edge barriers (Meadow v15, 2026-12-16)
- New folder `Map.Dressing.EdgeBarriers`, with every barrier set on the inside of the invisible PhaseWalls and BoundaryWalls:
  - North_Thorn: ThornWall at z −145.5.
  - West_Hedge: Hedgerow ×1.5 at x −201.
  - South_Hedge: Hedgerow ×1.5 at z 415.
  - East_Hedge: Hedgerow ×1.5 at x 425.
  - `*_Fill` and Crest: BushB ×1.5–1.8 thickets wherever the ground rises above a unit (gully banks, landslide mound, rockslide scarp, west upland).
  - Seams: bushes at the NW corner and the thorn-closure ends; boulders in the stream at the bridge and in the ford under the log jam.
- Closures (thorn hedge, bridge, landslide, rockslide, log jam, waterfall) were kept as their own visible reason; barriers only fill around them.
- Removed: 35 old Props.SouthHedgeLine hedgerows at z 400 inside x −215…440, replaced by South_Hedge at z 415. The 11 outside the play area remain.
- Edit check: rays every 1 stud along all 4 walls hit a visible barrier or terrain before the wall.
- Play: walking (no jump) stops at a visible barrier at all 11 test points. Spam-jumping can climb bush hulls because CharacterMaxSlopeAngle is 89; that's a StarterPlayer setting, so it's flagged, not changed.
- White line in M4/10: not present in Play from the same camera, so it was the Edit overlay.
- Checks: tags unchanged; 2999 workspace parts (+~460 for barriers); 0 scripts, 0 shadow lights, no `_G_`; no barrier within 8 of a tagged part.
- Shots: `meadow-phase1/M6/`.
- **Far-bank rock band (Meadow v16):** terrain Rock band along the gully's north lip, from x −44 to 76 at z ≈ −159.
  - Top at y 23–26, with a thin Grass cap. It makes a near-vertical face from about y 10 up.
  - The Miller (20, 30, −165) and the trail to the windmill now sit on top, behind it.
  - It's terrain only, with no parts, and lies outside PhaseWall_North.
  - Shots: M6/06 (about 35 studs) and 06b (the old 06 camera).

## 2026-12-23: PLAN-1.0 stage 1, Meadow benchmark slice (paper only)
- Files in `concepts/25-town/portal-hub/v4-slice/`: `meadow_slice_layout.json`, `meadow_slice_top.png/.svg`, `slice_layout.py` (generator), `SLICE-BUILD-RECIPE.md`.
- Site: x −360…−210, z −170…−20 (old West Hills side), entered through the rockslide closure, opened as a rock gate.
- Levels y 2 / 16 / 36, viewpoint y 41. Giant oak (−335, −131), falls (−313.5, −84), slimes (−250, −43), wolves (−243, −140).
- Layout v2: 604 pieces (562 slice, 42 backdrop), hill brook feeding the falls, height grid `.npy`, planting zones, `ambient` boxes for C. Kit names and sizes in the JSON are targets; G's final sizes win.
- Ground plan: custom terrain material slots per cell (docs checked 2026-12-23, untested in our Place), so the old Meadow keeps its colours.
- v16 rock band and hedge follow-ups are cancelled by the coordinator. No Place was opened or saved.
- Next: G composes and renders it; H builds after the owner's OK and once Studio is open.
- Coordinator accepted the layout and approved the 8 new monsters. First job when Studio opens: the 40 x 40 material test patch, nothing else before the owner OKs G's render.
- "Play Here" is overridden by our spawn code; the owner's test starts at pad `H_DevStart` (tag ZoneArrival, From = "DevStart"; Studio-only rule in TravelService, untested; recipe section 10). Leave `DevArrivalFrom` unset. **Remove the pad once the slice is accepted.**
- Agreed with C: tags `Sway` (SwayAngle, SwayPeriod, SwayRange) and `Ambient` (Effect, plus Count, Color, Trigger, Fall, Sound, Near, Far, Volume). Falls use `HorizonVfx` Waterfall, no Ambient sound box.
- C: `Falls_Vfx` (9 x 35.5 x 4) gets WaterSheet = false, SoundVolume = 0.6, SoundFar = 170, so only G's mesh shows falling water. A whole tree can carry `Sway` if crown and trunk are separate parts and only the trunk collides. Code untested in Studio.

## 2026-12-23 (evening): slice built in Studio, step 1 (Meadow v18)
- **Ground works.** Custom terrain slots 23-31, 4 MaterialVariants `FL_Ground{Grass,Lawn,Soil,Rock}` from 3 painted textures (`v4-slice/ground/`, assets 103219366624004 grass, 76526307257046 soil, 80970904371520 rock), tinted per slot. Slots on base **Grass** grow wind-blown blades in the slot's own tint (not in the docs); slots on base **LeafyGrass** stay short, used in the combat rings.
- **Terrain rule measured here:** the surface sits exactly 2 studs above the written occupancy height, so write h - 2. Ground now matches the layout: 2.0 / 16.0 / 36.0.
- **Water:** give the bed a whole cell. A paper-thin solid layer under water makes the water disappear.
- **Built:** hill, terrace, meadow, pool, stream, hill brook, gate, edge banks blended into the old plateau (y ~32). Wheat plateau around the slice repainted as meadow.
- **Place-wide changes** (old values in `ServerStorage.H_SliceParked.OldLighting`): morning light (ClockTime 9), sky, atmosphere, grade, clouds, water, wind (6,0,3), LeafyGrass and Grass colours.
- **Parked** in `H_SliceParked` (attribute H_From): Rockslide, 4 Hedgerows and 25 BushB at the west wall, 13 pieces at the NW corner.
- **Walls:** PhaseWall_West split (gate open z -49...-15), 4 new PhaseWall_Slice_*.
- **Gameplay:** Spawn_Slice_Slime (5), Spawn_Slice_Wolf (3), pad `H_DevStart`. **Remove the pad once the slice is accepted.**
- **C's effects:** `Map.Slice.Ambient`, 10 boxes + Falls_Vfx. WaterSheet stays on until G's falls mesh is in, then set it to false. Oak leaves box waits for the oak.
- **G's markers:** `ServerStorage.H_SliceMarkers`, 174 CFrameValues (oak, falls, spur, cliffs, trees, big boulders) with Scale and Group. Small plants come from the JSON.
- **Play:** starts at the pad; route 24 s without jumping; out of the pool on two sides; 5 walls tried, none walkable; birds and butterflies run.
- **Open:** Studio's automatic quality drops the far mountains and forest from view, so check on a phone. Three "no asset content" warnings are probably the new ground materials' texture packs; they look right on screen.
- Scripts: `v4-slice/studio/`. Shots: `v4-slice/shots-s1/`.
- **Layout v4 (G's render notes):** TreeOakL_001 to (-226, -21), TreePineL_003 to (-284, -138), giant oak yaw -80, 6 clumps on the viewpoint rock (`spur_top`). The same three markers are updated in the Meadow (v19).
- G's kit list and mesh names: `concepts/26-nature-kit-v2/h-layout/slice-h-stats.txt` and `MAP` in `tools/blender/nature_slice_h.py`. 241.6K triangles for 610 pieces against my 175K target.
- To try when placing: oak at 1.25 scale, since G says it reads as a big oak, not a wonder, from view 1.

## 2026-12-23 (night): full Meadow plan v4, 1200 x 1200 (paper)
- `concepts/27-world/v4-zones/`: `meadow_v4.py` (uses K's `zonelib.py`, unchanged), `meadow_v4_layout.json`, `meadow_v4_height.npy`, `meadow_v4_top.*`, `MEADOW-V4-PLAN.md`.
- Live Meadow coordinates, x and z from -600 to 600. Portal, camp, bowl, farm, mill and slice keep their places.
- 7 sub-regions, 133 places (101 without new code, 32 with), 5 riding routes, 57 monsters, 8 Waystones (5 new), 7 build chunks. All paper checks pass.
- v18 accepted as the base. Coordinator's slice notes (banks, warmer rock, open wolf view, fewer grass models) are steps in `SLICE-BUILD-RECIPE.md` section 11, for the pass with G's kit.
- The Meadow window stays idle and open; the coordinator may lend it out. Check the Place version before building again.

## 2026-12-23 (late): plan approved, chunk 2 prepared offline
- Decisions: about 105 monsters (sleep beyond 80 studs, max 15 awake at one spot), 8 small games for 1.0, the other 25 as scenery without prompts, 5 new Waystones approved (send id, name, position, level with each chunk).
- `concepts/27-world/v4-zones/MEADOW-MODELS.md`: one list of extra models with sizes.
- `chunkbuild.py <n>` computes a chunk's ground, water and paint, checks it and draws a preview. `meadow-chunks/terrain.lua` is the same maths for Studio: it compares itself with 60 test points and writes nothing if they differ. Works for any chunk.
- Chunk 2: `meadow-chunks/chunk2/` (STEPS.md, 00-park, 01-data, 03-snap-walls-spawns, preview). **Nothing has run in Studio yet.** C is using the Meadow window; wait for the coordinator.
- Chunk 2 approved. Window order: C, then G (one test oak), then H. Run `chunk2/00-check.lua` first: tags against v19, and terrain height again, because Expanded Terrain is now on.
- Small games: session I writes the code and accepted the markers. The Slime Swarm is data only; B's ZoneEventService is not written yet. Brief and markers in `concepts/27-world/v4-zones/SMALL-GAMES.md` (tag `MiniGame`, folder `Map.Games.<GameId>`, proposal). Lost Lamb left out until B's lamb can walk.
- **Quest needs from E (coordinator approved):**
  - Meadow, chunk 3: `Spawn_Rabbit_Wheat` at (278, 212), 25 studs from the centre of `area_farm_fields`; three new `herb_healing` nodes on the ditch banks at (206, 101), (230, 104), (250, 86). In the plan and its JSON (`resource_nodes`). The live map keeps today's rabbits and herbs until chunk 3. Zone total now 108 monsters.
  - Forest: keep a small `area_forest_deep` in the boar woods if the Forest opens before Iron Hills. Passed to K.
  - Greenhaven, not urgent, stays switched off until all parts exist: Traveller Road outside the Traveller Gate with Hale's spot and the caravan, `area_obelisk` at the plaza obelisk, one weapon rack per school hall. Sizes in `E-quests.md`, "(d) 3D list". Needs a Greenhaven window.
- **Slice layout v5:** edge banks (heights 6-21), 49 rubble pieces, two grassy slopes in the south bank closed by rocks and thicket, 73 grass accents and the viewpoint clumps are final in the JSON, so Blender and Studio match. 507 pieces, about 206K triangles with G's kit v3. The terrain behind the banks must be reshaped to `top_y` when the kit is placed.
- **World chests** (session I): 28 fixed numbers in `SMALL-GAMES.md` and the Meadow JSON (`chests`). Never renumber. Markers are placed only together with their prop.
- **2026-12-24, checks in the Meadow (nothing changed, not saved):** tags and 2917 parts match v19; custom ground slots survived the reopen; Expanded Terrain makes no difference to heights (+2.00). **Water is different: it is drawn exactly at the written height, no +2.** So the slice pool and stream sit at -1.4 instead of 0.6; `chunk2/03b-slice-water.lua` fixes that. Chunk 2 dry run: 60 of 60 points match Python. The park list was corrected (ruin, camp fittings and west hedges stay; the south hedge moves with the wall).
- **`NoMount` volumes for session I's first mount** (design: `I-mount.md`; code only for now, no hurry). Invisible, anchored **block** parts, no collision, touch or query, tag `NoMount`, folder `Map.NoMount`. Entering one dismounts the player; the mount can't be called inside.
  - **Greenhaven** (needs a window): the plaza and shopping core round the obelisk (-230, 230), radius about 100 made of rotated blocks, so the wall ring, open lawns and the roads to the gates still ride; tavern, guild hall and other walk-in interiors; the Ruins gate. Exact edges are set in the window against the live streets.
  - **Meadow**, with each chunk: slice, inside the oak's hollow; chunk 3, barn interior; chunk 4, Otter Cave; chunk 5, windmill interior and Smuggler's Grain; chunk 6, Echo Pit; chunk 7, Wind Cave and the watchtower stairs. The camp stays rideable.
  - **Forest and Iron Hills:** all cave ways and small rooms in K's plans.
  - Check in Play: doorways don't dismount a rider passing outside; a player leaving a volume can call the mount at once.
- **Next Greenhaven window, list so far** (no rush):
  1. Nell, the stable keeper (E): an NPC at the PetStable, tag `NPC`, `NpcId = "npc_stablekeeper_nell"`. She gives `q_first_mount`; until she stands there only Studio testers can take it. Place her like the other NPCs, by the stall side facing the Paddock, reachable, clear of the `NoMount` volumes.
  2. `NoMount` volumes (I), see above.
  3. `area_obelisk`, Traveller Road with Hale's spot and the caravan, one weapon rack per school hall (E), once the parts exist.
- `NoMount` confirmed by I: every block in `Map.NoMount` counts, tagged or not (point-in-box check), so keep nothing else in that folder. Riders wade up to 2.5 studs; `chunkbuild.py` makes every ride crossing a 1.3-stud ford, so all Meadow rides stay mounted.

## 2026-12-24: Meadow chunk 2 built (Place version 22, saved, not published)
- **Ground, water, routes** from the portal to the Rock Gate: 17,455 columns, x -208..176, z -152..592. South wall now at z 588 (x -206..176); hedges follow the new edges.
- **Waystone for the data:** `ws_oak`, Oak Hill, (-160, 2.03, -26), level 3-4. The stone itself is not placed until the entry exists.
- **Spawns moved** (old x, z to new x, y, z): Slime_Green (80, 250) to (60, 1.7, 262); Slime_West (-100, 90) to (-104, -5.1, 84); Slime_East (40, 50) to (22, -4.3, 48); Slime_North (-60, -10) to (-62, -5.2, -14); Slime_Field (170, 90) to (158, 4.2, 26); Rabbit_Green (-80, 220) to (-74, 4.5, 262). New: Slime_South (-28, 1.6, 516), 5 slimes level 1-2; Rabbit_Daisy (134, 2.8, 362), 3 rabbits.
- **Herbs moved:** 1 (-180, 140) to (-160, 1.7, 148); 2 (-160, 110) to (-146, 1.6, 116); 3 (-150, 40) to (-132, -4.4, 44). The other herbs, portal, arrival pads, camp, Waystones, event sites and Slime King keep x and z and dropped 1-3 studs with the ground.
- **Bridge:** (-170, 170) to (-174, 159.5), turned, across the Bowl Brook where the two rides meet.
- **Stone circle:** the seven old stones stand on their ring; `Map.Games.stone_circle` is live. The well and the springs have no props yet, so no markers.
- **Old trees, rocks and flowers** stand in `Dressing.C2_Interim` until G's kit comes. The rest is in `ServerStorage.H_Chunk2Parked` (incl. Waterfall_W, FieldWall, RuinPillar), attribute `H_From` = old place.
- **Water rule learned:** a brook needs at least 3 cells (12 studs) of width and a full empty cell of depth, or the ground swallows it. Fords are 2.5 studs deep, not 1.3. Run `meadow-chunks/fords.lua` after `terrain.lua` on every chunk.
- **After terrain changes at an edge, check for floating objects** (58 hedge pieces hung up to 17 studs in the air). Right after Play, Studio may show no ground for some seconds: check heights with rays before worrying.
- **Play check:** all tags right (15 spawns, 1 mini game), 57 monsters alive, no gaps in the walls, walked oak - bridge - ford - camp. Not walked: Oak Stream crossing, arrival through the real portal. Known asset warnings remain (136580978184117, 86932023710946, now also 121982770390088).
- Version 20 was not saved by me; 21 is my half-way save.

## 2026-12-24 (later): chunk 2 on nature kit v3 (Place version 26, saved, not published)
- **Placed:** 910 pieces, 354,182 triangles by the kit's manifest, in `Map.Dressing.C2_Nature`: Tree 109, Boulders 41, Rock faces 39, Backdrop 25, Bush 164, Plant 532. All cloned from `ServerStorage.NatureKit`. `Map.Slice.Nature` (507) is untouched.
- **Parked:** 355 pieces in `ServerStorage.H_Chunk2Parked` (now 440), attribute `H_From` = old parent. C2_Interim 211 and South_Hedge_C2 45 as asked. **My own call, beyond those two folders:** the old west hedge plants at z -20..420 (Crest 23, West_Hedge_Fill 56, West_Hedge 20). Earlier notes kept them until chunks 4 and 6; new bushes and rock now stand in front of that wall. To undo, move them back by `H_From`.
- **Slice rock:** 9 of the rock faces stand at the slice's edges (north bank gaps, inner side of the gate bank, top of the wolf bank). 16 terrain cells were removed in front of the viewpoint rock beside the falls (`09-falls-rock-trim.lua`).
- **Checked in Edit:** heights of all pieces except rock faces fit the ground; no colliding new piece inside a spawn radius; rays and sphere sweeps along the planned trails found one oak on the south kite trail, moved to (135, 530), now 4 studs clear at the closest. Arrival, gate, bowl, south wood, brook bank and from above looked at. **Not checked: Play, phone, frame rate.**
- **Files** in `chunk2/`: `place_kit_c2.py` (generator, needs numpy) writes 06, 07, 08 from `kit-place.template.lua`; order 05b, 06, 07, 08, 09. The files give the final layout, but were not re-run as a set: the last fixes (five cliffs shifted, one added, one oak moved) were made by hand in Studio and then written into the generator. Of 916 rows, 6 are skipped because they fall in water. Shots: `chunk2/shots-kit/` (0 is the old look).
- **Lesson:** a minimized Studio window gives plain white captures. Restore the window (it can stay behind the others); nothing is wrong with the lighting.
- **Still rough:** some bare rock behind the thorn hedge at the wolf bank's north end (z about -150) and on the west slope near z 80-110; the daisy hill reads thin from player height; two dark rocks at the lip of the slice's waterfall model, the right one seems to float (slice piece, left alone). Old-style firs behind the south and east edges, the north thorn line and Landslide wait for their chunks.

## START HERE next session (updated 2026-12-24)
The Meadow is saved as **version 26** with chunk 2 in the new kit; nothing of mine is unsaved. **Next: the owner's one test of the whole block** (slice and chunk 2), then fixes from it, then chunk 3. Walk in that test: the Oak Stream crossing at (-174, -89), arrival through the real portal, the stone circle (session I has not tested it), and a look at the frame rate on a phone.

Still open from chunk 2's `STEPS.md`: step 6, `04-game-markers.lua`, only for the well and the springs and only once their models stand there (`stone_circle` is already in; remove its line first, or the script rebuilds it); then `05-chests.lua`, once `WorldChest` is in Assets. Remove the pad `H_DevStart` once the slice is accepted.

**Greenhaven window list:** (1) Nell at the PetStable, `NpcId = "npc_stablekeeper_nell"`; (2) `NoMount` blocks; (3) for C: a part or model tagged `LookMirror` at the Inn mirror (prompt reaches 10 studs), and the QuestArea part with `AreaId = "area_obelisk"` centred on the plaza stone, bottom on the ground (prompt 3 studs above the bottom centre, reaches 16; the server accepts within 12 studs of the part's edge); (4) for E, when the parts exist: Traveller Road with Hale and the caravan, weapon racks at the school halls.
