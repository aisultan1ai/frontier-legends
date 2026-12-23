# FOOTPRINTS v4: round town (G, 2026-12-16, from Greenhaven v75 + hub-round-v4.json)

**This section replaces the v62 positions below**, which are kept for history only. Axes: north = -Z. Ground y 2.
"Plan rot" is the v4 plan's front bearing (0 = north, clockwise). Roblox yaw = 180 - rot (kit-house rule); "Studio yaw" is
what the live model has today. The obelisk is at (-230, 230); every building's front faces it.

| Building | Centre (x, z) | Plan rot | Studio yaw | Footprint w x d | Height cap | Live bbox today (x, z) |
|---|---|---|---|---|---|---|
| GuildHouse_1 | (-261.9, 28.5) | 171 | -171 | 20 x 24 | 22 | -271.9..-251.9, 16.7..40.3 |
| GuildHouse_2 | (-353.1, 72.4) | 142 | 38 | 20 x 24 | 22 | -363.1..-343.1, 60.6..84.2 |
| GuildHouse_3 | (-387.0, 98.2) | 130 | -130 | 20 x 24 | 22 | -397.0..-377.0, 86.4..110.0 |
| AdventurersGuild (neighbour) | (-289.3, 86.8) | 157.5 | -68 | 67 x 55 | 68 | -314.4..-259.0, 60.9..110.5 |
| PetStable | (-289.9, 394.4) | 20 | -174 | 19 x 26 | 16 (18 max) | -301.7..-278.1, 382.0..406.8 |
| Paddock (neighbour) | (-268.2, 426.3) | 101 | 25 | 29 x 23 | 3 | -282.5..-253.9, 415.0..437.6 |
| Bank (new, G preview) | (-192.6, 335.6) | 340.5 | -160.5 | 25 x 25 | 24 | stand-in KitHouse_South2 |
| Alchemist (new, G preview) | (-267.4, 335.6) | 19.5 | 160.5 | 25 x 25 | 24 | stand-in KitHouse_Tavern1 |

Notes:
- The Guild Houses moved to the NW guild quarter around the Adventurers' Guild; the forecourt banners moved with the
  Guild (H). The Guild Houses are unchanged models (still the v62 open hall, 20 x 24 x 18); only placement changed.
- GuildHouse_2's live yaw (38) is the plan rot mirrored (180 - 142 = 38), so its front faces the obelisk like the others.
- PetStable keeps its v62 brief (open stall front, hay loft, sign bracket). Its plan front (rot 20) faces the plaza,
  while the Paddock sits about 30 studs to its SE. The live stand-in (yaw -174) had its door on its own east face.
  **Decided (coordinator, 2026-12-16): the stalls face the Paddock.**
- Bank and Alchemist are 25 x 25 lots with a 24 height cap, both facing the plaza across the S (Ruins) avenue mouth.
  Preview renders: `concepts/25-town/civic/` (`tools/blender/town_civic.py`). Export only after the owner's OK.
- Lots 1, 2, 3, 4, 5, 9, 11 and 12 get kit-house clones (G `fill_lots.luau`); Lot_10 is blocked by the archery range.

---

# Guild Houses ×3 and Pet Stable: footprints for G (H, 2026-12-16, Greenhaven v62)

Axes: north = -Z, south = +Z. Ground is y 2 everywhere. Place with `PivotTo(CFrame.new(x, 2, z))`, pivot at bottom centre.

**No code reads any of these** (I grepped src for GuildHouse / PetStable / Paddock): no tags, no prompts, no NPCs on them. They're pure set dressing for future features, so the brief is "fit the spot and read clearly". If you add interaction hooks (a door, a claim plaque), name them and I'll wire nothing; the code owner will.

## GuildHouse_1..3: "Guild House · Unclaimed · for player guilds"
Today: an open-front hall, 20 wide × 24 deep × 18 tall, walk-in. Inside: a long table with benches and a ceiling lamp. Over the door: a hanging sign; to one side of the door: a banner pole (untagged).

