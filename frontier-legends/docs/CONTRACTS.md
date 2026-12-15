# FRONTIER: LEGENDS — module contracts (first slice)

This file is the agreement between the parts of the code. Every service and controller implements exactly
the methods listed here, so the parts can be written in parallel. Spec: GDD/TDD v1.1 (sections 3, 5, 9, 13-17).

**Frozen files** (owned by the coordinator, do not edit; ask the coordinator if a change is needed):
`default.project.json`, `src/shared/**`, `src/server/Bootstrap.server.luau`, `src/server/PlaceConfig.luau`,
`src/client/ClientBootstrap.client.luau`, this file.

## Rules

- Language: Luau, files `.luau`. Rojo 7 naming: `X.server.luau` = Script, `X.client.luau` = LocalScript, other = ModuleScript.
- Module `--!strict` where practical. Tabs for indentation. Code and comments in English.
- No external packages (no Wally) in this slice.
- Shared code: `ReplicatedStorage.Shared` (`Data/Balance`, `Data/Weapons`, `Data/Skills`, `Data/Items`, `Data/Monsters`,
  `Formulas`, `Net`, `Util/Signal`, `Util/Validate`). Server-only data: `ServerStorage.Data`.
- The client sends intents only. Damage, rewards, prices and stats are decided on the server.
- A service never edits another service's data: Gold changes only in EconomyService, items only in InventoryService.
- All numbers come from `Shared.Data.Balance` / data modules, never literals in logic.

## Service pattern (server)

```lua
local Service = {}
function Service:Init(registry) -- store references: self.Data = registry.PlayerDataService ...
end
function Service:Start() -- connect events, start loops
end
return Service
```
Init order = Start order = `PlaceConfig.Services`:
PlayerDataService, EconomyService, InventoryService, CharacterService, CombatService, LootService, MonsterService.
Client controllers follow the same pattern; order: StateController, InputController, EffectsController,
CombatController, UIController.

## Profile schema v1 (`PlayerDataService`)

```lua
{
	SchemaVersion = 1,
	Level = 1, XP = 0, Gold = 100, Gems = 0,
	UnspentPoints = 0,
	Allocated = { Strength = 0, Agility = 0, Intelligence = 0, Defense = 0 }, -- points spent by hand
	Mastery = { Sword = { Level = 1, XP = 0 }, Daggers = {...}, Bow = {...}, Staff = {...} },
	Loadout = { Primary = "itm_xxxxxxxx" or nil, Secondary = nil },
	Armor = { Helmet = nil, Chest = nil, Boots = nil, Accessory = nil },
	Inventory = {
		Capacity = 60,
		Stacks = { part_slime_gel = 3 },
		Items = { itm_xxxxxxxx = { Id = "wpn_sword_starter", Quality = "Standard", Enhance = 0, EnhanceFails = 0, Bound = true } },
	},
	Meta = { CreatedAt = 0, LastSave = 0, PlayTime = 0 },
}
```
Replication to the client: `Snapshot(data)` once, then `Delta(key, value)` per changed top-level key.

## Server services

### PlayerDataService (session A)
- `Loaded: Signal(player, data)` — fired once the profile is loaded and locked.
- `:Get(player) -> data?`
- `:WaitFor(player) -> data?` — yields; nil if the player left.
- `:GetLoadedPlayers() -> { Player }`
- `:Replicate(player, key: string)` — sends `Delta(key, data[key])`.
- `:SaveNow(player)` — immediate save (does not yield the caller).
- Session lock in the DataStore record, retries, migrations by SchemaVersion, autosave every
  `Balance.AutosaveInterval`, save + release on leave, `BindToClose`. Never play on an empty profile in live;
  in Studio without API access, fall back to an in-memory profile with a warning.
- Handles `RequestSnapshot`.

### EconomyService (session A)
- `:AddGold(player, amount, reason) -> boolean`
- `:SpendGold(player, amount, reason) -> boolean` — false if not enough, never negative.

### InventoryService (session A)
- `:AddStack(player, id, count) -> boolean`
- `:RemoveStack(player, id, count) -> boolean`
- `:CreateItem(player, itemId, fields?) -> guid?` — guid format `itm_` + 8 hex chars.
- `:GetItem(player, guid) -> itemInstance?`
- Replicates `Inventory` after each change.

### CharacterService (session A)
- `CharacterReady: Signal(player, character)`
- `:GetStats(player) -> Formulas.Derived?`
- `:GetWeapon(player) -> (weaponDef, itemInstance)?` — the Primary weapon; `weaponDef` from `Weapons.Items`.
- `:AddXP(player, amount)` — levels up (cap `Balance.MaxLevel`), +`PointsPerLevel` unspent points per level,
  heals to full, sends `Notify("LevelUp", { Level })` and `Effect("LevelUp", { Character })` to nearby players.
- `:IsInSafeZone(player) -> boolean` — inside any BasePart tagged `SafeZone`; if the map has none, true only in Studio.
- First load: creates `wpn_sword_starter` (Bound) and puts it in `Loadout.Primary`.
- Spawns the character with `player:LoadCharacter()` after the profile loads; respawns `Balance.RespawnDelay` s after death.
- On spawn: Humanoid MaxHealth/Health from stats; player attributes `MaxStamina`, `Stamina`, `MaxMana`, `Mana` set to full;
  welds a placeholder sword (right hand) and shield (left arm): CanCollide/CanQuery/CanTouch false, Massless.
- Remotes: `AllocateStat(stat, amount)`, `RespecStats()` (free, SafeZone only). Recomputes stats after each change.

### CombatService (session B)
- Handles `Action(action, aimDir, seq)`; rejects with `Correction(action, reason)`.
  Reasons: `Cooldown`, `Stamina`, `Mana`, `Busy`, `Locked`, `Stunned`, `Dead`, `NotImplemented`.
- Attack (3-hit combo), Heavy (Shield Bash), Dodge (i-frames), BlockStart/BlockEnd (parry window), Skill1-4 per
  `Skills[school]` (only `Implemented = true`, gated by Mastery level). Server timers for cooldowns.
- Melee hit on the server at the impact frame: `workspace:GetPartBoundsInBox` in front of the character, only
  monsters in `workspace.Runtime.Monsters`, range + `Balance.HitboxGrace`.
- `:DamagePlayer(player, rawDamage, sourcePosition, opts?) -> "Hit" | "Dodged" | "Blocked" | "Parried" | "GuardBreak" | "Ignored"`
  (`opts.Unavoidable` ignores i-frames). Applies block reduction, stamina cost, parry, guard break, Defense.
- `:Spend(player, "Stamina" | "Mana", amount) -> boolean`
- `:IsInCombat(player) -> boolean`, `:MarkCombat(player)`
- Regenerates `Stamina` and `Mana` player attributes (`Balance.Stamina`, `Balance.Mana`).
- Damage formula in `src/server/Systems/DamageCalculator.luau` (GDD 5.5).

### MonsterService (session B)
- Monsters live in `workspace.Runtime.Monsters`; each is a Model tagged `Monster`, `ModelStreamingMode = Atomic`,
  attributes `MonsterId`, `Level`, `Health`, `MaxHealth`.
