# I: Ancient Ruins dungeon and party (step 1: design and contract proposal)

Status: **proposal only, waiting for the coordinator**. I changed no code and touched nothing in Studio.

Sources:
- GDD 2.2 (Ruins 12–16, 1–4 players, its own Place, a Waystone at the entrance);
- GDD 3.4 (death), 5.3/5.4 (parry, Posture), 9.1–9.3 (Ruin Skeleton, Ruin Warden);
- GDD 6.1 (`stone_enhance_1`, `artifact_ancient_core`), 3.5 (XP potion from the Ruins chest), 8.1 (Ruins Owl from the chest);
- GDD 11.1, 12.2 (the Party row), 13/13.1 (Places, the teleport rules), 15.1 (PartyService, TravelService), 17.2/17.3 (saving and teleport).

Code read: `PlayerDataService` (lock), `MonsterService`, `CombatService`, `LootService`, `CharacterService` respawn, `Net`, `Bootstrap`, `PlaceConfig`, `UIController`/`InteractionController` wiring.

Ids: universe 10788121850; Greenhaven place 133593704297365; Ancient Ruins place 82154494921947.

---

## 0. Decisions in one table

| Topic | Proposal |
|---|---|
| Services | **PartyService** (Greenhaven), **TravelService** (both places: reserve, teleport, retry, return), **DungeonService** (dungeon place: the run). The names follow GDD 15.1. |
| Party scope | Per Greenhaven server, in memory only. No cross-server parties in the MVP. |
| Place selection | One codebase. `PlaceConfig` picks a config by `game.PlaceId`, through a new shared `Data/Places`. In Studio a `workspace` attribute `DevPlaceMode` overrides it. |
| Run authority | Greenhaven writes a run record to **MemoryStore**, keyed by the reserved server's `PrivateServerId`. The dungeon reads it. TeleportData is only a hint, because the client can tamper with it. |
| Lock handover | The source releases the lock on `PlayerRemoving`, as today. Before teleporting it does a **blocking save** (new `SaveAsync`). The destination waits for the lock with a faster poll for teleport arrivals. Nothing is released early, so a failed teleport never leaves a player without a lock. |
| Posture (deferred) | The Warden's "open for Break" is a fixed **Exposed** window after Whirlwind, using the existing statuses: Stun 4 s plus Mark +50 % for 4 s. It is the same in numbers as a GDD 5.4 Break, and Posture can later replace the trigger. |
| Daily chest | `Dungeon.ancient_ruins.LastFullDay`, a UTC day number. It is set in the same synchronous block as the full-chest grant. |
| Boss AI | B adds a "Brain" hook to MonsterService plus `Systems/Brains/RuinWarden.luau`. The Forest Guardian will reuse the same hook. |

---

## 1. Party (Greenhaven only)

### 1.1 Data model (PartyService, server memory)

```lua
type Party = {
	Id: string,                 -- "pty_" .. 8 hex
	Leader: Player,
	Members: { Player },        -- join order, 2..Balance.Party.MaxSize (4); Members[1] is not necessarily Leader
	Invites: { [Player]: number }, -- invitee -> os.clock() expiry
	State: "Idle" | "Starting" | "Teleporting",
	StartingUntil: number?,     -- countdown end (os.clock)
}
partyOf: { [Player]: Party }
lastInviteAt: { [Player]: { [Player]: number } } -- inviter -> target -> os.clock(), for the per-target cooldown
```

| Rule | Behaviour |
|---|---|
| Creation | A party exists only with 2 or more members. It is created when an invite to a player who is not in a party is accepted, and the inviter becomes Leader. A solo player has no party and counts as a party of 1 for the dungeon. |
| Invite | Leader only, or anyone who is not yet in a party (that creates a party on accept). The target is on this server, profile loaded, not in a party and not the inviter. The party has Members + open invites ≤ `MaxSize`. Expires after `InviteTimeout` (30 s). Cooldown per target `InviteCooldown` (10 s). At most 3 open invites. |
| Accept | The party still exists, `State == "Idle"`, there is room, and the invitee is not in a party. Accepting clears the invitee's other invites. |
| Decline / expire | The inviter gets `Notify("Message")`. |
| Leave | Any member, but not during `Teleporting`; during `Starting` it cancels the countdown. If the Leader leaves, leadership passes to the next member in join order. One member left means the party disbands. |
| Kick | Leader only, target in the party, `State == "Idle"`. |
| Promote | Leader only, target in the party. |
| Disconnect | `PlayerRemoving` counts as Leave. A player in `Teleporting` is dropped silently: the run record holds the party now. |
| Return from the dungeon | The party re-forms automatically (§2.6). |

### 1.2 Remotes (`Net/Definitions` style; Rate = tokens per second, at least 1)

```lua
-- Party (PartyService, Greenhaven): PartyInvite(userId), PartyRespond(partyId, accept), PartyLeave(), PartyKick(userId), PartyPromote(userId)
PartyInvite   = { Direction = "ToServer", Rate = 2, Validate = function(userId) return Validate.integer(userId, 1, 2^53) end },
PartyRespond  = { Direction = "ToServer", Rate = 4, Validate = function(partyId, accept) return isPartyId(partyId) and type(accept) == "boolean" end },
PartyLeave    = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
PartyKick     = { Direction = "ToServer", Rate = 2, Validate = function(userId) return Validate.integer(userId, 1, 2^53) end },
PartyPromote  = { Direction = "ToServer", Rate = 1, Validate = function(userId) return Validate.integer(userId, 1, 2^53) end },
-- Dungeon entry (TravelService, Greenhaven): DungeonStart(dungeonId) by the leader or a solo player at the entrance; DungeonCancel() by any member during the countdown
DungeonStart  = { Direction = "ToServer", Rate = 1, Validate = function(dungeonId) return isId(dungeonId) end },
DungeonCancel = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
-- Dungeon place (DungeonService): DungeonLeave() = return to Greenhaven now; OpenChest() is a ProximityPrompt, not a remote
DungeonLeave  = { Direction = "ToServer", Rate = 1, Validate = function() return true end },

PartyState   = { Direction = "ToClient" }, -- (state: PartyView?) nil = not in a party
PartyInvited = { Direction = "ToClient" }, -- ({ PartyId, FromUserId, FromName, ExpiresIn })
DungeonState = { Direction = "ToClient" }, -- (state: DungeonView?) dungeon place only; nil on Greenhaven
```
`isPartyId(v)`: `^pty_%x%x%x%x%x%x%x%x$`.

