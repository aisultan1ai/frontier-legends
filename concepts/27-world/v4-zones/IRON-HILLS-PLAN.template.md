# Iron Hills v4: the forge under the snow

Session K, 2026-12-23. 1400 x 1400 studs and caves, levels 7-13. **Paper only: nothing is built, and nothing has been measured in Studio or on a phone.**

- Top view: `ironhills_v4_top.png`; caves: `ironhills_v4_caves.png` (each with `-phone.jpg` and `.svg`)
- Data: `ironhills_v4_layout.json`, heights in `ironhills_v4_height.npy`
- Generator: `ironhills_v4.py`. Change numbers there and rerun it; don't edit the JSON or this file by hand (this text lives in the `.template.md`).

## 1. The zone in short

You arrive by a river in green foothills. Ahead stands a broad white mountain with a red gate in its side. A thread of liquid metal runs out of it, crosses the snow, drops down a cliff and goes dark in a black gorge.

- **Kept from v3:** three tiers, the serpentine road, Greta's camp and lift, Brann's watchtower, the caves that tie the tiers together, the spider's nest reached through the caves, the frozen waterfall and the mana grotto.
- **Changed:** the "Iron Spire" is gone, because spires are not allowed. The landmark is now a flat, broad mountain. The gorge is the heart of the map, and the caves open on both of its walls.
- **New:** the forge with a boss, the river of metal, three riding loops, {{NPLACES}} named places.

## 2. Heights

| Level | y | Where |
|---|---|---|
| River and vale | 8 | Greta's River, Pine Vale, mouth of the gorge |
| Gorge floor | 8-22 | walls 40-54 high on both sides |
| Ledges | 62 | East and West Ledges, 54 above the vale |
| Snow | 132 | Snow Pass, 70 above the ledges |
| Mountain top | 288 | Anvil Mountain, not walkable |
| Caves | 0-132 | from Glow Lake up to the Ice Cave Mouth |

## 3. The wonder: the forge and the river of metal

- **Forge Gate:** 58 high, set in the south face at y 132, red light behind it. It faces the portal.
- **River of metal:** leaves the mountain through a culvert beside the gate, crosses 90 studs of snow, drops 110 studs as the **Metalfall**, runs 310 studs along the gorge and ends in the black Slag Field. Steam rises where it meets ice.
- **See it from everywhere:** by the paper sight check, gate or metal is visible from the portal, from about three quarters of route length and about three quarters of all walkable ground. The north snow behind the mountain can't see it; there the smoke column takes over: it stands 172 studs above the mountain, leans with the wind and glows orange from below.
- **Touch it:** ride over it on the Slab Bridge (snow both sides) and the Chain Bridge (40 studs above), stand under the Metalfall, walk the Slag Field, look out of the Slag Gallery.
- **It burns:** touching the metal hurts and throws you to the bank. It never kills in one hit.
- **Inside:** Forge Hall, floor y 118, roof about y 205, arena r 46. Channels of metal in the floor, a giant anvil, three snow chutes in the roof (three, so nothing in the hall forms an X from above).

## 4. Places: {{NPLACES}} in all

{{NLARGE}} large (their own set piece), {{NMED}} medium (10-30 pieces), {{NSMALL}} small (3-12 pieces, mostly from kits). Numbers match the top view.
{{PLACES}}

**In 1.0** (coordinator, 2026-12-23): <<MODES>>. No prompt may appear that does nothing.

**Small games.** All use session I's existing kinds, so they need map points and data, not new code. Points and data are in `small_games` in the JSON and in `SMALL-GAMES-FOREST-IRON.md`.

<<GAMES>>

**Chests:** <<CHESTS>> places are planned with a chest, and session I adds a small `Chest` kind for them (approved 2026-12-23): each opens once a day per player, with a daily cap of 12 full rewards. The code is in; markers and fixed numbers are in `chests` in the JSON.

The first, bigger idea for a place is kept in the JSON as `later`.

A small story runs through the ruins: the Smith's Boots on the ledges, the Snow Sentinel's head behind the mountain and the carvings in Quench Court are one broken statue. It shows who built the Forgekeeper.

## 5. Monsters

{{MONSTER_TOTAL}}

{{MONSTERS}}

Zone events: **Ore Vein Rush** (level 9-11) and **Avalanche** (11-13). B's zone-event service is not written yet; until it is, both places are scenery.

### New monster: Slagling, level 10-13

