# Session I: the first mount (PLAN-1.0, 2026-12-23)

Task from the coordinator: zones are 1200-1500 studs across and planned for riding at about 45-50 studs/s.

Status: design plus code (`MountService`, `MountController`), lint only. Nothing has run in Studio and nothing is committed. For players the mount is off until its model exists; Studio gets a block stand-in.

## 1. Getting it
- **Free, never for Robux.** A level-5 quest in Greenhaven (E writes it, `Data/Mounts.UnlockQuest`) gives the mount on turn-in.
  - MountService listens for GameEvents `"QuestComplete"`. A player who finished the quest before MountService existed is granted it on load.
- **Ownership** is one lazy Counters key, `Mount = "<id>"` (no schema bump). `ActivityService`-style dev hook: `MountService:DevGrant(player)`.

## 2. Calling and dismounting
| Device | Call / dismount |
|---|---|
| Keyboard | **V** (free today) |
| Gamepad | **hold D-pad Down** (its tap stays Use Potion). C adds it in InputController as Action `"ToggleMount"` |
| Touch | a **Mount button** above the thumbstick, next to Sprint (C, MobileControls), calling `MountController.Toggle()` |
- **Summon:** 0.8 s standing still, with a small "Calling..." caption and a dust puff. Moving more than 2 studs, being hit or attacking cancels it.
- **Dismount:** instant, the same input. Also automatic in the cases in §3.
- **After a dismount:** a 3 s cooldown before the next summon, so it can't be spammed through checks.
- **The button shows only** when the player owns a mount, this Place allows riding, and the mount model exists (Studio: always).

## 3. Rules
- **Combat:**
  - You can't call it while in combat (`CombatService:IsInCombat`, 3 s since you last dealt or took damage).
  - While mounted, any combat mark dismounts at once: hitting a monster, being hit, or an attack press (the client also dismounts on Attack/Heavy/Skill input for a snappy feel).
  - Any health drop from any source dismounts too.