Payloads:
```lua
PartyView = { Id, Leader = userId, State = "Idle"|"Starting"|"Teleporting", StartsAt = serverTime?,
              Members = { { UserId, Name, Level, School } } }   -- sent to every member on each change
DungeonView = { DungeonId, RunId, Phase = "Waiting"|"Hall"|"Boss"|"Cleared"|"Failed", Hall = 1..3, Halls = 3,
                EndsAt = serverTime, Wipes = n, ChestOpen = bool?, ReturnAt = serverTime? }
```
New `Notify` kinds (toasts): `Party { Event = "Joined"|"Left"|"Kicked"|"Promoted"|"Disbanded", Name }` and `Dungeon { Event = "Countdown"|"TeleportFailed"|"HallCleared"|"BossPhase"|"Wipe"|"Cleared"|"TimeWarning"|"Returning", Text }`. Errors go out as `Notify("Message", { Text })`, as everywhere else.

Party HP frames read the members' `Humanoid.Health` on the client (it already replicates), so they need no remote.

---

## 2. Entering the dungeon

### 2.1 Entrance on the Greenhaven map (H builds it, I tag it)

| Object | Tag / attributes | Notes |
|---|---|---|
| Waystone | `Waystone`, `WaystoneId = "ws_ruins"` | New entry in `Data/Waystones` (coordinator): `ws_ruins = { Name = "Ancient Ruins", Order = 4 }`. GDD 2.2 lists it. |
| Ruins gate | `DungeonEntrance`, `DungeonId = "ancient_ruins"` | TravelService adds a ProximityPrompt "Enter Ancient Ruins", attribute `Interaction = "DungeonEntrance"`. |
| Gather area | the gate's position | Every member must be within `Dungeon.GatherRadius` (40) of it. |

Location: past the Iron Cave, toward the deep forest (zone 12–16, GDD 2.2). **H picks the spot.** H's step-1 plan doesn't mention the Ruins yet.

### 2.2 Start flow (TravelService on Greenhaven)

1. A player triggers the gate prompt, and the client opens the Party panel on its "Ancient Ruins" tab: the members, a check line for each, and an Enter button.
2. `DungeonStart("ancient_ruins")`. The server checks:
   - the sender is the leader or solo, and the party is `Idle`;
   - every member is loaded, alive, out of combat (`CombatService:IsInCombat`), at level `MinLevel` (12) or above, and within `GatherRadius` of a `DungeonEntrance` with that `DungeonId`;
   - `Dungeon.RequireQuest` is passed, if the owner wants a quest gate (open question).
   - On failure it sends a Message naming who and why ("Mira is below level 12").
3. Countdown: `State = "Starting"` for `Dungeon.Countdown` (5 s), shown in PartyView `StartsAt` and as a toast. It is cancelled by `DungeonCancel`, Leave, Kick, a disconnect, or a death.
4. At the end the server checks again (step 2). Then, in order:
   - set `State = "Teleporting"`. CharacterService/Combat need no freeze: any change before the client leaves is saved on release;
   - `PlayerDataService:SaveAsync(p)` for every member, in parallel, waiting at most `Dungeon.SaveTimeout` (8 s). If any save fails: abort, back to `Idle`, Message "Saving failed, try again". A broken DataStore means the destination could not load the player either.
   - `local code, privateServerId = TeleportService:ReserveServer(RuinsPlaceId)` in a pcall, with up to 3 tries, 1 s apart;
   - `MemoryStoreService:GetHashMap("DungeonRuns"):SetAsync(privateServerId, record, Dungeon.RunRecordTTL)`, where
     `record = { V = 1, RunId, DungeonId, PartyId, Leader = userId, Members = { userId }, SourcePlaceId, SourceJobId, CreatedAt = os.time() }`;
   - `TeleportOptions.ReservedServerAccessCode = code`; `SetTeleportData({ V = 1, RunId, DungeonId, PartyId })`, with no inventory and no stats (GDD 13.1);
   - `TeleportService:TeleportAsync(RuinsPlaceId, members, options)`: one call for the whole group, in a pcall;
   - set every member's `Waystones.Last = "ws_ruins"`, so a return or a later respawn lands at the entrance.

### 2.3 Failed teleport (GDD 13.1: up to 3 retries, then a message)

| Failure | Handling |
|---|---|
| `ReserveServer` throws 3 times | Abort before any teleport. Back to `Idle`. Message. |
| `TeleportAsync` throws | Retry the same call with the same access code, up to `Dungeon.TeleportRetries` (3), `RetryDelay` 2 s apart. |
| `TeleportService.TeleportInitFailed(player, result, msg, placeId, options)` for one member | Retry that member alone, with the same options, up to 3 times. After that: Message "Could not reach the Ruins", and the member stays. The others go on, and the run scales to whoever arrives. |
| Everyone fails | Back to `Idle`. The MemoryStore record expires by TTL. |
| A member leaves during `Teleporting` | Ignored. The run waits `ArrivalWait` and then starts without them. |

The profile is never released early, so a player who stays on Greenhaven keeps a live lock and saves as normal.

### 2.4 Solo players
- Allowed: GDD says 1–4. A solo player at the gate presses Enter, and TravelService treats them as a party of 1 (`PartyId = nil`).
- Pack sizes and boss HP scale down to 1 player (§4). The boss at 6000 HP is meant to be hard solo at level 15.

### 2.5 Profile lock handover (checked against `PlayerDataService`)

What the code does now:
- `acquire` cancels the update if another JobId holds a lock younger than 30 min;
- the load retries 6 times, 5 s apart, then kicks;
- `release` runs on `PlayerRemoving` and in `BindToClose`, and writes Data plus `Lock = nil`;
- `write` never overwrites a lock held by another server.

Timeline of a teleport:

| t | Greenhaven (source) | Ruins (destination) |
|---|---|---|
| 0 | `SaveAsync` ok (lock refreshed) → `TeleportAsync` | — |
| ~1–3 s | client leaves → `PlayerRemoving` → `release` (final write, lock cleared) | `PlayerAdded` → `acquire` → may see "Locked" (source still releasing) |
| +1 s polls | — | **new:** teleport arrivals poll every 1 s for up to 45 s (instead of 5 s × 6) → lock is free → load |

Why there is no double session: the destination never plays without the lock, and the source never writes after release, because `Released` blocks `save()`.

Why no save is lost:
- the final state is written at release;
- the pre-teleport `SaveAsync` keeps the window small if release fails;
- if the release write fails all 3 tries, the lock stays until it expires (30 min) and the destination kicks with "rejoin in a minute". That risk already exists for normal rejoins.

