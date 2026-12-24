# Hero body: model, sizes and joints (L, 2026-12-23)

> **2026-12-24, owner decision:** the custom hero body and the "Hero / Classic" choice are dropped. Everyone uses the blocky body. This file is an archive: do not import the model.

One body for every player (PLAN-1.0 stage 3), made for the spec in `A-armor-patches/HERO-RIG.md`. Blender only: nothing
was uploaded, and nothing has been tried in Studio yet.

| File | What it is |
|---|---|
| `tools/blender/hero_body.py` | Builds, exports and renders everything (command below) |
| `models/hero/hero_body.glb` | The 15 body parts, unjoined, standing on y = 0 |
| `models/hero/hero_body_rigged.glb` | The same meshes named `<Part>_Geo`, on an R15 armature: a second way in |
| `models/hero/hair_02_swept.glb` | Sample hair `Hair` (hair_02, "Swept") |
| `models/hero/outfit_traveller.glb` | Traveller's clothes: one node per R15 part, tinted pieces under it |
| `models/hero/face_01_lines.png`, `face_01_eyes.png` | Face "Steady": lines, and a grey iris layer to tint |
| `models/hero/hero_body.json` | Every number below at 4 decimals: read this rather than typing the tables |
| `concepts/29-hero/*.png` | Renders |

    tools/blender/run_one.sh --background --factory-startup --python tools/blender/hero_body.py -- all 1200
    (views: none | all | front,side,34,back,face,guard,run,bend,compare,phone,bare,skins,hand; then resolution; then folder)

**Triangles:** body 4998, hair 1520, outfit 4026. **Height:** 5.82 studs to the crown, about 6.1 with this hair. The head is
1.28 studs from chin to crown, so the hero is about 4.5 heads tall.

## Rig numbers (Roblox axes: x = the character's right, y up, -z front; studs)

- **HumanoidRootPart:** size 2, 2, 1, centre 0, 3.62, 0. `RootRigAttachment` at 0, -1, 0.
- **HipHeight = 2.62**: the bottom of the HumanoidRootPart is at the Root joint. With the traveller boots on, the soles are
  still at 0, so it doesn't change.
- `Size` is the mesh's bounding box **including the hidden round ends inside the neighbouring part**, so parts overlap and
  the sizes don't add up to the height. `Centre` = MeshPart.Position when the feet stand on y = 0.

| Part | Size | Centre | Tris | LookTint |
|---|---|---|---|---|
| LowerTorso | 1.189, 1.192, 0.682 | 0.000, 2.776, 0.011 | 396 | Legs |
| UpperTorso | 1.447, 1.612, 0.802 | 0.000, 3.655, -0.009 | 540 | Torso |
| Head | 1.216, 1.635, 1.208 | 0.000, 5.003, -0.033 | 910 | Skin |
| RightUpperArm | 0.541, 1.224, 0.540 | 0.806, 3.644, 0.015 | 240 | Arms |
| RightLowerArm | 0.412, 1.034, 0.422 | 0.874, 2.878, 0.029 | 240 | Arms |
| RightHand | 0.380, 0.622, 0.500 | 0.847, 2.289, -0.038 | 320 | Skin |
| RightUpperLeg | 0.579, 1.637, 0.629 | 0.307, 2.074, -0.003 | 240 | Legs |
| RightLowerLeg | 0.408, 1.436, 0.494 | 0.331, 0.933, 0.015 | 240 | Legs |
| RightFoot | 0.452, 0.503, 0.965 | 0.363, 0.253, -0.177 | 296 | Legs |
| LeftUpperArm | 0.541, 1.224, 0.540 | -0.806, 3.644, 0.015 | 240 | Arms |
| LeftLowerArm | 0.412, 1.034, 0.422 | -0.874, 2.878, 0.029 | 240 | Arms |
| LeftHand | 0.380, 0.622, 0.500 | -0.847, 2.289, -0.038 | 320 | Skin |
| LeftUpperLeg | 0.579, 1.637, 0.629 | -0.307, 2.074, -0.003 | 240 | Legs |
| LeftLowerLeg | 0.408, 1.436, 0.494 | -0.331, 0.933, 0.015 | 240 | Legs |
| LeftFoot | 0.452, 0.503, 0.965 | -0.363, 0.253, -0.177 | 296 | Legs |

**Joints.** World = the pivot in the rest pose. C0 = the `...RigAttachment` position in Part0, C1 = the same in Part1.
All rotations are zero, so the rest pose is every joint's Transform = identity.

