# Session A — data / economy / inventory / character services (done)

> **2026-12-24, owner decision:** the custom hero body and the "Hero / Classic" choice are dropped. Everyone uses the blocky body. Skip every step below about importing the hero or `Look.Body`.

## Profile v6: Settings.Client (2026-12-16, agreed with C)
File: PlayerDataService.
- SchemaVersion 6. Template + MIGRATIONS[5]: `Settings.Client = { Music = 0.6, Sfx = 0.8, Shake = "Full", HitStop = true }`
  (Shake "Full" | "Reduced" | "Off"); only missing / wrongly typed fields; Settings.Social untouched. Rides in the Snapshot.
- Handler `SetClientSettings(music, sfx, shake, hitStop)` in Start, registered ONLY if Net/Definitions has the remote (Net.on
  asserts on an unknown name; otherwise one warn). Re-validates: volumes finite and clamped 0..1, Shake enum, HitStop
  boolean; an invalid call is ignored whole. Writes the fields into the existing Settings.Client table. No Replicate, no
  SaveNow (autosave / release persists them).
- Static check only.

## Slice 8: profile v5, TakeItem / PutItem (2026-12-15)
Files: PlayerDataService, InventoryService.
- SchemaVersion 5. Template + MIGRATIONS[4] (missing / wrongly typed fields only; an existing Settings keeps its other
  keys): `Guild = { Id = "", JoinedAt = 0, LeftAt = 0 }`, `TradeLog = {}`,
  `Settings = { Social = { Trades = true, GuildInvites = true, PartyInvites = true } }`. All three are top-level keys,
  so they ride in the Snapshot and `PlayerDataService:Replicate(player, "Guild" | "TradeLog" | "Settings")` sends a Delta.
- `InventoryService:TakeItem(player, guid) -> { [string]: any }?`: removes the item, returns a deep copy of all its fields
  except Bound (today Id, Quality, Enhance, EnhanceFails). Nil and nothing removed if missing, Bound or equipped.
- `InventoryService:PutItem(player, fields) -> string?` (new guid): copies every field, forces Bound = false, validates
  Quality / Enhance / EnhanceFails like CreateItem / SetItemField (fallback Standard / 0 + warn). Nil and nothing added if
  the Id is not in Weapons.Items or the inventory is full.
- "Equipped" now also means any Armor slot (data.Armor values), for TakeItem and RemoveItem.
- Both synchronous (no yields) and replicate Inventory. Stacks for trade keep using `Consume(player, { [id] = count })`
  (all-or-nothing take), `RemoveStack(player, id, count)`, `AddStack(player, id, count)`, `CountStack`, `FreeSlots`.
- Checked statically only (read-through, ASCII, line length); no Studio run.

## Slice 7: root, WorldBosses, Guardian pity (2026-12-15)
Files: CharacterService, PlayerDataService.
- `CharacterService:ApplyRoot(player, seconds)`: server Humanoid WalkSpeed, JumpPower and JumpHeight 0 (replicates; the
  client CombatController takes a server WalkSpeed as its new base, so slow/smoke multipliers keep it at 0) and player
  attribute `RootUntil` = server time the root ends (0 = none). A second root keeps the LATER end time (never shortens).
  Ends by itself, on `:ClearRoot(player)` (restores the saved values on the same Humanoid), on death, on respawn
  (CharacterAdded resets RootUntil to 0) and on leave. Ignored for a dead player. `:IsRooted(player) -> boolean` extra.
  Attacks/skills untouched. Dodge: B's CombatService must refuse Dodge while RootUntil > GetServerTimeNow() (nothing in
  CharacterService gates it). Movement skills (Shadow Dash, Shield Charge) also still move a rooted player: B decides.
- `WorldBosses` is LAZY (no schema bump, still v4): `PlayerDataService:GetWorldBoss(player, bossId)` returns
  `WorldBosses[bossId] = { LastFullDay, Kills, BestTime }`, created on first use, wrong types reset to 0; nil if not loaded.
- `Counters.GuardianBlueprintPity`: lazy via `GetCounters` (or LootService's own lazy create). reconcile only fills
  template keys and the migrations never touch Counters/WorldBosses, so both survive every load.

## Slice 6: SaveAsync, teleport lock wait, profile v4, respawn provider (2026-12-15)
Files: PlayerDataService, CharacterService.
- `PlayerDataService:SaveAsync(player) -> boolean`: yields. Waits for an in-flight save (autosave/SaveNow), then for
  MIN_WRITE_INTERVAL (6 s) since the last write, writes Data and refreshes the lock. True only if that write returned Ok
  (always true for a Studio in-memory profile). False: not loaded, write error, lock lost (player kicked as before), or
  released (left/shutdown) meanwhile. No retries and no timeout inside: TravelService applies Balance.Dungeon.SaveTimeout.
  Worst case about 6 s + DataStore latency. A SaveNow queued before the write is covered by it; one queued during the
  write runs right after (spaced as usual).
- `PlayerDataService:GetCounters(player) -> table?`: the profile's Counters table, created if missing (lazy pity counters
  such as ElementalPity and RuinsBlueprintPity; unset = nil -> treat as 0). Not part of the template; reconcile never
  removes it.
- Load: if `player:GetJoinData().SourcePlaceId` is set (teleport arrival), a "Locked" acquire is polled every
  Balance.Data.TeleportLockPoll (1 s) until Balance.Data.TeleportLockWait (45 s) has passed; those polls don't count as
  attempts. Errors, and every miss of a normal join, keep LOAD_ATTEMPTS 6 x 5 s. Out of time -> the same kick as before.
  Release on the old server is unchanged. Each poll is an UpdateAsync (cancelled while locked): fine for the usual 1-3 polls,
  but 4 arrivals polling for the full 45 s would exceed the per-server DataStore budget and fall into the error path.