Requested PlayerDataService changes (A):

| Change | Why |
|---|---|
| `:SaveAsync(player) -> boolean`: yields; waits out `MIN_WRITE_INTERVAL` and any in-flight save, writes, returns true on "Ok" | A save that must succeed before the teleport (GDD 17.2 "Сохранение … перед переходом") |
| Teleport-aware load wait: if `player:GetJoinData().SourcePlaceId` is set, poll `acquire` every `Balance.Data.TeleportLockPoll` (1 s) up to `TeleportLockWait` (45 s) | Faster arrival (about 2 s instead of up to 5 s per miss) and more patience |
| Profile schema **v4**: `Dungeon = { ancient_ruins = { LastFullDay = 0, Clears = 0, BestTime = 0 } }` | Daily first-clear (§4.5). Migration 3 → 4 adds the missing fields only. |

### 2.6 Returning to Greenhaven

| Trigger | Who | Destination |
|---|---|---|
| Boss killed → `Dungeon.ExitDelay` (120 s), or the "Return" prompt at the exit portal | everyone still inside, in one group call | source server first (`TeleportOptions.ServerInstanceId = record.SourceJobId`); if that fails (full or closed), any public Greenhaven server, as a group |
| `DungeonLeave()` (HUD button, any time) | that player | same as above, alone |
| Time limit reached, or the run failed | everyone | same, as a group |
| Death | nobody: respawn inside at the checkpoint (§4.4) | — |

- Return TeleportData: `{ V = 1, ReturnFrom = RunId, Party = { userId } }`.
- PartyService on Greenhaven re-forms the party once 2 or more listed players have loaded within 30 s. They must all list the same `RunId` and each other: a mutual check, so a forged TeleportData cannot pull someone into a party.
- Players spawn at `Waystones.Last = "ws_ruins"`, the entrance, through the existing CharacterService respawn path.
- A return teleport that fails 3 times kicks with "Returning to Greenhaven failed, please rejoin". The kick releases the profile normally. It is the last safety net against being stuck.

---

## 3. Dungeon place runtime

### 3.1 How the place is chosen: by `game.PlaceId` inside `PlaceConfig`, through a new shared `Data/Places`

```lua
-- src/shared/Data/Places.luau (new, coordinator)
local Places = {
	Greenhaven   = { PlaceId = 133593704297365, Mode = "Hub" },
	AncientRuins = { PlaceId = 82154494921947,  Mode = "Dungeon", DungeonId = "ancient_ruins" },
}
-- Mode for this server or client: a Studio-only override workspace:GetAttribute("DevPlaceMode"), then by PlaceId, else "Hub".
function Places.Current(): string  -- "Hub" | "Dungeon"
return Places
```

Why `PlaceId` with a Studio override:
- one loader (`tools/load_studio.luau`) and one repo for both places, with no per-place file to forget;
- `PlaceId` can't be wrong once the place is published;
- an unsaved local file (`PlaceId 0`) falls back to Hub;
- the override is honoured only when `RunService:IsStudio()`, so a live server can never be switched;
- the client needs the same answer (DungeonHud and the Party panel), and a shared module gives it.

### 3.2 Exact coordinator changes

**`PlaceConfig.luau`** becomes:
```lua
local Places = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Places"))
local CONFIGS = {
	Hub = {
		PlaceName = "Greenhaven",
		Services = { "PlayerDataService","EconomyService","InventoryService","ProfessionService","MasteryService",
			"CharacterService","CombatService","LootService","MonsterService","GatheringService","ForgeService",
			"ShopService","WaystoneService","LoginRewardService","QuestService",
			"PartyService","TravelService" },              -- new, last
		DevSpawnsIfEmpty = true,
	},
	Dungeon = {
		PlaceName = "Ancient Ruins",
		Services = { "PlayerDataService","EconomyService","InventoryService","ProfessionService","MasteryService",
			"CharacterService","CombatService","LootService","MonsterService","QuestService",
			"TravelService","DungeonService" },            -- DungeonService last
		DevSpawnsIfEmpty = false,                         -- the dungeon spawns only through DungeonService
	},
}
return CONFIGS[Places.Current()]
```
**`Bootstrap.server.luau`**: no change. It already reads `PlaceConfig.Services`, and every service listed must exist in `Services/`.

**`ClientBootstrap.client.luau`**: add `"PartyController"` after `InteractionController`, before `UIController`.

### 3.3 Service list in the dungeon

| Service | In dungeon? | Why |
|---|---|---|
| PlayerData, Economy, Inventory, Mastery, Character, Combat, Loot, Monster | yes | core |
| ProfessionService | yes | MonsterService holds a reference (skinning), and it costs nothing |
| QuestService | **yes** | kills of `ruin_skeleton` / `ruin_warden` must count for quests (main quests 7–12 later). There are no NPCs or boards in the map, so nothing can be accepted or turned in there. E should confirm it has no hard map needs. |
| WaystoneService | no | no Waystones in the dungeon; respawn comes from DungeonService (A change below) |
| Gathering, Forge, Shop | no | no tagged parts; this saves loops |
| LoginRewardService | no | the daily popup belongs to the hub; the next Greenhaven load grants it anyway |
| PartyService | no | the run record is the party |
| TravelService | yes | for the return teleport |
| DungeonService | yes | the run |

**A change: respawn provider.** `CharacterService` currently calls `registry.WaystoneService:GetRespawnCFrame`. Change it to use `registry.DungeonService or registry.WaystoneService`: whichever exists with `GetRespawnCFrame`. It's a one-line change, and the nil path already falls back to the SpawnLocation.

### 3.4 Arrival in the dungeon place (DungeonService)

1. On Start:
   - if `game.PrivateServerId == ""` and not Studio: this is a public server of the dungeon place. Send everyone to Greenhaven on join; nobody should be here.
   - Otherwise read the run record: `DungeonRuns:GetAsync(game.PrivateServerId)`, up to 5 tries. Fallback: the first arrival's TeleportData `RunId` with `Members = arrivals`. That is still safe, because only our servers hold the access code.
2. A `PlayerAdded` whose userId is not in `record.Members` is sent back to Greenhaven.
3. `Phase = "Waiting"` until every member has loaded (`PlayerDataService:WaitFor`), or until `ArrivalWait` (60 s) passes. Then the run starts: Hall 1 activates and the timer starts.

---

## 4. The run: 3 halls and the boss

### 4.1 Map tags in the dungeon place (H builds, DungeonService reads)

