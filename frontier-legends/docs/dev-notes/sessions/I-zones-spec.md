# I: Zones behind portals (technical spec v2, decided)

**Owner decision (2026-12-16, confirmed twice):**
- Greenhaven is a hub with 4 gates.
- Meadow Fields, Whispering Forest and Iron Hills are each their own Place, plus the Ancient Ruins dungeon Place.
- This overrides the reviewer's "keep the Meadow in the hub". The §8 answers below come from `docs/reviews/2026-12-world-consult.md`.

Contents:
- the code ownership split is in §6;
- the shared-file patches (for the coordinator) are in §9;
- code distribution is in §10;
- the owner's Studio steps are in §7.

## 0. Summary

| Gate (hub) | Places key | Mode | Levels | Content |
|---|---|---|---|---|
| — | `Greenhaven` (start place) | Hub | — | Town, Training Ground, the 4 gates, the obelisk plaza (future regions) |
| North | `MeadowFields` | Zone | 1–5 | Meadow; opens after `main_first_steps` |
| East | `WhisperingForest` | Zone | 4–10 | Forest, Kael's camp, deep forest, Heartwood, **Guardian Glade** world boss (18–20) |
| West | `IronHills` | Zone | 7–13 | Greta's camp, Iron Cave, the snowy mountains |
| South | `AncientRuins` | Dungeon | 12–16 | Unchanged. The South gate is its `DungeonEntrance` (party start), with a "view of the ruins" behind it |