| House | Centre (x, z) | Front faces | Door at | Footprint today | Max footprint |
|---|---|---|---|---|---|
| GuildHouse_1 | (-325, 186) | **+Z** (south) | (-325, 193.5) | x -334..-316, z 178..194 | 22 × 26 (x -336..-314, z 173..199) |
| GuildHouse_3 | (-290, 186) (stays under variant B; H 2026-12-16 — the earlier move to (-290, 271) is cancelled) | **+Z** (south) | (-290, 193.5) | x -299..-281, z 178..194 | 20 × 24 (x -300..-280, z 174..198); **keep z ≤ 199**, the forecourt banners stand at z 207.5 |
| GuildHouse_2 | (-325, 274) | **-Z** (north) | (-325, 266.5) | x -334..-316, z 266..282 | 22 × 24 (x -336..-314, z 262..286); the street lamp at (-312, 268) is just outside |
| GuildHouse_2 (variant B) | **(-347, 208)** (moved from (-325, 274), H 2026-12-16; plan v3-compass, awaiting owner approval) | facing: H to confirm | — | — | — |

- **Neighbours:**
  - Houses 1 and 3 sit north of the Guild forecourt, with the **tagged** GuildBanner_1–6 stands and GuildBoard at x -297..-275, z 200..262.
  - GuildHouse_1 has the Adventurers' Guild hall south of it (x -351..-296, z 202..252) and the park flower bed to the north.
  - GuildHouse_2 is south of the Guild hall.
  - Don't let anything reach into the forecourt (z 199..262 for x -300..-275).
- **Wish:**
  - Keep it **walk-in**: an open arch or wide doorway ≥ 6 wide × 8 tall, an interior floor at about y 3, room for a table + benches, and a ceiling lamp (no shadows).
  - A spot over the door for a **guild crest / banner** that the guild feature can recolour later (a plain cloth panel, UsePartColor). Plus a hanging sign "Guild House".
  - All three the same model, so it can be instanced; a light-stone base matching the gates and the new kit houses. No crosses or X-bracing.
  - One `Collision` folder: walls, floor and roof boxes, leaving the doorway open.

## PetStable: "Pet Stable · Pets · Mounts"
- **Today:** a closed box, 16 × 20 × 15, centre (-345, 347). Door on the **east** face at (-336, 347), facing +X toward the paddock.
- **Max footprint:** x -357..-333, z 334..358 (24 × 24).
  - West: the town wall's inner face is x -358.5, and the SW corner tower is at (-360, 360). Keep the back ≥ 1.5 off the wall line.
  - South: the wall's inner face is z 358.5.
  - North: the new 3-bay house (KitHouse_SouthWest1) is at z 306..330, so the stable must end by z 332.
- **Neighbours:**
  - **Paddock** (rail fence, trough, hay) at x -328..-300, z 334..356, directly east. The stable door should face it. Leave a 4+ wide gap between the stable and the paddock fence (x -333..-328), or let the stable's side open into the paddock.
  - **Sign_PetStable** at (-319, 309), on the south street.
- **Wish:**
  - An open stable front (stall doors / half-doors) facing +X.
  - A hay loft and a sign bracket.
  - Room inside for 2–3 stalls (pets and mounts aren't coded yet).
  - Mood: a wooden barn on a stone footing, roof colour free.
  - One `Collision` folder.

## Delivery
Same as the landmarks: Models under `ServerStorage.Assets.Environment`; visual MeshParts with CanCollide false and a `Collision` folder; give me pivots and I place them, park the old ones and Play-check.

## Answers to G's checklist (added)
- **Max height:**
  - GuildHouses ≤ 24 (today 18; the Adventurers' Guild next door is 68, so they read as its satellites).
  - PetStable ≤ 18 (the town wall top is 15 right behind it).
- **Street side:**
  - GH1 and GH3 face +Z, onto the Guild forecourt lane.
  - GH2 faces -Z today; under variant B it moves to (-347, 208) (facing per H's plan).
  - Variant B: the AdventurersGuild moves to (-326, 267.5), turned 90° so its door faces north onto the W avenue.
  - The PetStable faces +X, onto the paddock. The south street is to the north at z ~298, so the stable's north gable is the one seen from the street.
- **Gameplay spots / tags / code: none exist today.**
  - No claim prompt, no recolour parts, no NPCs, no doors with code.
  - The only tagged guild things are the forecourt GuildBanner_1..6 (`GuildBanner` tag, attribute Slot) and the GuildBoard. Those stay where they are, outside these footprints.
  - Name a future claim spot `ClaimPlaque` (a BasePart near the door, untagged) and a recolour panel `CrestCloth` (UsePartColor), so the code owner can hook them later.
- **Pet NPC / pen / prompts:** none exist. The **Paddock stays as is** (rail fence x -328..-300, z 334..356, trough + hay bale). Sign_PetStable at (-319, 309) stays.
