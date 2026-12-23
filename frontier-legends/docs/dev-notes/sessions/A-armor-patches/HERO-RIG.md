# Hero body: what CharacterService needs from `ServerStorage.Assets.Characters.Hero` (A, 2026-12-23)

**How it is used:**
- At server start, CharacterService checks the model and puts a clone in StarterPlayer as `StarterCharacter`, at
  runtime only. The place file never changes.
- Every character then spawns from it with `Player:LoadCharacterAsync()`, with `CanLoadCharacterAppearance = false`,
  so no Roblox avatar parts are added.
- If the model is missing, fails the check, or a spawn fails, the server warns once and falls back to the block body
  (`Data/Looks.Body` through a HumanoidDescription). Players are never left without a character.

**Checklist (the server checks the first four; the rest is for the modeller):**
1. A `Model` named `Hero` in `ServerStorage.Assets.Characters`.
2. A `Humanoid` with `RigType = R15`. HipHeight must be correct for the body: HumanoidRootPart bottom to the floor
   with the feet on the floor. The code does not compute it.
3. A `HumanoidRootPart`, transparent, CanCollide off, about 2 × 2 × 1. It becomes `PrimaryPart`.
4. The 15 R15 parts as MeshParts, named exactly: Head, UpperTorso, LowerTorso, LeftUpperArm, LeftLowerArm,
   LeftHand, RightUpperArm, RightLowerArm, RightHand, LeftUpperLeg, LeftLowerLeg, LeftFoot, RightUpperLeg,
   RightLowerLeg, RightFoot.
   - Every part needs a joint. That is either a Motor6D (Root, Waist, Neck, LeftShoulder, ...) with Part0 / Part1,
     or an AnimationConstraint between the standard `...RigAttachment` attachments.
   - The usual way is to import the R15 body and run `Humanoid:BuildRigFromAttachments()`.
5. **Standard R15 rig attachments** so default animations and accessories fit:
   - `RootRigAttachment`, `WaistRigAttachment`, `NeckRigAttachment`, shoulder / elbow / wrist / hip / knee / ankle
     `...RigAttachment`;
   - `HairAttachment`, `HatAttachment`, `FaceFrontAttachment` on the Head.
6. **Animate script:** if the spawned character has no `Animate` LocalScript, add the default one to the model, or
   check that B's CharacterAnimator covers walking and idle. This is untested.
7. **Colours from the player's Look:**
   - Body parts without attributes are coloured like the block body: skin on the head and hands, the outfit's
     colours on the torso, sleeves and legs.
   - For finer control, give any part the string attribute `LookTint`. Values: `Skin`, `Hair`, `Eyes`, `Torso`,
     `Arms`, `Legs`, `Trim`, `Accent`.
   - A MeshPart with a TextureID shows the texture, not the colour. So use plain colour or a SurfaceAppearance on
     tinted parts. The code also sets `SurfaceAppearance.Color` as a tint.
8. **Face:**
   - The Head keeps its own `face` Decal until `Data/Looks.Face` entries get `Texture` ids.
   - Then our `LookFace` and `LookEyes` decals replace it, and `LookEyes` is tinted by EyeColor.
9. **Hair:**
   - A sample hair mesh in the model must be a part named `Hair` with `LookTint = "Hair"`. While it exists, the
     code-built hair stand-in is skipped.
   - Real styles go in `ServerStorage.Assets.Hair[...]` (armour model format). When those land, remove the sample
     hair from the body.
10. **Outfits:**
    - Code-built outfit stand-ins are never put on the hero body.
    - The sample outfit is either part of the body meshes (tinted through `LookTint` `Torso` / `Arms` / `Legs` /
      `Trim` / `Accent`), or a model at `ServerStorage.Assets.Outfits[entry.Model]` in the armour model format:
      - one child Model per R15 part;
      - WorldPivot = that part's CFrame;
      - `RefSize` = that part's size.
    - A part with attribute `Cover = "Chest" | "Boots" | "Helmet"` is left out while that armour slot is shown.
11. **Size and fit:**
    - Height 5.6–5.9 studs, the same for everyone.
    - Armour shells and outfit layers sit 0.05–0.2 stud off the surface. Keep pieces off the elbow, knee and waist
      joints.

**To test once the model is in:**
- spawn and respawn;
- no avatar items on players with big or layered avatars;
- `CharacterService:DescribeBody(player)` (Server) reports `Body = "Hero"` with the real sizes and joints;
- SetLook re-tints live;
- armour stand-ins line up;
- first person and nameplates still work.
