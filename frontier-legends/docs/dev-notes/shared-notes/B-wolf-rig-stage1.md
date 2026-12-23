# B: Wolf rig, Stage 1 (2026-12-23), offline part

Everything here was done in Blender 5.3.1 headless. Studio was not opened: nothing uploaded, no credits used,
nothing committed.

## Files (all new)
- `frontier-legends/tools/blender/wolf_rig.py`: builds the 22-bone skeleton on `models/wolf.glb` and skins it.
- `frontier-legends/tools/blender/wolf_anim.py`: the six clips, plus render, video, blend and FBX export modes.
  Run from the repo root: `blender --background --factory-startup --python frontier-legends/tools/blender/wolf_anim.py -- <deform|sheets|video|blend|export> <out_dir> [Clip,Clip]`
- `models/wolf-rig/renders/`:
  - `sheet_<Clip>.png`: 8 frames per clip, in the 3/4 view.
  - `wolf_<clip>_*.mp4`: 30 fps clips. Loops repeat 3 times; one-shots hold for 0.5 s.
  - `deform_*.png`: deformation tests (rest, stride, head/jaw/tail, crouch, jaw).
- `models/wolf-rig/wolf_animated.blend`: the rig and the six actions (`Wolf_Idle`, ...), to open in Blender.
- `models/wolf-rig/export/`: `wolf_rigged.fbx` (the mesh in rest pose with the skeleton and embedded textures) and
  `wolf_anim_<clip>.fbx` (one per clip, since Roblox takes one track per file). Root bone at 0,0,0, ground at 0,
  transforms applied. A re-import was checked in Blender: 22 bones, 21 deform groups, Root at the origin.

## Rig
- 22 bones:
  - Root (non-deforming, on the ground);
  - Hips, Spine, Chest, Neck, Head, Jaw;
  - Tail1-3;
  - per side: UpperArm, LowerArm, FrontPaw, Thigh, Shin, HindPaw.
