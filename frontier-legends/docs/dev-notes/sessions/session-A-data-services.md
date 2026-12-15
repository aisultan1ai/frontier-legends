# Session A — data / economy / inventory / character services (done)

## Slice 5a: weapon models (2026-12-15)
File: CharacterService only. buildWeapons clones ServerStorage.Assets.Weapons["<School>_<min(Tier,2)>"] (and
"Shield_<n>" with the sword's tier), PivotTo(anchor.CFrame * base), WeldConstraint per part, unanchored. Clone names:
WeaponSword, WeaponShield, WeaponDaggerRight/Left, WeaponBow, WeaponStaff; all carry PlaceholderWeapon = true.
Bases (bladeBase/bowBase/staffBase/shieldBase) are shared with the placeholder builders. The Staff uses its OLD upright
placeholder base (not the forward blade base); its tip light sits on an Attachment "Tip" at the mesh top along pivot +Y.
Missing asset -> one warn per name, then placeholder parts for that piece.

## Slice 4 additions (2026-12-15)
Files: PlayerDataService (v3), CharacterService, MasteryService, WaystoneService (new), LoginRewardService (new).
- Profile v3: Quests / Waystones / ActiveEffects / Login exactly as CONTRACTS "Profile schema v3". MIGRATIONS[2] only
  fills missing or wrongly typed fields; Waystones.Active.ws_town is always forced true. `ActiveEffects.XPBoost` is
  FRACTIONAL seconds (drained by real elapsed time) — use the `XPBoostUntil` attribute for the HUD, not the profile.
- WaystoneService (for C and E):
  - Attune on ENTERING ActivateDistance (surface distance, polled every 0.5 s). Entering any Waystone's radius also sets
    `Last` (checkpoint). First attune: Message "Waystone attuned: <Name>" + SaveNow. Triggering the prompt also attunes.
  - Prompt name `WaystonePrompt`, ActionText "Travel", ObjectText = Waystone Name, attributes Interaction="Waystone",
    WaystoneId. The server does nothing else on trigger; the client opens TravelPanel.
  - Travel(id): refusals are Messages ("You haven't attuned that Waystone yet.", "Stand next to a Waystone to travel."
    (Interact.Distance + 4 from any stone's surface), "You are already at that Waystone.", "You can't travel in combat.").
    No Notify when the cast starts: the client runs its own cast bar for Balance.Waystone.TravelCastTime. Cancel =
    Message "Travel cancelled." (damage, death, moving > 3 studs, or IsInCombat at the end). Success: PivotTo,
    Replicate("Waystones"), GameEvents "Travel" (fires only on success, not for attuning).
  - Landing spot: optional Attachment "Arrival" under the Waystone part (Studio), else 5 studs in front of the stone
    (part LookVector, flattened) on the raycast ground, facing away.
  - GetRespawnCFrame(player) -> landing spot of Last, nil if that stone is not on the map.
- CharacterService: every spawn (first spawn of a session too) PivotTo's to GetRespawnCFrame after LoadCharacter.
  UseItem: Heal unchanged; XPBoost refused at the cap ("already at its maximum"), else +seconds capped, attribute
  XPBoostUntil (server time, 0 = none), Replicate("ActiveEffects"), SaveNow, Message "XP boost active: N min left.".
  Boost end: Message "Your XP boost has worn off." + Replicate. GameEvents "UseItem"(itemId) only on a successful use.
  ApplySlow(player, amount 0..1, duration): attributes SlowAmount / SlowUntil (server time); a weaker slow is ignored
  while a stronger one runs; an equal one extends; a stronger one replaces. Both reset to 0 on each new character.
- XP boost multiplies CharacterService:AddXP and MasteryService:AddXP (Quest XP rewards included). Professions are not boosted.
- LoginRewardService: on Loaded. Notify("LoginReward", { Day, Reward = copy of Balance.LoginRewards[Day] }) is sent
  2 s after granting (client UI ready). Items that don't fit are dropped with Message "Your inventory is full: some
  login rewards could not be added." Gems -> Profile.Gems + Replicate("Gems"). Replicates "Login", SaveNow.

## Slice 3 additions (2026-12-15)
Files: MasteryService (new), CharacterService, MonsterService (A owns it this slice).
- MasteryService: GetLevel 0 when not loaded/unknown school. AddXP keeps FRACTIONAL XP (damage * 0.1 adds up), so
  `Mastery[school].XP` can be e.g. 12.4 — floor it in the UI. One Notify("MasteryUp") per level gained; `Unlocked` =
  skill/passive Name whose Mastery == that level, else nil.
- MonsterService for session B:
  - ApplyStatus(model, kind, params) returns boolean (applied). Burn: params.Damage required (per tick), Duration/Tick
    default to Balance.Status.BurnDuration/BurnTick; first tick one Tick after applying; re-applying keeps the stronger
    Damage, extends the end, does not reset the tick timer. Slow/Mark: a weaker one never replaces a stronger active one.
    Stun: Duration defaults to Balance.Status.SkillStunDefault; a shorter stun never shortens a longer one.
  - Burn ticks: Effect("Hit", { Position, Amount, Crit=false, AttackerId, Burn=true }) then ApplyDamage(model, Damage, Source).
    Mark is NOT applied to burn ticks (B applies GetDamageTakenMultiplier when computing Burn Damage if wanted).
  - ApplyDamage opts: { Stagger, Stun = seconds } (longer wins); other keys (BreaksBlock) are ignored.
  - GetMonstersInRadius counts a monster when center distance <= radius + body half-size (max(Size.X, Size.Z)/2).
  - Taunt: ignored by a monster returning from beyond its leash; a leash return clears the taunt. During a stun or a
    wind-up, the monster finishes it, then chases the taunter.
  - DropAggro sends affected monsters home (State Return), cancelling their wind-up; at home they reset to full health
    (existing leash behaviour).
  - Monster strike calls DamagePlayer(player, damage, sourcePosition, { Source = model }); the loop stops if the monster
    dies mid-strike (counter kill).
  - *Until attributes: BurnUntil, SlowUntil, StunUntil (also from stagger/parry stuns), MarkUntil = GetServerTimeNow()
    at the end; cleared (nil) on death/respawn. Not cleared when an effect expires: compare with server time.
- CharacterService: placeholder models carry attribute `PlaceholderWeapon = true`; names PlaceholderSword /
  PlaceholderShield / PlaceholderDaggers (both blades) / PlaceholderBow (left hand) / PlaceholderStaff (Tip = neon Ball
  with a PointLight). WeaponRack prompt: "Take <starter name>", ObjectText = school Name, HoldDuration 0,
  MaxActivationDistance Interact.Distance, attributes Interaction="WeaponRack", School. Server checks: alive, within
  Interact.Distance + 4 of the rack surface, out of combat, no duplicate (any item with that starter Id). New starter goes
  to Secondary only if Secondary is empty. Message "Training Daggers added to your inventory." / "You already have ...".

## Slice 2 additions (2026-12-15)
Files: PlayerDataService, InventoryService, CharacterService (changed); ProfessionService, ShopService (new).
- Schema v2: migration 1->2 adds Professions {Miner, Blacksmith, Hunter} = {Level 1, XP 0}; nothing else is touched.
  DataStore name stays "PlayerData_v1" (store name, not schema). New profiles: Capacity = Balance.Inventory.Capacity.
- SaveNow is now throttled per key: writes at least 6 s apart (DataStore per-key write limit), merged. Safe to call after
  every forge/shop transaction. Leave/shutdown release is never delayed.
- InventoryService: RemoveItem, CountStack, FreeSlots, SetItemField, Consume — all synchronous.
  EXTRA: `InventoryService.ItemChanged: Signal(player, guid, key)` fires after SetItemField. CharacterService listens and
  calls RefreshGear if the item is equipped, so ForgeService's own RefreshGear call is harmless but optional.
- ProfessionService:GetLevel returns 0 (not 1) when the profile isn't loaded or the profession is unknown (checks fail).
  Level-up Notify("Message", { Text = "Blacksmith level 3" }) — one message with the final level if several levels at once.
- CharacterService:RefreshGear(player): rebuilds welds (look by Primary Tier; PointLight on the blade if Enhance > 0) and
  re-applies stats keeping the health ratio. Never yields.
  SwapWeapon calls CombatService:SetBusy(player, Balance.WeaponSwap.Duration) only if that method exists, then swaps after
  the duration. Equip/Unequip are refused while a swap is in progress.
  UseItem: refuses at full health (no potion consumed). EXTRA player attribute `HealReadyAt` = workspace:GetServerTimeNow()
  when the shared healing cooldown ends (for the HUD potion slot).
- ShopService: proximity = distance from the HumanoidRootPart to the Shop part's SURFACE <= Interact.Distance + 4
  (4 = the client's close margin). Prompt: ActionText "Trade", HoldDuration 0, MaxActivationDistance Interact.Distance,
  RequiresLineOfSight false, attributes Interaction="Shop", ShopId. Tagged Models use PrimaryPart / first BasePart.
  SellStack refuses items whose SellPrice(Value) is 0 (e.g. part_slime_gel Value 2 -> floor(0.4) = 0) with a Message.

Files: src/server/Services/{PlayerDataService,EconomyService,InventoryService,CharacterService}.luau

## Behaviour other sessions may rely on
- PlayerDataService sends `Snapshot` BEFORE firing `Loaded`, so Deltas from Loaded handlers (starter sword, repairs) arrive after the Snapshot.
  Client still gets a Snapshot on `RequestSnapshot` once loaded (ignored if not loaded yet; the automatic one follows).
- `Loaded` may fire before a later service's Start connects (Studio offline load is near-instant). CharacterService covers this with
  `GetLoadedPlayers()`; B should do the same if it listens to `Loaded`.
- EconomyService: AddGold rounds DOWN (0 after rounding -> returns true, no change); SpendGold rounds UP. Negative/NaN -> false.
- InventoryService: AddStack rejects ids not in `Shared.Data.Items` (warns). CreateItem accepts only `Weapons.Items` ids for now.
  `fields` may override Quality/Enhance/EnhanceFails/Bound (unknown Quality -> "Standard"). GetItem returns the LIVE table: read only.
- CharacterService:
  - Placeholder weapons: `character.PlaceholderSword` (Model: Grip, Guard, Blade) and `character.PlaceholderShield` (Model: Plate, Boss).
    All parts CanCollide/CanQuery/CanTouch false, Massless, welded with `Weld`.
  - `CharacterReady` fires after the character is in Workspace, stats applied, weapons welded.
  - Spawn/level-up set player attributes `MaxStamina/Stamina/MaxMana/Mana` to full; AllocateStat/Respec keep the current ratio.
  - Rejections are sent as `Notify("Message", { Text })`.
  - GetWeapon returns `nil, nil` when no valid Primary.

## Constants not in Balance (proposed for the coordinator)
LOCK_EXPIRY 1800 s, LOAD_ATTEMPTS 6, LOAD_RETRY_DELAY 5 s, RELEASE_ATTEMPTS 3, RELEASE_RETRY_DELAY 2 s,
Inventory Capacity 60, LevelUp effect radius 150 studs.
