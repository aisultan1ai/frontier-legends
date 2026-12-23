# Whispering Forest v4: the ring of the Elders

Session K, 2026-12-23. 1500 x 1500 studs, levels 4-10, deep part 16-20. **Paper only: nothing is built, and nothing has been measured in Studio or on a phone.**

- Top view: `forest_v4_top.png` (`-phone.jpg`, `.svg`)
- Data: `forest_v4_layout.json`, heights in `forest_v4_height.npy`
- Generator: `forest_v4.py`. Change numbers there and rerun it; don't edit the JSON or this file by hand (this text lives in the `.template.md`).

## 1. The zone in short

You arrive in bright birch glades in the south-west. Far to the north-east, six glowing tree crowns stand over a dark wood. Everything in the zone leads to them.

- **Kept from v3:** six sub-regions, the ring road round the withered Heartwood, Kael's camp by the portal, the three wards, the Moss Golem dell, the Blight border, the dead-end hollow for the Heartbound Golem, three ways to the Guardian.
- **New:** the ring of giant Elders, a real 38-stud ravine, a sunken hollow, a 40-stud shelf, cliffs at y 62, two rideable loops, {{NPLACES}} named places.
- **No phases.** PLAN-1.0 ships the whole zone. The only lock left is the root wall of the Guardian's glade.

## 2. Heights

| Level | y | Where |
|---|---|---|
| Ravine floor | -34 | Mossy Ravine; rims at 4 and 13 |
| Hollow floor | -16 | Boar Hollows, 20 below its rim |
| Forest floor | 4 | glades, ring, low Blight |
| Terraces | 28-34 | Grey Terrace, High Mist |
| Elder Shelf | 44 | ring of the Elders, 40 above the wood |
| Grey Cliffs | 62 | Stag Court, 58 above the low Blight |
| On the roots | 66-74 | Root Round, Lantern Balcony |
| Crown Deck | 122 | view over the whole zone |

## 3. The wonder: Ring of the Elders

- **Six living Elders**, 164-198 tall, stand 123-149 studs from the centre of the glade. The seventh fell to the east. The Blight began where its crown came down.
- **From far:** crowns and bark seams glow mint green. By the paper sight check they are visible from the portal, from 95 % of route length and from 95 % of a grid over all walkable ground.
- **Walk on it:**
  1. **Long Root**, 11 wide, starts inside the ring road at level 8-10, passes over the road and climbs 66 studs to the Lantern Balcony. A level 8 player can look down on the sleeping Guardian without meeting a level 18 monster on the way.
  2. **Crown Deck**, y 122, by a stair inside the trunk.
  3. **Root Round**, a walk on the roots of four Elders at y 66-70, from the Guardian's Footprints round the north side. Waking the great blossom at the north end makes all six Elders flare.
  4. **Fallen Elder**, a 205-stud hollow trunk you ride through to the East Root Gate.
- **The fight stays as it is.** Flat arena r 58 (the brain uses 48), no trunk nearer than 100 studs, sky open above. Three root gates at r 65-90, all tagged `GuardianGate`, open together after `heart_planting`. The invisible `GladeBounds` ring (r 65) moves here too, because the balcony is above the floor.
- **After the bloom** the Heartwood gets its leaves back and glows too, so the hidden chain changes the skyline for that player.

## 4. Places: {{NPLACES}} in all

{{NLARGE}} large (their own set piece), {{NMED}} medium (10-30 pieces), {{NSMALL}} small (3-12 pieces, mostly from the shared kit). Numbers match the top view.
{{PLACES}}

**In 1.0** (coordinator, 2026-12-23): <<MODES>>. No prompt may appear that does nothing.

**Small games.** All use session I's existing kinds, so they need map points and data, not new code. Points and data are in `small_games` in the JSON and in `SMALL-GAMES-FOREST-IRON.md`.

<<GAMES>>

**Chests:** <<CHESTS>> places are planned with a chest, and session I adds a small `Chest` kind for them (approved 2026-12-23): each opens once a day per player, with a daily cap of 12 full rewards. The code is in; markers and fixed numbers are in `chests` in the JSON.

