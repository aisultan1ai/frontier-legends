# Greenhaven landmarks: gameplay footprints (H → G)

Measured in Studio (Greenhaven, Edit) and in code under `src/server`, 2026-12-16.
**Axes:** north = −Z (the North Gate is at z 110), south = +Z, west = −X, east = +X. Ground and floor are at y ≈ 2–3. An avatar is about 5.5 tall.

## Rules for every landmark
1. Code finds gameplay pieces **only by tag + attribute** (CollectionService). The building model's name doesn't matter.
   A tagged piece must stay a BasePart (or a Model where noted), keep its tag and attributes, and stay reachable: not buried, not behind a wall with no way round.
   I will move the existing tagged parts from the old building into the new one, so a landmark mesh only has to leave room for them.
2. **Interaction ranges:**
   - Talk to an NPC, QuestBoard, Shop, Forge, Waystone prompt, WeaponRack: **12 studs**.
   - Guild registrar desk: **6 studs**.
   - Waystone attunes by walking within **10 studs of the tagged part's surface** (measured to the box, not the centre).
   - Prompts ignore line of sight, but the player must be able to *stand* within range.
3. **NPC spot:** about 4×4 of free flat floor, 8 of headroom, facing the approach. NPCs are Models with a HumanoidRootPart tagged `NPC` and an `NpcId`.
4. **Doors:**
   - The clear opening is at least **4.5 wide × 7.5 tall**; public halls at least **8 wide**.
   - Doorways stay open walk-throughs. A DoorLeaf can be decorative: open, or CanCollide false.
   - Floor within ±1 of the street, or steps at most 1 high (walkable ramps are fine).
5. **Enterable interiors** (Tavern, Guild hall, School halls): keep them enterable. Inner clear height **≥ 12**, so the third-person camera doesn't clip.
6. **Collision:** walls, floors and roofs as simple boxes (CollisionFidelity Box). Decorative trims CanCollide false. Phone budget: see H-environment.md §8.

## 1. Forge (Craft row): **first**
- **Today:** open pavilion `CraftQuarter.Forge`, x −180..−156, z 321.5..340.5 (24×19), roof at y 14–18.
- **Envelope for the new forge:** x **−186..−142**, z **318..346**.
  - East: the Workshop starts at x −137.
  - West: Lamp at (−189, 325), Sign_Forge at (−188, 310).
  - South: the yard props z 346–352, then the town wall z 360.
  - North (front): the street z 305–318.
- **Gameplay:**
  - **Anvil** (tag `Forge`) at **(−171, 6.1, 330)**, 3.4×1.4×1.6, on a 2.4 block. The player stands within 12 of it, from open floor at the front.
  - **NPC Borin** (`npc_smith_borin`) at **(−176, 6, 326)** facing north (toward the street).
- **Front open toward the north.** An open smithy front, or an arch ≥ 10 wide.
- Landmark wishes from the review: a chimney with smoke, a glowing hearth, and the forge sign as the hero piece.

## 2. Adventurers' Guild hall (Guild Quarter): **second**
- **Today:** `GuildQuarter.AdventurersGuild`.
  - Hall floor x −341..−299, z 210..250 (42×40), walls 20, ridge about 36.
  - A small tower at the NW corner, to about 46. Whole bbox x −355..−297, z 195..253.
- **Door:** east wall x −300, opening **z 224..236 (12 wide)**, top y 16. It faces the forecourt and the plaza.
- **Inside:**
  - **Guild registrar desk** (tag `GuildRegistrar`) at **(−303.2, 7, 221.9)**, 3.2×0.3×2.4, **reach 6**. Keep it just inside the door, with clear floor around it.
  - **NPC Guildmaster Rhea** (`npc_guildmaster_rhea`) at **(−305, 6.2, 219)** facing SE, toward the door.
  - A meeting table and 6 benches (decorative).
- **Forecourt** in front, x −305..−273, z 201..253. These stay where they are; the hall's front must not cover them:
  - **GuildBoard** (tag `GuildBoard`), BoardFace at **(−286, 14, 202.7)**, 9×5, facing south into the forecourt.
  - **GuildBanner_1..6** (Models, tag `GuildBanner`, attribute `Slot` 1–6), each about 4.6×9.5×1.4.
    - Slots 1–3 at x −293/−286/−279, z 207.5.
    - Slots 4–6 at the same x, z 252.5.
  - HallBanner_N and HallBanner_S at x −296, z 218 and 242 (decorative).
- **Envelope:** x −358..−298, z 192..256. GuildHouse_1–3 (20×24 each) become kit houses.

## 3. Tavern: **third**
- **Today:** `TavernQuarter.Tavern`, walls x −178..−140, z 252..282 (38×30), walls 13 tall, roof about 25.
- **Door:** north wall, opening **x −162.5..−155.5 (7 wide)**, top y 12, facing the east–west street (z about 242).
  - Wider is welcome: 8–10.