**Rules:**
- A portal takes you to a **public** server of that zone, which Roblox matchmaking picks. A party goes as **one** group teleport.
- **Waystones are the fast-travel network across Places.** The portals are the walking route.
- **Death never teleports you.** You respawn in the same Place: at the last Waystone you attuned **in this Place**, otherwise at the entrance you came through.
- Quest state lives in the profile, so QuestService runs everywhere unchanged.
- Dailies, the forge, trade, guild founding and the showcases stay **hub only**. Each zone gets a **camp** at its entrance: a fire, its quest giver, a Waystone and a potion and loot vendor.
- **"Continue in <zone>" on join:** sessions always start in Greenhaven (Roblox's start place). If the last session ended in a zone, the player is offered a one-tap return.
- **No "Opens soon" anywhere.** A portal whose Place doesn't exist yet is just sealed decor, with no prompt and no label.

## 1. Modes and services

**`Data/Places`** (§9.1): `Mode` is "Hub" | "Zone" | "Dungeon".
- New functions: `Places.CurrentKey()`, `Places.Get(key)`, `Places.IsOpen(key)` (PlaceId ~= 0) and `Places.KeyForPlaceId(id)`.
- **Studio:** `workspace.DevPlaceMode = "Zone"` plus `workspace.DevZone = "<Places key>"` runs that zone inside any place file. "Hub" and "Dungeon" work as before.
- Once a zone's own file is published, its PlaceId selects it and no override is needed.

| Service | Hub | Zone | Dungeon |
|---|---|---|---|
| CORE (PlayerData, Economy, Inventory, Profession, Mastery, Character, Combat, Loot, Monster) | ✓ | ✓ | ✓ |
| GatheringService | ✓ | ✓ | — |
| ShopService | ✓ | ✓ (camp vendor: potions plus selling loot) | — |
| ForgeService, LoginRewardService, TradeService | ✓ | — | — |
| WaystoneService, QuestService, PartyService, TravelService | ✓ | ✓ | Quest, Travel |
| GuildService, SocialChatService | ✓ | ✓ (no Registrar or Board in zones) | — |
| WorldBossService | relay only (announce, Go) | **hosts in WhisperingForest** (`Extra`) | — |
| DungeonService | — | — | ✓ |

## 2. Portal travel (session I)

**Map contract (H):**
- **`ZonePortal`:** a part or model with `Place = "<Places key>"`.
  - The hub has 3 (N, E, W). The South gate is a `DungeonEntrance` (`DungeonId = "ancient_ruins"`).
  - Each zone has 1, with `Place = "Greenhaven"`.
  - **Optional sign:** a `SurfaceGui` with a TextLabel named `PortalLevels`. The client writes "Lv 4–10" there, coloured for the local player: green when in range, amber within 2 levels below, red when lower.
- **`ZoneArrival`:** a part (its front face looks the way the player should face) with `From = "<Places key>"`.
  - The hub has one per gate (`MeadowFields`, `WhisperingForest`, `IronHills`, `AncientRuins`), plus `From = "*"` at the obelisk plaza (normal joins) and `From = "Tutorial"` on the Training Ground (a new player's first spawn).
  - A zone has `From = "Greenhaven"` and `From = "*"` at its camp.
- **Portal state:**
  - Closed Places (PlaceId 0): the portal gets no prompt and attribute `Open = false`.
  - In Studio, `workspace.DevPortalsOpen = true` opens them as logged stubs.
  - Meadow is sealed **per player** until `main_first_steps` is done: the client hides the prompt and sets the local attribute `Sealed = true` for G/H's dimmed runes, and the server refuses too.

**Flow:**
1. **Prompt:** a ProximityPrompt "Travel", hold 0.5 s, Interaction `ZonePortal`. The **server** handles `Triggered` itself, so C has nothing to route.
2. **Confirm only when needed.** The server sends Notify `Zone` `{ Event = "Confirm", PlaceKey, Name, Levels, Reasons, Members }` when any of these holds:
   - the player is a party leader (`Reasons` includes "Party", with the member list);
   - their level is below the zone's minimum ("LowLevel");
   - it is their first use of this portal ("FirstUse", with a one-time note that logging out in a zone returns you to Greenhaven; tracked in `Counters.Portal_<key>`);
   - they are in a party but not its leader ("LeaveParty": travelling alone leaves the party).

   PortalPanel shows it; **Travel** sends `ZoneTravel(placeKey, true)`.
3. **Solo:** a **1.5 s charge** (`Balance.Zone.ChargeTime`), shown as Notify `Zone` `Countdown` with `Charge = true`. Stepping away (more than `PortalRange` + 4), dying, combat or a trade cancels it.
4. **Party leader:**
   - a **5 s countdown** for the party (`Balance.Zone.Countdown`, the Start machinery shared with the dungeon, `Kind = "Zone"`);
   - at the end, every member within `GatherRadius` (30) of the portal who is not blocked goes in **one** `TeleportAsync`;
   - the leader sees who is not coming and can cancel to wait;
   - members left behind get Notify `Zone` `PartyLeft` with a **Follow** button.
5. **Teleport:**
   - `SaveAsync` for everyone, then `TeleportAsync(placeId, players, options)` to a public server.
   - TeleportData v2 (ids only, untrusted): `{ V = 2, Kind, From, To, TravelId, Waystone?, Party?, Leader?, Build? }`.
   - Retries, `TeleportInitFailed` and the 30 s watchdog are as today. Giving up keeps the player here with a message; only the dungeon return kicks.
6. **Follow (5 min):**
   - The first arrival on the destination writes MemoryStore `ZoneTravel` key `TravelId` = `{ PlaceId, JobId }` with a 10 min TTL.
   - Follow reads it and calls `JoinPlaceServer(player, key, jobId)` with the same `TravelId` and party list.
   - PartyService re-forms the party on arrival, and late arrivals join it.
   - If a group splits across servers, each server re-forms whoever arrived, and the rest see "Your party is on another server: [Follow]".
7. **Return portal:** the same flow to a public Greenhaven server. You arrive at the hub's `ZoneArrival` with `From = <zone>`, the matching gate.
8. **Analytics** (`AnalyticsService:LogCustomEvent`; the fields are the route "From>To" and the kind):

   | Event | Logged by |
   |---|---|
   | `Transfer_Started` | the source |
   | `Transfer_Failed` | the source, on giving up |
   | `Transfer_Arrived` | the destination, once the profile has loaded |
   | `Transfer_LeftDuringLoad` | the destination, when the player leaves before the profile loads |
   | `Transfer_BuildMismatch` | the destination, when TeleportData `Build` differs from its own |

   Kinds: Portal, PartyPortal, Waystone, Follow, Continue, Join, Dungeon, Return.

**TravelService API (new, for other sessions):**
- `TravelService:TeleportToPlace(player, placeKey, info?) -> (ok, reason?)`, where `info = { Kind = "Waystone", Waystone = id }`. Solo; saves first. Used by A for Waystone hops and by the Continue flow.
- `TravelService:JoinPlaceServer(player, placeKey, jobId, info?) -> (ok, reason?)` joins one server of any public Place (Follow, J's "Join their server", B's world-boss **Go**).
  - `info.Fallback = "Public"`: a client-side failure (GameFull, a closed server) retries on a public server of the same Place instead of keeping the player here.
  - `JoinServer(player, jobId)` stays as the Greenhaven shorthand.
- `TravelService:GetArrival(player) -> { Kind, From, Waystone? }?`: this session's validated arrival. nil for a fresh join.
- `TravelService:TakeSessionSpawn(player) -> CFrame?`: the first spawn of a session only (later calls return nil):
  - for a Waystone hop: that stone's arrival point, if it is attuned and in this Place;
  - for a Continue: nil, so the normal rule applies;
  - otherwise: the entrance.
- `TravelService:GetEntranceCFrame(player) -> CFrame?`: `ZoneArrival` for this session's `From`, then `"*"`. A fresh hub join of a player who hasn't finished `main_first_steps` gets `"Tutorial"`.

## 3. Spawn, respawn, Waystones (A, using TravelService)

**`WaystoneService:GetRespawnCFrame(player)`** becomes:
```lua
local travel = registry.TravelService
local first = travel and travel:TakeSessionSpawn(player)      -- arrival spot, first spawn only
if first then return first end
local last = getState(data).Last
if placeOf(last) == Places.CurrentKey() then return arrivalCFrame(last) end   -- Waystones[id].Place, nil = Greenhaven
return (travel and travel:GetEntranceCFrame(player)) or arrivalCFrame(Waystones.Default)
```

**Also A:**
- Expose `WaystoneService:GetArrivalCFrame(id)`.
- In `onTravel`, when the target stone's `Place` differs from this Place: after the cast, `TravelService:TeleportToPlace(player, key, { Kind = "Waystone", Waystone = id })` instead of `PivotTo`.
- Add `WaystoneService:OnHopArrival(player, id)`, which TravelService calls after the profile loads on a Waystone arrival. It sets `Last = id`, replicates, fires `GameEvents "Travel"` (quest credit) and sets `nearby`.

**`Data/Waystones` gets `Place`** (§9.3):
- `ws_town` (Greenhaven), `ws_ruins` (Greenhaven, moved to the South gate);
- `ws_meadow` (new);
- `ws_forest` (Kael's camp), `ws_forest_deep` (new);
- `ws_cave` (Greta's camp), `ws_hills_pass` (new).

This means 2 stones per zone, entrance and deep. There is no profile migration: a `Last` in another Place just isn't used there.

TravelPanel (C) groups the stones by Place; a stone in another Place shows "→ Whispering Forest".

## 4. Quests across Places (E, with C for the UI)
QuestService runs in every Place; Kill, Gather and Skin steps count wherever they happen.

**Changes:**
1. `Data/Npcs.Place`:
   - Kael and Heartwood: WhisperingForest; Greta: IronHills; the zone vendors are new NPCs;
   - everyone else: Greenhaven.
2. `Quests.Areas = { areaId = PlacesKey }` for the tracker. H re-places `QuestArea` parts in the zone maps and keeps their ids.
3. **The Ruins quest** (`Quests.luau` ~207): drop `Reach area_ruins_approach`. The 8 `ruin_skeleton` kills then happen in the dungeon (decided).
4. Quest text that says "go to the forest" should name the gate: "the East gate".
5. Check the hidden-quest rules for map positions in another Place.
6. **C:** the tracker, NpcMarkers and QuestDialog show "Whispering Forest – East gate" when an objective's NPC or area is in another Place. In the hub, the marker points at that `ZonePortal`.

## 5. World boss in the Forest Place (B, C)
- WorldBossService runs only in `WhisperingForest` (through `Extra`). The schedule stays per server; nothing in the fight changes.
- **Announcing it in the hub:**
  - The Forest server publishes MessagingService `WorldBoss` `{ Boss, PlaceKey, JobId, Event, At, Players }` on Soon, Awake, Defeated and Fled.
  - The hub keeps the soonest server and toasts at most once every 5 min.
  - WorldBossHud gets a **Go** button. B's remote checks the announced JobId, then calls `TravelService:JoinPlaceServer(player, "WhisperingForest", jobId, { Kind = "Join", Fallback = "Public" })`. A full or closed server falls back to a public Forest server; a refusal (combat, already travelling) comes back as `reason`.

## 6. Who does what

| Who | What |
|---|---|
| **Coordinator** | The §9 patches: `Data/Places`, `PlaceConfig`, `Net/Definitions`, `Balance.Zone`, `Data/Waystones.Place`, `Data/Npcs.Place`, `Shared/Build` (§10). CONTRACTS "Slice 9". Set up Rojo (§10). |
| **I** | TravelService (portals, charge, party countdown, TeleportToPlace, JoinPlaceServer, Follow, arrivals, Continue, analytics); PartyService (re-forming generalised to `TravelId`); DungeonService (returns land at the South gate); PartyController (Zone events); new **PortalPanel** (confirm, charge ring, countdown, arrival title, Continue prompt, sign colours, local sealing, teleport GUI). |
| **A** | WaystoneService (§3); profile v6 `Travel = { LastZone = "" }` (TravelService creates it lazily until then); keep `TeleportLockWait` within 1–5 s on normal hops. |
| **B** | WorldBossService announces and listens across servers, plus the Go remote (§5). MonsterService: nothing. |
| **E** | §4 items 1–5. |
| **C** | Mount `Menus.Portal = PortalPanel.new(gui, registry)` (optional, as for PartyPanel); `INTERACTION_MENUS` ignores `ZonePortal` (the server handles it); TravelPanel grouped by Place; tracker hints (§4.6); a ReplicatedFirst **arrival loading screen** with zone art (`TeleportService:GetArrivingTeleportGui()`), held until the profile loads; the zone name on the HUD; Toasts `Zone`. |
| **J** | GuildService and SocialChatService run in zones without a Registrar or Board; presence carries `PlaceKey`; "Join their server" calls `JoinPlaceServer(player, presence.PlaceKey, jobId)`. TradeService stays hub only. |
| **H / G** | Rebuild the hub (4 gates with a backdrop view behind each, the obelisk plaza, `ZoneArrival` parts, gate signs); 3 zone maps (about 300×350, 600×650 and 500×600 studs, each with a camp, 2 Waystones and the existing tags); portal VFX in the zone's colour; `ServerStorage.Assets` as a **Package** in every Place. |

**Risks:**
- **Stale code in one of 5 Places.** Rojo plus the build stamp (§10).
- **Loading screens losing players.** Art loading screens, `StreamingEnabled`, and analytics to measure it.
- **Empty zone servers.** Server sizes and the world-boss Go button.
- **A party split across servers.** Follow and re-forming.
- **Logging out in a zone.** The Continue offer on join.

## 7. Owner: Studio and Game Settings, and when
**Now** (H needs the files to build in, and nothing in code waits for them):
1. Game Settings / Asset Manager → **Places → Add new place**, three times: "Meadow Fields", "Whispering Forest", "Iron Hills". Publish each once, even empty.
2. **Send back 3 PlaceIds** (Asset Manager → right click → Copy ID), labelled with their names. The universe should stay 10788121850.
3. Keep **Greenhaven as the start place**.
4. **Max players:** Greenhaven 30–40; each zone 12–16; Ancient Ruins unchanged (4).
5. In each new Place: Game Settings → Security → **Enable Studio Access to API Services**.

**Before the first zone gets code:** the Rojo setup in §10 (about 10 minutes, once).

## 8. Decisions (owner, 2026-12-16)
1. **Portal trigger:** hold 0.5 s. A confirm panel only for a party leader, a low level, the first use, or a member leaving their party; otherwise a 1.5 s charge that a step away cancels.
2. **Level gate:** a soft warning, plus the coloured level number on the gate sign.
3. **Field NPCs:** Kael, Greta and Heartwood stay in their zones. Each zone entrance gets a camp with a potion and loot vendor.
4. **Waystones:** hops across Places are allowed. Dailies, the forge, trade, guilds and the showcases stay in the hub.
5. **Ruins quest:** rewritten as dungeon kills (E).
6. **North gate:** opens after `main_first_steps`, and is visibly sealed before that. The tutorial is at most 2 min, and the first session starts on the Training Ground.

Also decided: no "Opens soon" text anywhere; "Continue in zone" on join in v1; analytics on every transfer; zone servers of 12–16 and a hub of 30–40.

## 9. Shared-file patches (coordinator lands these; exact text)

### 9.1 `Data/Places`
```lua
local Places = {
	Greenhaven = { PlaceId = 133593704297365, Mode = "Hub", Name = "Greenhaven" },
	MeadowFields = { PlaceId = 0, Mode = "Zone", Name = "Meadow Fields", Gate = "North", Levels = { 1, 5 },
		RequiresQuest = "main_first_steps", Color = Color3.fromRGB(240, 200, 90) },
	WhisperingForest = { PlaceId = 0, Mode = "Zone", Name = "Whispering Forest", Gate = "East", Levels = { 4, 10 },
		Extra = { "WorldBossService" }, Color = Color3.fromRGB(70, 200, 130) },
	IronHills = { PlaceId = 0, Mode = "Zone", Name = "Iron Hills", Gate = "West", Levels = { 7, 13 },
		Color = Color3.fromRGB(150, 200, 240) },
	AncientRuins = { PlaceId = 82154494921947, Mode = "Dungeon", Name = "Ancient Ruins", Gate = "South",
		Levels = { 12, 16 }, DungeonId = "ancient_ruins", Color = Color3.fromRGB(150, 100, 220) },
}
local MODES = { Hub = true, Zone = true, Dungeon = true }
-- CurrentKey(): Studio DevPlaceMode/DevZone override, else the entry whose PlaceId == game.PlaceId, else "Greenhaven".
--   DevPlaceMode "Hub" -> "Greenhaven"; "Dungeon" -> "AncientRuins"; "Zone" -> DevZone if it names a Zone entry,
--   else "WhisperingForest" (with a warn).
-- Current(): Places[CurrentKey()].Mode. Get(key) -> entry?; IsOpen(key) -> PlaceId ~= 0; KeyForPlaceId(id) -> key?
-- ForDungeon(dungeonId) unchanged.
```

### 9.2 `PlaceConfig`
- **Hub:** as today. `WorldBossService` stays (OPTIONAL) and **relays** there: B picks Host or Relay at Init from `Places.Get(CurrentKey()).Extra`. A Relay spawns nothing; it listens to MessagingService and handles Go.
- **Zone:** `list(CORE, { "GatheringService", "ShopService", "WaystoneService", "QuestService", "PartyService", "TravelService", "GuildService", "SocialChatService" })` plus `Places.Get(key).Extra`, with `DevSpawnsIfEmpty = false` and `PlaceName = entry.Name`.
- `config.PlaceKey = Places.CurrentKey()`.
- WorldBossService stays OPTIONAL.

### 9.3 Data
- `Data/Waystones`: `Place` on each entry (§3), plus the 3 new stones with `Order`.
- `Data/Npcs`: `Place` (§4.1).
- `Balance.Zone = { ChargeTime = 1.5, Countdown = 5, PortalRange = 14, GatherRadius = 30, FollowWindow = 300, ContinueWindow = 120, LevelWarnBelow = 2 }`.

### 9.4 `Net/Definitions`
```lua
-- Zone travel (TravelService, Slice 9). ZoneTravel(placeKey, confirmed) after a Confirm from the server (the portal
-- prompt itself is handled on the server); ZoneCancel() stops a charge or a party countdown; ZoneFollow(travelId)
-- follows the party; ZoneContinue(accept) answers the join-time "Continue in <zone>" offer.
ZoneTravel = { Direction = "ToServer", Rate = 2, Validate = function(key, confirmed) return Validate.shortString(key, 32) and (confirmed == nil or type(confirmed) == "boolean") end },
ZoneCancel = { Direction = "ToServer", Rate = 2, Validate = function() return true end },
ZoneFollow = { Direction = "ToServer", Rate = 1, Validate = function(travelId) return Validate.shortString(travelId, 40) end },
ZoneContinue = { Direction = "ToServer", Rate = 1, Validate = function(accept) return type(accept) == "boolean" end },
```
- Notify kind **`Zone`** carries `{ Event, ... }`:
  - Confirm `{ PlaceKey, Name, Levels, Reasons, Members }`;
  - Countdown `{ PlaceKey, Name, StartsAt, Charge, Leader }` (Charge = the solo 1.5 s charge);
  - CountdownEnded `{ PlaceKey }`;
  - Teleporting `{ PlaceKey, Name }`;
  - Failed `{ PlaceKey }`;
  - PartyLeft `{ PlaceKey, Name, TravelId, ExpiresIn, LeaderName }`;
  - Continue `{ PlaceKey, Name, ExpiresIn }`.
- Toasts ignore `Zone` (PortalPanel shows these).

## 10. Code distribution: Rojo for code, Packages for Assets (recommended)
**Why not Packages for code:**
- A Package copy only updates when its Place is opened in Studio, and every Place still has to be published again.
- Scripts inside Packages also drift away from the repo, which is the source of truth.

**Why Rojo:**
- The repo is already a Rojo project (`default.project.json`, with `rojo 7.4.4` pinned in `rokit.toml`).
- `rojo serve` syncs the exact files into whichever Place is open. It replaces our `serve.py` + `load_studio.luau` loader, which needs the same per-Place step but is pasted by hand.
- The map and `ServerStorage.Assets` are outside the project tree, so Rojo never touches them.

**For each release, per Place:**
1. Open the Place.
2. Rojo → Connect.
3. Check the build stamp.
4. File → Publish.

Claude can drive steps 1–4 through Studio MCP (`open_place`, `save_place`) once the owner allows it.

**Owner, once:**
1. Install Rokit: run its official install script from github.com/rojo-rbx/rokit in Terminal. Then, in the repo folder, run `rokit install`, which installs the pinned rojo, stylua and selene.
2. Run `rojo plugin install` (installs the Studio plugin), then restart Studio.
3. When Claude runs `rojo serve` from the repo, the Rojo panel in Studio shows Connect.

**Assets:** convert `ServerStorage.Assets` into a **Package** in Greenhaven, then insert it into each other Place.
- Turn on AutoUpdate, so a new model reaches every Place the next time it is opened and published.

**Build stamp:**
- `src/shared/Build.luau` returns `{ Id = "<git short hash or timestamp>" }`, written by a one-line tool before each sync.
- Every server logs it at boot. TravelService puts it in TeleportData and logs `Transfer_BuildMismatch` when the source and destination differ, which catches a stale Place on the first hop.

## 11. Implementation status (session I, 2026-12-16)
**Done, in my files.** Static checks only: no Studio run, nothing committed.
- **`TravelService`:**
  - Portals (prompt handled on the server, closed portals with no prompt, a sealed gate refused), the Confirm rules, the solo charge, and the party countdown with gather radius.
  - Follow (MemoryStore `ZoneTravel`), `TeleportToPlace`, `JoinPlaceServer` (with `Fallback = "Public"` for B), and `JoinServer` as a shorthand.
  - Arrivals: `GetArrival`, `TakeSessionSpawn`, `GetEntranceCFrame`. `Travel.LastZone` (created lazily) and the Continue offer.
  - Analytics, the build stamp check, and TeleportData v2. The dungeon return now sends v2 (with ReturnFrom kept for compatibility).
  - Studio hooks: `workspace.DevPortalsOpen`, `workspace.DevArrivalFrom`, `TravelService:DevSetLastZone(player, key)`.
- **`PartyService`:** re-forms from v1 `ReturnFrom` or v2 `TravelId`; `SetState(..., kind)` sets `StartKind` in PartyView; new `:Leave(player)`.
- **`PartyController`:** a `ZoneEvent` signal, and `ZoneTravel` / `ZoneCancel` / `ZoneFollow` / `ZoneContinue` (no-ops until the remotes exist).
- **`PartyPanel`:** a portal trip (`StartKind = "Zone"`) no longer shows as a dungeon countdown.
- **`PortalPanel` (new):** the confirm window, the travel bar with Cancel, the Follow and Continue cards, the arrival title, the teleport screen (plus `SetTeleportGui`), gate-sign level colours, and local sealing.

**§9 has landed (session I, with the coordinator's OK):** Places now has real PlaceIds and the CurrentKey, Get, IsOpen and KeyForPlaceId API. Also in: PlaceConfig Zone and Extra, Balance.Zone, the Zone* and WorldBossGo remotes, Waystones with Place plus 3 new stones, and the CONTRACTS "Slice 9" section. Portals are therefore live on any part tagged `ZonePortal`.

**Review fixes (independent subagent review, 2026-12-16):**
- Follow: polls for about 30 s and offers the card again after a failure. Members left behind are released at once (CountdownEnded, out of `startOf`).
- Starts: a start is refused while a member is already travelling. The watchdog sends Zone `Failed` and analytics, and clears marks for departed players.
- `saveAll` returns every member whose save failed. The leader goes first in the TeleportData party list and the dungeon members list, so the re-formed leader is right.
- `PartySvc:Leave` is no longer called on a teleport, so a failed trip keeps the party. A Waystone hop that fails messages the player.
- Known, not fixed: while Places run different builds, an old Greenhaven server re-forms a returning party only if its `readReturn` accepts V2 with ReturnFrom. Every Place ships the same build, so this doesn't matter in practice.

**Filling servers (reviewer consult 2026-12-hub-zones §6):**
- Each zone server publishes its player count to the MemoryStore sorted map `ZonePop_<key>`: every 30 s, 5 s after a join or leave, and it removes its entry on close.
- A solo zone trip (portal, Waystone hop, Continue) picks the fullest live server where N + 1 ≤ Max − 2, falling back to a public join.
- Parties stay a public-server group. Max is read live from `Players.MaxPlayers`, so the owner's 20–24 applies.
- Studio: off.

**Testing in Studio** (once allowed and §9 has landed):
1. In the Greenhaven file, tag a part `ZonePortal` with `Place = "WhisperingForest"` and set `workspace.DevPortalsOpen = true`. Check that the prompt, the confirm (first use), the charge, and the cancel on stepping away all work, and that the teleport is a logged stub.
2. With 2 clients in a party: the countdown; then one member far away gets the Follow card.
3. Set `DevPlaceMode = "Zone"` and `DevZone = "IronHills"`, plus a `ZoneArrival` with `From = "*"`. Check the spawn (needs A's WaystoneService change) and the arrival title.
4. Call `DevSetLastZone(player, "WhisperingForest")`, then rejoin: the Continue card appears.