- **Why:** the gorge and forge need something born from the metal. Goats and wolves don't belong there.
- **Silhouette:** a low lump of black crust with orange cracks, two short arms, no neck. Glows brighter before it attacks. About 3.5 x 3 x 3.5 studs.
- **Attacks:**
  1. *Slag spit*: slow glowing glob, range 22 (existing `Projectile` kind).
  2. *Belly flop*: disc of radius 5 (existing `Slam` kind).
  3. *Cooling burst* (optional code): when killed it swells for 1 s, then pops; step back or take a small hit.
- **Model:** Blender, about 1,200 triangles, no credits.

### New boss: the Forgekeeper, level 13

- **Why:** the zone climbs toward the forge, so its last fight has to be there. It also prepares players for the Ruin Warden at 15.
- **Silhouette:** a stooped iron giant 16 tall. One arm ends in a square hammer head as big as a hut door, the other in a ladle. A furnace burns in the chest behind a grate, and that is his weak spot. Flat helmet, no horns, no crest.
- **Attacks:**
  1. *Hammer fall*: 1.2 s wind-up, disc of radius 10, then a straight shock line 30 long.
  2. *Ladle pour*: sweeps the ladle and leaves a hot strip 30 x 6 for 6 s. The floor gets smaller, so players keep moving.
  3. *Bellows blast*: opens the chest and blows a wide cone that pushes players toward the channels.