- Weights are computed (not Blender's heat weights, which fail on this mesh). They use inverse distance to each bone
  segment with region rules:
  - legs never cross the midline;
  - the tail only takes the tail and rump;
  - the jaw takes only the lower jaw (below the lip line, above the throat).
  - At most 4 influences per vertex (the Roblox limit), normalized, and no vertex is left unweighted.
  - Split vertices at the same spot get the same weights, so the seams don't open.
- Ground contact is enforced when keying: after each pose the Root is raised by however far the deformed mesh sinks
  below the ground. Measured: idle, walk and hit within 0.002, and the worst anywhere is 0.03 between keys (wolf
  length 1.83).

## Clips (30 fps)
| Clip | Frames | Notes |
|---|---|---|
| Idle | 60, loop | Breathing, a slow head turn, ear/tail sway, weight shift |
| Walk | 30, loop | Diagonal pairs, 60 % stance |
| Run | 16, loop | Rotary gallop, spine flex, tail streams back |
| Bite | 34 | Crouch and coil 0-15, lunge with the jaw wide 15-17, **snap at frame 18 = 0.60 s = wild_wolf Attack.WindUp**, recovers by 34. The snap is the impact event |
| Hit | 12 | Flinch back and sideways, head jerk, settles |
| Death | 40 | Stagger, the legs buckle, rolls onto its right side (belly to the camera), settles, holds from 33 |

## Mesh problems (Rodin wolf.glb)
1. **Triangle soup:** 10,000 tris, 3,920 separate islands, many non-manifold edges. The fur is separate shingle
   cards. It bends acceptably only because the weights depend on position, not connectivity, so the cards move with
   the body. A cleaner retopo would bend better; it isn't needed for the benchmark.
2. **Sealed mouth:** there is no inner mouth, teeth or tongue. The jaw opens to a dark slit, visible up close but
   weak at game distance.
   - Fix: model a small mouth interior (dark gums, teeth, tongue) in Blender and weight it to Jaw and Head.
   - It costs no credits and takes about an hour. Worth doing before the owner judges the bite up close.
3. **Tail root:** at extreme tail angles (Tail1 above about 25 degrees) a fur sheet stretches at the rump. The clips
   stay below that.
4. **Triangle count:** 10K tris each means 200K for 20 wolves, a lot for a phone. Suggest a 3-4K tri copy for wolves
   beyond about 40 studs. The same weights transfer by position.
5. **The veteran is a different Rodin mesh** (`wolf-veteran.glb`: 18,765 verts, 10 % taller). The bone positions
   need refitting (about an hour); the weight code and the clips are reused. frost_wolf and ravine_stalker borrow
   the wild_wolf asset, so they get the rig for free.

## How it plays in Roblox: two options

**What the docs say (current pages, checked by a subagent on 2026-12-23):**
- Skinned meshes come only from FBX or glTF.
- At most 4 influences per vertex and 20K tris per mesh.
- The root bone sits at the origin with no influences; bones are frozen (scale 1, rotation 0).
- One animation per imported file.
- A non-humanoid needs AnimationController + Animator.
- `Bone.Transform` exists and is not replicated.
- Run NPC animation on the client, and spawn NPCs only near players.
- The docs say nothing about bone count limits or phone numbers, nor whether driving `Bone.Transform` every frame
  from a LocalScript is supported. It is widely done in the community, but **not proven in this project**.

### Option A: uploaded Animation assets
- Import the six `wolf_anim_*.fbx` in the Animation Editor; the owner publishes each one, so 6 uploads per monster
  type (about 12 with the veteran).
- The client loads the tracks on the AnimationController's Animator and plays them; Roblox does the blending and
  throttling in C++.
- Pros: cheapest per bone at runtime (native code); standard; KeyframeMarkers carry the impact event.
- Cons:
  - every tweak is a re-upload by the owner;
  - asset permissions to manage;
  - speed matching only through AdjustSpeed;
  - it can't layer procedural touches (head turned toward the target) without also writing Bone.Transform.

### Option B: pose Bones from code, as CharacterAnimator does joints (recommended)
- A tools/blender exporter turns the Blender actions into a Luau data module. It holds per-bone rotation keys
  relative to the rest pose, in model space, and the Root's translation.
- Each frame, MonsterAnimator sets `bone.Transform` from the sampled clip.
- Rotations are rebuilt in model space against `bone.WorldCFrame` at rest, so the importer's choice of bone axes
  doesn't matter.
- Pros:
  - **no animation uploads**: only the rigged mesh is uploaded once (needed in both options);
  - a tweak means re-running the exporter and Rojo syncs it;
  - the timing comes from the data (the bite is scaled so frame 18 lands on Attack.WindUp, the same way the sword
    lands on HitDelay);
  - the gait speed follows the measured speed;
  - procedural extras (looking at the target, the hit direction) layer in easily;
  - client-only, like MonsterAnimator today.
- Cons: the per-bone cost is in Luau, so it needs LOD.
- Size of the data module: about 200 frames x 22 bones, about 60 KB of source at 15 key/s. Fine.

**Phone cost for about 20 wolves: a GUESS, nothing measured.**
- Option B per wolf per frame: 22 bones x (2 key lookups + a CFrame lerp + a crossfade lerp + a multiply + a property
  write). Guessed at 2-4 us per bone on a mid phone, so about 45-90 us per wolf.
- All 20 at full rate would be about 1-2 ms per frame, out of the 33 ms of a 30 fps frame.
- With LOD (full rate within 40 studs, 15 Hz up to 120/80/50 studs by VfxQuality, frozen beyond, released past 150 as
  today), a pack fight with 6 near and 14 mid would be about 0.3-0.8 ms.
- Option A would be lower on the Lua side, but the skinning cost is the same.
- **The bigger phone cost is likely the mesh:** 20 x 10K tris, with 17.6K skinned verts each. Hence the low-poly
  copy in mesh problem 4.
- Numbers to take in Studio: the MicroProfiler with 20 wolves, then a phone in the Meadow benchmark.

**Recommendation:** Option B, with A as the fallback.
- The first Studio step is a 30-minute spike:
  - import `wolf_rigged.fbx` locally in Studio (no publishing);
  - drive one bone from a LocalScript in Play;
  - check that the mesh follows and that the Visual still scales with Model:ScaleTo (VisualScale 1.25);
  - time 20 wolves.
- If Bone.Transform from the client doesn't deform the mesh, or costs too much, switch to A. The FBX files for A
  already exist.

**Verified here:**
- the rig and skin;
- the clips and ground contact (measured);
- the FBX round trip in Blender;
- the doc limits listed above.

**Not verified:**
- the Roblox importer keeping the skin on this triangle soup;
- per-frame Bone.Transform from a LocalScript;
- ScaleTo on bones;
- any cost number;
- whether an Open Cloud mesh upload keeps the skin (the 3D Importer in Studio is the safe route);
- how SurfaceAppearance looks on the skinned mesh.

## MonsterAnimator: switching between rigged and static monsters (design only, no code yet)
- **Detection, once per Visual** (MonsterAnimator already re-captures when the Visual is swapped, e.g. for the
  veteran):
  - the rigged path needs the asset to carry the attribute `Rig = "wolf"`, a clip set registered under that name,
    and a `Bone` named Root under the Visual's MeshPart;
  - otherwise the static path, **unchanged**.
  - The check sits only in `capture()`; `gaitPose`, `place` and the Telegraph matching stay as they are for static
    monsters.
- **Rigged path:**
  - keeps the whole-body placement (the Visual follows the root with smooth turning) but drops the fake bob, pitch,
    roll and lunge offsets, since the clips carry them;
  - Idle / Walk / Run are chosen by measured flat speed, with crossfades of about 0.2 s; the playback rate =
    speed / the clip's authored ground speed, so the paws don't slide;
  - on Telegraph, play Bite time-scaled so the snap lands on the telegraph duration (= WindUp);
  - on the Hit effect, layer Hit additively;
  - LOD by distance as above.
- **Death needs no server change:** MonsterService already removes the monster and leaves a `Corpse` clone of the
  Visual (with its bones) under the carcass part (`CarcassModel = true`).
  - When that corpse appears, the client plays Death on it and holds the last frame.
  - A corpse first seen from far away (streaming, a late join) jumps straight to the held last frame.
  - The loot or skin prompt stays on the server's carcass part.
- **Rollout:** wild_wolf first; frost_wolf and ravine_stalker follow automatically (same asset). Boar, goat, spider,
  rabbit and slime stay static until each is rigged.

## Needs a yes from the coordinator or owner before the next step
1. New source files:
   - `src/client/MonsterRigs/Wolf.luau` (the generated clip data);
   - the exporter `tools/blender/export_clips.py`;
   - the MonsterAnimator rigged branch.
2. Owner: import `wolf_rigged.fbx` in Studio (3D Importer) and publish the mesh once; this one upload is needed in
   both options. Then wire it as the wild_wolf asset (whoever owns Assets).
3. Optional: the mouth interior (mesh problem 2) and the low-poly LOD (mesh problem 4), both in Blender, with no
   credits.

---

# Follow-up (2026-12-23, second pass): mouth, bigger bite, low-poly copy, rigged path, death, veteran

## Mouth (tools/blender/wolf_mouth.py)
- **The lips are now cut along the seam.** Before, opening the jaw only stretched the skin, because triangles
  spanned the seam.
  - Each face goes to the upper or the lower side by its centre, and the seam edges are split.
  - The lip vertices ahead of y -0.74 are pinned to Head or Jaw at full weight. The corners stay blended, so they
    stretch like skin.
- **A mouth is built inside the muzzle** (285 vertices, about 400 triangles):
  - roof and upper teeth on Head; floor, tongue and lower teeth on Jaw;
  - the cheek and throat walls stretch between the two;
  - 22 teeth, including upper and lower canines.
- **No new material or texture.** Each part uses one uniform patch of the wolf's own colour map, found automatically:
  near-black for the mouth, cream for the teeth, red-brown for the tongue.
  - It also works on the veteran's texture.
  - With G's brighter v2 ColorMap the same UVs give slightly brighter teeth, which is fine.
- With the jaw shut, the head renders exactly as before; nothing pokes through.

## Bite (wolf_anim.py clip_bite)
- 0-6: crouch, with the lips drawn back so the teeth show.
- 11: deep crouch, about 0.12 lower, head low, tail down.
- 15: last coil. 16: push-off.
- 17: long lunge, with the Root 0.40 forward (was 0.15) and the jaw open 40 degrees (was 26).
- **18: snap = 0.60 s = Attack.WindUp (unchanged).** Held to 22, back to rest by 34.
- The lunge keys are snapped to the ground, so the hind paws stay planted: a pounce, not a leap.
- Ground contact over the clip is within 0.016.

## Low-poly copy (wolf_rig.build_lod)
- 3,493 triangles and 1,795 vertices (full mesh: 10.4K triangles, 17.9K vertices).
- Made by welding the vertex soup, then collapse decimation. The Jaw side is welded separately, so the mouth still
  opens.
- Weights come through the decimation, limited to 4 per vertex and normalised. Same bones, UVs and texture.
- Compare: `models/wolf-rig/renders/lod_compare.png` (top row full, bottom row low-poly).
- Export: `models/wolf-rig/export/wolf_rigged_lod.fbx`.

## Rigged path in MonsterAnimator (code done, NOT run in Studio)
- **New data file:** `src/client/MonsterRigs/Wolf.luau` (85 KB), generated by `wolf_anim.py -- clips <path>`.
  - Per clip and frame: each bone's rotation away from rest, in model space.
  - Also: the Root's move, the ground speed of walk (0.71) and run (2.64) in Blender units per second, and the bite's
    impact frame.
- **The switch, made once per Visual** in `capture()`:
  - the Visual needs the attribute `Rig = "Wolf"`, a Bone named `Root` on a part, and a clip module;
  - otherwise `state.Rig = nil`, and the code path is exactly today's.
- **What a rigged monster gets:**
  - The same placement and smooth turning, plus the lean into turns. No fake bob, sway or lunge.
  - Idle, walk or run by measured speed, with a 0.2 s crossfade and the step phase kept between walk and run.
    Playback rate = speed / ground speed, clamped to 0.6-1.9.
  - Bite on the melee Telegraph, at rate = Impact / telegraph duration, so the snap lands at the strike.
  - Hit layered on top on Effect "Hit" (`payload.Target`).
  - Death actor on "MonsterDied" (see below).
- **Distance levels:**
  - posed every frame within 60/45/30 studs (VfxQuality High/Med/Low), then 15 poses a second up to 150;
  - past 150, rest pose and the static placement, as today;
  - the low-poly copy (a MeshPart with `RigLod = true`) shows past 70/50/35 studs.
- **Axes and scale are worked out at runtime** from the bones' rest positions (Head - Root, and the shoulders). This
  doesn't depend on how the importer orients bones.
  - Checked offline in Blender: a fake import (Y up, studs, random axes on every bone) run through the same maths on
    the real data file matches Blender's pose to within 0.0006 studs.
  - Still to confirm in Studio: Roblox applies `Bone.Transform` after `Bone.CFrame` (taken from the docs).
- Selene: 0 errors, 0 warnings. There is no Luau type checker on this machine.

## Death: how it plays and hands over (implemented client-side, no server change)
1. The server fires MonsterDied first, then makes the carcass, then unparents the model.
   - On MonsterDied, MonsterAnimator clones the live Visual (with its current pose) into `workspace.MonsterDeathActors`
     (client-only, anchored, no collision, joints removed).
   - It plays Death on the clone (1.33 s), blending 0.1 s from the last live pose. The model's state is kept for 1 s
     after it leaves, so this works whichever arrives first.
2. When the server's carcass arrives in `Runtime.Carcasses` (same MonsterId, within 4 studs):
   - its `Corpse` is hidden on this client and the actor is the body;
   - when the carcass goes (skinned, or expired), the actor fades out in 0.5 s;
   - with no carcass (no fighters, or not skinnable), the actor lies there for 2.5 s, then fades.
3. A Corpse seen without an actor (it streamed in, or the player arrived late):
   - it is stood back up on the carcass block (the server laid it on its side);
   - then it gets the Death clip's last frame, once.
4. Not handled: the darkened carcass tint. The actor isn't darkened, so the body keeps its living colours while it
   lies there. It can be added later.
5. **DeathBurst (C):** a one-line change was proposed to C. ghost() should keep `Bone` children in its copies;
   today it deletes them, so a rigged wolf's flash would show the standing bind pose.
   - Sent to C at about 21:20, no answer yet.
   - Flecks and sparks need nothing. DeathBurst runs first on MonsterDied (bootstrap order).

## Slash re-trigger (C's finding): fixed in CharacterAnimator only
- `PlaySwing` now ignores Heavy or Skill calls with combo > 1. These are extra strikes of the same swing, so the clip
  keeps running.
- The arc delay for those hits was already right: the server lands hit k at HitDelay + (k-1)*HitInterval, and the
  hook calls Slash at (k-1)*interval and waits ImpactDelay = HitDelay.
- No EffectsController change is needed; C has been told.

## Veteran wolf (WOLF_PROFILE=wolf_veteran)
- The veteran is mapped onto the standard wolf (`tools/blender/wolf_warp.py`). It uses the midline profile and the
  nose, head-top, paw and tail landmarks.
- The weight rules, the lip cut and the mouth are all defined once on wolf.glb; the bones are placed at the mapped
  positions.
  - Its ground is -0.609; it is 10 % taller with a slightly shorter head.
- Renders: `models/wolf-rig/veteran/` (deform tests, Bite/Walk/Death sheets).
- Export: `models/wolf-rig/veteran/export/`.
- It uses the same `Rig = "Wolf"` clip data. The deltas are in model space and the scale comes from its own bones.
- **The veteran's mesh has the same "tail fur between the hocks" problem the wolf had.** Both are fixed by the new
  `in_tail_skirt` rule (tail only), and the chest and belly underside on the midline follow the body.
  - Measured stretch: faces stretched over 1.8x in a wide stride went 236 -> 149 (wolf) and 284 -> 207 (veteran).
  - The rest are small faces on the underside.

## For whoever wires the asset (needs the owner)
- Import `models/wolf-rig/export/wolf_rigged.fbx` with the 3D Importer (and the veteran's).
- Optionally add `wolf_rigged_lod.fbx` as a second MeshPart with `RigLod = true`, in the same Visual.
- Set `Rig = "Wolf"` on the Visual model. Keep the Visual's pivot at the feet, as now.
- A Visual without `Rig` stays static, so this can be tried on one wolf asset first.

---

# Studio tests (2026-12-23, Greenhaven e5545f4d, Play only; nothing saved, nothing left in the Place)

## Bone route: WORKS (verdict)
- **Import:** `wolf_rigged.fbx` uploaded through Open Cloud as Model **81035831782116** (moderation Approved). The
  3D Importer produces:
  - one invisible `RootPart` that holds all 22 Bones (names with dots are kept);
  - `WolfMesh` and `WolfMesh_LOD`, both skinned to that one skeleton, joined to RootPart by Motor6D;
  - SurfaceAppearances, with the textures coming along;
  - an AnimationController and an InitialPoses folder (both unneeded).
  - MonsterAnimator was generalised for this layout: one shared skeleton, and LOD meshes found by `RigLod = true` or
    a `_LOD` name suffix.
- **Bone.Transform order:** confirmed. A child bone's world pose = parent × CFrame × Transform. `WorldCFrame` leaves
  out the bone's own Transform (`TransformedWorldCFrame` includes it).
- **ScaleTo:** scales the bone offsets and keeps Transform. MonsterService's level scale × VisualScale 1.25 (×1.354 at
  L4) gave correct bone heights on the live wolf.
- **Live wolves (Play, wolf asset swapped on the server for the session only):**
  - **Posing:** 22 bones posed every frame up close, with the full mesh shown and the LOD hidden. At 159 studs (beyond
    150) the wolf rests and the LOD mesh shows.
  - **Bite:** plays on every melee Telegraph, matched by `payload.Source`. The jaw peaks at 38-40 degrees 0.57-0.58 s
    after the Telegraph (WindUp 0.6) and the body lunges about 1 stud.
  - **Death:** the death actor plays from the live pose, with HitFlash, and holds lying down from 1.0-1.1 s. It hides
    the server's Corpse and goes when the carcass goes. The Skin prompt was enabled throughout.
- **Cost (desktop Studio, High tier):**
  - 1 wolf: **0.10 ms a frame** (58 FPS).
  - 21 wolves within ~70 studs, all posed every frame: **2.8 ms a frame = 0.13 ms per wolf**. That was at 21 FPS while
    the Mac was swapping, so the true cost is probably lower.
  - Phone estimate (guessed, not measured): 3-4× that. A typical pack of 3-5 near plus the rest at the far rate costs
    about 2-5 ms. 20 wolves all within 30 studs on a phone would be about 8 ms.
  - The far rate is now per tier (High 15 / Med 12 / Low 10 poses a second).
  - `MonsterAnimator:RigStats()` gives the numbers, from the real code path.

## Bugs found in Studio and fixed
1. **MonsterDied is an UnreliableRemoteEvent** and lands after the model has gone. The state was already released
   (Active false), so no actor played. Now the death checks camera distance instead of Active; DeathDelay does the same.
2. **The carcass usually arrives before MonsterDied.** The Corpse was posed as a late corpse and a second body appeared
   on top for about 4.7 s. Now a new actor claims a carcass that is already there (hides the Corpse). Measured: carcass
   1.71 s, actor 1.78 s, Corpse hidden from then.
3. **`payload.MonsterId` is the kind ("wild_wolf"), not a unique id.** The fallback match is now the nearest recent
   wolf of that kind within 4 studs.
4. **The importer layout** (see above).

## Sword swing test (standard block R15 with AnimationConstraint joints; 15 joints, no Motor6D)
- The real path was driven through `CombatController:_attack()` / `_heavy()` from a temporary LocalScript. Simulated
  mouse input never reached the game.
- **The combo advances:** step 1 is a diagonal from high right to low left, step 2 a level backhand left to right,
  step 3 a forehand right to left. No two arcs cross into an X. Only step 1 starts on a combo restart.
- **Blade angle:** the sword grip in CharacterService puts the blade along the hand's (0.38, 0.64, -0.66), not -Z, so
  every swing held the blade 45 degrees high.
  - Every sword RightWrist X moved by -45 degrees. At impact the blade is now level (pitch 1-10 degrees) and its
    midpoint runs at the arc's height (y 0.4-0.9 against the arcs' 0.4-0.5).