The first, bigger idea for a place is kept in the JSON as `later`.

## 5. Monsters

{{MONSTER_TOTAL}}

{{MONSTERS}}

Zone events: **Heartwood Bloom** (level 8-10) and **Blight Surge** (16-18), run at different times. B's zone-event service is not written yet; until it is, both places are scenery.

### New monster 1: Glowcap, level 7-10

- **Why:** boars end at level 9 and stalkers start at 10. The Heartwood Ring has nothing of its own.
- **Silhouette:** knee-high stump on two stubby feet under a cap wider than it is tall; the cap glows teal. Reads at once next to boars. About 3 x 4 x 3 studs.
- **Attacks:**
  1. *Spore puff*: slow round cloud at range 20 that slows by 30 % (existing `Projectile` kind).
  2. *Cap bash*: hop and flatten, small disc of radius 5 (existing `Slam` kind).
  3. *Root down* (optional code): under 30 % health it pulls its feet in and heals until hit.
- **Model:** Blender, about 1,500 triangles, no credits.

### New monster 2: Blight Stag, level 18 elite

- **Why:** the Blight has only melee thornlings and brutes and no reason to climb the cliffs.
- **Silhouette:** very tall thin stag, 11 to the shoulder, antlers like dead branches with violet lights, moss hanging from the neck. Antlers rise in a fan, uneven left and right.
- **Attacks:**
  1. *Charge*: line telegraph 40 long, ends in a skid that leaves him open for 2 s.
  2. *Antler sweep*: wide cone in front.
  3. *Blight stomp*: ring that grows to radius 20; jump or dodge through it.
- Walks a loop on the bare cliff top, so he shows against the sky from below. Two of the three attacks need a small Brain.
- **Model:** Blender, no credits (decided).

## 6. Models for G, beyond the shared kit

Blender only, no credits. Triangles are targets.

{{MODELS}}

- Trees more than 45 studs from any path or place use a simple copy of about 320 triangles. The JSON marks them `far: true`.
- No crossing branches or roots in any model; fans and curves only.

## 7. Light, colour and sound

One base for the Place: green half-dark, sun low in the south-west, soft shadows, light bloom. Each sub-region shifts it over about 60 studs. Roblox lighting is per Place, so the shift has to run on the client (new small job for C). Start values:

{{MOOD}}

- Fog must never hide the Elders. If density 0.40 in the ravine does, lower it there first.
- C's `Ambient` tag already has Butterflies, BirdFlock, BirdsTakeoff, Leaves and Sound. New effects wanted: `Fireflies`, `Spores`, `Mist`, `GlowPulse`.

## 8. Phone budget

{{NPIECES}} placed pieces ({{NTREES}} of them trees) and about {{NCLUMPS}} plant clumps by the density rule. Heaviest circle of 250 studs in each sub-region, **calculated, not measured**:

{{BUDGET}}

