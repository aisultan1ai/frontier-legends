# Armour models: list for the 3D side (session A, 2026-12-23)

**18 models:** `ServerStorage.Assets.Armor["Armor_<Set>_<Slot>_<Tier>"]`, with Set = Heavy, Light or Arcane, Slot =
Helmet, Chest or Boots, and Tier = 1 or 2. Until a model exists, the game shows a code-built stand-in with the same
silhouette and colours.

**Rules (owner):**
- Stylized Heroic Fantasy, regal and ornate.
- No wood or tree motifs, no crosses, no hoods.
- Emblems are rune diamonds, crests, studs or plates.
- Each set must read differently in silhouette at 30 studs:
  - Heavy is broad and angular;
  - Light is slim and asymmetric;
  - Arcane is tall and flowing.

- **The Arcane chest is a coat, never a robe or vestment:** buttoned or belted, sleeves, coat tails split front and
  back. It must read as a scholar's coat, not a priest's or monk's garment.

**Rig and fit (how the code places them):**
- **Model on the standard body only** (owner decision 2026-12-23: everyone has the same body). Get it from Studio
  with `Players:CreateHumanoidModelFromDescription` and the `Data/Looks.Body` scales, or export a spawned player's
  character. Its measured part sizes and joints are in session-A notes ("Standard body") once measured.
- Split each piece into one child Model per R15 part it covers, named exactly like that part.
- Set each child Model's WorldPivot to that body part's CFrame, and add the attribute `RefSize` (Vector3) = that body
  part's Size on the standard body. Do not include the body part itself.
- Fit pieces tightly; there is no per-player scaling any more (the code still scales by real size / RefSize, which is
  1 on the standard body). Shells should be 5–20 % larger than the part.
- Armour goes over an outfit (shirt, tabard, cloak or robe). Leave about 0.05 stud between an outfit layer and an
  armour shell, or let the armour fully hide the outfit part (the code removes an outfit part covered by the slot).
- Pieces must not span two body parts: a pauldron sits on UpperArm, not across the shoulder joint, so animation never
  stretches it. Leave gaps at the elbows, knees and waist.
- Materials: MeshPart plus a SurfaceAppearance or a single texture. Budget about 2–4k triangles per piece (phone).
- School accent colours: Sword red 200,65,58; Daggers violet 122,79,181; Bow green 78,154,74; Staff blue 60,120,200.

| Model | Body parts (child Models) | Silhouette and look | Colours (base / trim / accent) | Approx. size on the standard body (studs) |
|---|---|---|---|---|
| Armor_Heavy_Helmet_1 | Head | Closed iron helm, horizontal visor slit, short crest fin front to back | iron grey / dark steel / Sword red fin | 1.4 × 1.4 × 1.4, fin +0.4 tall |
| Armor_Heavy_Helmet_2 | Head | Silver helm, gold-edged visor, taller crest fin, gorget rim at the neck | polished silver / gold / Sword red | 1.45 × 1.5 × 1.45 |
| Armor_Heavy_Chest_1 | UpperTorso, LowerTorso, LeftUpperArm, RightUpperArm | Breastplate with a rune diamond, belt, front fauld plate, one-layer round pauldrons | iron grey / dark steel / Sword red | breastplate 2.2 × 1.7 × 1.3; pauldron 1.6 × 0.5 × 1.5 |
| Armor_Heavy_Chest_2 | same | Silver breastplate with a gold-inlaid diamond, two-layer pauldrons with gold rims, longer fauld | silver / gold / Sword red | as T1, pauldrons 1.7 × 0.8 × 1.6 |
| Armor_Heavy_Boots_1 | LeftFoot, RightFoot, LeftLowerLeg, RightLowerLeg | Plated sabatons, full greaves, knee cops | iron / dark steel | greave 1.15 × 1.3 × 1.2 each |
| Armor_Heavy_Boots_2 | same | Silver sabatons, greaves with a small red rune diamond, gold knee cops | silver / gold / Sword red | same |
| Armor_Light_Helmet_1 | Head | Open leather cap with a stitched brow band, small stud at the brow (face visible) | brown leather / dark leather / Bow green | 1.3 × 0.6 × 1.3 on the head top |
| Armor_Light_Helmet_2 | Head | Dark leather cap, silver brow band, half-mask edge under the eyes | charcoal-violet leather / silver / Daggers violet | 1.3 × 0.8 × 1.3 |
| Armor_Light_Chest_1 | UpperTorso, LowerTorso, LeftUpperArm | Fitted jerkin, one diagonal baldric strap, buckle, a single shoulder guard on the left (asymmetric) | brown / dark leather / Bow green | jerkin 2.1 × 1.65 × 1.15 |
| Armor_Light_Chest_2 | + RightUpperArm, LeftLowerArm, RightLowerArm | Night-dyed jerkin, silver-studded baldric, second small guard, bracers | charcoal-violet / silver / Daggers violet | + bracers 1.1 × 0.6 × 1.1 |
| Armor_Light_Boots_1 | LeftFoot, RightFoot, LeftLowerLeg, RightLowerLeg | Soft boots with shin wraps and a cuff | brown / dark leather | wrap 1.1 × 0.8 × 1.1 |
| Armor_Light_Boots_2 | same | Dark boots, silver cuff, a violet stud on the shin | charcoal-violet / silver / Daggers violet | same |
| Armor_Arcane_Helmet_1 | Head | Thin gold circlet with a blue gem at the brow (no hood, no veil over the face) | — / gold / Staff blue | 1.25 ring, 0.12 tall |
| Armor_Arcane_Helmet_2 | Head | Diadem with an upright central point and a glowing gem | — / gold / bright blue glow | 1.25 ring, point +0.4 |
| Armor_Arcane_Chest_1 | UpperTorso, LowerTorso, LeftUpperArm, RightUpperArm | Meadowweave Coat: deep-blue long coat, buttoned, high collar, belt, split coat tails front and back to the knees, small shoulder discs | deep blue / gold / Staff blue | panels 1.1 × 1.3 × 0.08 hanging from LowerTorso |
| Armor_Arcane_Chest_2 | + LeftLowerArm, RightLowerArm | Starweave Coat: ivory-and-gold long coat, glowing rune line down the front edge, flared cuffs | ivory / gold / bright blue glow | same + cuffs 1.25 × 0.5 × 1.25 |
| Armor_Arcane_Boots_1 | LeftFoot, RightFoot, LeftLowerLeg, RightLowerLeg | Soft slippers-boots with a gold cuff | deep blue / gold | foot 1.1 × 0.6 × 1.4 |
| Armor_Arcane_Boots_2 | same | Ivory boots, gold cuff, a glowing gem on the toe | ivory / gold / bright blue glow | same |

**Notes:**
- The Arcane front panel hangs from LowerTorso, so the legs move behind it. Keep it thin and in front of the knees to
  avoid clipping.
- A Heavy helmet hides the Look hair (closed helm). Light and Arcane helmets sit over the hair, so leave room for it.
- These are concept rules for the owner's approval before any 3D work (team rule: visuals first). The code-built
  stand-ins are good enough to judge the silhouettes in game first.