- **Water:** feet in water dismount you and you can't call it there. The server reads terrain voxels; the client also dismounts on the Swimming state.
- **Cliffs:** a mounted rider can't climb slopes steeper than 40° (`MaxSlopeAngle`), so cliffs stay cliffs. Small ledges keep you mounted. A long fall (falling fast with more than `FallDismount` = 30 studs of open air below) slips you off softly; the game has no fall damage. Water up to `MaxWade` = 2.5 studs deep is waded through; deeper water dismounts.
- **Doors, buildings, caves, small spaces:**
  - Parts tagged **`NoMount`** (H's volumes: the Greenhaven core, building interiors, caves, gates) dismount you on entry with a short line, and you can't call it inside.
  - Calling also needs at least 9 studs of headroom (a raycast up).
- **Town:** riding is allowed by Place in `Data/Mounts.Places`. Greenhaven's busy core is a `NoMount` volume, so the open edges and the roads out still ride.
- **Dungeons:** no riding in the Ruins: MountService isn't in the Dungeon service list, and a teleport always arrives on foot.
- **Small games:** using any ActivityService prompt dismounts first. Bubble Springs don't throw mounted riders.
- **Prompts:** NPCs, shops and Waystones work mounted. A Waystone hop keeps you mounted.
- **Death, respawn, leaving:** the mount is gone.

## 4. Movement and anti-cheat
- **The server owns the top speed.** MountService asks CharacterService (A) to set the server WalkSpeed to `Mounts.Speed` (48) while mounted: `CharacterService:SetMountSpeed(player, speed?)`.
  - The existing speed check (horizontal distance against the peak server WalkSpeed × 1.3 + 6) then covers riding with no special case.
  - Sprint is ignored while mounted, and a root still wins.
  - Without the hook the mount stays off.
- **The client only ever goes slower than that.** MountController steers by calling `Humanoid:Move` after the default controls each frame (RenderStep, Input + 1):
  - **Acceleration:** 0 to full in 1.2 s, slowing to a stop in 0.6 s, as a move-vector scale ≤ 1. It works the same on a thumbstick, keys and a gamepad.
  - **Wider turns at speed:** the heading turns at 540°/s at a walk, falling to 150°/s at full speed.
  - **A jump:** JumpHeight 9 (local).
- **Camera:** pulls back 4 studs (minimum zoom) and widens the FOV by up to 4° with speed, through HitFeel's sprint FOV so hit kicks still work. It returns on dismount.
- **Dust and hooves:** a dust emitter at the hooves with its rate set by speed. A `Hoof` sound (SoundLibrary, C) plays at the stride rate from the mount's `Stride` (studs per step pair).

## 5. The model and its animation
- **The mount model** lives at `ServerStorage.Assets.Mounts.<Model>`:
  - a `Body` MeshPart (PrimaryPart) with the skinned mesh;
  - an `AnimationController` with an `Animator`;
  - the attribute `SaddleHeight` (studs from the ground to the seat).
- **Riding setup:**
  - It is welded under the character's HumanoidRootPart: massless, no collision, query or touch.
  - The humanoid's HipHeight rises by `SaddleHeight`, so the player sits on top.
  - The player keeps one fixed body; the riding pose is B animation's (CharacterAnimator reads the character attribute `Mounted`).
- **Bones: the wolf's 22,** so the gait clips and the exporter are shared:
  - Root, Hips, Spine, Chest, Neck, Head, Jaw, Tail1-3;
  - per side: UpperArm, LowerArm, FrontPaw, Thigh, Shin, HindPaw;
  - plus one non-deforming `Saddle` bone on Spine for the seat.
  - Horns or antlers are rigid on Head.
- **The gait** (Idle, Walk, Run, Jump) is played on every client from the root's measured speed, as MonsterAnimator's rigged path does for wolves (Option B: Bone.Transform from data). It is B animation's hook; until it exists the mount glides.
- **Studio only:** without the model, a block stand-in (body, four legs, head) is built, so riding can be tuned before the art exists.

## 6. The animal: three ideas (the coordinator picks one for 3D)
1. **Woolhorn** (my pick).
   - A pony-sized, sturdy ram with big curled horns and a shaggy cream fleece over a moss-green saddle blanket.
   - Silhouette: a round, woolly body and the spiral horns. It reads at any distance.
   - Hooves, so the hoof sounds fit. It ties into the Meadow's sheep and the Lost Lamb.
   - Friendly: a broad face and a calm eye.
2. **Hearthhound.**
   - A big, friendly sheepdog the size of a pony, with floppy ears, a plumed tail and a shaggy coat.
   - It is the closest to the wolf rig, so it is the cheapest to animate.
   - Soft paws, not hooves, and it may read as "a wolf you ride" from far away.
3. **Barrow Stag.**
   - A stocky, short-legged stag like a forest pony, with short, broad antlers and a thick mane.
   - Silhouette: the antlers. Hooves.
   - Watch the antlers against low branches; they need a small collision-free cap.

## 7. Shared patches (coordinator)
1. **New file `src/shared/Data/Mounts.luau`.** The full text is in §8; it is mine to own.
2. **`Net/Definitions`:** `MountToggle = { Direction = "ToServer", Rate = 4, Validate = function(on) return type(on) == "boolean" end },` after `Sprint`.
3. **`PlaceConfig`:**
   - `"MountService"` in the Hub list after QuestService (it grants the mount there) and in the Zone list after ActivityService;
   - `MountService = true` in OPTIONAL;
   - not in Dungeon.
4. **`ClientBootstrap`:** `"MountController"` after ActivityController, and `MountController = true` in OPTIONAL.
5. **CONTRACTS:** a short section (Net, the attributes `Mounted` and `MountId`, the Counters key `Mount`, the tag `NoMount`, the hooks).

## 8. `Data/Mounts.luau` (proposed text)
```lua
-- The first mount (session I; docs/dev-notes/sessions/I-mount.md). Free through UnlockQuest, never for Robux.
local Mounts = {
	UnlockQuest = "q_first_mount", -- E's level-5 quest in Greenhaven; turning it in gives Default
	Default = "woolhorn",
	Places = { Greenhaven = true, MeadowFields = true, WhisperingForest = true, IronHills = true },
	NoMountTag = "NoMount", -- volumes where riding stops (town core, interiors, caves)
	Speed = 48, -- server WalkSpeed while mounted (studs/s)
	Accel = 1.2, -- s from a stop to full speed
	Decel = 0.6, -- s from full speed to a stop
	TurnSlow = 540, -- degrees/s at a walk
	TurnFast = 150, -- degrees/s at full speed
	JumpHeight = 9,
	MaxSlope = 40, -- degrees
	SummonTime = 0.8,
	Cooldown = 3, -- s after a dismount
	MinCeiling = 9, -- studs of headroom to call it
	MaxWade = 2.5, -- studs of water a rider wades through (Meadow's stream is 1.3); deeper dismounts
	FallDismount = 30, -- studs of open air below a falling rider before they slip off (small ledges stay mounted)
	NoMountFolder = "NoMount", -- workspace.Map.NoMount: H's blocks (tagged or not)
	CameraZoom = 4, -- studs the camera pulls back
	FovAtSpeed = 4, -- degrees at full speed
	Kinds = {
		woolhorn = { Name = "Woolhorn", Model = "Woolhorn", SaddleHeight = 2.6, Stride = 9 },
	},
}

return Mounts
```

## 9. Hooks asked
- **A (CharacterService):** `SetMountSpeed(player, speed?)`. While set, it is the server WalkSpeed in place of walk and sprint; a root still wins, and nil clears it.
- **B animation (`local_c043b0bd-…`):**
  - the wolf bone layout plus `Saddle` for the mount;
  - a mount clip set (Idle, Walk, Run, Jump) on the shared exporter;
  - MonsterAnimator (or a sibling) animating any Visual with the attribute `Rig = "mount"` from root speed;
  - a rider pose in CharacterAnimator while the character attribute `Mounted` is set.
- **C:**
  - InputController: hold D-pad Down fires Action `"ToggleMount"`;
  - MobileControls: a Mount button (shown when the player attribute `MountReady` is true) calling `MountController.Toggle()`;
  - SprintController: skip its FOV and dust while `Mounted`;
  - SoundLibrary: `Hoof` and `MountCall`.
- **E:** the level-5 quest `q_first_mount` (the Greenhaven stable keeper), turned in at the stable.
- **H:** `NoMount` volumes for the town core, interiors, caves and the Ruins gate.

## 10. Model brief: the Woolhorn (approved by the coordinator, 2026-12-23)
Our own creature for Greenhaven: a pony-sized, sturdy, friendly ram. It is ridden by the one fixed hero body (5.7 studs tall). It is made in Blender and imported as one skinned rig.

**Size (studs, with the hero at 5.7):**
| Part | Size |
|---|---|
| Length, nose to tail | about 5.0 |
| Shoulder height | about 3.2 |
| Seat height (the `Saddle` bone and the model attribute `SaddleHeight`) | **2.6**; the rider's hips sit here and their feet hang about 0.4 above the ground |
| Body width, fleece included | about 2.3; legs far enough apart that the rider's legs straddle without clipping |
| Head top with horns | about 4.2; the rider's eye line (about 2.6 + 2.4) stays well above the horns, so the view forward is clear |
| Whole thing with rider | under about 7.5 tall, so it fits the 9-stud headroom rule |

**Silhouette:** it must read at 100+ studs.
- **Body:** a round, woolly barrel.
- **Legs:** short and sturdy, with fleece "trousers" down to dark lower legs.
- **Neck and head:** a short, thick neck, the head carried low and forward. A broad, calm face with a slight smile at the muzzle.
- **Ears:** soft and floppy, pointing sideways.
- **Tail:** a short stub on three short tail bones.
- **Horns:** **full spirals close to the head**, about 1.5 turns each side, curling back, down and forward around the ear. They stay within about 0.4 of the head's width on each side. **Never crescents**, never sweeping out. They are rigid on Head, with ridged rings along the curl.
- **Hooves** (they fit the hoof sounds), dark, cloven.

**Colours** (stylized heroic: clean big shapes, soft gradients, no grunge):
| Part | Colour |
|---|---|
| Fleece | warm cream #ECE4D2, with a faint shadow tint in the curls |
| Face, ears, lower legs | warm grey-brown #6E5A48 |
| Horns | ivory #DCCFB2 at the root, warming to #A8957A at the tips |
| Hooves | #3B2F27 |
| Eyes | calm, dark amber, friendly |
| Tack | a moss-green saddle blanket #5E7A3A with cream trim; a simple leather saddle #7A4E2C; brass #B48A3C buckles |
| Blanket pattern | the Greenhaven crest or a plain stitched border. **No religious symbols**, no crosses |

**Rig: the wolf's 22 bones** (names identical, so B animation's exporter and gait clips are shared):
- Root (non-deforming, at the origin on the ground);
- Hips, Spine, Chest, Neck, Head, Jaw, Tail1-3;
- per side: UpperArm, LowerArm, FrontPaw, Thigh, Shin, HindPaw. FrontPaw and HindPaw are the hooves; the names are kept.
- **Plus `Saddle`:** non-deforming, parented to Spine, at the seat, 2.6 above the ground at rest.
- Horns and ears are weighted to Head; the ears may get a little Head-only wobble later.
- Limits: frozen transforms (scale 1, rotation 0); at most 4 influences per vertex; no unweighted vertices.

