# Session D: load into Studio and playtest (2026-12-15)

## How the code got into Studio (re-run recipe, no Rojo)
- In the repo root, serve the files: `py -3 -m http.server 34877 --bind 127.0.0.1`.
- `execute_luau` (Edit DataModel) calls `HttpService:GetAsync("http://127.0.0.1:34877/src/...")`.
  This works from the MCP plugin context with HttpEnabled = false, so Game Settings stay untouched.
- The loader fetches all 34 files first and checks each byte length against the size on disk.
  Then it destroys and rebuilds `ReplicatedStorage.Shared`, `ServerScriptService.Server`, `ServerStorage.Data`
  and `StarterPlayerScripts.Client` using Rojo 7 rules (init.luau makes the folder a ModuleScript).
- The rebuild must happen in Edit mode, not during Play.

## Gotchas for anyone testing through the Studio MCP
- `Lighting.Technology` cannot be read or written from MCP code (needs RobloxScript capability).
  The place has `RBX_LightingTechnologyUnifiedMigration`, and Technology is superseded by `LightingStyle` and
  `PrioritizeLightingQuality`. Set instead: LightingStyle = Realistic, PrioritizeLightingQuality = true.
- `require()` from `execute_luau` returns a FRESH module copy with no Init. Requiring a service that pulls in
  Shared.Net on the server creates a duplicate `ReplicatedStorage.Remotes`.
  To reach the live services during Play, parent a temporary `Script` to ServerScriptService:
  it shares the game's require cache.
- If you hook a RemoteEvent next to the game's handler, use `task.defer`. Roblox ran the later connection first.
- `user_keyboard_input` and `user_mouse_input` worked at first, then stopped reaching the game: keys were ignored
  and one mouse call timed out after 5 minutes. Combat timing tests were done at the remote level instead.

## Greenhaven blockout (place 133593704297365, saved as version 3)
Everything is in `workspace.Map` (folders GreenhavenTown, TrainingGround, MeadowFields, WhisperingForest, IronCave),
plus Terrain. The terrain surface is at y ≈ 2 (not 0). The Baseplate was removed.
- Town: centre (-190, 190), palisade 100×100, gates east (x -140) and north (z 140). SpawnLocation (-204, 2.5, 204).
  SafeZone part 108×40×108 at (-190, 20, 190). Forge = `Anvil` (-163, 6.1, 213). Shop = `Counter` ShopId general (-160, 4.75, 168.5).
- Training Ground: (-190, 92), fenced 52×40, MonsterSpawn training_dummy Count 4 Radius 8 RespawnTime 5.
- Meadow Fields: centre (-20, 60). Slime spawns at (-62, 64) c4, (28, 72) c4, (10, -10) c3. 10 herb_healing nodes.
  Crossroads signpost at (-47, 87).
- Whispering Forest edge: x 60..285, z -285..-40. Wolf spawns at (200, -200) c3, (140, -120) c2, (150, -240) c2.
  10 wood_oak nodes: the `Trunk` part of each OakTree model.
  Tree canopies are CanCollide/CanQuery false, so monster ground raycasts ignore them.
- Iron Cave: mouth at (-155, -189), tunnel along -Z to a chamber at (-157, -266). 5 ore_iron nodes (mouth + tunnel)
  and 2 ore_silver in the chamber. Each ore node is the `Rock` part of its model.
- Walk time from spawn to the forest sign (98, -53) is 29 s at WalkSpeed 16. The first wolf clearing is about 33 s, the main clearing about 40 s.
- Old code warns "[MonsterService] unknown MonsterId: training_dummy" until the new Monsters.luau is loaded.
- Edit-mode screen_capture rendered pure white in this Studio, even with the map hidden. Play-mode captures work.

## Slice 2 load and playtest (place saved as version 4, not published)