- **Your answer:** three levers drop snow from the roof chutes. If he stands under one, he hisses, his crust cracks and he is **Exposed** for 5 s. Each chute refills in 40 s.
- **Phase 2, at 50 %:** the channels overflow. Three raised plates stay safe, two slaglings crawl out, the hammer beat in the music gets faster.
- **Size of fight:** 1-6 players, 5,000 health solo and 75 % more for each extra player (the Warden's formula). Respawn 10 minutes. Leash is the hall itself.
- **Rewards** (coordinator, 2026-12-23): Gold and XP like the Ruin Warden, a forge material of his own for upgrades, and an Elemental blueprint chance with a guarantee. Full once a day, reduced after.
- **Model:** Blender, no credits (decided). Plates and boxes suit it.
- **Full brief for session B:** `FORGEKEEPER-BRIEF.md`.

## 6. Models for G, beyond the shared kit

Blender only, no credits. Triangles are targets.

{{MODELS}}

- Trees more than 45 studs from any path or place use a simple copy of about 320 triangles. The JSON marks them `far: true`.
- No spikes on the mountain, no crossed beams on bridges, lift or tower: braces run one way only.

## 7. Light, colour and sound

One base for the Place: cold clear day, sun from the south-east so the gate face and Metalfall are lit on arrival. Each sub-region shifts it over about 60 studs, on the client (new small job for C). Start values:

{{MOOD}}

- Orange belongs to the metal only. Keep other lights pale or blue so it stays the strongest colour.
- New effects wanted for C's `Ambient` tag: `Snowfall`, `Steam`, `Embers`, `HeatHaze`.

## 8. Phone budget

{{NPIECES}} placed pieces ({{NTREES}} of them trees) and about {{NCLUMPS}} plant clumps by the density rule. On snow and slag most clumps become drifts, pebbles or crust plates. Heaviest circle of 250 studs in each sub-region, **calculated, not measured**. Caves and the Forge Hall inside are not in it:

{{BUDGET}}

- These numbers leave out monsters (about 10,000 triangles each today).
- **Targets:** up to 450 thousand triangles placed within 250 studs; caves up to 200 thousand; one shadow light at most in the Forge Hall.
- **River of metal:** one glowing sheet with a moving texture plus crust plates. No real lights along it, except four wide ones without shadows at gate, bridge, Metalfall and Slag Pool.
- **Streaming:** default target radius is 1024 studs ([docs](https://create.roblox.com/docs/workspace/streaming)). The gate is 1,040 studs from the portal, so the mountain, gate, river and Metalfall stay always loaded. Keep it to those.
- If a phone drops under 30 fps, cut in this order: snowfall particles, plants beyond 60 studs, simple trees by a third, heat haze.
- Measure at the portal, Warm Stones, Chain Bridge, Tower Top, Slab Bridge and in the Forge Hall fight.

## 9. Travel

{{TIMES}}
- Riding routes are 12-16 wide, at most 14 degrees steep, with bends of radius 25 or more. Both bridges are rideable. Caves are on foot, 11 wide, ceiling 14 or more.
- **Loops:** River and Vale up to the Chain Bridge and back by the Serpentine; the whole lower loop over the Slab Bridge and Ice Stair (the one in the table); the Snow Loop round the mountain.
- **Shortcut:** the Ore Lift skips the lower half of the Serpentine.
- **Waystones (8):** {{WAYSTONES}}.
- **Ways to the Forgekeeper:** gate (south), caves and Cooling Tunnels (west), Snow Loop and Bellows Shaft (north).
- **Ways to the Ancient Spider:** Web Shaft from the west caves, Ice Cave Mouth from the snow, Cooling Tunnels from the forge. The first keeps level 9-10 players away from frost wolves.

## 10. Edges

- **North and west:** glacier and rock walls 60-70 high.
- **South:** wooded bank.
- **East:** foothills fall 45 studs toward Greenhaven, with a broken fence and boulders on the lip. The Pass Lookout sees the town lights.

## 11. Views to judge it by

{{VIEWS}}

## 12. Build order

{{BUILD}}

**Build facts from H (measured in the Meadow Place, 2026-12-23):**

- The terrain surface ends up 2 studs above the height you write, so write the grid height minus 2.
- Water needs a full 4-stud cell of depth, or it disappears. Streams here are cut 5 deep. **Ponds are only marked in the JSON, not cut into the height grid:** dig them 5 deep.
- Roblox's wind-blown grass grows on our painted ground if the slot's base material is Grass, and takes its colour. H plans about one plant clump in six because of it. The clump numbers in section 8 are therefore an upper limit for grassy ground. The phone cost of that grass is not measured, and snow, slag and rock on other base materials get none.

## 13. Quest markers

{{AREAS}}

NPCs: Greta (430, 432), Scout Brann (538, -72). `area_cave_depths` and `area_spider_nest` lie under walkable ground, so their parts must be about 24 high, not tall columns.

**Iron ore on the cave path:** nine `ore_iron` nodes before the lift, six along the Crystal Tunnels and three in the Crystal Hall (`resource_nodes` in the JSON). `main_deep_veins` asks for 6 ore between the cave door and the Crystal Hall. A node gives 4 ore with today's data, so the six tunnel nodes hold 24. The Ore Ledges stay the big iron spot. Other ore and wood spots are named places only; their nodes are still to be placed.

## 14. Data and code changes I need (proposals only)

1. **Waystones:** add `ws_pines`, `ws_watchtower`, `ws_gorge`, `ws_bunkhouse`, `ws_ice_cave`, `ws_forge`; keep `ws_cave` and `ws_hills_pass`. Rename the shown name of `ws_cave` to "Greta's Camp".
2. **Monsters:** `slagling`, `forgekeeper` with loot, and a Brain for the boss.
3. **Who runs the boss:** B, from `FORGEKEEPER-BRIEF.md`. He is not on the Guardian's 45-minute schedule.
4. **Quest text (E accepted, will change it):** Greta's camp is now about 270 studs from the cave door. "Greta's camp is just past the West gate, at the cave mouth" should become "...the cave door is up the rails from her camp".
5. **Brann's quests (E accepted):** quest b uses `area_pass_lookout` and `area_cave_mid`, and quest c uses frost wolves.
6. **ZoneEvents:** `hills_ore_rush` (330, 100), `hills_avalanche` (430, -520), and a second site for each.
7. **New code:** damage from liquid metal; snow chutes with levers (part of the boss Brain); session I's `Chest` kind. The lift is a timber stair in 1.0, because a moving lift has no code. Sleds use the existing Slide kind.
8. **MonsterService:** no change needed. The coordinator accepted the Forest total (relayed by H, 2026-12-23): the cap of 60 counts awake monsters only, and packs sleep when no player is within 80 studs. Rule for all zones: about 15 awake at any one spot. This plan wakes at most 9 (in the caves under the East Ledges), before event waves, summons and extra monsters on full servers.

## 15. Checks

H's v3 checker runs unchanged (lines marked v3), on the new height grid and the real tree crowns. The rest are new and stricter. Cave packs are left out of the v3 road rule, because they are under the roads, not beside them.

{{CHECKS}}

**The landmark, fixed.** The smoke used to end 84 studs above the mountain and was seen from 70 % of H's 20 points. It is now 172 studs tall. That gives 85 % of the 20 points and 92 % of 326 points across all open ground, and eight different tree layouts all gave the same result. The Meadow reaches 99 %. The remaining blind spots are close under a cliff or under the mountain itself. What it costs: one more always-loaded model of about 1,200 triangles, and some see-through overdraw that must be measured on the phone.

**What these checks can't show:** whether it is beautiful, real frame rate, how heat and snow look side by side, and cave ceilings (the caves are lines and circles, not a volume). The Forge Hall fits inside the mountain on paper: its roof at about y 205 is under the y 212 foot of the mountain.