- These numbers leave out monsters. A wolf is about 10,000 triangles today, so 10-15 monsters add 100-150 thousand. B's simpler distant copies matter more than any tree.
- **Targets:** up to 450 thousand triangles placed within 250 studs; on the Low tier plants only within 80 studs, no plant shadows, one shadow light at most.
- **Streaming:** default target radius is 1024 studs ([docs](https://create.roblox.com/docs/workspace/streaming)). The Elders stand 1,240-1,440 studs from the portal, so the six Elders stay always loaded (`Persistent`). The docs reserve that for rare cases; keep it to these and the Heartwood. Test SLIM for everything else.
- If a phone drops under 30 fps, cut in this order: plants beyond 60 studs, simple trees by a third, fireflies and spores, ravine mist. Never the Elders, cliffs or paths.
- Measure at the portal, South Signpost, Glowcap Grove, Lantern Balcony and Crown Deck.

## 9. Travel

{{TIMES}}
- Riding routes are 12-16 wide, at most 14 degrees steep, with bends of radius 25 or more. The Root Round, stairs and cave are on foot.
- **Waystones (7):** {{WAYSTONES}}. `ws_forest_deep` is 213 studs from the glade centre, which respects the owner's rule of no Waystone at the glade.

## 10. Edges

- **South and west:** walls of old trunks. The Old South Road visibly ends in them.
- **North:** cliff 74 above the shelf.
- **East:** the ground ends in a 70-stud drop into grey mist, behind a dead thorn hedge. The Mist Drop has a rail and a view.

## 11. Views to judge it by

{{VIEWS}}

## 12. Build order

{{BUILD}}

Each step is finished to the slice's quality before the next starts. The Elders come first because every other view depends on them.

**Build facts from H (measured in the Meadow Place, 2026-12-23):**

- The terrain surface ends up 2 studs above the height you write, so write the grid height minus 2.
- Water needs a full 4-stud cell of depth, or it disappears. Streams here are cut 5 deep. **Ponds are only marked in the JSON, not cut into the height grid:** dig them 5 deep.
- Roblox's wind-blown grass grows on our painted ground if the slot's base material is Grass, and takes its colour. H plans about one plant clump in six because of it. The clump numbers in section 8 are therefore an upper limit for grassy ground. The phone cost of that grass is not measured, and moss, mud and rock on other base materials get none.

## 13. Quest markers

{{AREAS}}

NPCs: Kael (-530, 552), Heartwood (0, 0). The `area_moss_dell` part must be about 24 high, because the Great Root Bridge passes above.

**Temporary area:** `area_forest_deep` sits at the Boar Lowland, among boars of level 6-8, because the live `main_thornback_hunt` still sends players to the Forest. It is needed only if the Forest is built before Iron Hills opens. Remove it once that quest's Iron Hills version (`area_mine_rails`) lands. Because of it, the Boar Lowland and its boars must be open for as long as the live quest points here.

## 14. Data and code changes I need (proposals only)

1. **Waystones:** add `ws_hollows`, `ws_heartwood`, `ws_ravine`, `ws_forest_east`, `ws_grey_terrace`; keep `ws_forest` and `ws_forest_deep`.
2. **Monsters:** `glowcap`, `blight_stag` with loot tables.
3. **`heart_keeper` text (E accepted, will change it):** "...at the end of the path behind the Fir Gate" instead of "from the glade's Waystone".
4. **`main_stones_that_walk`:** decision F2 (6 ravine stalkers) fits, and E adds a Reach for `area_moss_dell` when this part is built; Moss Dell has stalkers on both sides.
5. **`side_the_east_ring`:** nearest thornling pack is 150 studs east of the ring, on the grey side.
6. **ZoneEvents:** `forest_heartwood_bloom` (88, -62), `forest_blight_surge` (520, 62), and a second site for each.
7. **MonsterService:** no change needed. The coordinator accepted the Forest total (relayed by H, 2026-12-23): the cap of 60 counts awake monsters only, and packs sleep when no player is within 80 studs. Rule for all zones: about 15 awake at any one spot. This plan wakes at most 6 (by the Ribbon Tree), before event waves, summons and extra monsters on full servers.
8. **Client:** sub-region lighting shift.
9. **World chests:** session I's new `Chest` kind (section 4).

## 15. Checks

H's v3 checker runs unchanged (lines marked v3), on the new height grid and the real tree crowns. The rest are new and stricter.

{{CHECKS}}

**One narrow pass.** The v3 rule looks for a single beacon point, the top of Elder 1, from 20 points, and wants 80 %. This layout gets exactly 80 %. An earlier version got 75 %, and only the random tree positions had changed. Eight different tree layouts gave 80-90 % for Elder 1 and 85-90 % for any Elder. So it holds, but with no margin: keep the view lines in the generator free of trees when building. The blind points are deep under trees or under the Mist Falls cliff.

**What these checks can't show:** whether it is beautiful, real frame rate, fog, and whether G's crowns are thicker than my circles. The sight checks allow up to 60 studs of leaves in the way, the same as v3.