| Tag | Attributes | Use |
|---|---|---|
| `DungeonSpawnPoint` | `Hall = 0` | Arrival and respawn before Hall 1 opens |
| `DungeonCheckpoint` | `Hall = 1..4` | Respawn point once hall N is opened (4 = boss antechamber) |
| `DungeonPack` | `Hall = 1..3`, `MonsterId = "ruin_skeleton"`, `Radius = 8` | One pack spawn point (**not** `MonsterSpawn`, which respawns forever) |
| `DungeonGate` | `Hall = 1..3` | The gate at the end of hall N. Server opens it: CanCollide false, then a tween sinking it into the floor, replicated |
| `BossArena` | — | A part covering the arena (transparent, no collide/query). Engage and wipe checks. |
| `BossSpawn` | `MonsterId = "ruin_warden"` | Boss home, facing the entrance |
| `BossAdds` | — | 4–6 points where phase-2 skeletons rise |
| `DungeonExit` | — | Exit portal; the prompt "Return to Greenhaven" is enabled after the clear |
| `DungeonChest` | — | Chest model; hidden until the clear, then prompt "Open" (hold 1 s) |

Layout: entry → Hall 1 → gate 1 → Hall 2 → gate 2 → Hall 3 → gate 3 → antechamber (checkpoint 4) → open arch → arena → exit portal behind the boss.

### 4.2 Halls

- Pack size = `PackBase[h] + floor(PackPerPlayer[h] × (n − 1) + 0.5)`, where n = players in the dungeon when the hall activates.
- A hall activates at run start (Hall 1) or when the previous gate opens. A hall is cleared when all its spawned monsters are dead, and then its gate opens.

| Hall | Packs | PackBase | PackPerPlayer | Skeletons solo / 2p / 4p | Level range | Notes |
|---|---|---|---|---|---|---|
| 1 | 2 | 2 | 0.34 | 4 / 4 / 6 | 12–13 | Teaches the front guard |
| 2 | 3 | 2 | 0.34 | 6 / 6 / 9 | 13–14 | Wider room, packs aggro separately |
| 3 | 3 | 2 | 0.67 | 6 / 9 / 12 | 14–16 | Level 16 = veteran look (glowing runes, needs a G model) |

- Skeletons in halls give normal XP and loot.
- Monsters spawned here **never respawn**. Leash = `Dungeon.HallLeash` (60). They return to their pack point.

### 4.3 Monsters (data for `Data/Monsters`, coordinator)

```lua
ruin_skeleton = {
	Name = "Ruin Skeleton",
	Level = { 12, 16 },                 -- GDD 9.2; HP 420–540 from the base formula (60 + 30 × level)
	Behavior = "Aggressive",
	HealthMultiplier = 1,
	XP = { 140, 180 },
	MoveSpeed = 13,
	AggroRange = 30,
	Attack = { Damage = 20, Range = 5, WindUp = 0.7, Cooldown = 2.2 },
	-- "Blocks in front" (GDD 9.2) until Posture exists: hits from within Angle of its facing take Reduction less.
	-- The guard drops during its wind-up and for OpenAfterStrike seconds after a strike, and for BreakTime after any
	-- Stagger or Stun (Shield Bash, Shield Charge, skill stuns). Back hits always land in full.
	Guard = { Reduction = 0.5, Angle = 60, OpenAfterStrike = 1.0, BreakTime = 2.5 },
	Look = { Shape = "Block", Size = Vector3.new(2.4, 5.5, 2), Color = Color3.fromRGB(205, 200, 180), Transparency = 0 },
},
ruin_warden = {
	Name = "Ruin Warden",
	Level = { 15, 15 },
	Behavior = "Aggressive",
	Boss = true,                        -- immune to Stun/Stagger/Slow/Taunt/parry-stun; no leash (BossArena bound); Brain-driven
	Brain = "RuinWarden",
	FixedHealth = 6000,                 -- overrides the level formula; DungeonService passes the party-scaled MaxHealth
	XP = { 2000, 2000 },
	MoveSpeed = 12,
	AggroRange = 60,
	Attack = { Damage = 45, Range = 9, WindUp = 1.0, Cooldown = 2.5 }, -- Shield Slam (fallback for the generic AI)
	Look = { Shape = "Block", Size = Vector3.new(5, 10, 4), Color = Color3.fromRGB(150, 140, 120), Transparency = 0 },
},
```

### 4.4 Ruin Warden

HP = `6000 × (1 + 0.75 × (n − 1))`, where n = players in the dungeon at engage: 6000 / 10500 / 15000 / 19500. Engage happens when the first player enters `BossArena`.

Every strong attack has a ground telegraph of 0.8–1.5 s (GDD 9.4 rule), using the existing `Telegraph` and `TelegraphLine` effects.

| Phase | Attack | Telegraph | Numbers | Notes |
|---|---|---|---|---|
| 1 (100–50 %) | **Shield Slam** | `Telegraph` disc in front, Radius 9, 1.0 s | 45 dmg | Blockable, parry-able (no stun on boss) |
| 1 | **Shield Rush** (line charge) | `TelegraphLine` Length 30, Width 6, 1.2 s | 60 dmg, ChargeSpeed 55 | Targets the **farthest** player, to punish ranged players who stand still. Reuses the boar Charge code. |
| 1 | Pattern | — | Slam, Slam, Rush, repeating; 2.5 s between attacks | |
| → 2 at 50 % | **Call of the Ruins** | `Telegraph` Radius 3 at each add point, 1.5 s | Adds = 1 + n (max 5), `ruin_skeleton` L13, **XP 0, no loot** | 2 s roar, during which it is untargetable (anti-burst through the transition) |
| 2 | **Whirlwind** | `Telegraph` Radius 14 on the boss, 1.5 s | 3 ticks × 30 dmg over 1.5 s | Dodge out. Then **Exposed**: `ApplyStatus Stun 4 s` + `Mark Bonus 0.5, 4 s`. That equals a GDD 5.4 Break; later Posture adds the parry/heavy meter. |
| 2 | Slam / Rush | as phase 1 | as phase 1 | Pattern: Whirlwind every 18 s, Slam/Rush in between |
| 2 at 25 % | Second Call | as above | same count | Only if fewer than 2 adds are alive |

Wipe and reset:
- **Wipe**: every player in the dungeon is dead at the same time, or no living player has been inside `BossArena` for `BossResetDelay` (10 s).
- Then the boss resets to full HP and phase 1, adds despawn, `Wipes += 1`, and `Notify Dungeon "Wipe"`.
- No lock-in door: players can walk back in after a respawn. **Open question 3.**