- **Inside:**
  - **Bar counter** along z 277, x −172..−146, top y 7.
  - **NPC Tom** the innkeeper (`npc_innkeeper_tom`) at **(−175, 6.2, 277.5)**, at the west end of the bar, facing NE into the room.
  - Fireplace and 4 tables (decorative).
- **Envelope:** x −184..−136, z 248..288.
  - East: benches at x −134, House_6 from x −126.
  - South: lamps at z 291.
- The review wants 2–3 storeys, a big hanging sign, warm windows, and smoke from the chimney.

## 4. Shop: General Store (Market)
- **Today:** an open stall under an awning, `Market.GeneralStore`, floor x −177..−159, z 198..210, awning top y about 15.5.
  - The back wall is on the north (z 198); it is **open to the south**, toward the street at z about 216.
- **Ledger** (tag `Shop`, attribute **`ShopId=general`**) at **(−173.9, 6.7, 207.5)** on the counter (counter x −175..−161, z 207.5, top y 6.5).
- **NPC Lina** (`npc_merchant_lina`) at **(−160.2, 6, 205.2)**, behind the counter, facing south to the customers.
- **Envelope:** x −182..−154, z 192..214.
  - North: Market.Tree (−178, 186).
  - South: the street. Keep z 211–216 clear for the customers.
- Market stalls 1–6 (x −188..−148, z 140..168) and TradingCorner (−124, 158) have no gameplay tags, so they're free to redesign.

## 5. School quarter (4 halls)
- These are already the newest, MeshParts. The review wants them on a terrace raised 6–10. Lower priority.
- Each hall: one Model with attribute `School`, **one WeaponRack** (tag `WeaponRack`, attribute `School`), one trainer NPC inside, and a crest plus a CrestPlaque (attributes `School`, `AssetId`) over the door.

| Hall (School) | bbox x / z | Door (wall, span, top) | WeaponRack | Trainer NPC |
|---|---|---|---|---|
| HallOfTheShield (Sword) | −101.5..−66.5 / 169.5..206.5 | east x −70, z 183.6..192.4, y 13 | (−88, 4.8, 175.4) | Ser Bastian `trainer_sword` (−94.5, 6.2, 188) |
| HallOfTheArcane (Staff) | −104..−59.6 / 125.5..154.5 | east x −68.6, z 136.2..143.8, y 13 | (−83, 4.8, 130.2) | Magister Orrin `trainer_staff` (−91.6, 6.2, 140) |
| HallOfShadows (Daggers) | −33..2.2 / 127..151 | west x −30.2, z 135.6..142.4, y 12 | (−10, 4.8, 131.4) | Nyx `trainer_daggers` (−4.5, 6.2, 139) |
| HallOfTheHunt (Bow) | −35.8..3 / 168..206 | west x −30.2, z 182.6..191.4, y 13 | (−14, 4.8, 201.8) | Ilsa `trainer_bow` (−5, 6.2, 190.5) |

- `SchoolQuarter.SchoolGarden` holds 4 crest parts (attribute `School`) at about (−50, 10, 252).

## 6. Gates (no tags; keep the openings walkable)
- **North Gate** at (−230, 110), in the north wall.
  - Today's opening is **x −240.5..−218.5 (22 wide)**. Towers plus lintel are 29×19×7.
  - The main road from the north runs into the plaza along x −243..−217.
- **Meadow Gate** at (−50, 110).
  - Opening **x −63.6..−36.4 (27 wide)**; towers 7×19×33.
- **Keep:** a clear passage ≥ **16 wide, ≥ 14 tall**. Town walls are 12 tall, caps to 15. Wall segments carry the attribute `Annex` (keep it).

## 7. Obelisk = the town Waystone (plaza centre)
- **Site:** plaza centre **(−230, 230)**. The plaza is x −270..−190, z 190..270.
  - Spawn is at (−230, 256), looking north at it.
  - QuestBoard at (−255, 190), Elder Maren at (−248, 208).
  - Today's blockout is 42.6 to the gem, with a 3-step plinth of diameter 17.
- **To become the Waystone:**
  - **One** BasePart tagged `Waystone` with attribute **`WaystoneId=ws_town`**.
    - Make it the **low base block** (e.g. 6.5×4×6.5), not the shaft. Activation is 10 from that box's surface, so a player on the bottom step attunes.
    - If you tag the Model instead, set its PrimaryPart to that base.
  - A duplicate `ws_town` is ignored with a warning. At swap time I'll remove the tag from the old pillar at (−246, 7.5, 262).
- **Plinth:** steps walkable, each step at most 1.2 high. Total plinth diameter ≤ 18, so the plaza paths around it stay wide.
- Runes: rings, diamonds, chevrons, spirals; **no crosses**. Neon is #6FE3FF.

## Neighbours to respect
- SafeZone (tag `SafeZone`) is one big box over the whole town; no change.
- Street lamps live in `StreetLamps`. I'll re-place them; they aren't gameplay.