| Joint | Part0 → Part1 | World | C0 | C1 |
|---|---|---|---|---|
| Root | HumanoidRootPart → LowerTorso | 0.000, 2.620, 0.000 | 0.000, -1.000, 0.000 | 0.000, -0.156, -0.011 |
| Waist | LowerTorso → UpperTorso | 0.000, 3.120, 0.000 | 0.000, 0.344, -0.011 | 0.000, -0.535, 0.009 |
| Neck | UpperTorso → Head | 0.000, 4.380, 0.030 | 0.000, 0.725, 0.039 | 0.000, -0.623, 0.062 |
| RightShoulder | UpperTorso → RightUpperArm | 0.785, 4.010, 0.020 | 0.785, 0.355, 0.029 | -0.021, 0.366, 0.005 |
| RightElbow | RightUpperArm → RightLowerArm | 0.865, 3.220, 0.050 | 0.059, -0.424, 0.035 | -0.009, 0.342, 0.021 |
| RightWrist | RightLowerArm → RightHand | 0.885, 2.470, 0.000 | 0.011, -0.408, -0.029 | 0.038, 0.181, 0.038 |
| RightHip | LowerTorso → RightUpperLeg | 0.300, 2.620, 0.010 | 0.300, -0.156, -0.001 | -0.007, 0.546, 0.013 |
| RightKnee | RightUpperLeg → RightLowerLeg | 0.325, 1.460, -0.020 | 0.018, -0.614, -0.017 | -0.006, 0.527, -0.035 |
| RightAnkle | RightLowerLeg → RightFoot | 0.345, 0.360, 0.050 | 0.014, -0.573, 0.035 | -0.018, 0.107, 0.228 |
| LeftShoulder | UpperTorso → LeftUpperArm | -0.785, 4.010, 0.020 | -0.785, 0.355, 0.029 | 0.021, 0.366, 0.005 |
| LeftElbow | LeftUpperArm → LeftLowerArm | -0.865, 3.220, 0.050 | -0.059, -0.424, 0.035 | 0.009, 0.342, 0.021 |
| LeftWrist | LeftLowerArm → LeftHand | -0.885, 2.470, 0.000 | -0.011, -0.408, -0.029 | -0.038, 0.181, 0.038 |
| LeftHip | LowerTorso → LeftUpperLeg | -0.300, 2.620, 0.010 | -0.300, -0.156, -0.001 | 0.007, 0.546, 0.013 |
| LeftKnee | LeftUpperLeg → LeftLowerLeg | -0.325, 1.460, -0.020 | -0.018, -0.614, -0.017 | 0.006, 0.527, -0.035 |
| LeftAnkle | LeftLowerLeg → LeftFoot | -0.345, 0.360, 0.050 | -0.014, -0.573, 0.035 | 0.018, 0.107, 0.228 |

**Other attachments** (position in the part, no rotation unless noted)

| Part | Attachment | Position |
|---|---|---|
| LowerTorso | WaistFrontAttachment | 0.000, 0.244, -0.291 |
| LowerTorso | WaistBackAttachment | 0.000, 0.244, 0.259 |
| LowerTorso | WaistCenterAttachment | 0.000, 0.244, -0.011 |
| UpperTorso | NeckAttachment | 0.000, 0.725, 0.039 |
| UpperTorso | BodyFrontAttachment | 0.000, 0.195, -0.391 |
| UpperTorso | BodyBackAttachment | 0.000, 0.195, 0.389 |
| UpperTorso | LeftCollarAttachment | -0.420, 0.635, 0.029 |
| UpperTorso | RightCollarAttachment | 0.420, 0.635, 0.029 |
| Head | HatAttachment | 0.000, 0.818, 0.033 |
| Head | HairAttachment | 0.000, 0.818, 0.033 |
| Head | FaceFrontAttachment | 0.000, 0.117, -0.497 |
| Head | FaceCenterAttachment | 0.000, 0.117, 0.033 |
| RightUpperArm | RightShoulderAttachment | -0.021, 0.636, 0.005 |
| RightHand | RightGripAttachment | -0.019, -0.087, 0.038 |
| RightFoot | RightFootAttachment | -0.018, -0.253, 0.177 |
| LeftUpperArm | LeftShoulderAttachment | 0.021, 0.636, 0.005 |
| LeftHand | LeftGripAttachment | 0.019, -0.087, 0.038 |
| LeftFoot | LeftFootAttachment | 0.018, -0.253, 0.177 |

## Hair and outfit pieces

Offset = piece centre minus body part centre.