Death and respawn:
- `Balance.RespawnDelay` (5 s), at the `DungeonCheckpoint` of the furthest opened gate (the antechamber during the boss fight).
- Nothing is lost (GDD 3.4).
- Hall monsters that lose their target return to their pack point with their HP kept (the current leash behaviour).

Time limit:
- `Dungeon.TimeLimit` = 40 min. The GDD target is 15–20 min for 4 players; the limit frees the reserved server from AFK or stuck runs.
- Warnings at 5 min and 1 min. At 0 the run fails, with no chest, and everyone returns.

### 4.5 Chest and the daily first clear

- On the boss kill, the chest appears. Each player who is **in the dungeon at the kill**, alive or dead, may open it once.
- The chest is personal loot through `DungeonService`, which calls `LootService:RollTable(player, tableId)` (new, B) or rolls `LootTables` itself, giving gold through Economy and items through Inventory.

| Chest | Table id | Gold | Enhancement Stone I | Other |
|---|---|---|---|---|
| **Full** (first clear of the UTC day) | `chest_ruins_full` | 250–350 | 3–4 | `potion_xp` 25 %; `artifact_ancient_core` 5 %; `blueprint_elemental` 15 % with pity (guaranteed on the 7th full chest without one, `Counters.RuinsBlueprintPity`) |
| **Reduced** (later clears that day) | `chest_ruins_reduced` | 60–90 | 1 | — |

Full-chest rule, in one synchronous block (GDD 17.3):
1. `today = os.time() // 86400`;
2. `full = Dungeon.ancient_ruins.LastFullDay < today`;
3. check free slots (`InventoryService:FreeSlots`) for the new stack ids. If there isn't room: Message "Free N inventory slots, then open the chest". The chest stays openable until the run ends, and nothing is consumed.
4. grant everything;
5. if full, set `LastFullDay = today`;
6. `Clears += 1`; `BestTime = min`;
7. `SaveNow`;
8. `GameEvents.Fire(player, "DungeonClear", "ancient_ruins")`.

Also on the boss kill: every player in the dungeon gets the boss XP, and `GameEvents "Kill" ruin_warden` fires.

Skeleton loot (`LootTables.ruin_skeleton`): Gold 6–10; `stone_enhance_1` 6 % each; `part_ancient_bone` is optional and not in Items yet (skip).

Remove the wolf's placeholder 3 % stone drop: CONTRACTS slice 2 says "placeholder until dungeons exist".

Stone budget:
- a 4-player run gives about 27 skeleton kills × 6 % ≈ 1.6 stones per player, plus 3–4 from a full chest;
- going from +5 to +10 costs 21 stones, before failures;
- so about 4–5 daily runs per weapon. Repeat runs give about 2–3 stones each.

**The Ruins Owl pet** (GDD 8.1 chest source) waits until pets exist.

---

## 5. Shared data the coordinator adds

| File | Addition |
|---|---|
| `Data/Places.luau` (new) | §3.1 |
| `Data/Monsters` | `ruin_skeleton`, `ruin_warden` (§4.3). Header doc for the new fields `Guard`, `Boss`, `Brain`, `FixedHealth`. |
| `Data/Waystones` | `ws_ruins = { Name = "Ancient Ruins", Order = 4 }` |
| `Data/Items` | none required. `artifact_ancient_core` (Artifacts, Epic, Value 400) if the chest gives it; otherwise drop that row. |
| `Data/Dungeons.luau` (new, data per dungeon) | see below |
| `Balance.Party` | `{ MaxSize = 4, InviteTimeout = 30, InviteCooldown = 10, MaxOpenInvites = 3, ReformWait = 30 }` |
| `Balance.Dungeon` | `{ MinLevel = 12, GatherRadius = 40, Countdown = 5, SaveTimeout = 8, TeleportRetries = 3, RetryDelay = 2, RunRecordTTL = 7200, ArrivalWait = 60, TimeLimit = 2400, TimeWarnings = { 300, 60 }, ExitDelay = 120, HallLeash = 60, BossResetDelay = 10, ChestHold = 1 }` |
| `Balance.Data` | `{ TeleportLockPoll = 1, TeleportLockWait = 45 }` (A's PDS reads it; also resolves A's TODO about the tunables) |
| `Net/Definitions` | §1.2 (8 ToServer, 3 ToClient) plus `isPartyId` |
| `Systems/GameEvents` header | new kind `DungeonClear(dungeonId)` |
| `server-data/LootTables` | `ruin_skeleton`, `chest_ruins_full`, `chest_ruins_reduced`. Remove the wolf `stone_enhance_1` row. |
| CONTRACTS | new "Slice 6: dungeon and party" section, profile v4, Effects (`GuardBlock { Position }`) |

```lua
-- Data/Dungeons.luau
ancient_ruins = {
	Name = "Ancient Ruins",
	Place = "AncientRuins",            -- key in Data/Places
	Entrance = "ws_ruins",
	Halls = {
		{ PackBase = 2, PackPerPlayer = 0.34, Level = { 12, 13 } },
		{ PackBase = 2, PackPerPlayer = 0.34, Level = { 13, 14 } },
		{ PackBase = 2, PackPerPlayer = 0.67, Level = { 14, 16 } },
	},
	Boss = { MonsterId = "ruin_warden", BaseHealth = 6000, PerPlayer = 0.75,
		Adds = { MonsterId = "ruin_skeleton", Level = 13, Base = 1, PerPlayer = 1, Max = 5, AtHealth = { 0.5, 0.25 } },
		Whirlwind = { Radius = 14, WindUp = 1.5, Ticks = 3, TickDamage = 30, Every = 18, ExposedTime = 4, ExposedBonus = 0.5 },
		Rush = { Length = 30, Width = 6, WindUp = 1.2, Damage = 60, Speed = 55 },
		Slam = { Radius = 9, WindUp = 1.0, Damage = 45 },
	},
	Chest = { Full = "chest_ruins_full", Reduced = "chest_ruins_reduced",
		Blueprint = { Item = "blueprint_elemental", Chance = 0.15, PityChests = 7, Counter = "RuinsBlueprintPity" } },
}
```

Profile v4 (A, migration 3 → 4):
```lua
Dungeon = { ancient_ruins = { LastFullDay = 0, Clears = 0, BestTime = 0 } },  -- BestTime seconds, 0 = none
Counters.RuinsBlueprintPity  -- lazy, like Counters.ElementalPity
```

---

## 6. Ownership split