- Spawns from BaseParts tagged `MonsterSpawn` (attributes `MonsterId`, `Count` = 3, `Radius` = 15, `RespawnTime` = 20).
  No markers and `PlaceConfig.DevSpawnsIfEmpty` → test spawns near the origin.
- AI: Idle/wander, Chase, WindUp (sends `Telegraph`), Attack via `CombatService:DamagePlayer`, Return (leash), Stunned.
  Sleeps beyond `Balance.Monster.SleepDistance`. Passive monsters fight back only after being hit.
- `:ApplyDamage(model, amount, attacker: Player, opts?) -> boolean died` (`opts.Stagger` interrupts a wind-up).
- `:GetDefense(model) -> number`, `:GetMonster(instance) -> Model?`
- Death: every contributor gets `CharacterService:AddXP` and `LootService:Roll`; the model is pooled and respawned.

### LootService (session B)
- `:Roll(player, monsterId, level)` — table from `ServerStorage.Data.LootTables`; gold via EconomyService,
  items via InventoryService; sends `Notify("Loot", { Gold = n, Items = { { Id, Count } } })`.

## Effects (`Effect(kind, payload)`, unreliable, sent to nearby players)

| kind | payload |
|---|---|
| `Swing` | `{ Character = Model, Kind = "Attack" \| "Heavy" \| "Skill", Combo = n }` |
| `Hit` | `{ Position = Vector3, Amount = n, Crit = bool, AttackerId = userId }` |
| `PlayerHit` | `{ Character = Model, Amount = n, Result = string }` |
| `Telegraph` | `{ Position = Vector3, Radius = n, Duration = n }` |
| `MonsterDied` | `{ Position = Vector3 }` |
| `LevelUp` | `{ Character = Model }` |

`Notify(kind, payload)`: `LevelUp { Level }`, `Loot { Gold, Items }`, `Message { Text }`.

## Map tags (set in Studio with the Tag Editor)

- `MonsterSpawn` — BasePart, attributes `MonsterId` (string), `Count`, `Radius`, `RespawnTime`.
- `SafeZone` — BasePart covering the town; stat respec works only inside.

## Client controllers (session C)

- **StateController**: `Data`, `Changed: Signal(key)` (`"*"` after a snapshot), `:WaitForData()`; sends `RequestSnapshot` on start.
- **InputController**: `Action: Signal(name)`; `:Press(name)`, `:Release(name)` for touch buttons.
  PC: LMB tap = Attack, hold 0.6 s = Heavy, Shift = Dodge, Q hold = Block, 1-4 = skills, C = stats panel.
  Gamepad: RT attack, B dodge, LT block, X/Y/LB/RB skills. Fires UI toggles as `Action("ToggleStats")`.
- **EffectsController**: listens to `Effect`; damage numbers, slash arc, telegraph disc, death puff, level-up ring,
  light camera shake on own hits. `:Slash(character, kind)` for instant local feedback.
- **CombatController**: turns Actions into `Net.send("Action", action, aimDir, seq)`; instant local feedback; local dash
  for Dodge (LinearVelocity, `Balance.Dodge.Distance` over `Duration`); aim assist to the nearest monster within 30°;
  predicted cooldowns `:GetCooldown(slot) -> (remaining, total)`, reset on `Correction`.
- **UIController**: builds the UI from `src/client/UI/*` in style C (Elegant Dark Fantasy: charcoal panels, sharp
  corners, thin gold lines, emerald glow, serif only for titles). HUD (HP/Mana/Stamina, level, XP, gold), Character
  panel (allocate points, respec), skill bar, touch controls (buttons ≥ 56 px), monster nameplates, toasts.

---

# Slice 2: town, forge, shop, gathering, inventory (added 2026-12-15)

Everything above still holds. New frozen shared files:
- `Data/Items` now has `Value`, `Gather` and `Use`, plus new ids.
- New data modules: `Data/ItemDisplay`, `Data/Recipes`, `Data/Shops`.
- `Weapons.Items` entries gained `Value`, `Rarity` and `Category`. `Monsters.training_dummy` is new.
- `Balance` gained `Inventory`, `Interact`, `WeaponSwap`, `Shop`, `Professions` with `ProfessionXPToNext`, `Gathering` and `Forge`.
- `Formulas` gained `CraftQuality`, `NextQuality`, `EnhanceCost` and `SellPrice`.
- `Net/Definitions` has new remotes (below).

New service order (`PlaceConfig.Services`):
PlayerDataService, EconomyService, InventoryService, **ProfessionService**, CharacterService, CombatService,
LootService, MonsterService, **GatheringService**, **ForgeService**, **ShopService**.

Client order: StateController, InputController, EffectsController, CombatController, **InteractionController**,
UIController.

## Profile schema v2

The `SchemaVersion = 1 -> 2` migration adds the field below. New profiles start at v2.
```lua
Professions = { Miner = { Level = 1, XP = 0 }, Blacksmith = { Level = 1, XP = 0 }, Hunter = { Level = 1, XP = 0 } },
```
`Inventory.Capacity` defaults to `Balance.Inventory.Capacity`.

## Changes to existing services

### InventoryService
- `:RemoveItem(player, guid) -> boolean`: false if the item is missing or is equipped in `Loadout.Primary` or `.Secondary`.
- `:CountStack(player, id) -> number`
- `:FreeSlots(player) -> number`
- `:SetItemField(player, guid, key, value) -> boolean`: only `Enhance`, `EnhanceFails` and `Quality`.
- `:Consume(player, inputs: { [id]: count }) -> boolean`: removes all inputs or none (checks first, then removes).

### CharacterService
- `Equip(guid, slot)`:
  - Out of combat only (`CombatService:IsInCombat`). Owner check.
  - `Primary` must always hold a weapon. Equipping an item that sits in the other slot swaps the two.
  - Rebuilds the welds and stats, then replicates `Loadout`.
- `UnequipSecondary()`.
- `SwapWeapon()`:
  - Out of combat, with a Secondary present.
  - Takes `Balance.WeaponSwap.Duration`: the player cannot attack during it, so mark them busy through `CombatService:SetBusy(player, seconds)`. If CombatService has no such method, add it.
  - Then swaps `Primary` and `Secondary`.
- `UseItem(id)`:
  - Only `Items[id].Use` with `Heal`.
  - Shared healing cooldown `Use.Cooldown`.
  - Heals `Heal * MaxHealth`. Consumes 1 through `InventoryService:RemoveStack`.
  - Dead players cannot use items.
- Weapon welds: a placeholder look per tier is enough (e.g. starter grey, iron darker, silver bright), so the swap is visible.
- Respawn uses the SpawnLocation (town). Waystones come later.

### LootService
- The `wild_wolf` table also drops `part_wolf_pelt` (25%) and `stone_enhance_1` (3%). The stone drop is a placeholder until dungeons exist.
- `training_dummy` has no table.

## New server services

