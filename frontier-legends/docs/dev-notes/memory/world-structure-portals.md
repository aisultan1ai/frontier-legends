---
name: world-structure-portals
description: Owner decision 2026-12-16 — Greenhaven is a hub with 4 portal gates; each zone is its own Place
metadata:
  type: project
---

On 2026-12-16 the owner chose to put zones behind portals ("Порталы в зоны") instead of one walkable map. Before choosing, they heard the downsides: a loading screen on every move, and players split across servers.

**Layout:**
- **Hub (Greenhaven):** the town and Training Ground, with 4 portal gates in the town wall.
- **North:** Meadow Place, levels 1–5.
- **East:** Forest Place, levels 4–10, with the Guardian world boss.
- **West:** Iron Hills/Cave Place, levels 7–13, with snowy mountains.
- **South:** the Ancient Ruins dungeon.
- **Future regions** (Moonwood and later) get portals on the obelisk plaza when they release. No "coming soon" portals.

**Confirmed again the same day:** the owner kept zones-behind-portals after hearing two alternatives, keeping the Meadow inside the hub (the reviewer's advice) and one big streamed map (my advice). Meadow, Forest and Iron Hills each get their own Place. Don't reopen this decision. Defaults for portal behaviour come from `docs/reviews/2026-12-world-consult.md`.

**Why:** the owner disliked the current world. It is one 700×700 green plate with bubble hills, the town is in a corner, and the horizon is empty. They want each zone to be a big map of its own, plus an epic horizon on 4 sides.

**How to apply:**
- Session I writes the zone tech spec (`docs/dev-notes/sessions/I-zones-spec.md`), building on the existing Places/PlaceConfig/TravelService.
- H draws the hub and zone layout plans. G designs the portal gates and backdrop silhouettes.
- The owner approves the layouts before anything is built, and only the owner creates the new Places.
- Related: [[art-direction-stylized-heroic]]

**Hub layout approved (2026-12-16):** owner accepted the reviewer's "rose of roads" (docs/reviews/2026-12-hub-zones-consult.md): light pillars over each gate in zone colour (Meadow gold, Forest emerald, Iron Hills ice-blue, Ruins violet), obelisk-as-compass, straight coloured avenues, then REVISED same day: owner picked variant B "compass plaza" (docs/reviews/img/hub-compass-plaza.png) — 4 empty axis avenues to the gates, the 4 School halls on the plaza diagonals facing the obelisk, services at avenue mouths, ~8 houses moved to the old school quarter. Zones must be open non-linear worlds (beacon, loops, 3 heights, vistas, secrets), not a road with points.

**Also from revision 2:** the Ruins colour should change from amber (too close to the Meadow's gold) to violet. Zone sizes follow the level band: Meadow ~600–700, Forest ~800–850, Iron Hills ~800 plus caves; 1000 only with sprint. H draws the to-scale plan; the game-review session reviews H's hub and zone plans.

**Zone size (owner, 2026-12-16):** owner rejected ~40–50 s crossings ("одну локацию за минуту пройти? так не пойдет"). Zones must be big and explorable: Meadow ~800², Forest ~1100², Iron Hills ~1000×1100 + caves; 5–6 sub-regions each with a Waystone + magnet; built sub-region by sub-region. Don't argue smaller sizes again.

**Round town (owner, 2026-12-16, later):** owner rejected H's rectangular to-scale v3. Wants the reviewer's ROUND schematic literally: round wall, obelisk at exact centre, halls on diagonals, guild/forge/tavern/shop etc. around the plaza ring, 4 axis avenues to 4 gates. Training Ground must NOT sit on the way to a portal (moved into a quadrant). Town centred in the Place; flat lawn outside replaced by sculpted terrain blending into the horizon ring.
Approved: H's round-town plan v4 (concepts/25-town/portal-hub/v4-round/), 2026-12-16 — 20-sided wall r230 around obelisk (−230,230), halls on diagonals, 8 civic buildings at avenue mouths, Training Ground NW quarter, river/lake outside, distinct view beyond each gate. Obelisk is NOT raised (would be a spire).