| Who | Files | Work |
|---|---|---|
| **I (me)** | `server/Services/PartyService.luau`, `TravelService.luau`, `DungeonService.luau` (new) | everything in §1, §2, §3.4, §4 flow, chest, daily, run record, Studio dev mode |
| **I (me)** | `client/Controllers/PartyController.luau`, `client/UI/PartyPanel.luau`, `client/UI/DungeonHud.luau`, `client/UI/PartyFrames.luau` (new) | Party panel (invite list of nearby or all players on the server, members, kick/promote/leave, invite popup, Enter tab with the check list). Dungeon HUD (hall N/3, timer, boss bar from the boss model's attributes, Leave button, wipe/clear banners). Party HP frames under the player card. All in Theme style C. |
| **C** | `UIController`, `InteractionController`, `InputController`, `HUD`/`MobileControls` | Small wiring only: register `Party` in `Menus`; key `P` / a menu-column button; `INTERACTION_MENUS.DungeonEntrance = "Party"`; the InteractionController kind `DungeonEntrance`; mount DungeonHud/PartyFrames (or I do it, if C agrees to give me a hook) |
| **B** | `MonsterService`, `Systems/Brains/RuinWarden.luau` (new), `LootService`, `server-data/LootTables` | see the table below |
| **A** | `PlayerDataService`, `CharacterService` | `SaveAsync`, teleport-aware lock wait, profile v4, respawn provider (§2.5, §3.3) |
| **E** | `QuestService` | Confirm that it runs map-less in the dungeon. Later: main quests 7–12 using `Kill ruin_warden` / `DungeonClear`. |
| **H** | maps | Greenhaven: the Ruins entrance area + `ws_ruins` + `DungeonEntrance`. **Ruins place** (82154494921947): 3 halls, the antechamber, the arena, all tags in §4.1, lighting. Blockout first. |
| **G** | assets | `ruin_skeleton`, `ruin_skeleton_veteran`, `ruin_warden` monster models; the chest; optionally a gate. Assets must also exist in the **Ruins place's** `ServerStorage.Assets`: copy the needed subset, or package it. **Open question 6.** |
| **Coordinator** | shared, PlaceConfig, ClientBootstrap, CONTRACTS | §3.2, §5 |

MonsterService API that B adds (I depend on it):

| API | Purpose |
|---|---|
| `MonsterService.Died: Signal(model, monsterId, contributors: { Player })` | Counting hall clears and boss kills |
| `:Spawn(monsterId, cframe, opts) -> Model?` | `opts = { Level?, MaxHealth?, Leash?, Respawn = false, XPMultiplier?, NoLoot?, Aggro: Player?, Group: string? }`. Uses the pool, never respawns when `Respawn == false`. |
| `:Despawn(model)` | Remove with no rewards (adds on a wipe, the run end) |
| `:Reset(model)` | Full HP, home, clear aggro and statuses (boss wipe) |
| `def.Guard` in `ApplyDamage` | Front guard; send `Effect("GuardBlock", { Position })` on a reduced hit |
| `def.Boss` | No stun/stagger/slow/taunt/parry-stun; no `MonsterSpawn` leash, but `opts.Leash`/arena check by the Brain |
| `def.FixedHealth` / `opts.MaxHealth` | Boss HP |
| `def.Brain` | `require(Systems.Brains[def.Brain])` replaces `think` for that record. Helper API for the brain: face, move, telegraphed circle strike, line charge (the existing boar code), `ApplyStatus` on self, `SetUntargetable(seconds)`. It is reused by the Forest Guardian. |
| `LootService:RollTable(player, tableId) -> grants` | Chest rolls (or DungeonService rolls itself; B decides) |

---

## 7. Testing plan

TeleportService, ReserveServer and MemoryStore-across-places don't work in Studio. Split:

### 7.1 Studio, Greenhaven place (party and entry)
- Test → Clients and Servers with 2–4 players:
  - invite, accept, decline, expire, kick, promote, leave;
  - leader handover;
  - a disconnect (close a client window);
  - the countdown with a cancel by walking away, combat or death.
- TravelService in Studio: `RunService:IsStudio()` → **teleport stub**. It logs `[Travel] would teleport {userIds} → 82154494921947 code=<stub> data=…`, then runs the success path: state goes to `Idle`, and a Message "Dev: teleport skipped".
  - `workspace:SetAttribute("DevTeleportFail", true)` forces the retry → fail path.
  - `SaveAsync` uses the real DataStore with Studio API access on.

### 7.2 Studio, dungeon runtime
- Either:
  - **(a)** open the Ruins place (82154494921947) in Studio and load the code with the same loader; `PlaceId` gives Dungeon mode; or
  - **(b)** in Greenhaven, set `workspace.DevPlaceMode = "Dungeon"` before Play, on a test copy of the place, because the dungeon tags must exist.
  - (a) is the default; (b) is only for a quick check without the dungeon map.
- With no `PrivateServerId` in Studio, DungeonService builds a **dev run**: `Members` = everyone who joins in the first 5 s, `RunId = "dev"`.
- Dev hooks (Studio only, called through `execute_luau`):
  - `DungeonService:DevClearHall()`, `:DevSkipToBoss()`, `:DevSetBossHealth(0.51)`;
  - `:DevResetDaily(player)`, `:DevEndRun("Cleared" | "Failed")`.
- The return teleport is stubbed the same way, and logs.
- Checks:
  - packs scale with 1/2/4 players;
  - gates open;
  - respawn at the right checkpoint;
  - wipe resets the boss;
  - phase 2 at 50 %, adds at 50/25 %;
  - Whirlwind → Exposed (StunUntil and MarkUntil attributes);
  - full chest, then a reduced chest on the second clear the same day;
  - the full-inventory refusal;
  - the time limit with `TimeLimit` set short by a dev attribute.

### 7.3 Published test (owner publishes both places; needs 2 accounts for the party part)
1. Solo:
   - gate → teleport → arrival time;
   - log the lock wait (`[PlayerData] waited Xs for the lock`);
   - clear or fail → return to the **same** server → respawn at `ws_ruins`;
   - check gold and items persisted both ways.
2. Party of 2:
   - both arrive in the same reserved server; HP scales;
   - one uses Leave mid-run → returns alone, the party re-forms on Greenhaven after the other returns.
3. Failure cases:
   - leave the game during the countdown; and during the teleport;
   - kill the dungeon server (owner: Shut Down All Servers in Creator Hub) → players rejoin Greenhaven with their last saved state.
4. Direct join of the dungeon place (Creator Hub "Play" on that place) → bounced to Greenhaven.

---

## 8. Risks

| Risk | Mitigation |
|---|---|
| **Item dupe across places** | One profile lock per player (existing); no inventory in TeleportData; source never writes after release; chest grant + daily flag + SaveNow in one synchronous block; one chest open per player per run (`opened[userId]`) |
| **Lost progress** | `SaveAsync` must succeed before the teleport; final write on release; destination waits up to 45 s for the lock instead of kicking at once. Residual: if the source's release fails 3 times, the player waits for the 30 min lock expiry (existing risk, not new). |
| **Stuck in a reserved server** | `DungeonLeave` always available; time limit 40 min; ExitDelay auto-return; return retries ×3, then a kick (which releases the profile); public servers of the dungeon place bounce everyone |
| **Source server gone on return** | Fallback from `ServerInstanceId` to public matchmaking |
| **Forged TeleportData** | Members come from the MemoryStore record keyed by `PrivateServerId`; the access code never reaches clients; party re-form needs mutual RunId and member lists |
| **Party remote abuse** | Rate limits (§1.2); leader-only checks on the server; invite cooldown per target, 3 open invites max, 30 s expiry; `DungeonStart` re-checks everyone at the end of the countdown |
| **Scaling cheese** (4 enter, 3 leave before the boss) | Boss HP fixed at engage from players present; leavers get no chest. Accepted: it is a smaller group. |
| **Farming adds / stalling the boss** | Phase-2 adds give 0 XP and no loot; hall monsters never respawn; time limit |
| **Stone inflation** | Daily full chest; reduced chest after that; skeleton stone chance 6 %; wolf placeholder drop removed |
| **Boss reset exploits** (pull out, heal, re-engage) | Arena-bound boss; reset to full on wipe or empty arena |
| **DataStore/MemoryStore outage** | Entry aborts if `SaveAsync` fails; the dungeon falls back to TeleportData plus arrivals if MemoryStore read fails |
| **Assets missing in the Ruins place** | MonsterService falls back to placeholder looks (existing behaviour); G copies the assets |
| **ReserveServer throttling** | pcall + 3 tries; one reserve per party start; start limited to Rate 1 and the countdown |

---

## 9. Open questions for the owner

1. **Entry gate**: level 12 only, or also a main quest (the GDD 2.1 "задание-проводник"; main quests 7–12 aren't written yet)?
2. **Party scope**: same server only for the MVP (cross-server invites need MessagingService). OK?
3. **Boss room**: open arena (dead players can run back in) or a sealed door during the fight (classic, harsher)? I propose open.
4. **Time limit** 40 min with no chest at time-out: OK, or no limit?
5. **Chest contents**: XP potion 25 % and blueprint 15 % with pity on 7 full chests: OK? Should the Ancient Core drop now (it has no use yet)?
6. **Assets in the second place**: copy `ServerStorage.Assets` by hand once (simple, drifts over time) or publish the models as packages (auto-update, more setup)?
7. **Rejoin a run** after a crash or disconnect: skip it in the MVP (my proposal) or add "Rejoin" on Greenhaven while the run is alive?

---

# Step 2: implementation (2026-12-15)

The owner approved the design; the answers to §9 are in CONTRACTS "Slice 6". The shared files were landed by the coordinator.

## Files (session I)

| File | What |
|---|---|
| `src/server/Services/PartyService.luau` | Hub. Parties in memory; invites (proto one-member party so an invite has an id), accept/decline/expire, leave, kick, promote, leader handover, disconnect; party re-forming after a run (mutual TeleportData check). API: `GetParty`, `SetState`, `Changed`. |
| `src/server/Services/TravelService.luau` | Both Places. Hub: `DungeonEntrance` prompts, `DungeonStart`/`DungeonCancel`, countdown, re-check, `SaveAsync` of every member (falls back to `SaveNow` until A lands it), `ReserveServer`, MemoryStore run record (`DungeonRuns`, key = PrivateServerId), one group `TeleportAsync`, retries + `TeleportInitFailed`. Dungeon: `ReturnToHub(players, info)` (source server first, then any public one; kick after 3 fails), `SendToHub`. Studio: logged stubs; `workspace.DevTeleportFail = true` walks the failure path. |
| `src/server/Services/DungeonService.luau` | Dungeon Place. Run record (MemoryStore, TeleportData fallback, Studio dev run), bounce of non-members and of public servers, Waiting → Hall 1-3 → Boss → Cleared / Failed, gates, checkpoints (`GetRespawnCFrame`), boss HP scaling, adds at 50 / 25 %, wipe and empty-arena reset, time limit with warnings, personal chest (Full / Reduced, blueprint pity, free-slot check before rolling), exit portal, auto-return, `DungeonLeave`. Dev hooks: `DevClearHall`, `DevSkipToBoss`, `DevSetBossHealth`, `DevResetDaily`, `DevEndRun`; `workspace.DevTimeLimit`. |
| `src/client/Controllers/PartyController.luau` | Client state (`Party`, `Invites`, `Dungeon`) and intents; signals for the UI. |
| `src/client/UI/PartyPanel.luau` | Menu panel: tabs Party / Invite / Ruins (entry check per member, Enter, countdown with Cancel; in the dungeon: run status and Leave dungeon). |
| `src/client/UI/PartyFrames.luau` | HUD: member cards right of the player card (health from their Humanoid), invite popup top centre. |
| `src/client/UI/DungeonHud.luau` | Dungeon Place only: status strip (hall, timer or return countdown), Leave (tap twice), boss bar, event banner. |
| `src/server-data/LootTables.luau` | `ruin_skeleton`, `chest_ruins_full`, `chest_ruins_reduced` (no Ancient Core, per the owner). B removed the wolf's stone row. |

## UI hook (agreed with C)
- `PartyPanel.new(gui, registry)`, registered as `Menus.Party` (key P, the menu button, the D-pad Right hold). The gate prompt (`Interaction = "DungeonEntrance"`) opens it with `{ DungeonId }`, which goes to the Ruins tab. With no info it opens the Invite tab when an invite is pending.
- `PartyFrames.new(slot, registry, { Touch })`: rows inside C's slot under or right of the card. PC rows are 34 tall, phone rows 18, with at most 3 rows. The first row is "Invite: <name>" while someone has invited you, and it opens the Party panel.
- `DungeonHud.new(slot, registry, { Touch })` on a full-canvas slot:
  - PC: the strip runs from x 410 to canvasW-252, y 8–48;
  - phone: from x 384 to canvasW-8, y 8–56, so C puts the dungeon toasts at y ≥ 60;
  - the boss bar is inside the strip; the banner is at (0.5, 0.32).
- `Notify("Dungeon")` is drawn by DungeonHud. The server-only prompts `DungeonChest` and `DungeonExit` are ignored by InteractionController.

## Decisions made while building (for the coordinator)
- **Pack formula**: `round(PackBase + PackPerPlayer × (players − 1))` per `DungeonPack` marker (design §4.2 table: 4/6/9/12 skeletons). The header comment in `Data/Dungeons` says "× players" and "per MonsterSpawn marker"; the code follows the design table. Please fix the comment.
- **Boss adds**: B's Brain summons them and sets `BrainSpawnsAdds = true`, so DungeonService's own summon is only a fallback. DungeonService announces phase 2 when the boss's `Phase` attribute turns 2.
- **Boss HP**: set at spawn from the players present, then re-set at engage with `MonsterService:SetMaxHealth`, from the players present when the first one enters the arena (design §4.4). Every engage after a wipe re-scales it.
- **Pack aggro**: each `DungeonPack` marker is its own `Group` (`hall<N>_pack<i>`), so packs aggro separately.
- **Return spawn**: no Waystone API change is needed: walking up to `ws_ruins` already sets `Waystones.Last`, so H must place `ws_ruins` on the path to the gate.
- **Contributors** from `MonsterService.Died`: accepted as a list or a player → damage map.
- **Boss HP at engage** is re-set only while the boss is at full health: `SetMaxHealth` also refills, so a damaged boss keeps its value.
- **Party re-form**: every return from a run (an early Leave, the end of the run, the exit prompt) carries the run record's whole member list. The Greenhaven re-form record lives for `Dungeon.TimeLimit + ExitDelay + Party.ReformWait`, so an early leaver and the rest of the party end up together again. The first arrival's proto party is reused, so its invites are not lost.
- **Solo start**: TravelService sends `Notify("Dungeon", { Event = "Countdown", StartsAt })` and then `"CountdownEnded"` to every member of a start (solo has no PartyState). PartyController keeps `StartsAt`; PartyPanel shows the countdown and Cancel. `TravelService:IsStarting(player)` makes PartyService refuse invites and accepts around a start.
- **Return watchdog** (dungeon side): players are marked leaving as soon as `ReturnToHub` is called. After 30 s still here, the mark clears and they are told to press Leave again; DungeonHud's "Leaving..." resets after 35 s.
- **`GameEvents.DungeonClear`** fires when a player opens the chest (with the chest grade), not on the boss kill. The `Systems/GameEvents` header says "boss kill"; please fix the wording (coordinator's file).

## Waiting on other sessions
- **A**: `PlayerDataService:SaveAsync`, the teleport-aware lock wait, profile v4 `Dungeon` (DungeonService creates `Dungeon.<id>` lazily until then), and the CharacterService respawn provider (`DungeonService:GetRespawnCFrame`). Without it, dungeon respawns use the SpawnLocation.
- **B**: landed (Died, Spawn, Despawn, Reset, SetMaxHealth, Guard, Boss, Brain). It is not loaded into Studio yet.
- **C**: wiring the hook above.
- **E**: confirm QuestService runs map-less in the dungeon.
- **H**: Greenhaven entrance (`ws_ruins` + `DungeonEntrance`), the dungeon map with the §4.1 tags, and a `SpawnLocation` at the dungeon entry until A's respawn provider lands.
- **G**: models; copy `ServerStorage.Assets` into the dungeon place by hand.

## Tests so far
- No Studio run yet (the coordinator asked for no Studio Play while H edits the map). No Luau analyzer is installed on this Mac, so nothing was type-checked.
- Instead: a read-through and an independent review agent over every new file (requires, Net names, Theme/Widgets and B's MonsterService API). It found no syntax or API errors. It found 8 logic problems, all now fixed:
  1. a proto party orphaned on re-form;
  2. re-form failing for early leavers;
  3. a double return while the teleport retries;
  4. a stuck "leaving" mark;
  5. HallAlive changed while it was being iterated;
  6. invites accepted during a solo start;
  7. no countdown shown for a solo start;
  8. the boss refilled at engage.
- Next, once A/B/C land and Studio is free: §7.1 (Greenhaven, 2–4 clients: party, countdown, teleport stub, fail path) and §7.2 (dungeon place opened directly: dev run, DevClearHall/DevSkipToBoss/DevSetBossHealth, chest Full then Reduced, DevTimeLimit).

## Slice 8 (Social): I's parts (2026-12-15)
- **PartyService**: `onInvite` refuses a target whose `Settings.Social.PartyInvites == false`. The inviter is told "<Name> is not accepting party invites." A missing field counts as allowed.
- **TravelService**:
  - A dungeon start (the first check and the check at the end of the countdown) lists a member as "is trading" while `TradeService:Busy(member)` is true. TradeService is looked up lazily from the registry and called through pcall, so it stays optional.
  - A member who is changing servers blocks the start too.
  - New `TravelService:JoinServer(player, jobId) -> (ok, reason)`, Greenhaven only:
    1. Refuses with a player-facing reason when: this is not Greenhaven; the job id is bad or is this server; the player is already travelling, entering a dungeon, still loading, in combat, or trading.
    2. Marks the player as leaving, then blocks on `SaveAsync`.
    3. Checks combat and trade again.
    4. Teleports with `ServerInstanceId = jobId` and the same retries as the dungeon return. There is no public-server fallback: if that server is full or gone, the player stays.
    5. Returns `true` once the teleport call went through. A failure before that comes back only as `reason`; a later client-side failure sends its own message.
    6. A 30 s watchdog clears a teleport that never moves the client.
  - In Studio it returns `false, "Changing servers does not work in Studio."`.
  - The leaving mark and watchdog are now one helper, `markLeaving`, shared with `ReturnToHub`.
- **PartyPanel**:
  - In the Invite tab, a selected player gets a row of up to 4 buttons, built from `PlayerMenu.actionsFor(userId)`, just above Invite.
  - Assumed shape: `{ { Id, Label, Enabled?, Run } }` (`Text` and `Callback` also accepted). `Id` `InviteParty` or `Party` is skipped, because the panel's own Invite button covers it.
  - The module is required lazily through `FindFirstChild` and pcall. With no `PlayerMenu`, the row stays hidden and the panel works as before.
- **Checks**: static only, with no Luau analyzer. A block-balance script over every touched file found only false positives (if-expressions written across lines). No Studio run.