### ProfessionService
- `:GetLevel(player, profession) -> number`
- `:AddXP(player, profession, amount)`:
  - Levels up per `Balance.ProfessionXPToNext` up to `Balance.Professions.MaxLevel`.
  - Replicates `Professions`.
  - On level up, sends `Notify("Message", { Text = "Blacksmith level 3" })`.

### GatheringService (GDD 6.3)
- Map: BaseParts or Models tagged `ResourceNode` with attributes:
  - `ResourceId` (an `Items` id with `Gather`);
  - optional `Hits` and `RespawnTime`, which override `Items[id].Gather`.
- On Start:
  - Gives every node a unique attribute `NodeId` (string).
  - Adds a `ProximityPrompt` with:
    - `ActionText` "Mine", "Chop" or "Gather" (by Category Ore, Wood or Herbs);
    - `ObjectText` = item name;
    - `HoldDuration` = `Balance.Gathering.HoldDuration`;
    - `MaxActivationDistance` = `Balance.Gathering.Distance`;
    - `RequiresLineOfSight` false;
    - attribute `Interaction = "Gather"`.
  - Handles nodes added later (StreamingEnabled is server-side irrelevant).
- On `prompt.Triggered(player)`, the server checks:
  - distance ≤ `Gathering.Distance` + 2;
  - per-player `HitInterval`;
  - profession level ≥ `Gather.Level`;
  - per-player node state (hits left).
- If the checks pass:
  - +1 resource, or 2 with the Miner double chance. Use `Gather.Profession` XP.
  - On the last hit, the node is empty for that player for `Respawn` s. Send `NodeState(nodeId, readyIn)` to that player, and `NodeState(nodeId, 0)` when it refills.
  - Result: `Notify("Loot", { Gold = 0, Items = { { Id, Count } } })`.
  - Failures: `Notify("Message", { Text })`, e.g. "Requires Miner level 8".
- Tools are not required in this slice (GDD lists a pickaxe and axe; later).
- Miner level shortens the hold: the server sets the prompt's hold for everyone at level 1. The client InteractionController sets its local copy: `HoldDuration * (1 - MinerSpeedPerLevel * (level - 1))`.

### ForgeService (GDD 7)
- Map: parts tagged `Forge`. The service adds a ProximityPrompt `ActionText "Use Forge"`, attribute `Interaction = "Forge"`.
- Every remote checks:
  - the player is within `Balance.Interact.Distance` of any Forge part;
  - the player is alive;
  - one transaction: check → take → give → `PlayerDataService:SaveNow`. No yields in between (GDD 17.3).
- `Smelt(recipeId, count)`: `Recipes.Smelt`, Blacksmith level, inputs × count; gives Output × count; Blacksmith XP × count.
- `Craft(recipeId)`:
  - Checks `Recipes.Craft`, Blacksmith level, inputs, the Gold fee (`Value * CraftFeeRatio`, floor) and a free slot.
  - Quality comes from `Formulas.CraftQuality`, with an upgrade roll through `Formulas.NextQuality`. Then `InventoryService:CreateItem(..., { Quality })`.
  - Blacksmith XP.
- `Enhance(guid)`:
  - `targetLevel = Enhance + 1` ≤ `EnhanceMax`.
  - `Formulas.EnhanceCost(target, item.EnhanceFails)`; takes the Gold and stones.
  - Rolls the chance. On success Enhance + 1 and EnhanceFails = 0; on fail EnhanceFails + 1. The item is never destroyed or downgraded.
  - Equipped items may be enhanced; refresh the stats and welds if the item is equipped.
- `Dismantle(guid)`:
  - Not equipped, not Bound, has a craft recipe.
  - Returns `floor(input * ReturnRatio)` of each input, with a `StoneChance` stone.
  - At Enhance ≥ `StonesBackFromLevel`, returns `floor(stones spent so far * StoneReturnRatio)`.
  - The client confirms before sending (GDD 7.4).
- Each result sends `Notify("ForgeResult", { Op, Success, Text, Guid?, ItemId?, Quality?, Level? })`:
  - `Op` = "Smelt" | "Craft" | "Enhance" | "Dismantle";
  - `Text` = a ready-made English line for the toast.
- Errors send `Notify("Message", { Text })`.

### ShopService (GDD 11.1)
- Map: parts tagged `Shop` with attribute `ShopId` (a `Data/Shops` key). The service adds a ProximityPrompt `ActionText "Trade"`, `ObjectText = Shops[id].Name`, attributes `Interaction = "Shop"` and `ShopId`.
- Proximity check: as for the Forge, but near a Shop part whose ShopId matches. `SellStack` and `SellItem` work at any Shop.
- `Buy(shopId, itemId, count)`: `Price * count` through `EconomyService:SpendGold`; the stack is added. If the inventory is full, refund and send a Message.
- `SellStack(id, count)`: the player has the count; Gold = `Formulas.SellPrice(Items[id].Value) * count`. Value 0 cannot be sold.
- `SellItem(guid)`: not equipped, not Bound; Gold = `Formulas.SellPrice(Weapons.Items[id].Value)`.
- Results: `Notify("Loot", { Gold = earned, Items = {} })` for sells, `Notify("Message", { Text = "Bought 3 × Minor Healing Potion" })` for buys.

### Notify kinds (new)
`ForgeResult` as above. Gather results reuse `Loot`.

## Client (session F)

### InteractionController (new)
- `Opened: Signal(kind: "Forge" | "Shop", info: { ShopId: string? })`
- `Closed: Signal()`
- `:GetOpen() -> (kind?, info?)`
- Listens to `ProximityPromptService.PromptTriggered`. For `Interaction` "Forge" or "Shop", it fires `Opened` (Gather is server-only).
- Fires `Closed` when the player walks farther than `Balance.Interact.Distance` + 4 from that part, or dies.
- Applies `NodeState`: it keeps `nodeId → readyAt`. While a node is empty, it sets that node's ProximityPrompt `Enabled = false` locally. It re-applies the state when a node streams in (CollectionService `ResourceNode` added signal) and re-enables when the time is up.
- Sets the local Miner hold time (see GatheringService).
- Prompt look: the default Roblox ProximityPrompt is fine for this slice. Use `Style = Default`.

### InputController
- New: `I` = `Action("ToggleInventory")`, `X` = `Action("SwapWeapon")`, `H` = `Action("UsePotion")` (uses `potion_health_small`).
- Gamepad: D-pad left = inventory, D-pad right = swap, D-pad down = potion.
- Touch: an Inventory button next to Character, a Swap button, and a Potion button with its count in the combat cluster.

### UI modules (new, in `src/client/UI/`)
- **InventoryPanel**:
  - 60 slots in a grid, with category tabs from `ItemDisplay.Categories`.
  - Item details: name, rarity label and colour, quality, +Enhance, damage for weapons, sell value.
  - Buttons: Equip Primary or Secondary for weapons, Use for consumables. Sell for items and stacks when a Shop is open; stacks get a count chooser.
  - A comparison against the equipped weapon (damage difference).
  - Replaces nothing: the Character panel stays the stats screen. Both open from the HUD menu and keys, one menu at a time (GDD 12.3).