- **Impact yaw:** set so the blade crosses the front centre at the impact. Attack2 RightShoulder Y -5 -> 25 and
  Attack3 0 -> 20; now yaw 6 and -2 degrees, and attack 1 is centred.
- **Frame rate:** 4-58 FPS while the Mac was swapping, so timing was checked from samples and the poses statically.
  There is no video; one still of the Attack2 impact pose was taken.
- **For C:** the Sword Heavy is a Shield Bash, but EffectsController draws a 150-degree sword arc for it. It needs a
  shield-shove effect instead.
- **For A:** the 0.38 sideways cant of the grip tips the blade about 22 degrees outward.

## The importer output and how the test wired it (for whoever wires the real asset)
- In the test, the import was resized to the wild_wolf asset's size **by hand** (part sizes, part positions, bone
  offsets, Motor6D C0/C1 ×2.259), so the scale factor stays 1. Do not use ScaleTo for this: MonsterService's own
  ScaleTo would then set an absolute scale and undo it.
- Set the pivot at the feet, facing -Z (the import already faces -Z with its feet at the origin).
- Remove InitialPoses and the AnimationController.
- Set `Rig = "Wolf"`. Nothing else is needed: the LOD comes in the same FBX.

---

# Final state, end of 2026-12-23 (session B animation)
- **Sword swing works.** The 3-hit combo and the Heavy were driven through the real CombatController in Play. The
  blade is level at impact, at the arcs' height, and crosses the front centre.
  - The only open point is C's: the Heavy is a Shield Bash but gets a sword arc.
  - Not tuned in Play: feel at a real 60 FPS. The Mac ran Studio at 13-20 FPS.