| Piece | Part | LookTint | Cover | Size | Offset | Tris |
|---|---|---|---|---|---|---|
| LeftFoot_Trim | LeftFoot | Trim | Boots | 0.544, 0.425, 1.009 | 0.000, -0.041, -0.009 | 288 |
| LeftLowerArm_Accent | LeftLowerArm | Accent | – | 0.514, 0.230, 0.509 | -0.006, -0.133, -0.017 | 144 |
| LeftLowerArm_Trim | LeftLowerArm | Trim | – | 0.520, 0.410, 0.515 | -0.002, -0.128, -0.009 | 144 |
| LeftLowerLeg_Accent | LeftLowerLeg | Accent | Boots | 0.602, 0.250, 0.647 | -0.005, 0.212, 0.034 | 120 |
| LeftLowerLeg_Trim | LeftLowerLeg | Trim | Boots | 0.520, 0.820, 0.555 | -0.002, -0.183, 0.024 | 144 |
| LeftUpperArm_Torso | LeftUpperArm | Torso | – | 0.623, 0.945, 0.623 | -0.015, 0.184, -0.003 | 300 |
| LeftUpperLeg_Legs | LeftUpperLeg | Legs | – | 0.637, 1.070, 0.694 | -0.006, -0.069, -0.007 | 168 |
| LowerTorso_Accent | LowerTorso | Accent | Chest | 0.224, 0.190, 0.045 | 0.000, 0.209, -0.396 | 60 |
| LowerTorso_Torso | LowerTorso | Torso | Chest | 1.501, 0.610, 1.019 | -0.011, -0.101, -0.004 | 192 |
| LowerTorso_Trim | LowerTorso | Trim | Chest | 1.259, 0.405, 0.773 | -0.019, 0.082, -0.022 | 248 |
| RightFoot_Trim | RightFoot | Trim | Boots | 0.544, 0.425, 1.009 | 0.000, -0.041, -0.009 | 288 |
| RightLowerArm_Accent | RightLowerArm | Accent | – | 0.514, 0.230, 0.509 | 0.006, -0.133, -0.017 | 144 |
| RightLowerArm_Trim | RightLowerArm | Trim | – | 0.520, 0.410, 0.515 | 0.002, -0.128, -0.009 | 144 |
| RightLowerLeg_Accent | RightLowerLeg | Accent | Boots | 0.602, 0.250, 0.647 | 0.005, 0.212, 0.034 | 120 |
| RightLowerLeg_Trim | RightLowerLeg | Trim | Boots | 0.520, 0.820, 0.555 | 0.002, -0.183, 0.024 | 144 |
| RightUpperArm_Torso | RightUpperArm | Torso | – | 0.623, 0.945, 0.623 | 0.015, 0.184, -0.003 | 300 |
| RightUpperLeg_Legs | RightUpperLeg | Legs | – | 0.637, 1.070, 0.694 | 0.006, -0.069, -0.007 | 168 |
| UpperTorso_Accent | UpperTorso | Accent | Chest | 0.952, 0.900, 0.956 | -0.004, 0.465, -0.066 | 324 |
| UpperTorso_Torso | UpperTorso | Torso | – | 1.513, 1.160, 0.844 | 0.000, 0.075, 0.015 | 208 |
| UpperTorso_Trim | UpperTorso | Trim | Chest | 1.625, 1.172, 1.007 | 0.011, 0.061, -0.021 | 378 |
| Hair | Head | Hair | – | 1.383, 1.353, 1.484 | -0.002, 0.416, 0.023 | 1520 |

`Cover` = left out while that armour slot is shown. In Blender these are stored as glTF extras. **They will probably not
arrive as Roblox attributes, so set `LookTint`, `Cover` and `RefSize` from the JSON after importing.** `RefSize` = the
body part's Size above.

## How it is made to fit the code

- **Joints:** both parts of a joint end in the same rounded end round the pivot. The bent-joint test (elbows, knees,
  shoulder and hip at 90°, waist 30°, neck 40°, wrists 30°) shows no gaps.
- **Waist:** the hidden domes there are round, not oval, so a twisted chest does not push the hips through the shirt.
- **Grip:** the fist is closed round a front-to-back hole at `RightGripAttachment` / `LeftGripAttachment`. In the guard
  render the iron sword (4.4 studs) uses `bladeBase` without the 30° outward carry turn; the shield (2.5 studs) uses the
  forearm frame without `ForwardCant`. The fist never opens.
- **Neck belongs to the Head**, so it is always skin-coloured. A helmet or gorget needs to allow for that.
- **LowerTorso has `LookTint = Legs`** (the waist of the trousers), not Torso as on the block body. With the shirt colour
  there, the open shirt tails looked like underwear. For the plain body without an outfit, tint the torso, upper arms and
  legs one colour.