- **ForgePanel** has three tabs:
  - Smelt: recipe list, inputs with have/need, a count stepper, a Smelt button.
  - Craft: recipe list, inputs, Gold fee, Blacksmith level needed, the guaranteed quality and upgrade chance from `Formulas.CraftQuality`.
  - Enhance: pick a weapon; show the target level, Gold, stones and chance from `Formulas.EnhanceCost`, including the fail bonus.
  - It also has Dismantle with a confirm dialog.
  - It shows the Blacksmith level and an XP bar.
  - Disabled buttons say why ("Need 6 Iron Ingot", "Blacksmith 10").
- **ShopPanel**: the stock with prices and a quantity stepper (Buy), plus a Sell section listing sellable inventory.
- **Toasts**: handle `ForgeResult` (success emerald, failure muted red).
- **HUD**:
  - Potion quick slot with count (PC/gamepad hint `H`).
  - A weapon slot indicator showing Primary/Secondary names with the hint `X`.

### UI fixes found in the playtest
- Gold counter: Roblox's top-right corner buttons cover it. Move it so it doesn't overlap (e.g. under the HP block or bottom right), or position it from `GuiService:GetGuiInset()` / `TopbarInset`.
- Locked skill slots: the "Mastery N" label overlaps the key letter. Re-layout it.
- Chat: Roblox's chat window and notice sit on top of the HUD's top-left. Move the HUD clear of the chat (e.g. HP block bottom-left), or keep the chat but make sure nothing important is under it.

## Map (Studio session)

Greenhaven blockout, built in the place only and not in the repo. Placeholder parts in the style C palette are fine (stylized realism later). The zone layout follows GDD 2.2:
- **Greenhaven Town**:
  - the SpawnLocation;
  - one part tagged `SafeZone` covering the whole town (transparent, CanCollide false, CanQuery false);
  - a Forge (anvil/furnace placeholder tagged `Forge`);
  - a General Store stall tagged `Shop` with `ShopId = "general"`;
  - a few buildings, roads and lamps.
- **Training Ground** next to the town: a `MonsterSpawn` with `MonsterId = "training_dummy"`, `Count = 4`, `Radius = 8`, `RespawnTime = 5`.
- **Meadow Fields** (levels 1–5): slime spawns, `herb_healing` nodes.
- **Whispering Forest edge** (levels 4–10): wolf spawns, `wood_oak` nodes (trees).
- **Small Iron Cave entrance** (levels 7–13): `ore_iron` nodes, plus 2 `ore_silver` nodes deeper inside.
- Each zone has a readable entrance and a sign (BillboardGui or SurfaceGui text).
- Once the map has `MonsterSpawn` markers, the dev spawns turn off automatically.

---

# Slice 3: combat core, all four weapon schools (added 2026-12-15)

Spec: GDD 3.3 and 4.1–4.4, 5.1–5.6, 16.

Shared files changed (coordinator, frozen):
- `Data/Weapons`:
  - all four schools are `Implemented`, with `Attack.Kind`, `Block`, `DodgeCost` and `Heavy.HoldTime`, `Hits`, `BackCrit`, `Pierce`, `Explode` and `AimSpeed`;
  - 12 weapon items;
  - `Weapons.Starter[school]`.
- `Data/Skills`: 16 skills with a `Kind` (Melee / Dash / Counter / Buff / Projectile / Heal), plus `Skills.Passives`. Read the header comment of the file: it is the spec for each Kind.
- `Data/Items`: `crystal_mana` (gathered, Miner 5), `part_spider_silk` and `mat_bowstring`.
- `Data/Recipes`: Craft recipes for all schools, plus `smelt_bowstring`.
- `Data/ItemDisplay`: new category `Crystal`.
- `Data/Monsters`: `training_dummy.MasteryCap = 3`.
- `Balance`: `Mastery` with `MasteryXPToNext`, `Status`, `Projectile` and `Targeting`.
- `PlaceConfig`: **MasteryService** right after ProfessionService.

Not in this slice: synergies (GDD 4.6), Posture (5.4, comes with bosses), target lock on the server.

## MasteryService (new, session A)
- `:GetLevel(player, school) -> number`, which is 0 if the profile isn't loaded.
- `:AddXP(player, school, amount)`:
  - uses `Profile.Mastery[school] = { Level, XP }` and `Balance.MasteryXPToNext`, capped at `Balance.Mastery.MaxLevel`;
  - replicates `Mastery`;
  - on level up sends `Notify("MasteryUp", { School, Level, Unlocked = skillName? })`, where `Unlocked` is the skill or passive that opens at this level.
- `:HasPassive(player, school) -> boolean`: true when the level is at least `Skills.Passives[school].Mastery`.

## CharacterService (session A)
- Placeholder weapon looks per school and tier, welded like the sword:
  - Daggers: two short blades, one in each hand.
  - Bow: a curved bow in the left hand.
  - Staff: a long staff in the right hand, with a glowing tip.
  - No shield except for the Sword school.
  - Tier colours as for the sword.
- **Training Ground weapon racks:** parts tagged `WeaponRack` with the attribute `School`.
  - The service adds a ProximityPrompt: `ActionText "Take " .. Weapons.Items[starter].Name`, attribute `Interaction = "WeaponRack"`.
  - On Triggered, if the player doesn't own that school's starter yet, create it Bound. If their Secondary slot is empty, equip it there.
  - Send `Notify("Message")` in both cases: "Training Daggers added to your inventory." or "You already have Training Daggers."
  - The player is out of combat, and the item is never duplicated.
- `GetStats` and the damage stat: `Weapons.Schools[school].Stat` picks Strength, Agility or Intelligence. Combat already reads it.

## MonsterService API additions (session A owns MonsterService this slice)
- `:ApplyStatus(model, kind, params)`. Monster attributes for the client hold the server time the effect ends (`workspace:GetServerTimeNow()`). Kinds:
  - `"Burn"`: `{ Damage, Duration, Tick, Source: Player }`. Ticks go through `:ApplyDamage(model, Damage, Source)`, so contributors and death work, and send `Effect("Hit", { ..., Burn = true })`. Attribute `BurnUntil`.
  - `"Slow"`: `{ Amount, Duration }`. Move speed × (1 − Amount), at most `Balance.Status.MaxSlow`; the strongest slow wins. Attribute `SlowUntil`.
  - `"Stun"`: `{ Duration }`. Same as the stagger and stun state. Attribute `StunUntil`.
  - `"Mark"`: `{ Bonus, Duration }`. Attribute `MarkUntil`.
- `:GetDamageTakenMultiplier(model) -> number`: 1 + the Mark bonus while it lasts.
- `:Taunt(model, player, duration)`: the monster targets `player` until then and chases even if Passive. The leash still applies.
- `:DropAggro(player, radius)`: monsters within `radius` of the player that target them forget them and return home.
- `:GetMonstersInRadius(position, radius) -> { Model }`: living monsters only.
- `:GetMonsterId(model) -> string?`
- `ApplyDamage`'s `opts` gains `Stun = seconds` next to `Stagger`.

