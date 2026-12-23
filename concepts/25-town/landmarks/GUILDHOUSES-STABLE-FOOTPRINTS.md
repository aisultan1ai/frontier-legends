# Guild Houses ×3 and Pet Stable: footprints for G (H, 2026-12-16, Greenhaven v62)

Axes: north = -Z, south = +Z. Ground is y 2 everywhere. Place with `PivotTo(CFrame.new(x, 2, z))`, pivot at bottom centre.

**No code reads any of these** (I grepped src for GuildHouse / PetStable / Paddock): no tags, no prompts, no NPCs on them. They're pure set dressing for future features, so the brief is "fit the spot and read clearly". If you add interaction hooks (a door, a claim plaque), name them and I'll wire nothing; the code owner will.

## GuildHouse_1..3: "Guild House · Unclaimed · for player guilds"
Today: an open-front hall, 20 wide × 24 deep × 18 tall, walk-in. Inside: a long table with benches and a ceiling lamp. Over the door: a hanging sign; to one side of the door: a banner pole (untagged).

| House | Centre (x, z) | Front faces | Door at | Footprint today | Max footprint |
|---|---|---|---|---|---|
| GuildHouse_1 | (-325, 186) | **+Z** (south) | (-325, 193.5) | x -334..-316, z 178..194 | 22 × 26 (x -336..-314, z 173..199) |
| GuildHouse_3 | (-290, 186) | **+Z** (south) | (-290, 193.5) | x -299..-281, z 178..194 | 20 × 24 (x -300..-280, z 174..198); **keep z ≤ 199**, the forecourt banners stand at z 207.5 |
| GuildHouse_2 | (-325, 274) | **-Z** (north) | (-325, 266.5) | x -334..-316, z 266..282 | 22 × 24 (x -336..-314, z 262..286); the street lamp at (-312, 268) is just outside |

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