- **Moving bones from code works**, on live wolves in Play: gait, bite on the wind-up, death actor, carcass handover,
  LOD switch and level scaling.
- **Cost measured:** 0.10-0.13 ms per rigged wolf posed, on desktop Studio. 21 wolves posed every frame took 2.8 ms a
  frame. Phones were not measured; my estimate is 3-4×.
- **The rigged wolf is in the game:** Greenhaven `ServerStorage.Assets.Monsters.wild_wolf` (81035831782116) and
  `wild_wolf_veteran` (129722453434333), Rig = "Wolf". Saved as Greenhaven place v87. The veteran was also checked in
  Play: 22/22 bones posed.
- **Meadow:** it gets the wolves through the Assets package (104853456848585) once the owner runs "Publish to
  Package" from Greenhaven. Do not hand-swap. Until then it keeps the static wolves, which still work (no `Rig`
  attribute means the static path).
- **Clips and stills for the owner:** `models/wolf-rig/renders/studio-2026-12-23/`
  - `sword_combo_heavy_vs_rigged_wolves_side.mp4`: the sword visible, about 10 FPS, the first ~4 s frozen;
  - `..._back.mp4`: about 24 FPS, from behind;
  - `rigged_pack_in_game.jpg` and `rigged_wolf_pounce.jpg`;
  - `sword_side_contact_sheet.jpg`.
  - Both clips were captured on the memory-starved Mac, so they are choppier than the game.
- **Not run / not done:**
  - the sword at full frame rate;
  - phone timing;
  - the Hit and Death preview MP4s;
  - veteran render sheets;
  - the Pounce/Special clips;
  - boss clips;
  - the other three schools;
  - rigs for other monsters;
  - the mount.
  - Console noise (not mine, not chased): `ContentId 112576812530450 ... No asset content representation found`,
    repeated. No part, mesh or texture in the client uses that id.
- **Next:**
  0. FIRST: a clean, smooth clip of the sword combo against a rigged wolf, with the player's camera, at normal speed, in a
     real fight. Tonight's recordings are too choppy to show (the Mac was overheating and short of memory).
  1. The owner runs Publish to Package (Greenhaven Assets), so the Meadow pulls the rigged wolves.
  2. Watch the sword at full FPS on a phone.
  3. Pounce clip.
  4. Then rigs for the next monsters and the other schools, same route.
  5. Mount (I's Woolhorn) after that.