**Meshes and budget:**
- **LOD0:** about 6K triangles for the body, fleece and horns (the fleece as sculpted curl clumps, not cards).
- **Tack:** a separate skinned mesh on the same skeleton, about 1K triangles, so colour variants can swap only the tack or tint the fleece.
- **LOD1:** about 2K triangles in all, used beyond about 40 studs (weights transfer by position, as on the wolf). Horn spirals stay readable at LOD1: keep their silhouette and drop the ring detail.
- **Textures:** one 1024 colour map per mesh (fleece/body and tack) plus a normal map. The fleece's colour region sits in its own UV island, so later variants recolour it (black-faced, brown fleece, snowy Iron Hills coat) without new geometry.

**Roblox setup** (my code expects this):
- Folder `ServerStorage.Assets.Mounts.Woolhorn`: a Model with PrimaryPart `Body` (the skinned MeshPart), the tack MeshPart, an `AnimationController` with an `Animator`, and the attribute `SaddleHeight = 2.6`.
- The pivot is bottom-centre on the ground, facing -Z.
- No collision is needed; the code makes every part massless, with no collide, query or touch.
- **Clips** (B animation, Option B data): Idle, Walk, Run (a canter at about 48 studs/s), Jump. `Stride` in Data/Mounts (9 studs per step pair at a run) should match the Run clip's ground speed.