## CombatService (session B)
Generalize everything per school from `Weapons.Schools[school]` and `Skills[school]`.
- **Basic attack:**
  - Combo length, interval, window and hit delay come from the school.
  - Melee uses the existing hit box with the school's Range.
  - Projectile schools fire one server projectile (`Systems/Projectiles`).
- **Heavy:** `Hits`, `BackCrit` (attacker behind the monster: dot of the monster's look and the direction to the attacker < −0.3), `Pierce`, `Explode` (area at the impact point), `Stagger`. Resource is Stamina or Mana.
- **Dodge:** costs `school.DodgeCost or Balance.Dodge.Cost`.
- **Block:**
  - Uses `school.Block.ParryWindow or Balance.Block.ParryWindow` and `Block.Reduction`.
  - `Block.Resource` pays half the blocked damage: Mana for the Staff. With 0 of that resource you get a guard break.
  - Daggers have Reduction 0: after the parry window a block does nothing, but still parries inside it.
- **Skills by Kind** (see the `Data/Skills` header):
  - **Melee**: Hits/HitInterval, Backstab side multipliers, BreaksBlock, Stun.
  - **Dash**:
    - The client moves the character. After `Duration` the server takes the character's new position and accepts a move of at most `Distance + 4` studs from the start; anything further is clamped.
    - It hits monsters in a capsule of `Width` along the path.
    - Shadow Dash (BehindTarget): the client ends behind the first monster in front of it; the server only checks distance.
  - **Counter**: for `Window` seconds the next `DamagePlayer` returns `"Blocked"` with 0 damage and deals `CounterMultiplier` to the attacking monster if it is within `Range`. `DamagePlayer` needs the attacker model, so the opts gain `Source = model`. MonsterService passes it; if it is absent, only block.
  - **Buff**:
    - DamageTakenMultiplier, applied in DamagePlayer.
    - Taunt: `MonsterService:Taunt` for monsters in the radius.
    - SpeedBonus: the client applies it.
    - DropAggro: `MonsterService:DropAggro`.
    - Sets the player attributes `StanceUntil` / `SmokeUntil` for the client.
  - **Projectile**: Count/Spread fan, Pierce, Explode with radius damage at impact, and Mark/Burn/Slow via `MonsterService:ApplyStatus`.
    - Burn damage per tick = hit damage × `Balance.Status.BurnRatio`.
    - Chain: after the first hit, jump to up to Count other monsters within Radius of the last one, each at `Chain.Multiplier`.
  - **Heal**: heals self and players within Radius. Send `Effect("Heal", { Position, Radius })`.
- **Passives** (only when `MasteryService:HasPassive` is true for the equipped school):
  - Bulwark: a parry gives +ParryStamina.
  - Bloodrush: a crit cuts all of this player's skill cooldowns by 0.5 s.
  - Eagle Eye: crit multiplier +0.2 when the target is more than 30 studs away.
  - Arcane Flow: every 3rd basic Staff projectile that hits restores 5 Mana.
- **Mastery XP**:
  - Every damaging hit grants `damage × Balance.Mastery.XPPerDamage` to the equipped school.
  - A killing blow also grants `monster XP × KillShare`.
  - Skip both when the monster has `MasteryCap` and the player's mastery in that school is at least the cap.
  - Calls `MasteryService:AddXP`.
- **Damage**: the target's Mark multiplier `MonsterService:GetDamageTakenMultiplier` is applied, and the school's `Stat` is used.
- **aimDir validation**:
  - Melee uses the flattened aimDir.
  - Projectiles keep the vertical part, clamped to `|Y| ≤ Balance.Projectile.VerticalAim` and renormalized.
  - The origin is the character's root, plus 1.5 up.

### Systems/Projectiles.luau (new, session B)
- `Projectiles.Fire({ Owner, Origin, Direction, Speed, Range, Radius, Pierce, OnHit(model, position) -> (), OnEnd(position) })`.
- Simulated on Heartbeat with `workspace:Spherecast` or raycast steps, against the world and the monsters. Monsters are found through `MonsterService:GetMonster`. Players and characters are excluded.
- Removed at Range or after `Balance.Projectile.MaxLifetime`.
- Effects for display, sent to nearby clients **except the owner**, who draws their own projectile locally at once:
  - `Effect("Projectile", { Id, Owner = userId, Kind = displayKey, Origin, Direction, Speed, Range })`;
  - `Effect("ProjectileEnd", { Id, Position, Kind, Explode = radius? })`, which goes to everyone so the owner's local projectile can stop at the real impact.

### New Effect kinds (client)
| kind | payload |
|---|---|
| `Projectile` | `{ Id, Owner, Kind, Origin, Direction, Speed, Range }` |
| `ProjectileEnd` | `{ Id, Owner, Position, Kind, Explode? }` |
| `Chain` | `{ Points = { Vector3 } }` (lightning) |
| `Heal` | `{ Position, Radius }` |
| `Buff` | `{ Character, Kind = "Stance" \| "Smoke" \| "Counter", Duration }` |
| `Dash` | `{ Character, Kind = skill Id }` (for other players' trails) |
| `Hit` | gains `Burn = true` for burn ticks |

`Notify("MasteryUp", { School, Level, Unlocked? })`.

## Client (session C)
- **CombatController**:
  - Fully per school, from the data: combo length and timings, Heavy hold time per school (`Heavy.HoldTime`; InputController asks it).
  - Bow charge: WalkSpeed × `AimSpeed` while held, with a charge ring.
  - Staff charge.
  - Dodge cost per school.
  - Dash skills move the character locally, like Dodge; Shadow Dash ends behind the target.
  - Smoke speed buff.
  - Local projectile visuals for your own shots, using the data Speed and Range, stopped by `ProjectileEnd` with the matching Owner.
- **Aiming**:
  - Melee as now.
  - Ranged:
    - PC: the mouse's world hit point (from the character, `Balance.Projectile.VerticalAim` clamp).
    - Gamepad and touch: the camera centre, or the locked target.
  - **Target lock**: Tab / middle mouse / R3 / a Target button on touch. Locks the nearest monster in view within `Balance.Targeting.LockRange`; pressing again cycles or clears. A highlight ring sits on the locked monster. Aim assist goes toward the locked target first.
  - On touch the first attack auto-locks (GDD 5.1).
- **EffectsController**:
  - Visuals per projectile Kind: Arrow, ChargedArrow, MarkArrow, FireArrow, Bolt, Sphere, Fireball, IceSpear, Lightning.
  - Explosion rings, the Chain bolt line, a Heal ring, Buff auras, Dash trails, and an orange number for Burn hits.
  - Status icons and tints on monster nameplates from the attributes `BurnUntil`, `SlowUntil`, `StunUntil` and `MarkUntil`.
  - Everything stays placeholder neon or particles.
- **HUD**:
  - The skill bar follows the equipped school, and it already reads `Skills[school]`.
  - The weapon row shows the school names.
- **Specialization panel** (new; a tab or panel next to Character, key `K`, gamepad D-pad up + hold or a menu button):
  - Shows the 4 schools, each with its mastery level and XP bar.
  - Lists the 4 skills with unlock levels and descriptions, plus the passive.
  - Has a synergy section that says "Unlocks at Mastery 10 in two schools (coming soon)".
- **Toasts**: `MasteryUp` shows "Sword Mastery 5 — Shield Charge unlocked".

## Studio (map)
- **Training Ground**: 4 weapon racks tagged `WeaponRack` with `School` = Sword / Daggers / Bow / Staff, each a placeholder rack with a sign. Add a few archery targets as decoration.
- **Iron Cave**: 3 `crystal_mana` nodes (glowing blue crystals) in the tunnel, between the iron and the silver.

---

# Slice 4: game loop (quests, Waystones, XP potions, login rewards, new monsters, skinning, school halls) (2026-12-15)

Spec: GDD 2.2 (including "Дома школ"), 3.4, 3.5, 6.4, 9.1–9.2 and 10.1.

Shared files changed (coordinator, frozen):
- **`Data/Monsters`**:
  - New monsters: `thornback_boar` (Attack.Kind "Charge"), `cave_spider` ("Projectile" with Slow), `meadow_rabbit` (Behavior "Flee", no Attack, 0 XP).
  - New fields: `Skinnable` (wolf, boar) and `Pack` (wolf).
  - Read the header comment.
- **`Data/Items`**: `potion_xp` (Bound, `Use.XPBoost = 900`).
- **New `Data/Npcs`**: the NPC ids, the map tag `NPC` with the attribute `NpcId`, and the 4 school trainers.
- **New `Data/Waystones`**: `ws_town`, `ws_forest`, `ws_cave`, plus `Waystones.Default`.
- **`Balance`**: `XPBoost`, `LoginRewards` (7 days), `Waystone`, `Skinning` and `Quests`.
- **`Net/Definitions`**: `AcceptQuest`, `TurnInQuest`, `AbandonQuest`, `TalkTo` and `Travel`.
- **New `server/Systems/GameEvents.luau`**: `Fire(player, kind, id, count?)` and `Connect(fn)`. The header lists the kinds.
- **`PlaceConfig`**: `WaystoneService`, `LoginRewardService` and `QuestService` come last, in that order.

**Exception to the frozen rule:** `src/shared/Data/Quests.luau` is new and is owned by the quest session (E). It holds the quest content, which follows the schema below.

## Profile schema v3 (session A, migration 2 → 3 adds these, keeps everything)
```lua
Quests = { Active = { [questId] = { Progress = { [objectiveIndex] = number } } }, Completed = { [questId] = true },
           Daily = { Day = 0, Offered = { questId }, Done = { [questId] = true } } },
Waystones = { Active = { ws_town = true }, Last = "ws_town" },
ActiveEffects = { XPBoost = 0 }, -- seconds left
Login = { LastDay = 0, Streak = 0 }, -- LastDay = UTC day number (os.time() // 86400)
```

## Data/Quests schema (session E writes the content)
```lua
Quests[questId] = {
	Name = "First Steps",
	Type = "Main" | "Side" | "Daily" | "School" | "Profession",
	Giver = npcId,                -- Daily: "board" (QuestBoard part)
	TurnIn = npcId?,              -- default = Giver
	Level = 1,                    -- min character level
	Requires = { questId }?,      -- all completed first
	School = "Sword"?,            -- School quests: trainer of that school
	Repeatable = false?,          -- Daily quests are repeatable per day automatically
	Text = { Offer = "...", Progress = "...", Complete = "..." },   -- English, short, in-world voice
	Objectives = {
		{ Kind = "Kill", Target = monsterId, Count = 5 },
		{ Kind = "Gather", Item = itemId, Count = 3 },      -- counted from accept on (GameEvents "Gather")
		{ Kind = "Collect", Item = itemId, Count = 3 },     -- must be in the inventory at turn-in; removed then
		{ Kind = "Craft", Item = itemId, Count = 1 },
		{ Kind = "Skin", Target = monsterId, Count = 2 },
		{ Kind = "UseItem", Item = itemId, Count = 1 },
		{ Kind = "Enhance", Level = 1 },                    -- enhance any weapon to at least this level
		{ Kind = "Talk", Npc = npcId },
		{ Kind = "Reach", Area = areaId },                  -- map part tagged QuestArea, attribute AreaId
		{ Kind = "Travel", Waystone = waystoneId },
		{ Kind = "Mastery", School = "Sword", Level = 2 },  -- state check, done as soon as true
		{ Kind = "Equip", School = "Bow" },                 -- state check: Primary weapon of that school
	},
	Rewards = { XP = 100, Gold = 50, Items = { [id] = n }?, Mastery = { School = "Sword", XP = 100 }?, Gems = 0? },
}
Quests.MainOrder = { questId, ... }   -- the main chain in order
Quests.DailyPool = { questId, ... }
```
**Content for this slice:**
- **Main chain, 6 quests.** It runs from the Training Ground (Captain Aldric) through the town (Elder Maren), the forge (Borin), the meadow, the forest (Kael, the wolves, the first skinning) and the Iron Cave (Greta, iron, mana crystal), and ends at a boar hunt. Main quests 7–12 come with the Ruins and the bosses later.
- **School quests, 2 per school, 8 in total**, from the trainers. Quest 1 is "equip a weapon of this school and reach Mastery 2". Quest 2 is "use the school's first skill on monsters" or "Kill with this school", and rewards Mastery XP.
- **Side quests, 6 or more**, from the townsfolk: the innkeeper, the merchant, the guildmaster and so on.
- **Profession quests, 1 per profession**: Borin (smelt and craft), Greta (mining) and Kael (skinning).
- **Daily pool, 10 quests.**
- **Areas:** reuse the area ids `area_meadow`, `area_forest_edge`, `area_forest_deep`, `area_cave_entrance`, `area_cave_depths`, `area_viewpoint`, `area_training`. Studio places them.
- **XP budget:** quests should give about half of the character XP of levels 1–10 (GDD 3.2). Use `Balance.XPToNext`. Gold rewards stay modest (GDD 11).

## QuestService (new, session E)
- Prompts:
  - On NPC-tagged parts: "Talk", attribute `Interaction = "Npc"` and `NpcId`.
  - On QuestBoard-tagged parts: "Daily Quests", `Interaction = "QuestBoard"`.
- `AcceptQuest`: checks the giver is nearby (`Balance.Interact.Distance`), the level, `Requires`, school, the `Balance.Quests.MaxActive` limit, and that the quest is not already active or done. Daily quests must be in today's `Daily.Offered`.
- Progress:
  - From `GameEvents` (Kill, Gather, Craft, Skin, UseItem, Enhance, Travel, Talk, Reach).
  - From state checks (Mastery, Equip, Collect counts). Check these on accept and on relevant `Delta`s, or every few seconds.
  - Reach: polls the players' positions against the QuestArea parts every `Balance.Quests.ReachCheckInterval`.
- `TurnInQuest`:
  - Checks that the turn-in NPC is nearby and all objectives are done, and that Collect items are present; it removes them.
  - Grants rewards: XP through `CharacterService:AddXP`, Gold through Economy, Items through Inventory (a full inventory means refuse and send a Message), and Mastery XP through `MasteryService:AddXP`.
  - Marks the quest Completed (Daily goes into `Daily.Done`) and calls `SaveNow`.
- Daily quests: at the first access each UTC day, roll `Balance.Quests.DailyCount` from `DailyPool` into `Daily.Offered` and reset `Done`.
- Replicates `Quests`. Notifications:
  - `Notify("Quest", { Event = "Accepted" | "Progress" | "Ready" | "Completed", QuestId, Text? })`;
  - `Progress` at most once a second per quest.
- Talk objectives count when the client sends `TalkTo(npcId)` near that NPC. TalkTo also fires GameEvents "Talk".

## Session A: profile v3, Waystones, XP boost, login rewards, player slow
- **PlayerDataService**: v3 migration as above.
- **New WaystoneService**:
  - Parts tagged `Waystone` with `WaystoneId`. A player who comes within `Balance.Waystone.ActivateDistance` activates that Waystone (Notify Message "Waystone attuned: Forest Edge") and it becomes `Last`.
  - Prompt "Travel", attribute `Interaction = "Waystone"` and `WaystoneId`. The client opens the travel panel.
  - `Travel(id)`: the target is active, the player is near any Waystone, out of combat and alive. Wait `TravelCastTime`, cancelled if the player takes damage; check that through `CombatService:IsInCombat` at the end. Then `PivotTo` a spot near the target, set `Last`, and fire GameEvents "Travel".
  - `:GetRespawnCFrame(player) -> CFrame?`: CharacterService respawns the player at `Last`. If it has none, the SpawnLocation.
- **XP boost**:
  - `UseItem` handles `Use.XPBoost`: adds seconds to `ActiveEffects.XPBoost`, capped at `Balance.XPBoost.MaxSeconds`.
  - A server loop drains it each second while the player is online.
  - `CharacterService:AddXP` and `MasteryService:AddXP` multiply by `Balance.XPBoost.Multiplier` while it is above 0. Professions are not boosted.
  - Player attribute `XPBoostUntil` (server time) for the HUD. Replicate `ActiveEffects` on change, not every second.
- **New LoginRewardService**:
  - On profile load, compute the UTC day. If `LastDay == today`, do nothing. If `today == LastDay + 1`, Streak + 1, wrapping 7 back to 1. Otherwise Streak = 1.
  - Grant `Balance.LoginRewards[Streak]` (items through Inventory; if full, send `Notify("Message")`. Do not lose them: grant what fits and mail later is not in scope, so just grant what fits). Gems go to Profile.Gems.
  - Set `LastDay`, then send `Notify("LoginReward", { Day = Streak, Reward = table })`.
- **Player slow**:
  - `CharacterService:ApplySlow(player, amount, duration)` sets the player attributes `SlowAmount` and `SlowUntil` (server time); the client applies it to WalkSpeed.
  - CombatService's `DamagePlayer` `opts.Slow = { Amount, Duration }` calls it when the result is "Hit" or "Blocked" (session B passes it).
- **GameEvents**: fire `UseItem` in `UseItem`. InventoryService needs nothing.

## Session B: monsters, skinning, events, Piercing fix
- **MonsterService** (B owns it again this slice):
  - **Behavior "Flee":** when a player is within `FleeRange`, run directly away at MoveSpeed and stay in the leash. No attack.
  - **Attack.Kind "Charge":** telegraph a line, using the new `Effect("TelegraphLine", { Position, Direction, Length, Width, Duration })`, then rush (kinematic, ChargeSpeed) along the line. Hit each player once whose position lies in the line box; it is blockable and dodgeable through DamagePlayer. Stop at walls.
  - **Attack.Kind "Projectile":** after WindUp, `Effect("Telegraph")` is optional. Fire a projectile at the target using `Systems/Projectiles` with a player-hit mode, or a simple server raycast projectile toward players. Show it with `Effect("Projectile", { Kind = "Web", ... })`. On hit call `DamagePlayer(..., { Source = model, Slow = def.Attack.Slow })`. Monsters keep their distance at Range × 0.8.
  - **`Pack`:** markers spawn this monster in groups.
  - **Kills:** on death fire `GameEvents.Fire(player, "Kill", monsterId)` for each contributor.
  - **`Skinnable`:**
    - On death a carcass part (placeholder) stays `Balance.Skinning.CarcassTime` seconds at the death spot, with prompt "Skin", HoldDuration `Balance.Skinning.HoldDuration` and attribute `Interaction = "Skin"`.
    - Only contributors may skin it, each once, and only with Hunter level ≥ `Skinnable.Level`; otherwise a Message.
    - The item goes through Inventory, Hunter XP through `ProfessionService:AddXP`, then `GameEvents "Skin"` and `Notify("Loot")`.
    - Move the wolf pelt drop: remove `part_wolf_pelt` from the wolf loot table, since skinning gives it now.
- **CombatService**: `DamagePlayer` accepts `opts.Slow` and forwards it to `CharacterService:ApplySlow`. The Mark bonus also applies to Burn ticks: pass the multiplied Damage.
- **Projectiles**: Piercing fix. After a pierce hit, a projectile with `Pierce > 0` continues flat (Y = 0, renormalized) so it can hit the next short monster in line.
- **GameEvents**: `GatheringService` fires `Gather(itemId, count)`. `ForgeService` fires `Craft(outputItemId)` and `Enhance(itemId, newLevel)`.

## Session C: client
- **InteractionController** handles the `Interaction` values `Npc` (open the quest dialog and send `TalkTo`), `QuestBoard` (daily quests panel) and `Waystone` (travel panel). Skin is server-only.
- **New UI**:
  - **QuestDialog**: NPC name and role. Lists the quests this NPC offers that the player can take (data plus profile: level, requires, school, not done), with Accept. Lists the quests that turn in here and are ready, with Complete. Lists active quests from this NPC with their progress text.
  - **QuestLog** (key `J`, plus a menu button): active quests with objectives and progress, Abandon (not for Main), and completed count.
  - **QuestTracker** on the HUD: up to 3 active quests with their objectives. Hidden while a menu is open, compact on touch.
  - **TravelPanel**: active Waystones, Travel button, cast bar.
  - **DailyBoard**: today's 3 daily quests, accept and progress.
  - **LoginReward popup**: the day N of 7 track, with today's reward highlighted.
  - **XP boost timer**: an icon and mm:ss on the HUD while `XPBoostUntil` is in the future.
- **NPC markers**: above NPC-tagged parts show the name and role (BillboardGui), plus a gold `!` when a quest is available, a `?` when one is ready to turn in, and a grey `?` when one is in progress.
- **Effects**:
  - `TelegraphLine` (red rectangle on the ground), monster `Projectile` Kind `Web`, a "Slowed" chip on the HUD.
  - The client applies the player slow: WalkSpeed × (1 − SlowAmount) while `SlowUntil` is in the future, combined with the Bow AimSpeed and Smoke as before.
- **Toasts**: `Quest` events ("Quest accepted: …", "Quest complete: …", progress "Wolves 3/5") and `LoginReward`.

## Studio (map)
- **School halls**: 4 buildings in town, in a "school quarter" near the plaza. Each is distinct and walk-in.
  - Names: Hall of the Shield (Sword), Hall of Shadows (Daggers), Hall of the Hunt (Bow), Hall of the Arcane (Staff).
  - A crest placeholder over each entrance: a flat panel with the school colour. The real crest comes in the models phase.
  - Inside: a trainer NPC placeholder (tag `NPC`, `NpcId = trainer_*`), a `WeaponRack` of that school, and seats.
- **NPC placeholders**: simple humanoid-shaped part groups with a tagged root part, one for each other NPC in `Data/Npcs`, at its Zone.
- **QuestBoard**: on the plaza, a part tagged `QuestBoard`.
- **Waystones**: tagged `Waystone` with `WaystoneId`. `ws_town` on the plaza edge, `ws_forest` at the forest-edge sign, `ws_cave` at the Iron Cave entrance. Use a stone pillar with a glowing rune.
- **QuestArea parts**: invisible, CanCollide, CanQuery and CanTouch all false, tagged `QuestArea` with `AreaId`, for each area id in the quest list.
- **Monster spawns**:
  - `thornback_boar`: 2–3 markers deeper in the forest.
  - `cave_spider`: 2 markers in the tunnel or chamber, away from the ore and crystal nodes.
  - `meadow_rabbit`: 2 markers in the meadow.
  - Keep wolf markers with Count 3; packs are automatic.
- **Hunter camp** at the forest edge for Kael (tent and fire), and **Greta's mining camp** at the cave entrance.

---

# Models phase (slice 5a): 3D models for weapons and monsters

The assets are already in the place (Claude made them; Higgsfield Rodin GLB, then Open Cloud, then Studio). Asset ids are in `docs/ASSETS.md`.
They live in **`ServerStorage.Assets`**. This folder is not managed by the loader or Rojo: never delete or rebuild it from code. Clone only.

## Asset conventions (frozen)
Every asset is a `Model` holding one `MeshPart` named `Mesh`, with a `SurfaceAppearance` (ColorMap and NormalMap).
- The mesh is Anchored, with CanCollide, CanTouch and CanQuery off and Massless on.
- Sizes are final. Do not rescale, except for monster level scaling.
- `Model.WorldPivot` is the attach point. Always place with `model:PivotTo(...)`.

**`Assets.Weapons`**
- **`<School>_<n>`**: School is `Sword`, `Daggers`, `Bow` or `Staff`, and n is 0, 1 or 2. Use `n = clamp(Tier, 0, 2)`: higher tiers use model 2 until their models exist.
  - The pivot is the **grip point**.
  - Pivot +Y points along the blade or shaft toward the tip.
  - Pivot +Z is the wide axis of a blade or guard. For a bow it is the side with the string and limb tips, which faces the archer.
  - So it matches the placeholder convention exactly: `base = hand.CFrame * CFrame.new(gripPosition) * CFrame.Angles(-math.pi/2, 0, 0)`, then `model:PivotTo(base)`.
  - For Bow, use the old bow base: upright in the left hand, with limbs toward the archer.
- **`Shield_<n>`** (n = clamp(Tier of the Sword, 0, 2)):
  - The pivot is the **centre of the back face**.
  - Pivot LookVector (-Z) is the outward front face, and +Y is the shield's up.
  - Place it on the outside of the left forearm, like the old plate: the back face touches the arm surface (+ `SHIELD.Gap`), the front faces away from the arm (-X of the arm), and the shield's up runs along the arm.
- Lengths in studs:

  | Type | Tier 0 / 1 / 2 |
  |---|---|
  | Sword | 4.2 / 4.4 / 4.7 |
  | Daggers | 2.0 / 2.1 / 2.2 (the same model in each hand) |
  | Bow | 4.4 / 4.6 / 4.8 |
  | Staff | 5.5 / 5.8 / 6.2 |
  | Shield height | 2.2 / 2.5 / 2.7 |

**`Assets.Monsters`**
- **`<monsterId>`**: forest_slime, wild_wolf, thornback_boar, cave_spider, meadow_rabbit. Also **`<monsterId>_veteran`** for wild_wolf, thornback_boar and cave_spider.
  - The pivot is the **bottom centre**.
  - Pivot LookVector (-Z) is where the face points.
  - Each mesh is already scaled to fit inside that monster's `Look.Size` box at scale 1.0.
- `training_dummy` has no model and keeps its placeholder.

## Session A: CharacterService weapon looks
- `buildWeapons` clones the asset for the Primary's school and tier and places it with the conventions above.
  - Unanchor the mesh and attach it with a `WeldConstraint` to the hand (or forearm for the shield).
  - Keep the `PlaceholderWeapon` attribute on the clone, so the existing cleanup still removes it.
  - Keep `addEnhanceLight` on the mesh (`Enhance > 0`). The Staff keeps its tip `PointLight` at the top end of the shaft.
- **Fallback**: if an asset is missing, build the existing placeholder parts. Keep that code, and keep `LOOKS` for colours.
- Daggers: one clone per hand.
- Masses: Massless is already on, so movement does not change.

## Session B: MonsterService models and size by level
- `buildModel` keeps the invisible `HumanoidRootPart` hitbox part, exactly as now: size `Look.Size`, Transparency 1, CanQuery true. All combat code keeps using it.
  - Drop the placeholder eyes only when a model is used.
  - Add the visual clone (`Assets.Monsters[id]`) as a child Model named `Visual`.
  - Its pivot sits at the root's bottom centre: `root.CFrame * CFrame.new(0, -root.Size.Y/2, 0)`. Keep it anchored, moved by `Model:PivotTo` of the monster model as now.
  - If there is no asset, keep the current coloured placeholder.
- **Size by level** in `activate`. Pooled monsters are reused at a new level, so set it every time:
  - `scale = 1 + Balance.MonsterScale.MaxBonus * (level - min) / (max - min)`. Use 1 when min == max.
  - Resize the root to `Look.Size * scale` and update `rec.HalfHeight`, so ground placement, hit range and anything else that uses it stays right.
  - Scale the visual so it matches: `Visual:ScaleTo(scale)`, which scales around the pivot, so the feet stay on the ground.
  - Set the model attribute `Scale`.
- **Veteran**: when `Balance.MonsterScale.VeteranAtTopLevel` is on, `level == max`, `max > min` and `Assets.Monsters[id .. "_veteran"]` exists, use that visual instead.
  - Swap the visual on activate only when it changes.
  - Set the model attribute `Veteran = true`, otherwise false.
  - Stats do not change: veteran is purely visual and is the top level anyway.
- Carcasses: if a visual exists, the carcass may reuse a clone of it lying on its side (rotated 90° around Z, darkened via the mesh Color or a Highlight) instead of a block part. This is optional; if it is risky, keep the block.
- The wolf/boar/spider attack wind-ups and charge keep working on the root. Do not move the visual separately.