- **Arms** are `Arms`: skin when the outfit has no `Arms` colour.
- **Colours:** COLOR_0 is near white (shading only) and multiplies `MeshPart.Color`. Set material SmoothPlastic, no texture.
- **Face:** the 1024 px images cover the front of the Head's bounding box, ears and neck included.
  - Put both on the Head as Decals with Face = Front. `face_01_eyes` is tinted by EyeColor; `face_01_lines` goes above it
    (higher ZIndex). The irises are holes in the lines layer, so the order hardly matters.
  - The Head's UVs use the same projection, so the result should be the same whether Roblox projects or uses the UVs.
  - A new face must be drawn in the same frame. `paint_face` in the script draws in studs, so copying it is easiest.
  - Lines are dark brown. On the two darkest skins the brows and mouth are faint, so a lighter variant would help.
- **`LowerTorso_Torso` (shirt tails) and the scarf tails** are single sheets: turn on `DoubleSided` for those pieces.

## Roblox facts

**Verified in the Roblox documentation (2026-12-23), not in Studio**
- The 15 part names; the docs' import files add `_Geo` (the rigged GLB does).
- Limits per part group: head 4,000 triangles, torso 1,750, each arm or leg 1,248, total 10,742. Ours fit.
- Size limits: whole body 1 × 4 × 0.5 to 8 × 10 × 4 studs. Ours fits, and so does each part group.
- `HipHeight` on R15 = floor to the bottom of the root part: root height = half the root part + HipHeight.
- `BuildRigFromAttachments` starts at the root part and joins attachments with the same name ending in `RigAttachment`;
  the joint's name is what comes before that. The docs' sample code makes AnimationConstraints.
- A `StarterCharacter` Model in StarterPlayer is used as every player's character.
- The importer reads .gltf / .glb and vertex colours. A glTF mesh arrives as a Model with a MeshPart inside, and a name
  shared by node and mesh gets a `_Node` suffix. **So expect to pull each MeshPart out and rename it.**
- `Decal.ZIndex` and `Decal.Color3` do what the face needs.
- Studio's own R15 body format wants VertexColor 1, 1, 1, `_Att` helpers, cages and facing +Z. That is for Marketplace
  bodies. We don't sell this body, so it has no cages and **layered clothing will not work on it**.

**Conflicts with HERO-RIG.md**
- Item 5 lists the rig attachments but not the accessory ones on the torso, arms and feet. They are in the JSON.
- The docs say `BuildRigFromAttachments` also scales the character and sets body colours. Turn off
  `Humanoid.AutomaticScalingEnabled` first, and check the sizes afterwards.

**Not verified: check these first in Studio**
1. GLB import: sizes at Scale Unit = Studs, facing -Z, colours, names.
2. The joints after `BuildRigFromAttachments`, and that the character stands with its feet on the floor.
3. Decals on this Head: where they land, whether the sides stay clean, and mipmaps from far away. A 2022 forum post says
   Decals on MeshParts are projected and ignore UVs; the docs don't say.
4. The default Animate tracks. They were made for other proportions, so feet may slide and hands may touch the thighs.
5. Whether `hero_body_rigged.glb` with Rig Type R15 gives a ready rig. If it does, it saves step 2.
6. Frame rate with many heroes: body, hair and outfit are 36 MeshParts per player. Merge the Trim and Accent pieces per
   part if that is too much.

## Import steps (proposed)

1. Import `hero_body.glb` (No Rig, Studs). Take the 15 MeshParts out, rename them, set Color, SmoothPlastic, CanCollide off,
   and place them at `Centre`.
2. Add the root part, a Humanoid (R15, `AutomaticScalingEnabled` off, HipHeight from the table) and all attachments.
3. Run `BuildRigFromAttachments`, compare each joint with the table, then set `LookTint`.
4. Import the hair as `Hair` with `LookTint = Hair`, welded to Head at its offset.
5. Import the outfit as `ServerStorage.Assets.Outfits.<name>`: one child Model per part, WorldPivot = the part's CFrame.

## Where it stands

- **Done:** body, face, hair_02, Traveller's clothes, tint test, poses, exports. The GLBs were re-imported into Blender
  and match the numbers here.
- **Good enough to build on**, subject to the owner's yes in game: the silhouette, the face, the proportions and the joints.
- **Weak spots seen in the renders:**
  - the front shirt tails are cut by a thigh raised about 30° or more;
  - clothes are plain up close: no stitching or folds beyond the big shapes;
  - hands are simple fists, fine from the game camera but blocky in a close-up;
  - at the crown the back hair shows where the strands meet.
- **Next:** the Studio test above, then seven more faces, eleven hairstyles, the four school outfits and the armour on
  these sizes.