Loader: one Python server on 127.0.0.1:34877 (allowlisted by the owner). It serves the repo and `/__manifest` (each `src/**/*.luau` with its byte size). The loader script in Edit mode rebuilt the four roots: 47 files, each size checked against disk. To reach live services during Play, parent a temp `Script` to ServerScriptService (it shares the game's require cache). `require` from execute_luau gets a fresh copy.

### Results: all PASS
- Console clean ("Greenhaven server started with 11 services"); training_dummy warning gone.
- v1→v2 migration: SchemaVersion 2, Professions Miner/Blacksmith/Hunter added; Level 1 / XP 30 / Gold 102 / gel 3 / starter sword kept.
- Dummies stand still and hit back: Telegraph r=4.125, then PlayerHit 3 a second later, every ~2.5 s.
- Gathering herb/oak/iron: prompt, hits, loot toast, NodeState hides the prompt, refill NodeState 0 re-shows it. Silver: "Requires Miner level 8".
- Forge: Smelt (Max) ok; Craft iron sword fee 30 Gold, quality roll (got Fine); Enhance +1/+2/+3 for 50/200/450 Gold and 1/1/2 stones, then "Need 800 Gold"; Dismantle shows a confirm and returns 1 ingot. Panel closes when you walk away.
- Shop: buy 3 potions; sell a stack; sell a weapon (with confirm); panel closes when you walk away.
- Equip Primary/Secondary; X swaps out of combat; in combat: "You can't change weapons in combat."
- H potion heals and shows a 10 s cooldown on the slot.
- One menu at a time: I↔C and Shop→I each close the other.
- Persistence: stop and Play again → identical profile.

### Bug fixed
- src/shared/Formulas.luau:103 `SellPrice` floored to 0 for Value 1–4 (all ores, wood, herbs, gel, fang), so they were unsellable and hidden from the Sell list. CONTRACTS says only Value 0 can't be sold. New: `if value <= 0 then return 0 end; return math.max(1, math.floor(value * SellRatio))`. Retested: Oak Wood / Healing Herb / Slime Gel now listed at 1 G.

### Minor notes (not fixed)
- Locked skill slots: a faint ghost abbreviation ("SC") is still visible behind the Mastery number.
- Potion can be used at full HP (wasted).
- Sword Mastery XP stayed 0 after hitting dummies (may be intended).

### Owner profile after cleanup (PlayerData_v1 / player_11144651430)
Gold 102, Training Sword (Bound) as Primary, no Secondary; Stacks: part_slime_gel 3, herb_healing 1, wood_oak 1; Miner XP 32 (from real gathering), Blacksmith XP 0, Hunter 0. Removed: the crafted iron sword +3 (made from granted ore and gold), the remaining potion (bought with granted gold), and Blacksmith XP 70. Both test swords were already gone (dismantled and sold); all granted stones were spent. No MCP_ scripts or attributes left.

## Greenhaven Town enlarged (place saved as version 5, not published; no code touched)
Supersedes the town line of the version-3 blockout above. Town = 160×160 inside stone walls: x -280..-120, z 120..280, centre (-200, 200).
In this map -z points north, toward the Training Ground, the Meadow and the cave.
- Terrain: flat at y=2 to x -292 / z 292. The SW hill ring's inner slope was cut back into a ramp of about 0.9 rise per stud (WriteVoxels). The ring still closes around the town.
  Ground: Cobblestone streets, a Pavement plaza, Grass lawns, a Ground (dirt) craft yard, a Mud paddock.
  Gotcha: the rendered terrain surface is 2 studs above the top of the last full voxel layer.
- Walls `TownWalls`: 12 high, 4 corner towers, 2 gatehouses with 16-stud openings.
  East Gate (-120, 200) is the main entrance, with a dirt road east. North Gate (-200, 120) leads to the Training Ground.
- Streets:
  - main street z=200 runs from the East Gate to the plaza, then on west to the Guild;
  - north and south streets at x=-200;
  - cross street x=-150, z 140..262;
  - lanes at z=155 and z=245.
- Plaza 40×40 (x -220..-180, z 180..220): Fountain (-200, 200), QuestBoard sign (-213, 186.5), SpawnLocation (-212, 2.5, 214).
- Craft quarter: Forge centre (-166, 224); `Forge`-tagged Anvil at (-169, 6.1, 223), prompt "Use Forge". Workshop (-133, 225), woodpile, ore cart.
- Market: GeneralStore centre (-167.5, 182) facing the main street; `Shop` Counter (ShopId general) at (-167.5, 4.75, 185.5).
  3 empty stalls: MarketStall_1 (-140, 187), _2 (-130, 187), _3 (-134, 211.5).
- Adventurers' Guild (biggest, with a tower) centre (-255, 200), door east. Warehouse (-245, 172). PetStable (-262, 264) + Paddock (-238, 264).
  Inn moved to (-200, 264), door north. 9 houses in `Houses`. 33 `StreetLamps` (same lamp clone).
  Signs: header boards on the Guild, Warehouse, Inn and Store; post signs for the Stable, Workshop, Forge and Quest Board; gate signs outside both gates.
- SafeZone part: 168×40×168 at (-200, 20, 200); properties unchanged.
- Training Ground moved by (-10, 0, -12): MonsterSpawn (-200, 3, 80), fence x -226..-174, z 60..100, opening facing the North Gate.
- Old roofs were V-shaped (wedges flipped the wrong way); fixed on the Forge and Inn, new buildings are built correctly.
- Walk times at WalkSpeed 16 from the spawn: forest sign 29.7 s, Forge 2.9 s, Shop 3.9 s, Training Ground entrance 7.5 s.
- Checks: respec refunded on the plaza and refused outside ("Stats can only be reset in town."). The temp point was removed (Allocated 0 / Unspent 0).
  IsInSafeZone is true at the plaza, inside both gates, the corners, the Guild and the Stable; false just outside both gates and at the Training Ground.
- Screen captures rendered pure white for the whole session (Studio viewport issue), so nothing visual was verified.

## Greenhaven social hub (version 6, replaces the v5 layout)

No code changes. Saved to Roblox as place version 6 (not published).

**Shape.** Walls x -300..-110, z 110..300 (190 x 190), 12 studs high, with corner towers.
- East Gate (-110, 205): 20 wide, faces the Meadow road.
- North Gate (-205, 110): 16 wide, faces the Training Ground.
- Viewpoint tower at the NE corner (-110, 110):
  - deck at y 18.6, with 2 benches;
  - reached by a 16-step stair inside the north wall, from x -166 to -118;
  - line of sight to the Meadow is clear.
- Avenues:
  - east avenue: z 195..215;
  - north avenue: x -213..-197;
  - south avenue to the stage;
  - west avenue to the Guild.

**Districts**
- **Plaza:** x -237..-173, z 173..237, centred on the fountain at (-205, 205). The fountain was scaled 1.6x.
  - 8 three-seat benches, 4 planter trees, and 2 corner benches.
  - Notice board at (-225, 176). Leaderboard spot at (-185, 176).
  - Spawn at (-205, 2.5, 228).
- **Guild quarter (W):**
  - Adventurers' Guild walk-in hall: centre (-272, 205), 34 x 36, 18 high, door facing E.
    - Inside: a meeting table with 14 Seats, 4 side benches, a banner, and a board.
    - Outside: a 34-stud tower at (-284, 230).
  - 3 walk-in guild houses, "Unclaimed", each with a table, 4 seats, and a blank banner:
    - (-268, 172)
    - (-268, 242)
    - (-246, 252)
  - 4 blank banner spots on the west avenue.
- **Tavern (SE):** walk-in, centre (-151, 237), 26 x 34, door facing N.
  - Inside: a bar with 4 stools, 4 tables with 4 seats each, and a fireplace with a chimney.
  - A porch with 2 benches outside.
- **Craft quarter (SE):**
  - Forge anvil at (-153, 6.1, 277), `Forge` tag kept.
  - Workshop at (-122, 272).
  - Yard props.
- **Market (NE):**
  - General Store counter at (-150, 4.75, 185.5), `Shop` tag and ShopId=general kept. It faces the avenue.
  - Market square: x -172..-128, z 136..168, with 6 empty stalls.
  - Trading Corner: x -128..-112, z 150..195, covered, with 2 trade tables, 8 seats, and crates.
- **Park (NW):** x -292..-218, z 116..160.
  - Paths, 10 trees, 6 benches, 4 flower beds, and a pond.
- **Amphitheater (S):** stage at (-205, 292) with a backdrop and curtain.
  - 3 tiers at r 14 / 18.5 / 23, with 30 Seats and a centre aisle.
- **South-west:**
  - Warehouse at (-283, 268).
  - Pet Stable at (-286, 289).
  - Paddock: x -270..-246, z 281..297.
- **Houses:** 8 closed houses.
- **Lamps:** 43.

**SafeZone:** 206 x 40 x 206 at (-205, 20, 205), covering x -308..-102 and z 102..308. Properties kept.
- Only Sign_TownEast lies outside it.

**Training Ground:** shifted -5 x, so its opening is centred on the North Gate.
- Spawn at (-205, 3, 80). It is outside the SafeZone.

**Gate signs moved:** East to (-100, 224), North to (-224, 103).

**Checks**
- 1088 parts swept: no overlaps between structures.
- No MonsterSpawn or ResourceNode inside the town.
- 148 Seats in town. 53 PointLights (lamps, interiors, fire).

**Play results** (character_navigation / MoveTo timing):

| From the spawn to | Time |
|---|---|
| Forest sign (98, -53) | 29.3 s |
| Forge | 5.0 s (panel opens on the first E) |
| Shop | 4.8 s (panel opens on the first E) |
| Guild hall interior | 3.8 s (sat at the meeting table) |
| Tavern | 5.0 s (sat on a bar stool) |
| Training Ground entrance | 9.5 s |

- Stair foot to the viewpoint deck: 4.6 s.
- IsInSafeZone:
  - true: plaza, guild hall, tavern, park, stage, deck, inside both gates, NW and SE corners;
  - false: outside the East Gate, the Training Ground, and the TG entrance.
- Respec: refused outside the gate with "Stats can only be reset in town."; refunded on the plaza.
  - The temporary Str 1 was restored to 0/0. The profile is still Gold 102.
- Console clean.

**Caveats**
- Screenshots render white in this Studio, so a human must check the look.
- Players who walk into a bench Seat sit down (standard Roblox behaviour). This happened once on the plaza ring.
- The pathfinder cannot route over the scaled fountain basin. Players walk around it.

## Greenhaven spread out + grounding fixes (version 7, replaces the v6 layout)

No code changes. Saved to Roblox as place version 7 (not published).

**Fountain bug: cause and fix**
- The Fountain model's pivot is rotated 90° (the basin is a cylinder on its side).
- After `ScaleTo(1.6)`, the v6 build rested it on the ground with `GetBoundingBox()`, whose box is in that rotated frame, so its "height" was really the 22.4-stud basin diameter.
- Result: the basin bottom sat at y 7.04 over ground at y 2.0, floating 5.04.
- Now it is placed by its true world-space bottom: y 2.00, centred at (-230, 230).

**Size**
- Walls x -360..-110, z 110..360, so 250 x 250 (was 190 x 190).
- Grown toward -x and +z, away from the meadow (+x) and the forest / Iron Cave (-z). The east wall and the NE viewpoint corner did not move.

**Gates**
- East Gate (-110, 230), 20 wide.
- North Gate (-230, 110), 16 wide.

**Main avenues: 22 wide**
- east: z 219..241
- north: x -241..-219
- south: x -241..-219, to the stage
- guild square: x -300..-273

**Side streets: 12 wide**
- cross street: z 292..304
- guild lanes: z 195..207 and z 253..265
- guild link: x -296..-284
- market links: z 148..160 and x -152..-140

**Plaza:** 86 x 86 (x -273..-187, z 187..273), fountain at (-230, 230).
- Open ring out to r 36.
- 6 three-seat benches in bays at the plaza edges, between shrub planters, away from the avenue mouths. Corner trees.
- Notice board (-255, 190). Leaderboard spot (-205, 190).
- Spawn (-230, 2.5, 256).

**Districts**
- **Guild hall:** 44 x 40, centre (-320, 230), door facing E.
  - Interior 42 x 38, with the table in the back half: 14 side seats plus 1 end seat, and 18 wall-bench seats.
  - 113 free 3x3 standing cells.
  - Tower at (-350, 200).
- **Guild houses:** (-325, 186), (-325, 274), (-290, 186).
- **Banner spots:** 4.
- **Tavern:** 38 x 32, centre (-159, 267), door facing N.
  - Bar along the back wall with 5 stools at the end of the door lane.
  - Fireplace on the W wall. 4 tables x 4 either side of the door lane.
  - 43 free standing cells.
  - Outdoor benches beside the tavern at x -134, not in front of the door.
- **Forge:** anvil (-171, 6.1, 330). Workshop (-128, 331). Craft yard x -192..-114, z 304..356.
- **General Store:** counter (-168, 4.75, 207.5), facing the east avenue.
  - Market square x -196..-140, z 132..176, with 6 stalls.
  - Trading Corner canopy centred at (-124, 158).
- **Park:** x -352..-276, z 118..172.
  - 12 trees, 6 benches set 3 studs back from the paths, pond at (-296, 128), 4 flower beds.
- **Amphitheater:** stage at (-230, 344). 3 tiers at r 17/22/27 with 36 seats, and a 4-segment aisle in line with the south avenue.
- **Warehouse:** (-340, 316). **Pet Stable:** (-345, 347). **Paddock:** x -328..-300, z 334..356.
- **Houses:** 6 (was 8). 2 were dropped and 1 was made smaller (12 x 12) to get the spacing.

**Clear gaps between buildings:** 10-25 studs, mostly 13-20 (v6 was mostly 6-10).

**SafeZone:** 264 x 40 x 264 at (-234, 20, 234), covering x -366..-102 and z 102..366. Tag and properties kept.

**Training Ground:** shifted -25 x, so its opening is centred on the North Gate. Spawn (-230, 3, 80).
- Gate signs: East (-97, 254), North (-262, 102).

**Terrain**
- Flat to x -374 / z 374, with a 0.9 ramp into the hill ring. The ring now peaks at about 25 (was about 43).
- Under the Training Ground: flattened, with a 0.9 ramp.
- The old ~20-stud terrain cliff at z ~96 north of the west wall is now a 0.9 slope.

**Grounding fixes**
1. Fountain: was 5.04 above the ground, now on it.
2. TrainingGround.WeaponRack: was 0.52 above the ground, now on it.
3. Training Ground fence posts at x -256 were buried 0.5-0.62 in a terrain bump; the terrain was flattened.
4. Viewpoint stair rail posts: hung 1.2 beside the steps. The rail moved onto the step edge (z 117.4) and each post now stands on its step.

**Final check**
- 171 models: none floating or buried more than 0.5.
- Remaining flags are intentional hanging parts: rails, sign boards, the curtain, the leaderboard panel, the weapon-rack crossbar.
- No overlaps between structures. 1097 parts, 150 Seats, 56 PointLights.

**Play results**

| From the spawn to | Time |
|---|---|
| Forest sign | 33.5 s |
| Forge front | 6.0 s (panel opens on the first E) |
| Shop | 5.9 s (panel opens on the first E) |
| Guild hall interior | 5.1 s |
| Tavern interior | 6.0 s |
| Training Ground dummy area | 12.0 s |

- IsInSafeZone:
  - true at the plaza, guild hall, tavern, park, stage, forge, warehouse, deck, inside both gates, and the NW, SW and SE corners;
  - false outside the East Gate, outside the west wall, at the Training Ground and at its entrance.
- Respec: refused outside with "Stats can only be reset in town."; refunded on the plaza. The temporary Str 1 was restored to 0/0. Gold 102.
- The first playtest found the old tavern terrace benches catching walkers. They were moved, and on the replay nobody sat by accident.
- Plaza diagonal and edge-loop walks: no accidental sits.
- Console clean.

## Slice 3 map: weapon racks, archery range, mana crystals (version 8)

No code changes; no code reload. Saved to Roblox as place version 8 (not published).

**Training Ground weapon racks** (folder `TrainingGround.WeaponRacks`)
- Each is a model `WeaponRack_<School>`. The single tagged part is `Rack`: a 5 x 3.5 x 1.6 wooden cabinet standing on the ground, with tag `WeaponRack` and attribute `School`.
- Each model also has a backboard, a placeholder weapon shape, and a small sign on the front ("<School>" / "Take a starter weapon").
- They sit along the inside of the south fence, either side of the 12-stud entrance (x -236..-224), fronts facing into the yard (north).

| School | Rack position | Placeholder weapon |
|---|---|---|
| Sword | (-251, 3.75, 96) | sword + round shield |
| Daggers | (-242, 3.75, 96) | two crossed daggers |
| Bow | (-218, 3.75, 96) | bow + quiver |
| Staff | (-209, 3.75, 96) | staff with a glowing tip (small PointLight, no shadows) + spellbook |

- The old untagged decorative WeaponRack was removed. The 3 straw bales moved to the west fence (x -252.5, z 74 / 78.5 / 83).
- The training_dummy spawn (-230, 3, 80) is unchanged.

**Archery range** (folder `TrainingGround.ArcheryRange`)
- Plain parts: a shooting-line plank at z 91.5, x -217..-205.
- 4 targets on stands, with the face centre at y 6:

| Target | Position | From the Bow rack | From the shooting line |
|---|---|---|---|
| 1 | (-211, 70) | 26.8 | 21.3 |
| 2 | (-207, 64) | 33.7 | 27.3 |
| 3 | (-215, 62) | 34.0 | 29.3 |
| 4 | (-250, 66), west lane | 30 from the Sword rack | |

**Iron Cave mana crystals**
- Each is a model `ManaCrystal_n`: a rock base, the tagged `Crystal` part, and 3 Neon shards.
- The tagged part is Glass, blue, with a PointLight (range 14, no shadows). It has tag `ResourceNode` and `ResourceId = "crystal_mana"`, matching the IronOre pattern (tag on one part inside the model).
- They sit at the mouth of the silver chamber, between IronOre_5 (-150, -247) and the silver nodes.

| Crystal | Position (x, base bottom y, z) | Nearest node |
|---|---|---|
| ManaCrystal_1 | (-159, 1.81, -254) | 8.5 |
| ManaCrystal_2 | (-148, 1.75, -261) | 13.0 |
| ManaCrystal_3 | (-162, 1.62, -262) | 8.5 (8.9 to SilverOre_1) |

- ManaCrystal_1 is on the west side of the 13-stud flat tunnel floor, so the east side stays open for walking.

**Checks**
- Grounding: all racks, targets and bales are 0.00 off the ground. Crystals: no float, worst sink 0.19 / 0.22 / 0.33.
  - The first crystal placement had sat ManaCrystal_1 at the foot of a wall slope (2.3 buried on one side). It was moved.
- No overlaps with anything in the map.
- All 4 WeaponRack tags and School attributes are set. All 3 crystal_mana tags and ResourceIds are set.
- Walking from the Training Ground entrance (-230, 104) to each rack front: Sword 2.0 s, Daggers 1.3 s, Bow 1.3 s, Staff 1.9 s.
- All crystals can be walked up to from the tunnel.
- Expected console warnings with the current (Slice 2) code: `[GatheringService] ResourceNode needs a ResourceId with Gather` for the 3 crystals, because `crystal_mana` comes with the Slice 3 Items. Rack prompts also need the Slice 3 code.

## Task 8: Slice 3 load and full playtest (place version 9, not published)

Loaded 52 files. Console clean ("Greenhaven server started with 12 services", no crystal_mana warnings). Profile backed up first and restored at the end (store re-checked: L1 XP30 Gold 102, Mastery all 1/0, Loadout Primary only, 1 item, Miner 1/32).

### Pass
- Racks: all 4 prompts; Sword "You already have Training Sword."; Daggers/Bow/Staff added; 2nd Daggers take "You already have Training Daggers."; Secondary filled.
- Looks: daggers x2 (both hands), bow (left), staff (right, light), sword + shield; shield only with Sword.
- Sword combo 10/11/15, Shield Bash 16 + Stagger.
- Daggers combo 6/6/6/7/7; Twin Fang from behind: both hits crit (18/18, after fix); dodge costs 15; parry at 0.1 s, full hit at 0.6 s.
- Bow arrows hit; charged shot slows to 9.6 (x0.6) and pierces 1; block 20 -> 11.
- Staff bolts 8-9; charged sphere explodes on 2 dummies, costs 10 Mana; Mana Barrier 20 -> 8 (Mana 50 -> 44); 0 Mana -> GuardBreak.
- Skills: Shield Charge 12 + Stun; Counter Strike blocks and counters 30 (300%); Defensive Stance 20 -> 13 + taunt 4 dummies; Quick Strike 3 hits; Shadow Dash hits (16) and ends behind facing the target (after fix); Backstab 15 front vs 40-41 behind; Smoke Escape DropAggro + WalkSpeed 20.8 for 4 s; Hunter's Mark chip + arrow 7 -> 8; Multi Shot 5 arrows; Explosive Arrow explode 8 + Burn ticks (orange numbers, Burn chip); Fireball Burn; Ice Spear Slow (chase speed 8.3 -> 5.0); Mending Light +18 HP for 35 Mana; Lightning Burst 31 + chain to 3 (Chain effect 4 points).
- Passives at 20: Bulwark parry +15 stamina (55.4 -> 70.4); Arcane Flow +5 mana on the 3rd bolt.
- Mastery: dummies give XP at mastery 2, nothing at 4 (cap 3); slimes give XP; toast "Sword Mastery 5 - Shield Charge unlocked" and skill slot unlocks.
- K panel: 4 schools with bars, skills with levels, passive; I/C/K replace each other (one menu at a time).
- Target lock: Tab locks (ring + highlight), cycles through dummies then clears; Hunter's Mark arrow went to the locked slime with the mouse elsewhere.
- Crystals: "Requires Miner level 5" below 5; gathered at Miner 5 (+1 crystal_mana, +14 Miner XP). Forge Craft tab lists 8 recipes; Iron Daggers and Apprentice Staff crafted through the UI.
- Regression: shop buy (25 G), potion H (+40%), swap X (refused in combat by design, works out of combat), autosave writes the store.

### Bugs fixed (src, no src/shared changes)
1. client/Controllers/InputController.luau:220-226 - Tab arrives with gameProcessed=true (Roblox player list binds Tab), so target lock never fired on PC. Now Tab passes unless a TextBox is focused.
2. server/Services/CombatService.luau:37-39, 724-745 (startDash) - dash hit box sampled the root before replication caught up, so Shadow Dash / Shield Charge hit at the start point (Shadow Dash did no damage). Now waits (max 0.6 s) until the root left the start and stayed still 0.12 s.
3. server/Services/CombatService.luau:549, 566-571, 594-595 - Twin Fang's 2nd hit lost its back crit (the 1st hit turned the monster). The side is now decided at each monster's first strike of the action and cached.
4. server/Services/MonsterService.luau:43-44, 151-175, 639 - monsters snapped to face their target every AI tick, so back attacks on engaged monsters were impossible. Now they turn at 240 deg/s and start a wind-up only when facing within ~45 deg. Design-level change: please confirm.

### Not fixed (needs a decision)
- Piercing Shot vs short monsters: aim slopes down from head height (root + 1.5) to the target, so the arrow hits the ground ~5 studs past the first slime; "several in a line" only works on close or tall targets. Options: aim flat at target height after the first hit, or start the shot lower / ignore terrain for a few studs.

### Human check
- Feel: combo timing, dash distances, monster turn rate (240 deg/s), charge slow.
- Phone aim and touch buttons; gamepad (D-pad, lock on R3/middle).
- Visuals of chips (Stun/Slow chips exist but only Mark/Burn were seen on screen), lock ring, explosions, chain lightning, heal ring.
- Escape opens the Roblox menu and does not close game panels (walk away or press the key again). Fine, but worth knowing.

## Task 9: Slice 4 map (fl-studio), saved as place v10 (not published, no code reloaded)

### School Quarter
New walled annex east of the old East Gate: x -110..10, z 110..262.
- The main avenue (z 219..241) continues into it.
- School Lane (cobblestone x -60..-40) runs north to the new MeadowGate at (-50, 110), which lines up with the meadow dirt road.
- The old east wall segment z 118..217 was removed.
- Corner towers at (10,110), (10,262) and (-110,262).

Halls (floor top y 3.2, doors face the lane):
- **HallOfTheShield** (Sword, red): stone keep, x -99..-69, z 172..204, centre (-84, 188). Door E. 12 seats. Rack (-88, 175.4). Trainer Ser Bastian, torso (-94.5, 6.8, 188).
- **HallOfTheArcane** (Staff, blue): round tower r 12.5, centre (-82, 140). Door E, orb at y 44.9. 10 seats. Rack (-83, 130.2). Trainer Magister Orrin, torso (-91.6, 6.8, 140).
- **HallOfShadows** (Daggers, violet): narrow, dark, lantern-lit, x -31..1, z 129..149, centre (-15, 139). Door W. 15 seats. Rack (-10, 131.4). Trainer Nyx, torso (-4.5, 6.8, 139).
- **HallOfTheHunt** (Bow, green): timber lodge, x -31..1, z 170..204, centre (-15, 187). Door W, antlers on the gable. Archery lane along the N wall with targets at x -1. 11 seats. Rack (-14, 201.8). Trainer Ilsa, torso (-5, 6.8, 190.5).

Each hall has a Crest panel (attribute School) above its door.
- SchoolGarden: crest obelisk at (-50, 252), 4 trees, 2 benches.
- 7 new street lamps; the lamp at (-100, 203) was moved to (-106, 216).

### NPCs
Each NPC is a placeholder model; the Torso is tagged NPC, has the NpcId attribute and is the PrimaryPart. Each has a name-sign post. Torso positions:
- Aldric (-246, 5.6, 89) at the Training Ground
- Maren (-248, 5.6, 208) on the plaza
- Rhea (-305, 6.8, 219) in the guild hall
- Borin (-176, 6.6, 326) in the forge
- Lina (-168, 6.6, 204) behind the store counter
- Tom (-175, 6.8, 277.5) at the west end of the bar
- Kael (60, 5.6, -85) at HunterCamp (tent, fire, drying rack)
- Greta (-133, 5.6, -175) at MiningCamp (tent, fire, crates, pick)

Camps are in Map.Camps.

### Board, Waystones, areas, spawns
- QuestBoard: Plaza.QuestBoard.Board (-255, 9, 190), tagged QuestBoard. This is the renamed NoticeBoard.
- Waystones are in Map.Waystones; the pillar carries the tag and WaystoneId.
  - ws_town (-246, 262)
  - ws_forest (92, -46)
  - ws_cave (-170, -178)
- Map.QuestAreas:
  - area_meadow: x -102..85, z -28..106
  - area_forest_edge: x 40..300, z -150..-30
  - area_forest_deep: x 40..300, z -295..-150
  - area_cave_entrance: x -190..-100, z -195..-150
  - area_cave_depths: x -185..-130, z -285..-195
  - area_viewpoint: x -118..-102, y 17..32, z 102..118
  - area_training: x -250..-210, z 54..106
- New spawns:
  - Boar: (255,-250), (90,-220), (110,-175); C2, R12/12/10, RT25.
  - Spider: Tunnel (-150,-197) and Alcove (-171,-247), R4 C2 RT25. Nearest nodes are 13.5 and 13.8 studs away. The alcove is a new terrain pocket at x -180..-164, z -252..-240.
  - Rabbit: (-35,15), (45,100); R14 C3 RT15.
- All 3 wolf markers are now Count 3, as the contract says.

### Checks run
- Tag counts: NPC 12, Waystone 3, QuestBoard 1, QuestArea 7, WeaponRack 8, MonsterSpawn 14.
- Line of sight to every NPC torso, Waystone and the board: OK.
- No collidable overlaps.
- Bottoms sit on the ground.
- Door paths are clear.
- Studio screen_capture renders blank, so nothing was checked visually; the next playtest should look.

## Task 10: Slice 4 load and full playtest

**Outcome:** 67/67 files loaded with the byte-size check. The owner's v2 profile was backed up before the load (backup-profile-slice4-player_11144651430.json) and written back exactly afterwards; the DataStore was read back and matches (SchemaVersion 2, L1, XP 30, Gold 102, 1 sword, Miner 1/32, no lock). The place is saved as v11 and was not published. The playtest is stopped and the file server is stopped. Temporary MCP scripts and attributes were removed and Bootstrap is enabled.

**Restore choice:** I restored the pre-test v2 profile, not a migrated v3 copy. On the owner's first real join the v2→v3 migration runs and day 1 of the login reward (+50 g) is granted for real.

### Results by checklist item
1. **Load and migrate: PASS.**
   - The console is clean ("15 services"); the only errors came from my own probe scripts.
   - v3: level, gold, items, mastery and professions are unchanged.
   - Added: ActiveEffects, Login {Streak 1}, Waystones (ws_town active and last), and Quests with 3 dailies offered.
2. **Login reward: PASS.** The day-1 popup appears once (+50 g). After a rejoin on the same day there is no popup and the console has no LoginReward line.
3. **Markers and main chain: PASS.**
   - Markers: `!` is shown only over quest givers, with name and role.
   - The whole chain ran to the end: First Steps → Elder's Welcome → Quenching Gel → Wolves at the Edge → Deep Veins → Thornback Hunt.
   - Reach areas, Talk, Kill, Gather, Skin and Collect (removed at turn-in) all work. XP, gold and item rewards and the toasts are correct (Thornback: +1300 XP, +75 g, +2 Enhancement Stone I).
4. **School quests: PASS.**
   - Shield and Steel (Equip + Mastery 2) is ready the moment it is accepted.
   - Hold the Line (4 wolves with Sword) pays out 300 Sword Mastery XP (241 → Level 4).
5. **Quest UI: PASS.**
   - Board: 3 offered. Gel Supply completed and shows "Done today"; Slime Cull progress counts.
   - Log (J): Abandon opens a confirm dialog. A Main quest shows "Main quests cannot be abandoned", and the server refuses with "Main quests can't be abandoned."
   - The tracker updates. One-menu rule: pressing I closes the log.
6. **Waystones: PASS.**
   - Attune messages appear.
   - The Travel panel lists 3 Waystones. The cast bar runs and the teleport lands clear of geometry.
   - Damage cancels the cast ("Travel cancelled.").
   - Respawn happens at the last Waystone.
7. **XP potion: PASS after a fix.**
   - Character and mastery XP get ×1.5; profession XP is not boosted.
   - The HUD chip "XP x1.5 mm:ss" shows.
   - BUG (fixed): the fifth potion was spent at about 3599 s, because the boost drains every second and the cap check was `>=`.
8. **Monsters: PASS.**
   - Boar: TelegraphLine (len 20.8, width 4, 0.8 s), then exactly one charge hit (21). A parry gives "Parried" with 0 damage and stuns the boar 1.5 s.
   - Spider web: SlowAmount 0.4, WalkSpeed 16 → 9.6, Slowed chip shown.
   - Rabbit: flees and gives 0 character XP.
   - Wolves come in packs of 3. Hitting one from 45 studs pulls all 3 in.
9. **Skinning: PASS.**
   - The carcass gets a Skin prompt; skinning gives a pelt and Hunter XP.
   - Wolves no longer drop pelts as loot.
   - The refusals for a non-contributor or a second skin were checked by reading the code only, because there was one player.
10. **Piercing Shot: PASS.** One shot hit 2 slimes in a line.
11. **Regression: PASS.**
    - Combat in all 4 schools, each with its own skill bar.
    - Swap (PS ↔ HS), shop buy and sell, forge smelt (Blacksmith XP) and enhance +1.
    - Inventory UI, healing potion, save (LastSave refreshes).
12. **Map: PASS.** Play screenshots worked this time: the 4 halls, the Ser Bastian hall interior and the town Waystone (neutral runes).

### Fixes (src only)
- `src/client/UI/QuestDialog.luau:297`: offers now use QuestInfo.objectiveLine, so they show counts ("Bring Slime Gel 5/6"). Before, the text had no count.
- `src/server/Services/CharacterService.luau:205, 823`: BOOST_FULL_MARGIN = 60. A boost within 60 s of the cap counts as full, so the potion is refused and kept.

### Notes for design (no change made)
- Wolves are very strong for their level: an L4 and an L7 player each died to a pack of 3.
- An NPC whose quest is above the player's level shows "Nothing for you right now", with no hint about the level needed (Borin at L3).
- XP potion: using one with more than 45 min left still wastes the part above 60 min (refusal applies only within 60 s of the cap).
- The QuestDialog keeps the previous selection when reopened, even if a new Main quest is listed first.
- "Ready to turn in" can arrive before the throttled "4/4" progress toast.
- With one key per prompt, the shop counter's Trade prompt wins over Lina's Talk prompt in front of the counter. Players have to stand to the side.

## Task 11: Map fixes from owner feedback (place v12, not published; no code reload)

1. **Waystone symbol.**
   - On all 3 Waystones, the 4 cross-shaped runes (a vertical Rune bar crossed by a RuneBar) are removed, 24 parts in total.
   - Each face now has a neon ring (8 segments, radius 0.72) with a diamond inside (RuneRing / RuneDiamond). Same color and material as before.
   - No code referenced the old part names.
2. **Cross sweep.**
   - A geometry scan looked for crossing perpendicular bar pairs.
   - A name and text scan covered graves, crests, emblems, banners and cross glyphs.
   - One real hit: on the Arcane tower, the lower GlowBand ring ran through the middle of the 6 neon Windows, making glowing "+" shapes. The windows moved up to y 19 (16.5–21.5), so the band is now a sill under them. Nothing overlaps.
   - Already clear:
     - The crests are plain colored panels.
     - The crossroads signpost arrows stick out to one side.
     - The training dummy is a block.
     - There are no grave markers.
     - The other hits were structure (chimneys and roofs, Waystone name plates).
3. **Lina and the Trade prompt.**
   - Lina moved to the right end behind the counter (-160.2, 205.2), still facing the street.
   - The Shop tag and ShopId moved from Counter to a new Ledger (with LedgerPages) on the counter's left end (-173.9).
   - Each end now has only its own prompt in range; the other is 14–15 studs away against a range of 12. In the middle, the one you look at wins.
   - Tested in Play: E at Lina's end opens her dialog; E at the ledger end opens the General Store.
- **Visual:** Play captures rendered white this time, so the new symbol and windows were checked by geometry only. The owner should take a look.
- **Profile:** the stored profile was NOT reset. The owner has played since Task 10, so it holds their live data; my attempt to write the old backup was blocked and nothing was written. These playtests only opened Lina's dialog and the shop; nothing was bought or accepted.

## Task 12: HUD layout load and smoke check

- **Load:** 67/67 files loaded with the byte-size check. On Play the console is clean ("15 services", nothing else).
- **Chat:** TextChatService.ChatWindowConfiguration is now HorizontalAlignment Right, VerticalAlignment Bottom (bottom-right). That is clear of the card (top-left), the tracker (top-right) and the skill bar (bottom-centre, x 456–996 on a 1452-wide screen).
- **Layout, measured in Play at 1452×804:**
  - Status card: top-left (12–450, 12–237).
  - C/I/K/J: a column on the left edge (x 12–96, y 249–621).
  - Skill bar: bottom-centre. Toasts: top-centre.
  - No overlaps.
  - Tracker: anchored top-right in code (offset −8, 8). It was hidden because the owner has no active quest.
- **Panels:**
  - C, I, K, J and an NPC dialog all open and close, and opening one closes the other.
  - The backdrops are fully transparent (no dimming).
  - Escape opens the Roblox menu and does not close panels (normal Roblox behaviour).
- **Locked quest:** Borin (owner at L1): the row and the button show "Requires level 7" for Hammer and Anvil.
- **Note:** centred windows (900 wide) cover the right half of the card's gold and weapon row while open.
- Owner's profile: only panels were opened. The place is saved as v13 (not published) and the file server is stopped.

## Task 13: slice 5a (3D models) load and smoke check

- **Load:** 67/67 files loaded with the size check. ServerStorage.Assets was left untouched (15 weapons, 8 monsters). Place saved as **v16**.
- **Weapons:**
  - WeaponSword and WeaponShield are asset meshes (Sword_0, Shield_0): 1 part each, WeldConstraint, 0 anchored.
  - Walking with a held W covered 31.8 studs in 2 s.
  - Equipping tier 2 Bow, Staff and Daggers, then Sword again, replaced the model cleanly each time, with no duplicates. Daggers put one Daggers_2 mesh in each hand, and the Staff keeps 1 PointLight.
  - The test items were removed afterwards.
- **Monsters:**
  - Every wolf, boar, spider, slime and rabbit has a Visual, and Scale is between 1.00 and 1.25.
  - Top-level wolves (L6) and boars (L9) have Veteran=true and the _veteran mesh. No spider was at L10 at spawn time, so the spider veteran was not seen.
  - The root hitbox is Transparency 1 and its size is Look.Size × Scale.
  - The Visual bottom is level with the ground (raycast offset 0.00).
  - Slime top level (L3) has Veteran=false, which is correct because slime has no _veteran asset.
- **Wolf kill:** left a block carcass (the optional model carcass was not used). "Skin Wild Wolf" works and gave a Wolf Pelt.
- **Melee:** one sword hit on an L1 slime took 90 → 80.
- **Console:**
  - No errors, and no "Weapon asset … is missing".
  - About 180 warnings like `ContentId: rbxassetid://<id> failed due to: Asset content representation is being generated`, for 7 ids. None of these ids appear in Assets, workspace or src. They come from Roblox still processing freshly uploaded content, and should go away once processing finishes.
- **Owner profile:** restored to its pre-test snapshot (XP 30, Gold 152, no pelt).
- **New repo files:**
  - `tools/serve.py` (default root = repo, port 34877). Tested: 67-line manifest.
  - `tools/load_studio.luau`.
  - HANDOFF "Loading code into Studio" steps 3 and 4 updated.