- SchemaVersion 4. Template + MIGRATIONS[3]: `Dungeon = { ancient_ruins = { LastFullDay = 0, Clears = 0, BestTime = 0 } }`
  (LastFullDay = os.time() // 86400 of the last full chest, BestTime seconds, 0 = none). Only missing/wrongly typed fields.
- CharacterService: respawn provider = registry.DungeonService, else registry.WaystoneService (first with
  GetRespawnCFrame, picked at each spawn); nil or a nil CFrame keeps the SpawnLocation.
- Tested (Studio Edit, standalone harness with the real save/release/SaveAsync/migration/load-loop code and a mocked
  DataStore; no Play): SaveAsync ok/no profile/write interval/error/lock lost/release during wait/queued SaveNow; migration
  3->4 (keeps values, fixes wrong types, empty profile, newer schema refused); load loop (teleport Locked x3 then Ok, lock
  never freed -> gives up at the deadline, normal join counts 6 attempts, mixed Error/Locked). Not tested: real DataStore,
  real teleports, the respawn provider with a DungeonService (none exists yet).

## Shield facing fix (2026-12-15)
Files: CharacterService, FirstPersonController.
- Owner: "the shield on the arm seems reversed". Measured with EditableMesh on Shield_0..2: the boss/emblem side is mesh -Z =
  PIVOT +Z, and the pivot sits on that front face (strap side at pivot -Z). Shield_0: round boss on -Z, off-centre handle
  bar on +Z; Shield_1/2: convex toward -Z (rim curls to +Z), Shield_2 has a central ridge on -Z. CONTRACTS says front =
  pivot -Z with the pivot on the back face, so shieldBase pressed the boss onto the forearm and showed the strap outward.
- Fix (assets untouched): SHIELD.AssetFrontIsPlusZ = true -> shieldAssetFix(name) = CFrame.new(0, 0, zMin) * Angles(0, pi, 0)
  (zMin = the mesh box's lowest pivot-space Z, i.e. its depth), applied by placeAsset(..., fix). WeaponPivot stays the
  convention frame, so FirstPersonController's shield pose is right without its own flip. shieldBase also cants the front
  20 deg forward (SHIELD.ForwardCant). New Elemental shields from the same pipeline probably share the quirk: check them, or
  set AssetFrontIsPlusZ = false for convention-correct ones.
- Blocking has no arm/shield animation (CombatController only tracks `blocking`), so in third person the shield stays on the
  forearm while blocking, as before. In first person the shield now eases (BLOCK_BLEND_SPEED 12/s) to a centred guard
  pose (BLOCK_POSES) while CombatController:IsBlocking().

## XP potion refusal + weapon asset override (2026-12-15)
File: CharacterService only.
- useXPBoost refuses (potion NOT consumed) when boost > 0 and boost + potion > MaxSeconds + BOOST_FULL_MARGIN (60 s).
  Message: "Your XP boost already lasts <ceil(boost/60)> min; drink another <potion Name> once it is under
  <floor((MaxSeconds - potion)/60)> min." (900 s potion, 3600 cap -> "under 45 min"). If the potion alone is >= the cap,
  the old "Your XP boost is already at its maximum." is used. Under the threshold: unchanged (capped, at most 60 s lost).
- Weapons.Items[id].Asset / .ShieldAsset (optional strings) name the weapon / shield model. resolveAsset: override if
  ServerStorage.Assets.Weapons has it, else the clamped "<School>_<min(Tier,2)>" / "Shield_<n>" (one warn per missing
  override), else placeholder parts as before. LOOKS stays clamped at tier 2.
- placeAsset now takes `kind` explicitly (school, or "Shield"), so WeaponKind no longer depends on the asset's name.

## First person + grip pose (2026-12-15)
Files: CharacterService, NEW src/client/Controllers/FirstPersonController.luau (bootstrap ORDER: last, after UIController).
- Cause of "weapons vanish in first person": the PlayerModule TransparencyController sets LocalTransparencyModifier on every
  BasePart under the character; our weapon clones are Models, not Tools, so they faded with the body.
- FirstPersonController (BindToRenderStep "FrontierFirstPerson", Camera+1): camera-to-focus distance < 2 -> LTM 0 on the
  weapon parts and the arm/hand parts (head, torso, legs, accessories stay hidden). Distance < 1 (first person) -> the 3D
  weapon models are moved LOCALLY to the bottom of the screen: WeldConstraint.Enabled = false, Anchored = true, CFrame from
  the camera each frame (POSES by WeaponKind/WeaponHand). On zoom out/death/respawn they are put back on the hand and
  re-welded. Server and other clients never see this. Placeholder-part weapons only get the visibility fix.
- placeAsset now sets on each clone: WeaponKind (Sword/Shield/Daggers/Bow/Staff), WeaponHand (Left/Right), WeaponAnchor
  (part name), WeaponPivot (CFrame of the pivot in the anchor's space). Clone WorldPivot goes stale once welded parts move.
- Grip pose (owner: right hand showed only a brown handle): math matched CONTRACTS, but with hanging arms the blade pointed
  forward at hip height and, with the owner's idle anim (hands turned ~30 deg inward), crossed in front of the body, so the
  camera behind saw only the grip. New bladeBase: raised (Sword 40 deg, Daggers 30 deg), turned 30 deg outward, wide axis
  across the fist (BLADE_POSE.Flat). Bow tilted 50 deg (top forward): an upright 4.4-4.8 stud bow put its lower limb through
  the ground on standard avatars. Staff turned 90 deg about its shaft so its head faces the camera behind.
  CONTRACTS line "base = hand.CFrame * gripPosition * Angles(-pi/2, 0, 0)" is now only the starting frame (coordinator).
- The two black katanas on the owner's back are their avatar accessory "Sheathed Katana Set [Back]", not ours.
- Owner avatar joints are AnimationConstraint (joint upgrade), not Motor6D: don't rely on Motor6D C0 for arm poses.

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

## Slice 9: Waystones across Places, profile v7 (2026-12-16, per I-zones-spec 3 and 6)

**PlayerDataService:** `SCHEMA_VERSION = 7`. Template `Travel = { LastZone = "" }` ("" = hub or none).
`MIGRATIONS[6]`: creates `Travel` if missing, keeps a lazily created table's other keys, and resets a non-string
`LastZone` to "". TravelService owns the writes.

**WaystoneService:**
- A stone's Place is `Data/Waystones[id].Place` (nil means Greenhaven). This server's key comes from
  `Places.CurrentKey()`, falling back to Greenhaven until the Slice 9 Places module lands. It is read once in `Start`.
- Only this Place's stones are set up, so prompts, attuning, `nearestInteractable` and arrival all ignore other
  Places. A tagged part for another Place's stone gets one warn and is ignored.
- **`GetRespawnCFrame(player)`:**
  1. `TravelService:TakeSessionSpawn` (first spawn only);
  2. the Last stone, if it is in this Place and on the map;
  3. `TravelService:GetEntranceCFrame`;
  4. ws_town, if it is on this map;
  5. nil, which keeps the SpawnLocation.
- **`GetArrivalCFrame(id) -> CFrame?`:** nil if the stone is unknown, in another Place or not on the map.
- **Travel to a stone in another Place:**
  - Needs `TravelService:TeleportToPlace`; without it, the player gets "can't be reached".
  - Same cast and checks as a local trip, then
    `TravelService:TeleportToPlace(player, key, { Kind = "Waystone", Waystone = id })`.
  - `traveling` stays set while that call yields.
  - The source does not change `Last`. TravelService shows its own refusal and give-up messages; A notifies only if
    the call errors.
- **`OnHopArrival(player, id)`:** for an attuned stone in this Place, sets `nearby`, sets `Last` (replicating if it
  changed) and fires `GameEvents "Travel"`.
- **TravelService calls are guarded with `type(...) == "function"`,** so the file runs before I's API lands. The
  hub then works exactly as before.

**TeleportLockWait on normal hops:** the arrival polls every `TeleportLockPoll` (1 s). The source releases the lock
on PlayerRemoving, right after the client leaves. A normal hop therefore waits for the release write plus at most
one poll, which is the 1–5 s the spec asks for. The 45 s `TeleportLockWait` is only the give-up ceiling. No change.

**Checks:** selene: 0 errors and 0 parse errors in both files. ASCII only. New lines are within 120 characters.
Not run in Studio.

**Free travel within a zone (2026-12-16, hub-zones consult section 6):**
- Waystone travel has never had a cost: no gold, no item, no cooldown, only the `TravelCastTime` cast. So no rule
  changed. The comment on `onTravel` and a CONTRACTS line under Slice 9 WaystoneService now say so.
- Fixed while checking the contract: a `(false, reason)` return from `TeleportToPlace` now shows `reason` to the
  player. If the call throws, or returns false with no reason, the player gets "can't be reached".

## Sprint, server side (2026-12-16, agreed with C)

**CharacterService:**
- **Intent:** `Sprint(on)` stores the intent. The handler is registered only if `Net/Definitions.Sprint` exists;
  otherwise there is one warn and sprint stays off.
- **Resolver `applySpeed`:**
  - effective = intent, alive, not rooted and not suppressed;
  - server WalkSpeed = `Balance.Sprint.Speed` (26) when effective, else `StarterPlayer.CharacterWalkSpeed`;
  - WalkSpeed is written only when it changes, and never while a root holds it (the root keeps 0);
  - player attribute `Sprinting` = the effective state.
- **Root:** ClearRoot re-resolves WalkSpeed instead of restoring the saved value, so a sprint held through a root
  resumes. ApplyRoot turns `Sprinting` off.
- **`SuppressSprint(player, seconds)`:** a timed suppression keeps the later end, `math.huge` holds until released,
  and `<= 0` clears both. A token-checked timer re-resolves at the real end.
- **`IsSprinting(player)`.**
- **`MarkTeleport(player)`:** skips the speed-check window. It is called after the spawn PivotTo and the Waystone
  PivotTo.
- **Speed check (log and flag only):**
  - Every `CheckWindow` (1 s), the horizontal distance moved is checked against
    `max(peak, previous peak) x (1 + Smoke bonus if SmokeUntil was active in the window) x CheckFactor x elapsed +
    CheckSlack`.
  - The previous window's peak covers a speed drop reaching the client one ping later.
  - A miss adds 1 to the attribute `SpeedFlags` and warns at most once a minute per player. No snap-back.
- **Intent cleared:** on Died and CharacterAdded (the client re-sends after 1 s), and on PlayerRemoving.
- **Balance fallbacks until the coordinator lands `Balance.Sprint`:** Speed 26, CheckFactor 1.3, CheckSlack 6,
  CheckWindow 1.

**Others:**
- **B:** call `SuppressSprint` for each accepted attack, cast, dodge, block and Bow charge. Call `MarkTeleport` after
  a server dash correction (CombatService PivotTo) and after dash skills, since the 10–12 stud dashes exceed the
  slack.

**Checks:** selene: 0 errors in both files. Not run in Studio.

**Sprint Play test (C, 2026-12-16):** run with real key input.
- Passed:
  - Ctrl: 26 and `Sprinting` true; releasing gives 16.
  - An attack gives 16 for about 0.4 s, then 26.
  - Block holds 16 and `Sprinting` false; releasing gives 26 straight away.
  - `SpeedFlags` stayed 0 over 5 s of sprinting.
  - The validator flagged one deliberate server teleport.
- Not tested yet: root interplay, Bow aim and dash skills (B's MarkTeleport).

**2026-12-16 (coordinator):** Studio play-tests now use DataStore "PlayerData_v1_studio" (live stays "PlayerData_v1"), same `_studio` convention as GuildService/TradeService. Reason: Studio tests of new code had saved the owner's live profile at SchemaVersion 7, so the published (older) servers kicked them with KICK_NEWER_SCHEMA. Studio profiles start fresh from this change.

## Armour you wear and see (2026-12-23, PLAN-1.0 stage 3, GDD 3.1 / 7.1)

### Design
**Scope (GDD 7.1):**
- 3 sets (Heavy, Light, Arcane) × 3 slots (Helmet, Chest, Boots) × 2 tiers = 18 crafted pieces.
- The 4th slot, Accessory, works in code but has no items yet (later: drops, quests, Codex).
- Any set can be worn by anyone.

**Data:**
- New shared module `Data/Armor` with `Armor.Items`, `Armor.Slots` and `Armor.Sets`.
- `Weapons.luau` merges `Armor.Items` into `Weapons.Items` at require time. Every existing unique-item path then
  handles armour with no change: inventory, forge Craft/Enhance/Dismantle, trade, sell, loot, quest rewards, chat
  links, ItemInfo.
- Code that means "a weapon" must check `def.School ~= nil`. Armour has `Slot` instead and never `School`. In my
  files, CharacterService is updated for this.
- Item shape:
  `{ Name, Slot, Set, Tier, Stats = { Defense, Health, Stamina, Strength, Agility, Intelligence }, Value, Rarity,
  Category = "Armor", Asset? }`.
- An instance in the inventory is the normal unique item `{ Id, Quality, Enhance, EnhanceFails, Bound }`.

**Profile v9:**
- `Armor = { Helmet?, Chest?, Boots?, Accessory? }` (item guids) has been in the template since v1 and is now used.
- New: `Settings.Appearance = { HideArmor = false, HideClothing = false }`.
- `MIGRATIONS[8]` repairs `Armor` (a table; only known slots with string guids) and adds `Appearance`.
- CharacterService additionally drops a guid that is not owned armour for that slot, on load.

**Stats:**
- `Formulas.ArmorStats(pieces)` sums every equipped piece. Each stat is
  `round(base × QualityMultiplier × (1 + EnhancePerLevel × Enhance))`, the same +5 % per level as weapons (GDD 7.3).
- `CharacterService:GetStats` passes the result as `gear` to `Formulas.DerivedStats`, which already adds it:
  - Strength, Agility, Intelligence and Defense are added to the primary stats;
  - Health goes to MaxHealth;
  - Stamina goes to MaxStamina (GDD: Stamina "only from equipment");
  - Mana follows Intelligence.
- **No change to CombatService, MonsterService or DamageCalculator.**
  - Player damage already reads `GetStats()[school.Stat]` and `CritChance`.
  - Damage taken already reads `GetStats().Defense` through `100 / (100 + D)`.
  - So armour feeds S and D of GDD 5.5 automatically, Vanguard included.

**Attaching to the body: rigid, welded per body part. Layered clothing is not used for now.**
- **Why not layered clothing (create.roblox.com: Cage meshes, Layered accessory caging):** every piece needs an
  inner and an outer cage, skin weights and identical UVs, made with the fitting tooling. That costs the 3D side 18
  caged meshes before anything shows, and HSR/wrap results vary on user bodies. Rigid parts animate correctly
  because each one is welded to the R15 part it covers, and they work on any body.
- **Each piece is one or more parts:**
  - Helmet: Head.
  - Chest: UpperTorso, plus pauldrons on both UpperArms, plus a fauld on LowerTorso.
  - Boots: both Feet, plus both LowerLegs.
- Parts are Massless, with CanCollide, CanQuery and CanTouch off, joined by a WeldConstraint to the body part, which
  is the same pattern as the weapons. CharacterAnimator / AnimationConstraint joints move the body parts, and the
  armour follows them.
- **Fit:** each part is scaled per axis by the size of the actual body part divided by the reference size it was
  modelled on (`RefSize`), so slim and blocky bodies both fit.
- **Stand-ins until the models exist:** code-built shapes per set (see the model list below for silhouettes).
- **Settings, applied by the server, so everyone sees them:**
  - **HideArmor:** no armour parts are built; stats stay.
  - **HideClothing:** classic Shirt, Pants and ShirtGraphic, and layered clothing accessories (Shirt, TShirt, Pants,
    Jacket, Sweater, Shorts, DressSkirt, LeftShoe, RightShoe), are taken off the character and put back when the
    setting is turned off.
  - **A visible helmet** also takes off Hat accessories. The Heavy helmet also takes off Hair, because it is a
    closed helm.
  - **Late-loading accessories:** these are caught with ChildAdded.
- **First person:** the camera already hides everything under the character. FirstPersonController keeps arm armour
  visible together with the arms.

**Balance:**
- **Today's monsters:** they deal flat damage (wolf 9, boar 24, skeleton 20, brute 34, Guardian 55), tuned for
  Defense 5, which is 4.8 % taken off. Player HP is 100 + 12/level.
- **Budget:** a full Standard set at its tier's level should add at most about 35 % effective HP for Heavy (the
  tank set), about 15 % for Light and about 8 % for Arcane. Light and Arcane pay back in offence: Agility or
  Intelligence, plus Stamina for Light.

| Set totals (helm + chest + boots, Standard +0) | Defense | Health | Main stat | Stamina |
|---|---|---|---|---|
| Heavy T1 / T2 | 12 / 22 | 15 / 25 | Str 4 / 7 | - |
| Light T1 / T2 | 7 / 12 | - | Agi 7 / 11 | 20 / 30 |
| Arcane T1 / T2 | 4 / 7 | - | Int 7 / 12 | - |

- **Worked examples:**
  - Heavy T1 at level 6 (160 HP, D 5 → 17): damage taken 0.952 → 0.855; effective HP 168 → 205 (+22 %).
  - Heavy T2 at level 12 (232 HP, D 27): 0.787 taken; effective HP 244 → 327 (+34 %).
  - Light T2 at level 12 (D 17): 0.855 taken; effective HP +11 %, plus +11 Agility (about +6 % damage near S 85,
    +1.1 % crit) and +30 % Stamina (one more dodge).
  - Arcane T2 at level 12 (D 12): 0.893 taken; effective HP +7 %; +12 Int gives about +6 % damage and +24 Mana.
- **Worst case:** Masterwork 1.25 × +10 Enhance 1.5 on Heavy T2 gives D 41 + 5 = 46, so 0.685 taken, and +47 HP. At
  level 20 (328 HP) that is +60 % effective HP. This takes about 10 stones per piece and is the end goal, so it is
  acceptable.
- **If the owner finds level 12+ content too soft after a playtest,** the lever is a `Balance.Monster.DamageScale`
  for those monsters, not weaker armour. I'm not proposing it now.
- **Offence stays small by design:** +7 to +12 of the main stat is +4–7 % damage. Weapons and mastery carry offence.

**Crafting (GDD 7.1 materials):**
- Heavy uses Iron Ingot (T1) and Silver Ingot + Iron (T2).
- Light uses Wolf Pelt (+ fangs on the T1 chest, + silver studs on T2).
- Arcane uses Spider Silk + Mana Crystal (+ silver on T2). **Landed version (coordinator):** T1 uses Healing Herb +
  Slime Gel instead, so a new mage can craft it in the Meadow; T2 keeps silk and crystal.
- Blacksmith level is 3 / 4 / 5 for T1 Heavy / Light / Arcane and 11 / 11 / 12 for T2. XP is 30 for T1 and 90
  for T2.
- **Gap:** Arcane T1 needs Spider Silk, which drops only from Iron Cave spiders (level 8–12), so staff players get
  T1 armour late. The owner can accept that, or swap the T1 silk for Healing Herb.

**Equipping:**
- New remotes:
  - `EquipArmor(guid)`: the slot comes from the item's `Slot`; out of combat and not during a weapon swap; replaces
    what was in that slot.
  - `UnequipArmor(slot)`: out of combat.
  - `SetAppearance(hideArmor, hideClothing)`.
- Replicated keys: `Armor` and `Settings`.

### Code (A's files; not committed)
- **PlayerDataService:**
  - `SCHEMA_VERSION = 9`; template `Settings.Appearance`.
  - `MIGRATIONS[8]` cleans `Armor` (only the 4 slots, with string guids) and adds `Appearance`.
- **InventoryService:** `IsEquipped(player, guid)` covers the Loadout and every Armor slot. The ItemDefs comment now
  says armour lives there.
- **CharacterService:**
  - **Weapon-only checks:** `isOwnedWeapon`, the `repairLoadout` pick and `GetWeapon` now require `def.School`,
    because Weapons.Items will hold armour.
  - **`repairArmor`:** on load, drops a missing item, a non-armour item, a wrong slot or a duplicate guid.
  - **`GetStats`:** passes `armorGear(data)` (Formulas.ArmorStats over the equipped pieces) to DerivedStats.
  - **`buildArmor`:**
    - runs on CharacterAdded (after the weapons), from RefreshGear, on equip/unequip and on SetAppearance;
    - ItemChanged on an equipped armour guid (Enhance) triggers RefreshGear.
  - **Stand-ins:** `STAND_INS[set][slot]` bits sized relative to the body part, in the set's tier colours; T2 bits
    and Neon gems; no crosses and no hoods.
  - **Assets:** `ServerStorage.Assets.Armor[def.Asset]` per the model contract (body-part child Models, WorldPivot,
    RefSize, per-axis scale).
  - **Avatar hiding:** HideClothing takes off classic clothing and layered clothing types; a helmet takes off its
    `Hides` types. Items are stashed (Parent nil) and put back by reparenting, since AccessoryWeld and WrapLayer stay
    inside them. ChildAdded catches late appearance loads. The stash is reset on a new character and on leave.
  - **Remotes:** `EquipArmor`, `UnequipArmor` and `SetAppearance` are registered only if the Net definitions exist
    (one warn otherwise).
- **FirstPersonController:** armour parts welded to arm parts stay visible together with the arms.

### Patches and handover (in `docs/dev-notes/sessions/A-armor-patches/`)
- `Armor.luau`: the new shared module.
- `ArmorStats.formulas.luau`.
- `Recipes.armor.luau`.
- `PATCHES.md`: Weapons merge, Formulas, Net, Recipes, ItemDisplay, ForgeService and ShopService one-liners, CONTRACTS.
- `MODELS.md`: 18 models with body parts, silhouettes, colours and sizes.
- `UI-NOTE-C.md`.

### Checks
- selene: 0 errors in CharacterService, PlayerDataService, InventoryService, FirstPersonController, and the
  Armor / Formulas / Recipes drafts (in stub modules).
- Recipe inputs were checked against Items and outputs against Armor (18 of 18).
- Lines are within 120.
- **Untested (both Studio windows busy):**
  - stand-in placement and scale on real avatars (Rthro, slim, AnimationConstraint rigs);
  - avatar hiding, putting back and late loads;
  - migration v8 → v9 on a real profile;
  - stats in combat;
  - first-person arm armour.

## Standard body and Look (2026-12-23, owner decision: our own avatar for everyone; PLAN-1.0 stage 3)
**What it does:** every player spawns with one standard R15 body, never their Roblox avatar.
- `spawnCharacter` builds a fresh `HumanoidDescription` (`buildDescription`) and calls
  `Player:LoadCharacterWithHumanoidDescriptionAsync`, falling back to the deprecated non-Async name if the Async one
  is missing. Because the description is new, it carries none of the player's clothing, accessories, body parts,
  scales or animation packs. Animation ids are 0, which gives the defaults (B's CharacterAnimator plays on top).
- `Players.CharacterAutoLoads = false` was already set in Bootstrap, so this is the only spawn path.
- **Body:** `Data/Looks.Body`, built into CharacterService as `BUILTIN_LOOK` until the module lands.
  - Default block R15 parts (ids 0).
  - HeightScale 1.05, WidthScale 1.05, DepthScale 1.0, HeadScale 1.0, BodyTypeScale 0.3, ProportionScale 0.
  - **Aim:** a bit taller and broader than classic R15, so it reads heroic under chunky gear, but not Rthro-realistic.
  - **Not tuned:** no screenshot exists yet. The owner approves after the render pass.
- **Look on top**, rebuilt by `buildArmor` on every spawn, gear change and SetLook:
  - body colours: skin on the head and hands, outfit colours on the torso, sleeves and legs;
  - face: the built-in Roblox face until our decals exist; then `LookFace` plus a `LookEyes` layer tinted by EyeColor;
  - outfit: a stand-in `Look_Outfit` Model, one of Traveller, Tabard, Leathers, Cloak or Robe, with no hoods;
  - hair: a `Look_Hair` Model, either from `ServerStorage.Assets.Hair[entry.Model]` or a Short / Long / Tied stand-in,
    tinted by HairColor;
  - armour is built last. An outfit part whose `Cover` slot is armoured is left out, and a Heavy helm hides the hair.
- **SetLook(look):**
  - validates all six ids and that the outfit is owned, and is refused in combat;
  - sets `Chosen = true` and saves;
  - re-applies the description with `ApplyDescription(Async)`, then rebuilds the pieces.
- **`CharacterService:GrantOutfit(player, id)`:** the school weapon rack grants `Looks.SchoolOutfit[school]` on the
  first visit. This is E's "first Equip in the hall"; the rack is that hall's equip point.
- **`CharacterService:DescribeBody(player)`:** a dev hook that returns the measured part sizes, HipHeight, height and
  Motor6D C0/C1. The height includes hair and armour.
- **Removed:** HideClothing, the avatar stash and ChildAdded watch, `CLOTHING_TYPES`, and the Hat handling.
  `SetAppearance(hideArmor)` now takes one argument.

**Profile v10 (shared with E; was planned as v9, moved to v10 because v9 had landed):**
- `Settings.Appearance = { HideArmor }`.
- `Look = { Hair, HairColor, Face, EyeColor, Skin, Outfit, Chosen }`.
- `Outfits = { outfit_traveller = true }`.
- `Origin = { Id, Variant, Book, Tokens, Draws, Pity, Pending, Granted }`, as E designed it.
- **MIGRATIONS[9]** (v9 to v10):
  - adds the missing fields with the right types;
  - removes the draft HideClothing.
- **Repair on load (`repairLook`):**
  - unknown ids go back to the default;
  - the default outfit is always owned;
  - an outfit the player doesn't own goes back to the default.
- **Origin clamping** (Tokens 0..5, Pity ≥ 0, Pending ≤ 3) belongs in OriginService.

**Patches:** `A-armor-patches/Looks.luau` is the new `Data/Looks`. PATCHES.md covers:
- §4 SetAppearance(hideArmor) and the new SetLook;
- §4b Looks;
- §10 CONTRACTS.

UI-NOTE-C.md and MODELS.md have been updated: models go on the standard body only, and outfit layers sit under armour.

**Game Settings (not touched):** the code needs the experience rig to allow R15. The other Avatar Settings
categories should stay on "Player Choice"; Roblox docs say that loads characters "without any modifications".
Whether a Custom Scale or Custom Build setting clamps a description loaded from code is not documented, so leave
those off. The coordinator should confirm both with the owner.

**Checks:**
- selene: 0 errors on CharacterService, PlayerDataService and Looks.luau.
- **Untested in Studio:** both Studio windows were unresponsive or busy, so there are no renders.
- To test:
  - that a player with a big Rthro or layered avatar spawns as the standard body;
  - that `DescribeBody` returns the real sizes;
  - that SetLook re-dresses live;
  - that the hair, outfit and armour stand-ins line up on the scaled body;
  - that BodyTypeScale 0.3 really changes the block parts.

### Landed (coordinator, 2026-12-23)
- All armour patches have landed in `src/shared`, and those files are now the source of truth. The drafts in
  `A-armor-patches/` are history.
- **Changes the coordinator made:**
  - Arcane T1 is made from Healing Herb and Slime Gel;
  - the Arcane T1 set is called "Meadowweave";
  - both Arcane chest pieces are "Coats", not "Vestments".
- MODELS.md now says the Arcane chest is a coat, not a robe or vestment.
- **Profile versions:** v9 had already landed in the shared code with HideClothing. So Look, Outfits and Origin go to
  **v10** (`MIGRATIONS[9]`), which also removes HideClothing. `MIGRATIONS[8]` stays the armour step. The current
  version is 10.

## OriginService (2026-12-23; E's design, Data/Origins by E, landed)
New file `src/server/Services/OriginService.luau`. Patches and CONTRACTS text are in
`A-armor-patches/ORIGIN-PATCHES.md`:
- Net remotes;
- PlaceConfig: add it to CORE;
- a WorldBossKill event line for WorldBossService;
- CONTRACTS;
- a note for C.

**Draws**
- **The Awakening:** 3 free draws go into Pending, and `OriginChoose(i)` keeps one.
- **Later draws:** each costs 1 token and draws one origin.
  - If it is the origin you already have, it is kept automatically (Book +1, and maybe a colour variant).
  - Otherwise it waits in Pending for Take new (`OriginChoose(1)`) or Keep mine (`OriginChoose(0)`).
- **Location:** all draws happen at the obelisk (QuestArea `area_obelisk`, within 12 studs).
- **Pending** survives a rejoin, and a new draw waits until it is answered.
- **Pity:** the draw that would reach the limit (5 / 12 / 25) is forced to that rank or better, picked by weight.
- **Variants:** `Book[id]` counts every draw, and variants unlock at 2 / 4 / 6 draws of your own origin.

**Tokens**
- `GrantToken(key)` pays once per key.
- At the 5-token cap the key stays unpaid, so it is paid later.
- **When grants are checked:**
  - levels, main quests and login day 7 are checked on load (after 5 s, once LoginRewardService has run), on
    QuestComplete and every 15 s;
  - the weekly token comes from DungeonClear, WorldBossKill, or for now the killer's Kill of a world-boss monster.
- **Repair rules (E):** Tokens are clamped to 0..5, Pity to integers ≥ 0, Pending to at most 3 known ids; unknown
  Book ids and unknown Ids are cleared.
- **Python sim check, 100 000 players × 15 draws:**
  - the longest runs without a pity rank were Rare 4, Epic 11 and Legendary 15 draws, so pity holds;
  - share of draws: Common origins 47 %, Uncommon 27 %, Rare 13 %, Epic 9.3 %, Legendary 3.7 %;
  - Starwoven was seen by 45.7 % of players within 15 draws.
- **Lint:** selene shows 0 errors. **Untested in Studio:** the obelisk area might not exist yet, so a draw there
  would say "Draws happen at the obelisk".

## Hero body support, AddXPBoost, origin wording (2026-12-23)
**Hero body (the coordinator's request; the custom body is being modelled per L-hero-body.md):**
- **Spawn:** if `ServerStorage.Assets.Characters.Hero` passes `heroProblem`, Start puts a clone in StarterPlayer as
  `StarterCharacter`, at runtime only. `spawnCharacter` then calls `LoadCharacterAsync`, with the old LoadCharacter
  name as fallback and `CanLoadCharacterAppearance = false`.
  - **Check:** a Humanoid with RigType R15, a HumanoidRootPart, and the 15 parts, each with a Motor6D or
    AnimationConstraint joint.
  - **Guard:** `stripAvatar` removes any Accessory or clothing that isn't in the template.
  - **Fallback:** if a spawn fails or comes out incomplete, `dropHero` removes our StarterCharacter, warns, and loads
    the block body through the description. A StarterCharacter that isn't ours (no `FrontierHero` attribute) is
    never replaced.
- **Look:**
  - SetLook on a hero re-tints only; no ApplyDescription.
  - `applyBodyColors` now runs last in `buildArmor` and tints MeshParts plus their `SurfaceAppearance.Color`.
  - Any part with a `LookTint` attribute (Skin, Hair, Eyes, Torso, Arms, Legs, Trim, Accent) takes the palette colour.
  - Outfit models from `Assets.Outfits[entry.Model]` are used, with their `Cover` parts removed under armour.
    Code-built outfit stand-ins never go on a hero.
  - If the hero has its own `Hair` part, the hair stand-in is skipped.
- **DescribeBody:** now also reports AnimationConstraint joints (attachment CFrames as C0 / C1) and Body = Hero or
  Block.
- **Roblox best practice (2026-12-15):**
  - R15 avatars spawn with AnimationConstraint joints, and from 2027-02-18 every R15 game does. Saved Motor6D rigs
    don't change.
  - Code must find joints by class and never write C0 or C1. Mine doesn't; the weapon Weld is ours.
  - B was told.
- **The rig spec** for the modeller is `A-armor-patches/HERO-RIG.md`.
- **Untested:** everything here. The Hero model doesn't exist yet.

**`CharacterService:AddXPBoost(player, seconds, source) -> boolean`** (I, for the Wishing Well):
- It extends the same `ActiveEffects.XPBoost` up to `Balance.XPBoost.MaxSeconds`.
- It refuses with a message (returns false, so I refunds) when the cap would cut more than `BOOST_FULL_MARGIN`
  (60 s) off. That is the same rule as the potion, because the boost ticks down every second.
- On success it sets the attribute, replicates, saves and notifies.

**OriginService (from E):**
- Players see "Awakening token". The cap message is "You hold 5 tokens. Use one at the obelisk." (from
  E-Opening-Texts).
- The weekly DungeonClear counts only `ancient_ruins`.

## SetMountSpeed (2026-12-23, for I's MountService)
**`CharacterService:SetMountSpeed(player, speed?)`** (stored in `mountSpeeds`):
- While it is set, `targetWalkSpeed` returns that speed instead of walk or sprint.
- `sprintActive` is false while mounted, so the Sprinting attribute is off and the sprint intent is ignored but kept.
- A root still holds the player at 0. ClearRoot re-resolves to the mount speed.
- `applySpeed` now always writes `targetWalkSpeed` and raises `sample.Peak` with it, so the speed check allows
  riding with no special case. The drop back on dismount is covered by PrevPeak.
- `nil` clears it. `resetSprint` also clears it on death and on a new character, and it is cleaned up on
  PlayerRemoving.
- These are ignored: a non-number, NaN, a value ≤ 0, or a value over 100.
- **Client:** CombatController takes any server WalkSpeed as its base, so slows still multiply the riding speed.
- **Untested:** lint only (selene: 0 errors).

## Play test, Ancient Ruins window (2026-12-23, coordinator's order; block body, no Hero model yet)
Five Plays in the Ancient Ruins window. Each was stopped afterwards and nothing was saved to the Place.
- **The temporary probe Scripts** under ServerScriptService were Server-DataModel only and were removed. B's tip was
  followed: no require from the command bar.
- **Edit is clean afterwards:** no probe and no attributes.

**1. Spawn, death and respawn: pass.**
- **The body:**
  - 15 MeshParts with 15 AnimationConstraint joints (the joint upgrade is live), plus Animate;
  - no Accessory, Shirt or Pants on the owner's account;
  - HumanoidDescription scales 1.05 / 1.05 / BodyType 0.3, and no hair, shirt or face ids;
  - height 5.84 studs, HipHeight 2.40.
- **Look:** head and hands in skin `cc9670`, torso in linen `d6c8ac`, the hair stand-in and the Traveller outfit.
- **Weapons:** the sword is welded to RightHand, 0.27 stud from it; the shield to LeftLowerArm.
- **Death:** a new character after 10.1 s with the same Look and weapons, full health 148, WalkSpeed 16.
- **Console:** no errors of ours.

**2. Migration from v9 to v10, then a rejoin: pass.**
- **Setup:** the live profile was reshaped to the v9 form: SchemaVersion 9, no Look, Outfits or Origin, and
  `HideClothing = true`. It was saved through the normal stop.
- **After the rejoin:** SchemaVersion 10, Appearance `{ HideArmor = false }`, and the default Look with
  `Chosen = false`. Outfits is `{ outfit_traveller }` and Origin has the full default shape.
- **OriginService** paid `level5` right away, with Tokens 1, because the account is level 5.
- **Not run:** a v8 profile. Edit mode can't write DataStores (403), so the old profile had to be made inside Play.

**3. Armour: pass, except craft and enhance.**
- **Equip:** 3 Heavy T1 pieces made with CreateItem were equipped through the real EquipArmor remote.
  - Their models appear on the body. The helm hides the hair, and the outfit parts under chest and boots are left out.
  - Stats: Defense 5 → 17, Strength 5 → 9, MaxHealth and Humanoid health 148 → 163.
  - Damage taken goes from 0.952 to 0.855 of a hit through `Formulas.DamageTaken`, the path CombatService uses.
    I did not take a real monster hit.
- **Masterwork +5 on the chest:** Defense 19.8, Strength 10.1, MaxHealth 166. That is one decimal by design in the
  landed ArmorStats. The UI must round floats such as 10.100000000000002 for display.
- **Hide and unequip:**
  - HideArmor removes the models and keeps the stats;
  - showing them again rebuilds the models;
  - unequipping the helmet brings the hair back and lowers Defense by 4.
- **Not tested:** craft and enhance through the Forge, because the Forge is hub-only.

**4. First person with armour: found two problems and fixed them in FirstPersonController (mine).**
- **First problem:** Heavy pauldrons on the upper arms sat beside the camera and covered the lower half of the screen.
- **Second problem:** the bare block-body upper arms filled both lower corners.
- **The fix:**
  - in first person, only forearms and hands stay visible (`ARM_PARTS` without the UpperArms);
  - armour and outfit (LookPiece) parts show only on the forearms and hands (`FOREARM_PARTS`).
- **Re-tested:** the upper arm and pauldrons are hidden and the lower arm and hand are visible; the screenshot shows
  a clear view.

**5. DevSimulate(20000):** one long pity chain gave:

| Origin | Share |
|---|---|
| Hearthfolk | 23.4 % |
| Stonekin | 22.1 % |
| Reedfolk | 13.2 % |
| Rootborn | 12.5 % |
| Moonmarked | 12.8 % |
| Emberblood | 9.8 % |
| Starwoven | 6.3 % |

This matches the Python logic: in one long chain, Legendary pity fires about every 20 draws. A real Awakening is
untested, because there is no obelisk here.

**Left in the Ruins Studio profile:** 3 Bound Heavy T1 armour pieces and a Masterwork +5 chest. It is Studio-only data.

## Origin passives in CharacterService (2026-12-23, B set the values in Data/Origins)
**Code:**
- **`originPassive(player, kind)`** reads `OriginService:GetOrigin` (pcall). It gives 0 before the Awakening and
  where OriginService doesn't run.
- **MaxHealth (Stonekin, 0.03):** GetStats multiplies MaxHealth and rounds it.
- **OutOfCombatSpeed (Reedfolk, 0.04):** `targetWalkSpeed` multiplies walk or sprint speed while the player is not in
  combat (`CombatService:IsInCombat`).
  - Mounts never get it.
  - Combat state has no event, so a 0.5 s loop re-resolves the speed for players with this passive.
  - The speed check covers it through `sample.Peak`.
- **PotionHealing (Hearthfolk, 0.02):** `useHeal` heals `Use.Heal × (1 + value)`.
- **`CharacterService:RefreshOrigin(player)`:** refreshStats (keeps the health ratio) plus applySpeed.
  - OriginService calls it, deferred, after every confirm, and from DevReset.
  - On spawn, GetStats already includes the passive.

**Quick check (Ruins Play):**
- Stonekin: MaxHealth 166 → 171.
- Reedfolk: WalkSpeed 16 → 16.64 out of combat, 48 while mounted, 16.64 after dismounting, 16 in combat.
- Hearthfolk: a small potion gave +69.4 HP. The expectation is 67.7 plus about 1 s of regeneration; without the
  bonus it would be 66.4.
- No errors of ours. Play was stopped and nothing was left in the Place.
- The Ruins Studio profile now holds `Origin.Id = "hearthfolk"`, which the test set. It is Studio data only;
  `OriginService:DevReset` clears it.
- **Untested:** sprint × Reedfolk (by code it is SPRINT_SPEED × 1.04), and a real Awakening confirm calling
  RefreshOrigin.

## Status at the end of 2026-12-23 (A)
**Passed in Play:**
- spawn, death and respawn with the standard block body;
- the v9 → v10 migration and a rejoin;
- armour equip, unequip, hide, quality and enhance stats, and the Look layering;
- first person, after the fix;
- DevSimulate;
- the three origin passives.

**Untested:**
- Forge craft and enhance of armour (the Forge is hub-only);
- a v8 profile;
- a real Awakening at the obelisk (C is testing the screen in Greenhaven);
- a real monster hit with armour on;
- the hero body path (there is no Hero model yet);
- AddXPBoost (I), SetMountSpeed in MountService (I, waiting for Meadow chunk 2);
- sprint with Reedfolk.

**Next, in order:**
1. **Import the hero body** (`models/hero/`, `hero_body.json`, `docs/dev-notes/sessions/L-hero-body.md`). It differs
   from HERO-RIG.md in these ways:
   - the neck belongs to Head;
   - LowerTorso is tinted Legs;
   - attributes must be set from the JSON after import;
   - AutomaticScalingEnabled should probably be off.
   Then test the hero path: spawn, StarterCharacter, Animate, tints, and the fallback.
2. **Forge test of armour crafting and enhance** in Greenhaven.
3. **Open questions:**
   - B anim: the sword grip cants about 22° outward from the arm line (the blade is not in the hand's Y-Z plane).
     Fix it together with the hero grip pass, and tell B, because B's wrist angles depend on it.
   - C: put real hair and outfit models, or copies of them, in `ReplicatedStorage.Assets.Hair` / `Outfits`, so the
     Look preview shows them.

## Next-time design note: two body styles, Hero and Classic (owner decision 2026-12-23; nothing built)
- **Profile:** `Look.Body = "hero" | "classic"`, default `"hero"`. A v11 migration adds it, and `repairLook` resets
  unknown values. SetLook takes it as a seventh field, with a Net patch.
- **Spawning must change:** StarterCharacter applies server-wide, so it can't give each player their own body.
  - **Hero:** clone `Assets.Characters.Hero` per player, set `player.Character = clone`, and copy in Animate and
    StarterCharacterScripts. This needs a Play test: camera, network ownership, CharacterAdded, respawn.
  - **Classic:** keep `LoadCharacterWithHumanoidDescriptionAsync`.
  - **Fallback:** Hero falls back to Classic, as before.
- **One size:** Classic is 5.84 studs, Hero 5.82 to the crown. Make the HipHeight and HumanoidRootPart identical,
  because hitboxes, reach and stats are server-side and must stay the same. DescribeBody measures both.
- **What can be shared:**
  - **Rigid armour on near-box parts:** helmets, pauldrons, bracers and greaves. Author them on the Hero; on Classic
    the per-part RefSize scale works (the code already does it).
  - **Weapons:** they are welded to the hands, so shared. The grip pass does both bodies, including fixing the 22°
    sword cant.
  - **Colours:** LookTint and BodyColors cover both bodies.
- **What can't be shared, or needs a second fit:**
  - **Chest pieces (6) and boots (6):** the Hero's tapered torso and real feet against Classic's boxes. Scaling per
    axis leaves gaps at the waist and ankles. Plan for a second fit inside the same model, as an optional child
    `Classic_<BodyPart>` Model that the code prefers on Classic. That is 12 extra fits of existing designs, not new
    designs.
  - **Faces (8):** Classic uses a front Decal, while a Hero MeshPart head maps a decal through its UVs. So there are
    two sets of textures from the same drawings.
  - **Hair (12):** the heads differ in size and shape. Try one mesh per style on `HairAttachment` with RefSize scaling
    first, and do second fits only where a fringe or the Reedfolk ears clip.
  - **Outfits (5):** on the Hero they are tinted body meshes and Outfit models. On Classic they are BodyColors plus
    stand-ins, or Classic Outfit models. So two fits for each real outfit model.
  - **Origin traits:** decals behave like faces (two sets). Ears and tail attach to the attachments, so they can be
    shared once scaled.
- **Rough extra cost for Classic:** 12 armour fits, 8 face textures, 5 outfit fits, origin decals × 2, and some hair
  fits. Helmets, arms, legs and weapons are free.

**Final order for next time (coordinator, 2026-12-23):**
1. Import the hero body, together with the two body styles (`Look.Body`, spawning each player separately).
2. Forge test of armour crafting.
3. Sword grip cant.
The origin passives are finished and lint-clean. Nothing is half-done.