## 11. Status and review (2026-12-23, end of night)
**Landed (lint only; nothing run in Studio; nothing committed):**
- New files: `MountService`, `MountController`, `Data/Mounts`.
- Shared patches, applied with the coordinator's OK: Net `MountToggle`; PlaceConfig Hub and Zone lists plus OPTIONAL; ClientBootstrap ORDER plus OPTIONAL; a CONTRACTS section.
- ActivityService prompts dismount the rider first; the Bubble Springs pads ignore riders.
- Hooks are in from A (`SetMountSpeed`), C (D-pad Down hold, the Mount button, Sprint standing aside, `Hoof` and `MountCall` sounds) and E (`q_first_mount`, Nell at the PetStable).
- Still to come: B animation (gait, clips, rider pose), H (NoMount blocks and Nell's NPC part), and the Woolhorn model (brief in §10).

**Off for players:** `MountReady` needs the model at `ServerStorage.Assets.Mounts.Woolhorn`. Without it only Studio gets the block stand-in. Granting still works: a quest completed now stores the mount, and the line says it "will be ready to ride soon".

**Independent review: 13 findings. Fixed:**
1. The mount floated by SaddleHeight. Now an explicit `Weld` with C0/C1 offsets puts its feet on the ground under the raised root.
2. Overlapping zoom nudges could leave the player's zoom limit stuck. The base is now saved once, with a token-guarded restore.
4. The dust attachment was placed before it had a parent, so it ended up far away. Now it is parented first.
5. The `MarkTeleport` on dismount removed the speed-check grace. Removed.
6. The server missed deep water when the root itself was under water. Added a terrain voxel check at the root.
7. Other riders' dust and hooves keyed off FloorMaterial, which isn't computed on this client. Now judged by vertical speed.
8. Dismounting while rooted could restore the jump. Now only our own JumpHeight and MaxSlope are put back.
9. A gear change clamping Health no longer dismounts. A HipHeight reset (a look change) re-applies the seat.
10. Removed the FOV ease loop that fought SprintController.
11. Dodge and BlockStart also dismount on the client.
12. Fixed the Granted line, and this doc's falls text.
13. Rigged models: parts already joined anywhere in the model are no longer re-welded.

**Open, needs someone else:**
- **B (combat), CombatService `_OnAction` (finding 3):** while a player is mounted, call `registry.MountService:Dismount(player)` (it exists; guard with `type(... ) == "function"`) before handling any action. ActivityService does the same. Without it, a modified client can use Smoke or a first attack while riding at 48. Legit clients already send the dismount on the same press. Needed before live riding, not urgent.
- **C, low:** SoundController's per-name `REPEAT_GAP` (0.04 s) can swallow hoof steps when two or more riders are close. Optionally exempt `Hoof`, or allow a per-sound gap.
- **B animation, low:** in first person, Roblox's TransparencyController hides your own mount. Fine for now, but worth a look if a first-person riding view is ever wanted.
- **Not handled:** a Bow or Staff charge start isn't an Action, so its slow applies while mounted until the release (Heavy) dismounts. B's `_OnAction` fix makes the server side safe.

**Play checklist (comes with Meadow chunk 2):**
- `MountService:DevGrant(player)`, then V: the stand-in appears with its feet on the ground and the rider on top.
- Ride the stream at (-170, -91) and stay mounted; enter deep water and get dismounted.
- Hit a wolf and get dismounted; get hit and get dismounted. Healing doesn't dismount; bumping a wall doesn't.
- No SpeedFlags while riding at 48, and none after dismounting.
- On a phone, the touch button and thumbstick steering, with the wider turn at speed.
- The D-pad Down hold on a gamepad.
- Respawn while mounted: you come back on foot, the zoom limits are normal, and V works again after the 3 s cooldown.
