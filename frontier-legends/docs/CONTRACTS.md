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
  items via InventoryService; sends `Notify("Loot", { Gold = n, Items = { { Id, Count } }, Position? })` (Position: where the monster died, kills only; 2026-12-23).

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

- `MonsterSpawn` — BasePart, attributes `MonsterId` (string), `Count`, `Radius`, `RespawnTime`. Optional `LevelMin` / `LevelMax` (numbers, clamped to the monster's Level range) override the level range for this spawn. In a Zone server with `Balance.Monster.Population.From`+ players, markers with `Count` >= 2 (not Boss, Elite or MoveSpeed 0) get extra monsters (+`PerStep` per `Step` players, at most `MaxBonus`); extras retire at their next respawn when players leave. Studio: workspace attribute `DevPopulationPlayers` fakes the player count.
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
- **Sprint** (A server, C client): the client sends `Sprint(on)`, its intent. The effective state is intent on, alive, not rooted and not suppressed.
  - The server writes WalkSpeed = `Balance.Sprint.Speed`, or the base, and sets the player attribute `Sprinting`. The client applies slows, Bow charge and Smoke on top. Death and respawn clear the intent.
  - `:SuppressSprint(player, seconds)`: a timed call keeps the later end; `math.huge` holds; `<= 0` releases the hold and any timer. B calls it for accepted attacks, casts, block (hold) and Bow aim (`AimStart`/`AimEnd`).
  - `:IsSprinting(player)`.
  - `:MarkTeleport(player)`: call after any server PivotTo of a player character, so the speed check skips that window.
  - Speed check: log and flag only (player attribute `SpeedFlags`); no snap-back.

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
  - So it matches the placeholder convention: the starting frame is `base = hand.CFrame * CFrame.new(gripPosition) * CFrame.Angles(-math.pi/2, 0, 0)`, then `model:PivotTo(base)`.
  - For Bow, use the old bow base: in the left hand, with limbs toward the archer.
  - Carry poses (slice 5b, CharacterService constants): blades are raised (`SWORD.Raise` 40°, `DAGGER.Raise` 30°), turned 30° outward and laid flat across the fist (`BLADE_POSE`); the bow is tilted 50° top-forward (`BOW.CarryTilt`); the staff head is turned 90° to face the camera behind (`STAFF.Turn`).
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

---

# Slice 5b: owner playtest fixes (2026-12-15)

- **Client bootstrap order:** StateController, InputController, EffectsController, **MonsterAnimator**, CombatController, InteractionController, UIController, **FirstPersonController**.
- **MonsterAnimator** (new, client): procedural gait for the static monster meshes. Within 150 studs of the camera it overrides the `Visual` pivot each RenderStepped from the root's CFrame plus a gait offset. The server still moves the whole model with `PivotTo`.
- **FirstPersonController** (new, client): in first person it keeps the weapons and arms visible and moves the 3D weapon models locally to the bottom of the screen. CharacterService tags each weapon clone with `WeaponKind`, `WeaponHand`, `WeaponAnchor` and `WeaponPivot` for it.
- **Carcass:** the block part carries the attribute `CarcassModel` (true when the model corpse `Corpse` is used).
- **UI scale:** `Theme.computeScale` (PC: viewport against `Theme.DesktopSize` 1060x540; phones: fit `Theme.DesignSize`), clamped 0.6-1.4; `Theme.Layout` holds the HUD sizes; `Theme.placeWindow` keeps panels clear of the card.

## Slice 5c: Elemental weapon tier (2026-12-15)
Step 4 of the GDD 6.2 weapon ladder. The owner's ladder (Starter, Iron, Royal, Elemental...) takes the 7.1 "Guardian T2+" slot numbers. Data lives in `src/shared` (coordinator):
- `Weapons.Items`: 8 tier-3 weapons, `wpn_<school>_frost` / `wpn_<school>_inferno`. Each has BaseDamage 42, Value 2500, Rarity Epic, and the same stats as its pair.
  - New optional field `Asset` names the 3D model (e.g. "Sword_3_Frost"). Sword weapons also get `ShieldAsset` (e.g. "Shield_3_Frost").
- `Items.blueprint_elemental` (Materials, Epic, Value 200). One blueprint is spent per Elemental craft as a normal recipe input.
- `Recipes.Craft.craft_<school>_<frost|inferno>`: Blacksmith 15, XP 250. Frost and Inferno of one school cost the same; the player picks the look by picking the recipe. Added to `CraftOrder`.
- `Balance.ElementalBlueprint = { Item, VeteranChance = 0.04, PityKills = 40 }`.

Owners:
- **A (CharacterService).** Use `def.Asset` / `def.ShieldAsset` as the asset name when the template exists. Otherwise fall back to `School_<min(Tier, 2)>` / `Shield_<min(Tier, 2)>`, then to the placeholder parts.
- **B (LootService, MonsterService).** A veteran kill rolls the blueprint at `VeteranChance`, with bad-luck protection:
  - the counter is per player, kept in the profile at `Counters.ElementalPity`, and created lazily;
  - after `PityKills` veteran kills without a blueprint, the next veteran kill drops it;
  - any blueprint drop resets the counter;
  - non-veterans never drop it.
  - API: `LootService:Roll(player, monsterId, level, opts?)`. `opts.Veteran = true` turns the roll on; MonsterService passes it from the model's `Veteran` attribute.
- **G (assets, later).** 8 weapon models plus 2 shields: `Sword_3_Frost`, `Sword_3_Inferno`, `Daggers_3_*`, `Bow_3_*`, `Staff_3_*`, `Shield_3_Frost`, `Shield_3_Inferno`. Same conventions as tiers 0-2.

# Slice 6: Ancient Ruins dungeon and party (approved by the owner 2026-12-15)

The full design is `docs/dev-notes/sessions/I-dungeon.md` (sections 1 to 8). It is the contract for this slice; the
owner's answers below override it where they differ.

**Owner's answers (section 9 of the design):**
1. Entry gate: level 12 only (`Balance.Dungeon.MinLevel`). The guide quest joins later, with main quests 7 to 12.
2. Party: same-server invites only. Cross-server invites are deferred.
3. Boss room: open. Dead players can run back in.
4. Time limit: 40 minutes (`Balance.Dungeon.TimeLimit`), and no chest on time-out.
5. Chest:
   - XP potion 25 %;
   - Elemental blueprint 15 %, guaranteed on the 7th full chest;
   - `artifact_ancient_core` does not drop yet: remove that row.
6. Assets in the dungeon place: copy `ServerStorage.Assets` by hand once. Packages come later.
7. Rejoining a run after a disconnect: not in the MVP.

**Shared data (coordinator, landed):**
- `Data/Places` (new): `Places.Current()` returns "Hub" or "Dungeon"; `Places.ForDungeon(id)`. In Studio only, the workspace attribute `DevPlaceMode` overrides it.
- `Data/Dungeons` (new): `ancient_ruins` with the halls, boss and chest.
- `Data/Monsters`: `ruin_skeleton` and `ruin_warden`, and the header doc for the new fields `Guard`, `Boss`, `Brain` and `FixedHealth`.
- `Data/Waystones`: `ws_ruins` (Order 4).
- `Balance.Party`, `Balance.Dungeon` and `Balance.Data` (the lock wait across teleports).
- `Net/Definitions`:
  - ToServer: `PartyInvite`, `PartyRespond`, `PartyLeave`, `PartyKick`, `PartyPromote`, `DungeonStart`, `DungeonCancel`, `DungeonLeave`;
  - ToClient: `PartyState`, `PartyInvited`, `DungeonState`.
  - The payloads (`PartyView`, `DungeonView`) are as in I-dungeon.md section 1.2.
- `PlaceConfig` picks the service list by mode:
  - Hub adds `PartyService` and `TravelService`;
  - Dungeon runs the core services plus `QuestService`, `TravelService` and `DungeonService`.
  - These three are skipped with a warning until their modules exist.
- `ClientBootstrap` loads `PartyController` once it exists, placed after `InteractionController`.

**Owners:**

| Who | Work |
|---|---|
| I | **Server:** `PartyService`, `TravelService`, `DungeonService`.<br>**Client:** `PartyController`, `PartyPanel`, `DungeonHud`, `PartyFrames`.<br>Also the server loot tables for the dungeon: `ruin_skeleton`, `chest_ruins_full` and `chest_ruins_reduced` in `server-data/LootTables` (B reviews them). |
| A | **PlayerDataService:**<br>- `SaveAsync(player) -> boolean` (waits for the save to finish);<br>- a teleport-aware lock wait (`Balance.Data`);<br>- profile v4: `Dungeon.ancient_ruins = { LastFullDay, Clears, BestTime }`, with `Counters.RuinsBlueprintPity` created lazily.<br>**CharacterService:** the respawn provider is `DungeonService or WaystoneService`. |
| B | **MonsterService:**<br>- `Died` signal;<br>- `:Spawn(id, cframe, opts)`, `:Despawn`, `:Reset`;<br>- the `Guard`, `Boss`, `FixedHealth` and `Brain` fields;<br>- the `GuardBlock` effect.<br>**Brain:** `Systems/Brains/RuinWarden`, with helpers reusable by the Forest Guardian.<br>**LootService:** `RollTable(player, tableId)`.<br>**Loot table:** remove the wolf's placeholder `stone_enhance_1` row. |
| C | **Menu wiring:**<br>- the `Party` menu (key P plus a menu button);<br>- `INTERACTION_MENUS.DungeonEntrance = "Party"`;<br>- a mount hook for DungeonHud and PartyFrames. |
| E | Confirm that QuestService runs without the map in the dungeon place. (`DungeonClear(dungeonId)` is already added to the GameEvents kinds by the coordinator.) |
| H | After the Training Ground and Meadow pass:<br>- **Greenhaven:** the Ruins entrance with `ws_ruins` and the `DungeonEntrance` part;<br>- **Dungeon place (82154494921947):** 3 halls, the antechamber and the arena, with the tags in section 4.1. Blockout first. |
| G | Monster models `ruin_skeleton` and `ruin_warden`, and the chest, after H's environment models. |

## Slice 7: Forest Guardian and "Сердце леса" (owner approved 2026-12-15)
Designs: B-combat-monsters-loot.md "Forest Guardian design" and E-quests.md "Сердце леса design". The map is
H-environment.md, "Final as-built layout" (coordinator, 2026-12-15). It replaces "Update after E's reply".
- **Final coordinates:**
  - Heartwood grove (315, -150);
  - glade (200, 2, -346), floor r58, gate across its 28-wide north opening;
  - golem hollow (80, -340);
  - thornling spawns (305, -212) and (318, -243);
  - wards N (200, -90), E (265, -175), S (122, -276).

**Owner answers:**
1. Everyone on the server may fight and loot. Loot is personal and follows the contribution rules.
2. The first awakening comes 5 min after the first `heart_planting` turn-in on a server, then every 45 min.
3. Health is 30 000 x participants at engage (min 2, max 10). **During phase 1 it is topped up** for joiners, keeping
   the health fraction (`Health.TopUpInPhase1`). B proposed a fixed value; the owner picked the top-up.
4. Guardian Bark has no use yet and stockpiles for the next tier. The Sprout pet waits until pets exist.
5. Ancient Core does not drop until it has a use.
6. Full loot once per UTC day, reduced after.
7. No Waystone at the glade.
8. One shared root gate (`GuardianGate`) for everyone.
- From the chain review: the trigger is level 15 or higher **and** the Ruins cleared once. Quest text stays in shared
  data; only the reveal rules are in server-data `HiddenQuests`. `heartbound_golem` exists alongside the L12 Moss
  Golem. Main quest 12 gets a rumour line.

**Shared data (landed by the coordinator):**
- `Data/WorldBosses.forest_guardian`.
- `Data/Monsters`: `forest_guardian`, `guardian_sprout`, `guardian_root`, `blight_thornling`, `heartbound_golem`,
  and the optional `Leash` field.
- `Data/Items`: `part_blighted_sap`, `part_guardian_bark`, `quest_heart_seed` (new Category "Quest", also in
  `ItemDisplay.Categories`).
- `Data/Npcs.npc_heartwood`.
- GameEvents kind `"QuestComplete" (questId)`.
- `PlaceConfig` Hub adds `WorldBossService` (OPTIONAL until it exists).

**Owners:**

| Owner | Work |
|---|---|
| B | `WorldBossService`, `Brains/ForestGuardian`, the Body helpers (LineStrike, ConeStrike, RingWave, Heal, Tether, DamageArea), MonsterService (`Died` amounts, `AddSupport`, reading `def.Leash`), CombatService (`Unblockable`, support hooks), LootTables for the Guardian, the thornling and the golem, LootService `RollPity` |
| A | `CharacterService:ApplyRoot/ClearRoot` (`RootUntil` attribute), the profile key `WorldBosses` (lazy) |
| E | 5 Hidden quests, `server-data/HiddenQuests`, QuestService reveal on Talk, `QuestComplete` at every turn-in |
| C | World boss bar, `Notify WorldBoss` banners, the effects `TelegraphCone`, `RingWave`, `SafeZone`, `Tether` and `Hit.Heal`, the Rooted state, hiding Hidden quests that aren't active, an inventory tab label for "Quest" |
| H | The forest pass, the glade, the gorge and the tags (`WorldBossSpawn`, `WorldBossArena`, `GuardianSproutPoint`, `GuardianThornWall`, `GuardianGate`), the Heartwood, the wards, and the thornling and golem spawns |
| G | The Forest Guardian model (refs first, for the owner), then the Elder tree, the fern and the Heartwood refs |

# Slice 8: Social — trade and guilds (approved by the owner 2026-12-15)

The design is `docs/dev-notes/sessions/J-social.md`. The owner approved all 18 answers as recommended, and the mock-up sheets in `concepts/23-social/`.

**Rules:**
- **Trade:** same server, inside the town SafeZone, from level 5, within 15 studs.
  - 8 slots plus Gold per side, Ready then Confirm, a 3 s lock after any change, and a version check on Confirm.
  - Bound, equipped and Quest items, and Gems, never trade.
  - The swap runs in one synchronous block, then both profiles SaveNow, with a receipt in each profile's `TradeLog`.
- **Guilds v1:**
  - founding at the Guild Registry for 2 500 Gold from level 10, with TextService-filtered unique names and tags;
  - ranks Leader, Officer and Member, at most 30 members;
  - one DataStore record per guild, changed only through UpdateAsync;
  - online status in MemoryStore, and invites and kicks across servers through MessagingService;
  - a guild chat channel on each server, with system lines from other servers;
  - `[TAG]` above heads, and 2 colours out of 12, with no emblems;
  - a 12 h rejoin cooldown, and a Leader disbands only when alone;
  - Studio uses separate `_studio` DataStores.
- **Party polish:** a party chat tab, diamonds above members, edge arrows, and the player menu (click a player).

**Shared data (coordinator, landed):**
- **`Net/Definitions`:**
  - ToServer: `TradeRequest`, `TradeRespond`, `TradeAddItem`, `TradeAddStack`, `TradeRemove`, `TradeSetGold`, `TradeReady`, `TradeConfirm`, `TradeCancel`, `GuildCreate`, `GuildInvite`, `GuildInviteName`, `GuildRespond`, `GuildLeave`, `GuildKick`, `GuildSetRank`, `GuildTransfer`, `GuildDisband`, `GuildSetMotd`, `GuildRoster`, `GuildJoinServer`, `SetSocialSetting`, `Inspect`, `SetClientSettings` (music, sfx 0..1, shake "Full"/"Reduced"/"Off", hitStop boolean; stored in profile `Settings.Client`, SchemaVersion 6);
  - ToClient: `TradeState`, `TradeRequested`, `GuildState`, `GuildInvited`, `GuildRosterList`, `GuildFeed`, `InspectResult`;
  - the payloads are as in J-social.md 4.1;
  - Notify kinds: `Trade` and `Guild` (with `Event` and `Text`).
- **`Balance`:** `Balance.Trade`, `Balance.Guild` (with `Colors` and `ColorNames`), `Balance.Social`.
- **`PlaceConfig`:** Hub adds `TradeService`, `GuildService` and `SocialChatService`. All three are OPTIONAL until they exist, and the Dungeon place doesn't run them.
- **`ClientBootstrap`:** loads `SocialController` if it exists, after `PartyController`.

| Session | Owns |
|---|---|
| J | `TradeService`, `GuildService`, `SocialChatService`; `SocialController`; `TradePanel`, `GuildPanel`, `GuildCreate`, `PlayerMenu`, `SocialMarkers`, `GuildBoard`. API: `TradeService:IsTrading/IsSettling/Busy(p)`, `PlayerMenu.actionsFor(userId)`. |
| A | Profile v5 (`MIGRATIONS[4]`): `Guild = { Id = "", JoinedAt = 0, LeftAt = 0 }`, `TradeLog = {}`, `Settings.Social = { Trades, GuildInvites, PartyInvites }`. `InventoryService:TakeItem(player, guid)` and `:PutItem(player, fields)`, both synchronous, as in J-social.md 4.3. |
| I | `PartyService` honours `Settings.Social.PartyInvites`. `TravelService` refuses `DungeonStart` while `TradeService:Busy(member)`, and adds `:JoinServer(player, jobId)`. `PartyPanel`'s "Players here" rows use `PlayerMenu`. |
| C | `Menus.Guild` (key G, a 6th menu button), `Menus.Trade` (opens on `TradeState`, close = `TradeCancel`), the `GuildRegistrar` interaction and `INTERACTION_MENUS.GuildRegistrar = "GuildCreate"`, mount hooks for `PlayerMenu` (an overlay) and `SocialMarkers`, the 6-button HUD layout on PC and phones, Toasts for `Trade` and `Guild`, and no HUD collision with the chat tabs. |
| H | The Guild Quarter forecourt (x −297…−275, z 200…262), as in `concepts/23-social/guild-quarter.png`: the `GuildRegistrar` desk in front of Rhea, the `GuildBoard`, 6 `GuildBanner` stands (attribute `Slot` 1–6), paving, benches and lamps. The banner frame is two posts and a top beam. Nothing may read as a cross. |

# Slice 9: Zones behind portals (owner confirmed 2026-12-16)
Design: `docs/dev-notes/sessions/I-zones-spec.md` (decisions §8, patches §9). The reviewer consult: `docs/reviews/2026-12-world-consult.md`.

**What it is:**
- Greenhaven is the hub with 4 gates. Behind them are separate Places:
  - North → Meadow Fields (Lv 1–5, sealed until `main_first_steps`);
  - East → Whispering Forest (Lv 4–10, the Forest Guardian);
  - West → Iron Hills (Lv 7–13);
  - South → the Ancient Ruins dungeon.
- Forge, trade, login rewards and dailies stay in the hub. Each zone entrance has a camp vendor and a Waystone.
- Nothing says "coming soon": a portal to a Place with no PlaceId has no prompt.

**Shared data (session I, under the coordinator's review):**
- **`Data/Places`:**
  - Entries carry `Mode` ("Hub" | "Zone" | "Dungeon"), `Name`, `Gate`, `Levels = { min, max }`, `RequiresQuest?`, `Extra?` (extra services), and `Color`.
  - PlaceIds: Meadow Fields 139481899045341, Whispering Forest 119046862395163, Iron Hills 122570930330717.
  - API: `CurrentKey()`, `Current()`, `Get(key)`, `IsOpen(key)`, `KeyForPlaceId(id)`, `ForDungeon(id)`.
  - Studio: `workspace.DevPlaceMode = "Zone"` together with `DevZone = "<key>"`.
- **`PlaceConfig`:**
  - New mode `Zone`: CORE plus Gathering, Shop, Waystone, Quest, Party, Travel, Guild and SocialChat, with `DevSpawnsIfEmpty = false`.
  - The entry's `Extra` is appended (WhisperingForest runs `WorldBossService`).
  - The Hub keeps `WorldBossService` as a relay.
  - `config.PlaceKey` is set; in a zone `config.PlaceName` is the entry's Name.
- **`Data/Waystones`:**
  - Every entry gets `Place` (nil = Greenhaven).
  - New stones: `ws_meadow`, `ws_forest_deep`, `ws_hills_pass`.
  - `ws_ruins` moves to the hub's South gate.
- **`Data/Npcs`:** `Place` (E).
- **`Balance.Zone`:** `ChargeTime 1.5`, `Countdown 5`, `PortalRange 14`, `GatherRadius 30`, `FollowWindow 300`, `ContinueWindow 120`, `LevelWarnBelow 2`.
- **`Net/Definitions`:**
  - ToServer `ZoneTravel(placeKey, confirmed?)`, `ZoneCancel()`, `ZoneFollow(travelId)`, `ZoneContinue(accept)`, `WorldBossGo(bossId)`.
  - Notify kind `Zone` with `Event` = Confirm | Countdown | CountdownEnded | Teleporting | Failed | PartyLeft | Continue. The payloads are in I-zones-spec §9.4. Toasts ignore it; PortalPanel shows it.
- **Map tags:**
  - `ZonePortal` (attribute `Place` = a Places key; optional `TextLabel` `PortalLevels` on the gate sign). The server adds a "Travel" prompt and sets the attribute `Open`; the client sets `Sealed` locally.
  - `ZoneArrival` (attribute `From` = the source Places key, `*`, or `Tutorial`) marks where arriving players stand, facing the part's front.
- **Profile v7 (A):** `Travel = { LastZone = "" }`, written by TravelService (the zone the last session ended in, used for "Continue").
- **TeleportData v2:** `{ V = 2, Kind, From, To, TravelId?, Waystone?, Party?, Leader?, Build? }`. It holds ids only, the client can tamper with it, and `SourcePlaceId` wins over `From`.
- **MemoryStore:** `ZoneTravel` maps travelId → `{ PlaceId, JobId }` (10 min) for Follow.
- **`PartyPositions`** (ToClient, unreliable): sent every 1 s to each member of a party of 2+, with the other members' `{ UserId, Place, Position? }`.
  - Position is nil while dead; Place is always this server's key, since parties are same-server.
  - Owner: I (PartyService). Reader: C (compass), which hides party dots after 3 s without a feed.
- **MemoryStore:** sorted map `ZonePop_<placeKey>`, JobId → `{ N, Max, At }` with sortKey N, written by each zone server (TTL 90 s).
  - A solo trip into a zone joins the fullest server that still has room, keeping 2 seats spare.
  - Parties, Follow and Join are unchanged.
  - Analytics: Transfer_Started gets kind `<Kind>+Fill` when a server was matched.
- **Analytics:** `Transfer_Started`, `Transfer_Failed`, `Transfer_Arrived`, `Transfer_LeftDuringLoad`, `Transfer_BuildMismatch` (field 1 "From>To", field 2 the kind).

**APIs:**
- **`TravelService` (I):**
  - `:TeleportToPlace(player, placeKey, info?) -> (ok, reason?)`
  - `:JoinPlaceServer(player, placeKey, jobId, info?) -> (ok, reason?)` (`info.Fallback = "Public"` retries on a public server)
  - `:JoinServer(player, jobId)` (Greenhaven)
  - `:GetArrival(player)`, `:TakeSessionSpawn(player)` (first spawn only), `:GetEntranceCFrame(player)`, `:IsTeleporting(p)`, `:IsStarting(p)`
  - Every false return carries a player-facing `reason`. On a failure after the call went through, TravelService messages the player itself.
- **`WaystoneService` (A):**
  - `:GetArrivalCFrame(id)`, `:OnHopArrival(player, id)`.
  - `GetRespawnCFrame` order: TakeSessionSpawn → Last (if in this Place) → GetEntranceCFrame → ws_town → nil.
  - Waystone travel is free (no gold, item or cooldown). A trip within the same Place costs only the `TravelCastTime` cast; a cross-Place hop is the same cast, then `TeleportToPlace`, which shows its `reason` when it refuses.
- **`PartyService` (I):** `:Leave(player)`; `PartyView.StartKind` ("Dungeon" | "Zone") while Starting or Teleporting.

| Session | Owns |
|---|---|
| I | `TravelService` (portals, charge, party countdown and gather, Follow, Continue, arrivals and spawn, analytics), `PartyService` (v2 re-form, `Leave`), `PartyController` (`ZoneEvent`, Zone intents), `PortalPanel` (confirm, travel bar, Follow and Continue cards, teleport screen, gate-sign colours, local sealing), and these shared patches. |
| A | Profile v7 `Travel`; WaystoneService across Places (hops, respawn order, `GetArrivalCFrame`, `OnHopArrival`). |
| B | WorldBossService Host (WhisperingForest) and Relay (hub): MessagingService `WorldBoss` and `WorldBossGo` → `JoinPlaceServer(..., { Kind = "Join", Fallback = "Public" })`. Zone monsters (review 2026-12 hub-zones §5): `slime_king` (Meadow elite, lv 5), `ridge_goat` (Iron Hills lv 9-11, drops `part_goat_horn`), `frost_wolf` (Iron Hills lv 11-13); `ravine_stalker` (Forest Mossy Ravine lv 10-12), `blight_brute` (Forest Guardian's Reach lv 18-20); `AssetTint`, `Attack.Knockback`, and population scaling (`Balance.Monster.Population`). |
| E | Quests across Places: `Quests.Areas`, `Npcs.Place`, the Ruins quest rewritten as dungeon kills, gate wording. |
| J | Guild presence carries `P` (place key); "Join their server" goes through `JoinPlaceServer`; Trade is off in zones. |
| C | `Menus.Portal` mount; TravelPanel grouped by Place; cross-Place hints in the tracker and markers; the ReplicatedFirst arrival screen (`ZoneArt`); the HUD zone name and first-entry title; Toasts skip `Zone`. |
| H/G | The hub's 4 gates (`ZonePortal`, `PortalLevels` sign, `ZoneArrival From=<zone>` in front of each), and in each zone a `ZoneArrival From="*"`, a `ZonePortal Place="Greenhaven"` back, a camp, a vendor and 2 Waystones. |

## Plan 1.0: Posture and school synergies (2026-12-23; untested in Studio)

- Profile `Synergy` (string id, "" = none), schema v8.
- Remote `SetSynergy(id)`, answered with Notify "Synergy" `{ Id, Ok, Reason }`.
- Notify "MasteryUp" adds `Synergies`.
- Effect "PostureBreak" `{ Target, MonsterId, Boss, Position, Duration, Bonus }`.
- Effect "Hit" adds `Posture`, `Break`, `WeakPoint` and `Synergy`.
- Model attribute `Posture` (0..1); `ExposedUntil` is also set by a Posture Break.
- Player attributes `Synergy` and `DuelistUntil`.
- DamagePlayer opts `Ranged`; ApplyDamage opts `WeakPoint`.

## Plan 1.0: boss feel (2026-12-23; untested in Studio)

- Effects:
  - "BossIntro" `{ Target, MonsterId, Title, Subtitle, Duration }`; "BossDefeated" `{ Model (still copy), MonsterId, Name, Position, Duration }`; "BossEnrage" `{ Text }`.
  - "BossStance" `{ Target, MonsterId, Attack, Sound, Duration }`; "TelegraphRing" `{ Position, InnerRadius, OuterRadius, Duration, Source, Attack }`.
- Telegraph payloads from boss moves add `Source`, `Attack`, `Sound` (a SoundLibrary key) and `Weak`. Monster Specials add `Source`, `AttackKind` and `Special`.
- "GuardBlock" adds `Shield = true`.
- Model attributes `ShieldUntil`, `Enraged`; player attribute `RootStruggle` (0..1 while rooted).
- Notify "BossParticipation" `{ BossId, Qualified = true }`, once per fight.
- Remote `RootStruggle("Tap" | "Hold" | "Release")`.
- `MonsterService:GetContribution(model, player)`; Spawn opt `NoSpecial`.

## Plan 1.0: origin combat (session B, 2026-12-23; untested in Studio)

- **Action:** Net `Action("Origin", aimDir, seq)` is the 5th button. CombatService runs `Data/Origins[id].Active`.
  The origin comes from `OriginService:GetOrigin(player)`.
  - Its cooldown is separate from the skill cooldowns: Ranger and Bloodrush never cut it, and a weapon swap or death
    doesn't reset it.
  - Correction reasons: `Locked` (no origin), `Cooldown`, `Busy`, `Rooted`.
- **Active kinds:**
  - `Heal`; with `Over`, it heals over time, on the caster only.
  - `Buff`: `DamageTakenMultiplier` uses the Stance; `NoStagger` means no knockback and no guard-break stun;
    `DropAggro` uses the Smoke; `NextHits` + `BonusMultiplier` + `Duration` is Kindle.
  - `Dodge`: a free extra dodge with no stamina cost and no dodge cooldown. The client plays its normal dodge motion.
  - `Projectile`: `Range`, `Root`, `BossSlow`; projectile Kind `"Bramble"`.
  - `Dash`: `Distance`; `Multiplier = 0` means movement only. Effect "Dash" has Kind = the active's Id.
- **Effects:**
  - "OriginCast" `{ Character, Id, Kind }` on every cast.
  - "Hit" adds `Kindle = true`.
  - "Heal" adds `Character` and `Duration` for a heal over time.
  - "Buff" adds Kind `"Kindle"` and `"Veil"` `{ Character, Duration }`. "Veil" (Moonveil) draws no aura: the client fades the character on "OriginCast".
- **Player attributes:** `OriginReadyAt` (server time), `NoStaggerUntil`, `KindleHits` (nil when spent or when the buff ends), `VeilUntil` (server time, Moonveil; `SmokeUntil` is the Daggers' Smoke only).
- **MonsterService:** `ApplyStatus(model, "Root", { Duration, BossSlow })`.
  - A normal monster is stunned for Duration and gets the model attribute `RootUntil`.
  - Elites and bosses get a Slow of BossSlow instead; this deliberately bypasses the boss Slow immunity.
- **Passives:**
  - CombatService: `NightCrit` (Lighting ClockTime < 6 or >= 18) and `BurnOnHit`.
  - GatheringService:
    - `GatherSpeed` shortens the server hit interval. The client should shorten its prompt hold by the same factor,
      reading the replicated `Origin` key and Data/Origins.
    - `BonusCommonDrop` gives a chance of the yield again, Common resources only.
  - LootService: `BonusCommonDrop` gives a chance of a Common monster drop twice.
  - Not built by B: `MaxHealth` and `OutOfCombatSpeed` (CharacterService) and `PotionHealing` (potion use).

## Plan 1.0: armour, standard body and looks (session A, 2026-12-23; untested in Studio)

- **Data:**
  - `Data/Armor`: `Items`, `Slots`, `Sets`, `Order`.
  - Armour items are merged into `Weapons.Items`, with `Category = "Armor"`, a `Slot` and no `School`.
  - **Any code that means "a weapon" must check `def.School ~= nil`.**
- **Profile** (armour = schema v9; Look, Outfits and Origin = v10):
  - `Armor = { Helmet?, Chest?, Boots?, Accessory? }` (guids);
  - `Settings.Appearance = { HideArmor }`;
  - `Look = { Hair, HairColor, Face, EyeColor, Skin, Outfit, Chosen }`, `Outfits = { [outfitId] = true }`,
    `Origin = { Id, Variant, Book, Tokens, Draws, Pity = { Rare, Epic, Legendary }, Pending, Granted }` (E's design;
    OriginService owns the Origin rules);
  - replicated keys `Armor`, `Settings`, `Look`, `Outfits` (and `Origin` from OriginService).
- **Remotes:**
  - `EquipArmor(guid)`: the item's own slot, out of combat;
  - `UnequipArmor(slot)`: out of combat;
  - `SetAppearance(hideArmor)`;
  - `SetLook(look)`: all six ids known, the outfit owned, out of combat; sets `Look.Chosen = true`.
- **Standard body:** every character is loaded by CharacterService with `LoadCharacterWithHumanoidDescriptionAsync`
  from `Data/Looks.Body` plus the player's Look. The player's Roblox avatar (clothing, accessories, body parts,
  scales, animation packs) is never used. Nobody else may call `LoadCharacter`.
- **Outfits:** `CharacterService:GrantOutfit(player, outfitId) -> boolean`. The school weapon racks grant
  `Looks.SchoolOutfit[school]` on the first visit.
- **Stats:** `Formulas.ArmorStats(pieces)` is the `gear` of `DerivedStats`, with quality and +5 %/Enhance level per
  stat.
- **Equipped check:** `InventoryService:IsEquipped(player, guid)` covers the Loadout and Armor. Use it before
  removing an item.
- **Character model:**
  - each piece is a Model under the character with attribute `ArmorPiece = slot` and `ArmorId`;
  - its parts carry `ArmorBodyPart` (the R15 part they are welded to) and are Massless, CanCollide, CanQuery and
    CanTouch off;
  - the Look pieces are Models with attribute `LookPiece = "Hair" | "Outfit"` (same part rules); the face decals
    `LookFace` / `LookEyes` sit on the Head;
  - an outfit part is left out while armour covers its slot; a helmet with `Hides = { "Hair" }` hides the hair.
  - Don't destroy or reparent these from other services.
- **Armour models:** `ServerStorage.Assets.Armor["Armor_<Set>_<Slot>_<Tier>"]`. Each is a Model with one child Model
  per covered body part (named exactly like the R15 part). Its WorldPivot is that part's CFrame on the standard body,
  and its Vector3 attribute `RefSize` is that part's size there. Everyone has the standard body, so the runtime scale
  is 1; RefSize only absorbs a later retune of `Looks.Body`. A missing model falls back to the code-built stand-in.
  Hair models (`ServerStorage.Assets.Hair`) use the same format.

## Plan 1.0: origins (session A, 2026-12-23; untested in Studio)

- **Profile v10:** `Origin = { Id, Variant, Book, Tokens, Draws, Pity = { Rare, Epic, Legendary }, Pending, Granted }`,
  replicated as `Origin`. OriginService is the only writer.
- **Remotes:** `OriginDraw()`, `OriginChoose(index)`, `OriginSetVariant(variant)`.
- **Draw rules:**
  - draws happen at the obelisk, inside or within 12 studs of the `QuestArea` part with `AreaId = "area_obelisk"`;
  - the Awakening gives 3 free draws and you keep one;
  - each later draw costs 1 Fate Token. The same origin is kept automatically; a different one waits for Take new or
    Keep mine;
  - `Pending` survives a rejoin, and a new draw waits until it is answered;
  - pity forces the draw that would reach `Draw.Pity[rank]` to that rank or better;
  - colour variants unlock at `Draw.VariantAt` draws of your own origin.
- **Tokens:**
  - `OriginService:GrantToken(player, key) -> boolean` pays once per key: `level<N>`, `quest:<id>`, `login7`,
    `week:<n>` (UTC `os.time() // 604800`) or `code:<id>`;
  - at the 5-token cap the key stays unpaid. Levels, quests and login are paid later; a weekly source pays on the next
    qualifying event in the same week;
  - level, quest and login sources are checked on load, on QuestComplete and every 15 s;
  - weekly sources are `GameEvents` `"DungeonClear"`, `"WorldBossKill"`, and for now the killer's `"Kill"` of a
    world-boss monster;
  - tokens are never sold, traded or bought, directly or through a currency (GDD 21.1).
- **For combat (B):** `OriginService:GetOrigin(player) -> (id?, def?, variant)`. The passives and the Origin skill
  live in CombatService.
- **Event:** `GameEvents.Fire(player, "Origin", originId)` on every confirmed origin, at the Awakening pick and on
  Take new.
- **Dev hooks (Server):** `DevGiveTokens(player, n)`, `DevReset(player)`, and `DevSimulate(n) -> counts` (odds with
  pity).

## Plan 1.0: small games and events (Activities; session I, 2026-12-23; untested in Studio)
Design: docs/dev-notes/sessions/I-activities.md.
- **Data:** `ZoneEvents.ActivitySettings` (incl. `ChestDailyCap`, `ChestToken`) and `ZoneEvents.Activities` (per id: `Place`, `Kind` = Sequence | Offering | Launcher | Slide | Defend | Beacon | Escort | Chest, `Name`, Kind fields, `Daily`, `Reward = { Table?, XP?, Gold? }`, texts `HintText`, `DoneText`, ...). Loot tables `act_*` and `chest_*`.
- **Map:** `workspace.Map.Games.<GameId>`: a part `Root` tagged `MiniGame` with `GameId` and `Radius`, plus named marker parts outside any Model (Stone_n / Frog_n / Note_n, Chest(_n), Water, Spring_n with Size and optional Power, Top, Path_n, Bottom, Door, WolfFrom_n, Fire, Horn, Start_n, Goal). The server writes `Role` and `Index` on the points. A game with missing points is off and has no prompt.
- **Net:** no new remotes. The server handles ProximityPrompts (attributes `Interaction = "Activity"`, `ActivityId`) and checks the distance. Notify kind `Activity` carries `{ Event = Note | Wrong | Solved | Song | Blessed | Slide | Beacon | Defend | Escort | Opened, Id, ... }`; Toasts ignore it.
- **Attributes (replicated):** player `ActivityDay`, `ActivityDone` ("id,id"), `ActivityBless` (id or ""), `ActivityChests` ("m3,f12"). Root `ActivityOn`; Defend `State`, `EndsAt`, `Integrity`, `IntegrityMax`; Beacon `LitUntil`; Escort `State`, `LambUser`. Points get `Role`, `Index`, chests `ChestKey`; pads get `Offset`.
- **Profile:** four `Counters` keys holding one UTC day only (no schema change): `ActDay`, `ActDone`, `ActBless` (one XP blessing a day across every Offering), `ActChests`.
- **GameEvents:** `"Activity"` (activityId) on every game reward; `"Chest"` (activityId) on every chest opened.
- **Hooks:** `CharacterService:AddXPBoost(player, seconds, source) -> boolean` (A). `CharacterService:MarkTeleport` (during a slide). `MonsterService:Spawn`, `Despawn`, `Died` and `GetMonstersInRadius` (B, existing).
- **Owners:** I owns `ActivityService` and `ActivityController`. H and K own the map markers. C owns the SoundLibrary entries `NoteStone`, `NoteFrog`, `Splash`, `FireLight` and `Horn`.

## Plan 1.0: the first mount (session I, 2026-12-23; untested in Studio)
Design: docs/dev-notes/sessions/I-mount.md. The Woolhorn (approved).
- **Data:** `Data/Mounts` (tuning, `Kinds`, `Default`, `UnlockQuest = "q_first_mount"`, `Places`, `NoMountTag`, `NoMountFolder`).
- **Net:** `MountToggle(on: boolean)` ToServer. Notify kind `Mount` carries `{ Event = "Calling", Time }` and `{ Event = "Granted", Kind }`; Toasts ignore it.
- **Server:** `MountService` (Hub and Zone, optional; never in the Dungeon). `IsMounted(player)`, `Dismount(player, text?)`, `DevGrant(player)`. Ownership is in profile `Counters.Mount = kindId` (lazy). It is granted on GameEvents `QuestComplete` for `UnlockQuest`, or on load if that quest is already done.
- **Attributes:** player `MountOwned` (kind id), `MountReady` (the button may show), `Mounted` (kind id); character `Mounted` (kind id). The mount model is the character's child `Mount` (attributes `Rig = "mount"`, `MountKind`), welded to the HumanoidRootPart.
- **Map:** parts tagged `NoMount`, or blocks in `workspace.Map.NoMount`, stop riding inside them. Water deeper than `MaxWade` and falls with more than `FallDismount` studs of open air dismount softly.
- **Hooks:**
  - `CharacterService:SetMountSpeed(player, speed?)` (A): the server WalkSpeed while riding, so the speed check covers it.
  - C: InputController Action `"ToggleMount"` (hold D-pad Down); MobileControls Mount button calling `MountController:Toggle()`; SprintController stands aside while Mounted; SoundLibrary `Hoof` and `MountCall`.
  - B animation: the mount gait for `Rig = "mount"`, and the rider pose while the character attribute `Mounted` is set.
- **Assets:** `ServerStorage.Assets.Mounts.<Model>`: PrimaryPart `Body`, an AnimationController with an Animator, and the attribute `SaddleHeight`. Without the model, the mount is off for players; Studio uses a block stand-in.
- **Owners:** I owns `MountService`, `MountController` and `Data/Mounts`. E owns the quest; H owns the NoMount volumes.
