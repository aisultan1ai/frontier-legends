# Session C (client): what the client assumes from the server

> **2026-12-24, owner decision:** the custom hero body and the "Hero / Classic" choice are dropped. Everyone uses the blocky body. Skip the "Body style on the look screen" step.

Files: src/client/Controllers/{State,Input,Effects,Combat,UI}Controller.luau,
src/client/UI/{Theme,HUD,SkillSlot,CharacterPanel,MobileControls,Nameplates,Toasts}.luau

- StateController sends RequestSnapshot on start and every 5 s until a Snapshot arrives. Deltas that arrive before the first Snapshot are dropped.
- HP comes from Humanoid.Health/MaxHealth. Mana/Stamina come from the player attributes Mana/MaxMana/Stamina/MaxStamina.
  Level, XP, Gold, UnspentPoints, Allocated, Mastery, Loadout and Inventory come from the profile.
- Weapon school = Weapons.Items[Inventory.Items[Loadout.Primary].Id].School, with "Sword" as the fallback.
- Local prediction mirrors CombatService: attack interval, Heavy/skill Busy, a start-to-start dodge cooldown, and a dodge that clears Busy.
  Local timers wait an extra 0.05 s. A Correction resets the matching timer.
- Notify Loot reads item.Id/item.Count, and also accepts {id, count}. Notify Message is shown as a toast.
- Nameplates adorn the monster's HumanoidRootPart (or its PrimaryPart or first BasePart) and are parented to that part,
  so pooling and streaming remove them. They are rebuilt when the "Monster" tag is added again.
- Client-only changes to Roblox defaults: shift-lock is moved to Ctrl (the MouseLockController.BoundKeys value), the Health and Backpack CoreGui are disabled,
  and on touch devices the default JumpButton is hidden and replaced by our own Jump button.

## Slice 2 (client)
- InteractionController reads the prompt attributes `Interaction` and `ShopId` from the ProximityPrompt itself, falling back to the prompt's parent.
  The open part is prompt.Parent: a BasePart, Attachment or Model.
- The Miner hold-time reduction is applied only to nodes whose `Items[ResourceId].Gather.Profession == "Miner"`. Wood and herb nodes keep the server value.
- UseItem has no Correction. The client predicts the potion cooldown and drops the prediction when the potion stack has not shrunk within 1.5 s.
- New Action names: ToggleInventory, SwapWeapon, UsePotion. Local rejection reasons: NoPotion, PotionCooldown, FullHealth, NoSecondary.
- Notify kinds handled: LevelUp, Loot, Message, ForgeResult (uses Text; falls back to "<Op> succeeded/failed").

## Slice 3 (client)
- New helper modules: Controllers/Targeting, Controllers/ProjectileVisuals. They are not controllers; ClientBootstrap is unchanged.
- Own projectiles are drawn locally with the school's `Attack.Speed` and `Range`, including Heavy and skill shots (skills have no Speed of their own).
  A `ProjectileEnd` with Owner = me matches the nearest live (or just-ended) local copy of the same Kind, within 30 studs.
- Bow and Staff Heavy: hold to charge, release after a full charge to fire. Releasing earlier fires a normal Attack. The server just gets "Heavy".
- Ranged aim: the locked target wins on every device. Otherwise the mouse world point with mouse and keyboard, or the camera centre plus aim assist on gamepad and touch.
- Smoke speed: WalkSpeed × (1 + SpeedBonus) while SmokeUntil (server time) or the local cast is active.
  An outside WalkSpeed write becomes the new base speed.
- Swing payload: if it carries `School`, other players' Bow and Staff swings draw no slash arc. Without it, a melee arc is drawn.
- Nameplate status chips read BurnUntil, SlowUntil, StunUntil and MarkUntil against workspace:GetServerTimeNow().

## Slice 4 (game loop) - session C, client
New UI files: QuestInfo (helper, mirrors QuestService accept rules), QuestDialog (NPC), DailyBoard (QuestDialog with Board=true),
QuestLog (J / D-pad left hold / HUD button), QuestTracker, TravelPanel, LoginRewardPopup, NpcMarkers.
Changed: InteractionController (Npc -> TalkTo + dialog, QuestBoard, Waystone), UIController (menus, INTERACTION_MENUS,
login popup queued until no menu is open, tracker hidden while a menu is open), InputController (J, MENU_KEYS for D-pad tap/hold),
HUD (Quests button, XP boost and Slowed chips), Toasts (Quest, LoginReward), CombatController (GetSlow, slow in speedMultiplier),
EffectsController (TelegraphLine), ProjectileVisuals (Web style; remote shots without Id matched by kind + distance).
Touch layout: tracker in the top strip x 312..592, y 8, 2 one-line quests (clipped); chips under the menu row (y 230).
PC: tracker top-right under the top bar; chips right of the 4 menu buttons.
Checks: block/comma checkers OK on 29 files, ASCII only, new syntax and properties compiled in Studio. Not playtested.

## Layout pass (after Slice 4)
Card top-left (8,8) everywhere. Menu C/I/K/J: PC one column x 8, y 166..414, key hints to the right, wraps to a 2nd
column when the canvas is shorter (small windows); touch 2x2 (x 8..128, y 166..286). Chips: PC right of card (308,8);
touch right of menu grid (136,166). Tracker: PC top-right (1,-8,0,8); touch top strip (312,8). Toasts: column 280 wide,
centre >= 448 (clears card), PC y 64, touch y 8; long toasts wrap at 250. Backdrops transparent (still catch taps);
window/character panels opaque. QuestDialog: level-locked / log-full quests listed as Locked ("Requires level N"),
selection reset on every open.

## Compact HUD pass (2026-12-15, owner: "UI feels like big blocks")
Scale: Theme.computeScale(viewport, area, touch), called by UIController on camera ViewportSize, CurrentCamera and
ScreenGui AbsoluteSize changes. fit = min(area / DesignSize 720x330) keeps every 700x316 panel inside the safe area.
Touch: scale = fit (unchanged from before). Mouse/gamepad: min(fit, viewport / DesktopSize 1060x540), so a PC
window no longer blows the phone canvas up. Clamp Theme.MinScale 0.6 .. MaxScale 1.4 (was 0.8 .. 1.5).
Scales: 950x500 -> 0.90, 1280x720 -> 1.21, 1920x1080 -> 1.40, landscape phone 800x380 -> ~1.04, 667x375 -> ~0.93.
Shared sizes in Theme.Layout (design units): card 232x84 (badge 34x45, HP 15 tall / text 13, Mana and Stamina
12 / 11, XP 3, gold + weapons on one 18 row); menu buttons 40 (PC column, step 46, y 100..278) and 48 (touch 2x2,
x 8..110, y 100..202); PC skill and potion slots 46 (gap 6), skill-slot text follows the slot size
(SkillSlot.bigText/smallText). Chips 72x34: PC (248, 8), touch (118, 100). Toasts: column 260, centre >= 382,
PC y 50. Tracker: PC top-right, 236 wide, text 14; touch (252, 8). MobileControls: every size and centre x 0.86
(Attack 93, skills 53, Dodge/Block/Jump/Potion 52, Swap/Target 48).
Panels: Theme.placeWindow centres a panel, nudges it down (or right) when it would cover the card; when nothing
fits (phones) UIController calls HUD:SetCovered(true), which hides the card, menu buttons and chips while it is open.
Widgets.window and CharacterPanel re-place an open panel on resize. Not playtested.

## Compact nameplates (2026-12-15)
Nameplates: 130x42 offset BillboardGui at scale 1, with a UIScale. The plate scale follows the viewport like the HUD
(min(viewport / DesktopSize), clamped 0.9..1.3), and the billboard is resized to match. Name line 12 pt; HP bar 96x7,
11 tall with 10 pt numbers only while the monster is damaged or locked. Gold bar edge while locked (Targeting.Changed);
the lock Highlight stays in EffectsController. Chips 30x12, text 9 pt. Visibility is re-checked every 0.2 s from the
character: locked, damaged or with a status -> within 60 studs; full HP -> only the one nearest idle monster, within
20 studs (40 for Behavior "Aggressive"). MaxDistance 70. Still adorns the root, is parented to the part and is
rebuilt on tag re-add. Not playtested.

## Phone layout pass (2026-12-15, owner: controls take the whole phone screen)
Phones still use scale = fit of the 720 x 330 canvas (Theme.computeScale), so the touch sizes are fixed shares of the
screen; the design sizes themselves shrank. Lowest phone scale ~0.92 (iPhone SE): 48 units = 44 pt.
Card: Theme.useTouchLayout() (UIController, before building) sets Theme.Layout.CardW/H = 184 x 60; HUD CARD_SPECS.Touch:
badge 26x31 with only the number, HP 13 tall (11 pt numbers), Mana and Stamina 7 tall without numbers, XP 2, gold and
the weapon on one 12-tall row (weapon truncates, never wraps). Menu: one row of four 48s under the card (x 8..218,
y 76..124). Chips (226, 76). Tracker: left, under the menu row (8, 132), 220 wide, 2 one-line quests, no input.
Toasts: top strip from x 384, at most 3 on touch.
MobileControls: Attack 80 at (-64, -58) from the bottom-right; skills 52 in an arc of radius 72 at 200/154/108/62
degrees; top row Jump (-30, -183), Target (-84, -183), Potion (-138, -183); left column Dodge (-188, -32), Block
(-188, -86), Swap (-188, -140), all 48. Every gap >= 4 units, no overlaps. Cluster x -212..0, y -207..0
(29% x 63% of the canvas; it was about 47% x 88%). Round captions 12 pt, Potion 10 pt + count 14.
SkillSlot: the lock is opaque and the initials hide while locked (they showed through). Round (touch) lock = small
padlock + level number inside the circle; "Mastery" only on the square PC slot.
PC layout unchanged. Not playtested.

## Slice 6 wiring (2026-12-15)
- Input: P = ToggleParty. Gamepad D-pad Right is now a MENU_KEY: tap = SwapWeapon (fires on release), hold 0.5 s =
  ToggleParty.
- Interaction: prompt `Interaction = "DungeonEntrance"` -> Opened("DungeonEntrance", { DungeonId }). UIController maps
  it to the Party menu (INTERACTION_MENUS), which closes when the player walks away.
- UIController hook (API sent to session I): PartyPanel, PartyFrames and DungeonHud are optional
  (UI:FindFirstChild).
  - PartyPanel.new(gui, registry) becomes Menus.Party, a standard menu: IsOpen, Backdrop, Window or Panel,
    Open(info?), Close().
  - PartyFrames.new(HUD.PartySlot, registry, { Touch }).
  - DungeonHud.new(full-canvas slot, registry, { Touch }), mounted before the panels.
- HUD: a fifth menu button, Party (group icon, hint P), only when PartyPanel exists.
  - PC: column y 100..324.
  - Phone: row x 8..272; chips move to x 280.
  - HUD.PartySlot: PC (72, 100), 168 wide, AutomaticSize Y, following the column wrap. Phone (200, 8), 176 x 60.
  - The slot hides with the card on SetCovered.
- Toasts: phone column from x 438. In the dungeon place with DungeonHud: phone toasts start at y 60, at most 2. The
  top strip y 8..56 belongs to DungeonHud (agreed with I: PC strip x 410..W-252 y 8..48 incl. Leave; phone strip
  x 384..W-8 y 8..56). Notify("Dungeon") is DungeonHud's banner; Toasts and InteractionController ignore unknown
  kinds (DungeonChest / DungeonExit prompts are server-only).
- Known edge case: Party opened with P while another interaction was open closes when the player walks away from that
  interaction (the Closed handler closes every INTERACTION_MENUS entry).
- Not playtested.

## Skill icons (2026-12-15)
SkillSlot shows `Skills[school][n].Icon` in an ImageLabel:
- the image is inset 2 inside the gold border, ScaleType Crop, and clipped to a circle on round touch buttons;
- the initials are only the fallback when Icon is nil;
- skills not yet implemented show a greyed icon.
Layer order (ZIndex): icon and initials 1, cooldown wipe 2, seconds 3, the opaque lock 4-6, key hint 7. The key hint
gets a text stroke so it stays readable over the art. The same module covers the PC/gamepad bar and the phone arc.
Not playtested.

## Slice 7 client: Forest Guardian and "Сердце леса" (2026-12-15)
Not playtested; no Studio Play, no commits. The server side (B's WorldBossService and Brain, A's root) was not
landed while this was written. B confirmed the fields; boss attributes: Phase 1|2|3, ExposedUntil, Engaged,
WorldBoss = id, Health, MaxHealth, Boss, UntargetableUntil (roars). SafeZone comes as one effect with Positions.
- **WorldBossHud** (new, `UI/WorldBossHud.luau`). UIController mounts it on the hub only, in its own full-canvas
  slot, and passes it `Notify("WorldBoss")`.
  - Strip: the same look and zone as I's dungeon strip. PC x 410..W-252, y 8..48; phone x 384..W-8, y 8..56.
    - Left: the boss name and health bar. Right: "Phase N" (attribute `Phase`, else from `WorldBosses.Phases`),
      or "Exposed!" while `ExposedUntil` is in the future.
    - The boss is the "Monster"-tagged model whose MonsterId is a key in `Data/WorldBosses`.
    - Shown while it is alive and not dormant (`UntargetableUntil` more than 1000 s ahead counts as dormant), and
      either the player is within 120 studs of a `WorldBossSpawn` part or the boss (hidden again past 140), or the
      player has it locked. While B's `Engaged` attribute is true the range is 300 (the glade approach, not the town;
      a server-wide bar would sit over the town HUD for the whole fight).
    - On phones, `Toasts:SetTopReserved(true)` moves the toasts to y 60 (at most 2) while the strip shows.
  - Banners: `{ Event, Text, BossId, Position, At? }`. Text comes from the server, with defaults per event.
    - Colours: Soon and Awake gold, Defeated green, Wall red, Fled and Reset dim.
    - Soon with `At` (server time) adds a live "Awakens in m:ss" line and stays 6 s; the others stay 3.5 s.
  - Rooted: the pill "Rooted: break the roots!" at y 0.45 while the player's `RootUntil` is ahead (attribute
    signal plus the 0.2 s tick).
  - A Dodge refused with the Correction reason "Rooted" (B) shows the hint "You are rooted! Break the roots"
    (UIController `REJECT_HINTS`).
- **EffectsController**, fields as agreed with B:
  - `TelegraphCone { Position, Direction, Range, Angle (deg, full width), Duration }`: a red wedge fan (WedgeParts)
    that darkens over the wind-up, with a rim on the far arc. Angle 360 falls back to the disc.
  - `RingWave { Position, StartRadius, EndRadius, Speed, Width, Delay }`: an amber ring pulses at StartRadius for
    Delay, then a 0.9-tall amber band runs out linearly at Speed.
  - `SafeZone { Position | Positions (max 8), Radius, Duration }`: a pulsing leaf-green disc with a bright rim, a
    faint light column, rising green motes and a PointLight.
  - `Tether { From, To (Model or BasePart), Duration, Kind }`: a green flowing Beam. It ends for good after
    Duration, or the moment either model leaves the workspace or its Health attribute drops to 0 (event-driven).
    B pools sprouts, so a returning model never revives a beam. A repeat for the same live pair extends it.
  - `Hit { Position, Amount, Heal = true }`: green "+N".
- **Hidden quests** (E's rule): `QuestInfo.isHiddenStart(def)` (Type "Hidden", no or empty Requires).
  `canAccept` returns false with "Hidden" for those, so there is no "!" marker, no offer, no Accept and no locked
  row. Active ones show normally ("?" when ready). The log and tracker tint Hidden titles leaf green
  (`QuestInfo.HIDDEN_COLOR`); the log's type line too.
- **Inventory**: tab label `Quest = "Quest"` (10 tabs, the list already scrolls).

## Slice 8 client wiring: Social, trade and guilds (2026-12-15)
Static checks only; no Studio, no commits. J's modules don't exist yet, so everything mounts optionally (UIController
`optionalUI`), the same pattern as Slice 6.
- **UIController hooks** (documented in its header):
  - `Menus.Guild = GuildPanel.new(gui, registry)`: key G, the 6th menu button.
  - `Menus.Trade = TradePanel.new(gui, registry)`: no key or button. `_wireTrade` listens to `TradeState`:
    - a view opens the panel (`OpenMenu("Trade", view)`) and calls `panel:SetView(view)` if the panel has it;
    - nil closes it silently;
    - when the player closes it any other way (close button, Esc, another menu), `TradeCancel(id)` is sent and
      late views of that trade are ignored until the server's nil.
  - `Menus.GuildCreate = GuildCreate.new(gui, registry)`: `INTERACTION_MENUS.GuildRegistrar = "GuildCreate"`, so it
    closes on walk-away like the other prompt menus.
  - `PlayerMenu.new(gui, registry)`: an overlay built after the panels (draws above them), not in `Menus`, so
    OpenMenu never closes it.
  - `SocialMarkers.new(slot, registry, { Touch })`: a full-canvas slot below the panels, in both places.
  - Chat: `ChannelTabsConfiguration.Enabled = true` (pcall).
- **InteractionController**: kind `GuildRegistrar` -> `Opened("GuildRegistrar", {})`.
- **InputController**: `G` = `ToggleGuild`; gamepad has no binding (menu button only).
- **HUD**:
  - `opts.OnGuild` adds the 6th button with a banner placeholder: a cloth on a rod with knobs, a swallowtail notch
    and a gold diamond. There is no pole through it, so nothing reads as a cross.
  - PC column y 100..370; the existing wrap still applies.
  - Phone row x 8..326, chips x 334..484. The phone canvas is ~720 design units wide at every phone size, so the
    row never wraps.
  - `HUD.ChipsRight` gives where the phone toasts may start.
- **Toasts**:
  - `SetMinLeft`: UIController puts phone toasts at ChipsRight + 8 (492 with 6 buttons). The column narrows to fit
    (200..260), so it no longer overlaps the chips.
  - `Notify Trade/Guild { Event, Text }` become toasts: trade gold, guild green, Declined/Cancelled/Left dim,
    Kicked/Disbanded red.
- **Widgets for J**:
  - `Widgets.slot` (Set({ Text, Color, Count, Corner, Dim }) or nil, Flash(), SetSelected);
  - `Widgets.slotGrid { Columns, Rows, Size, Gap, OnClick(index) }`;
  - `Widgets.swatches { Colors, Names, Columns, Size, Selected, OnSelect }` (+ SetDisabled for the other colour);
  - `Widgets.toggle { Text, Width, Value, OnChanged }` (Set, SetEnabled).
- **Chat collision**: the chat window is bottom-right (set in the place).
  - PC: there is nothing of ours there (skill bar bottom-centre, tracker top-right). A narrow window (< ~1000 px)
    could let a wide chat box touch the right end of the skill bar: eyeball it.
  - Phones: the chat covers the touch cluster only while it is open.

# Combat juice pack, client side (2026-12-16; static checks only, not committed, not played)
Review plan item 3 (`docs/reviews/2026-12-game-review.md` section 5). B's server fields are in (see B's notes, "Combat
juice pack"): Hit `Target, Kind, School, Element, Heavy, Killing, Blocked, Knockback`; PlayerHit `Attacker, Heavy,
Unblockable, Killing, Knockback` (velocity); MonsterDied `Model, Boss, Elite, KillerId, Crit...`; Swing `School`.
Concept frames for the owner: `concepts/26-combat-juice/` (PNGs plus `combat-juice.html`, a looping sequence).

New modules (all in `src/client/Controllers/`, none is a bootstrap controller, ClientBootstrap stays untouched):
- **CombatVfx**: `Slash` (crescent of 12 tapered segments, white core + school-colour edge, swept in 0.05-0.07 s,
  gone in 0.16-0.2 s), `Spark` (BillboardGui 6-point star, rays at 90/30/150 deg, never a "+" or an "X", round glow,
  6-10 chunky neon shards; `light` = star only), `SpeedLines` (16 radial lines, crit), `Cracks` (jagged lines in
  #3B3F5C plus a shock disc, melee heavy), `Element` (Frost crystals, Fire tongues + embers, Storm zigzag bolts,
  Celestial motes). School colours Sword #C8413A, Daggers #7A4FB5, Bow #4E9A4A, Staff #3C78C8. Touch devices get
  ~55 % of the parts and particles.
- **HitFeel**: `Stop(duration, target, includeSelf)` freezes animation tracks (AdjustSpeed 0, restored after; one
  shared end time), `Flash(model, color)` a Highlight for 0.12 s (max 8 at once), `Kick(degrees)` FOV punch with a
  Back spring. Durations: normal 0.05, heavy 0.10, crit 0.12, heavy crit 0.16; a killing blow at least 0.10. Ranged
  hits freeze only the target.
- **SoundController** + **SoundLibrary** (all ids) + **ClientSettings** (Music, Sfx, Shake Full/Reduced/Off, HitStop).
  SoundGroups FrontierSfx / FrontierMusic; `Play(name, at?)` (Vector3, part or nil = 2D), max 24 voices, the same
  sound at most every 0.04 s, PlaybackRegion slices of longer files. Music by zone every second with a 2 s
  crossfade: dungeon place Ruins (Boss near a living Boss monster), hub Boss (world boss up within 140), Town inside a
  SafeZone part, a `MusicZone`-tagged part's `Track` attribute (for H), else Meadow. Started by EffectsController and
  put in the registry as `registry.SoundController`.
- Audio is only Roblox partner libraries (ProSoundEffects, APMOfficial, DistrokidOfficial), picked by name through
  the Studio asset search: **nobody has listened to them yet**. `MonsterDeath` is empty (no licensed creature sound
  found); StaffCast and BossDeath are stand-ins.

Wiring:
- EffectsController: `Slash` uses CombatVfx + swing sounds; `_onHit` (own hit: stop, flash, spark, element, speed
  lines on crit, cracks on melee heavy, kick and shake; others' hits: light star + sound; Target falls back to the
  nearest Monster within 6 studs); `_onPlayerHit` (parry gold spark + 0.08 s stop + kick, block / guard-break spark
  and shake, heavy blows shake 0.38 + kick, the server's Knockback velocity added to our root, capped 120);
  MonsterDied sound (boss: big shake + kick); LevelUp sting; bow / staff release sounds for our and others' shots;
  `Shake` scales with the setting; crit numbers 46 px with a 3 px outline, new "Heavy" number 32 px.
- CombatController: `Effects:Dodge(character)` after the local dodge (whoosh).
- UI: `Widgets.slider`; new `UI/SettingsPanel` (Menus.Settings, opened by a "Settings" button in the Character
  panel header); `Theme.button` plays a click; `OpenMenu` plays a soft open; Toasts play loot coins, a sting for
  Rare / Epic / Legendary loot and quest complete.

Storm rule (coordinator): never an X. The two bolts come from separate sectors (left and right of the hit along the
camera's right axis), jitter only outward and only go down, so they meet only at the hit point (a V).
Settings persistence: `ClientSettings.Bind(StateController)` (called in EffectsController:Init) loads
`Data.Settings.Client` on each snapshot / "Settings" replication and sends `SetClientSettings(music, sfx, shake,
hitStop)` 1 s after the last edit. Skipped until `Definitions.SetClientSettings` exists. Proposed to A: schema v6,
default `Settings.Client = { Music = 0.6, Sfx = 0.8, Shake = "Full", HitStop = true }`, migration [5] and the
handler. Landed: A (v6, migration, handler), coordinator (Definitions, CONTRACTS); the coordinator saw a
SetClientSettings call stored in Settings.Client in Greenhaven Play (2026-12-16).
Open: ear-check every sound in Studio. Mesh crescent with a gradient texture could replace the part sweep later (only `CombatVfx.Slash`).

## Zones behind portals, client side (Slice 9, 2026-12-16)

Spec: `I-zones-spec.md` section 6 (C's row). Everything reads `Data/Places` (CurrentKey, Get, Name, Gate, Levels, Color) through the new `UI/ZoneInfo`, which falls back to built-in names, gates, levels and colours if the data lacks them.

- **ZoneInfo (new, UI):** `currentKey`, `get`, `name`, `color`, `levelText` ("Lv 4-10"), `gateText` ("East gate"), `route(target)`, `portalToward(target)` and `placeOf(def)` (where a missing Place means Greenhaven). `route` gives "Whispering Forest - East gate" from the hub, "Greenhaven" from a zone to the hub, and "Iron Hills (via Greenhaven)" from one zone to another. It returns nil for this Place.
- **UIController:** mounts `Menus.Portal = PortalPanel.new(gui, registry)` (optional). PortalPanel hears Notify "Zone" through `PartyController.ZoneEvent`, so UIController does not route it. `INTERACTION_MENUS` has no ZonePortal entry, because the server handles that prompt itself. Once `StateController:WaitForData()` returns and the character is in (or after 6 s), UIController sets the local Player attribute **`ClientReady` = true**; 0.7 s later it calls `ZoneBanner:ShowArrival()`.
- **Toasts:** ignore "Zone". `SetTopReserved` also calls `Toasts.OnTopReserved(reserved)`, which UIController points at the zone pill.
- **ZoneBanner (new, UI):**
  - **Pill:** top-centre, y 8..32, showing a zone-colour diamond, the name and "Lv a-b". It always shows with mouse/gamepad, but only for 10 s after the arrival title on phones. It hides while the world boss strip (or its call strip) holds the top-centre, and never shows in the dungeon Place, whose strip names it.
  - **Arrival title:** shown once per session, centred at y 30%. The name is 48 pt Garamond (40 on phones), over a gold rule with diamonds and a detail line ("Lv 4-10  -  beyond the East gate", or "Town" in the hub). It fades in over 0.5 s with a 1.08 to 1 scale, holds, then fades out over 0.9 s. PortalPanel leaves the title to C.
- **ReplicatedFirst (`src/first`, new):** both files sit directly in ReplicatedFirst. The Rojo mapping `"ReplicatedFirst": { "$path": "src/first" }` is coordinator-owned and not added yet.
  - `ZoneArt.luau` is shared with PortalPanel's teleport screen: `ZoneArt.build(parent, key, opts?) -> (frame, { SetStatus, SetTip })` and `ZoneArt.info(key)`.
  - The art is plain Frames, with no Theme and no Shared: a sky gradient, a sun with a halo, three depth layers per zone (Town, Meadow, Forest, Hills, Ruins) and particles, plus a text block at bottom-left (name, gold rule, levels and gate, a random tip, a status line) and a sweeping progress sliver.
  - Shapes are 45-degree squares and rounded frames only, with no crosses. Peaks and gables come from occlusion: a ground or wall drawn at a higher ZIndex hides the lower half.
  - ZIndex runs 1-70 for the art and 80-91 for the overlay.
  - `ArrivalScreen.client.luau`:
    - removes the default loading screen and adopts `GetArrivingTeleportGui()`;
    - picks the key from TeleportData.To, else from a copied PlaceId table, else Greenhaven, then redraws when `Places.CurrentKey()` disagrees (this covers Studio's DevPlaceMode);
    - waits for `ClientReady` (at least 1.6 s, at most 45 s) and fades out over 0.6 s.
  - Concept renders (HTML mock with the same coordinates): `concepts/27-zone-loading/01..05-<zone>.png` and `06-arrival-title.png`.
- **TravelPanel:**
  - Stones are grouped by Place: this Place first, then Greenhaven, Meadow, Forest, Hills, Ruins. Each group has a header row with a zone-colour diamond, the name, the levels and "you are here". Headers only appear when the stones span more than one Place.
  - A stone in another Place gets the subtitle prefix "-> Whispering Forest" and an info line about the short loading screen.
  - For a cross-Place cast the cast bar waits 12 s for the teleport before giving up.
- **QuestInfo:**
  - `npcPlace`;
  - `objectivePlace`: Talk uses the NPC's Place, Reach uses `Quests.Areas`, Travel uses the Waystone's Place, DungeonClear uses `Places.ForDungeon`, and Kill/Skin use `Monsters[id].Place` when it exists;
  - `nextPlace(data, id)`: the turn-in NPC's Place when the quest is ready, else the first unfinished objective's Place;
  - `routeHint`;
  - `placeStatus(data)`: the strongest marker status per Place.
- **QuestTracker:** shows a "> Whispering Forest - East gate" line in the zone colour under the quest title. On phones it replaces the objective text.
- **QuestDialog:** unfinished objectives in another Place get "(route)" in the zone colour, and the turn-in line gets "(Place)".
- **NpcMarkers:**
  - `ZonePortal` parts and the `DungeonEntrance` gate get a billboard (MaxDistance 220) with the zone name in its colour, the levels and the strongest quest mark of that Place.
  - In a zone, the Greenhaven portal carries the marks of every other Place.
  - `Sealed` (PortalPanel, local) shows "Sealed" with no mark; `Open = false` hides the marker.
- **WorldBossHud (B's Remote notify in the hub):**
  - `{ Remote = true, Event = Soon | Awake | Ended, BossId, At?, Engaged?, PlaceKey, Toast }` drives a call strip in the boss strip's place. It shows the boss name, then "Awakens in 2:31 - Whispering Forest", "Awake in ..." or "Battle underway in ...", and a **Go** button that sends `WorldBossGo(bossId)` (in a pcall) and is disabled for 6 s.
  - Ended hides the strip. The banner plays only when `Toast == true`.

## Portal surfaces: PortalVfx (2026-12-16)

The coordinator approved the plan and budget. HorizonVfx waits for G's anchor list; its contract and budget are in the coordinator thread.

**VfxQuality** (`Controllers/VfxQuality.luau`, new):
- `tier()` returns "High", "Med" or "Low":
  - touch without a keyboard is Low;
  - otherwise Roblox graphics quality decides: Automatic or 6+ is High, 3-5 Med, 1-2 Low.
- `pick(high, med, low)` and `rate()` (30, 15 or 10 Hz).
- `Changed(tier)` fires on graphics slider moves.
- No profile field.

**PortalVfx** (`Controllers/PortalVfx.luau`, new; started from `EffectsController:Start` after SoundController):
- Dresses the `PortalSurface` part inside every `ZonePortal` gate (attribute `Place`) and `DungeonEntrance` gate (`DungeonId`), in the zone's Places colour.
- **Vortex:** a SurfaceGui on both faces of the surface's thinnest axis, with LightInfluence 0, Brightness 1.6, MaxDistance 240, and 24, 16 or 12 px per stud by tier. Inside it:
  - a dark tinted veil;
  - 3 banded discs turning at 16, -28 and 44 deg/s (2 discs on Low);
  - a pulsing core of 3 concentric discs.
  - No crosses: the first core design used two glows on crossed axes, which formed a plus shape, so it was replaced.
- **Swirl texture:** `SWIRL_IMAGE` is empty for now. Set it to an uploaded spiral texture (white on transparent) and each disc becomes that image, tinted and turning.
- **Motes:** one ParticleEmitter over the surface volume, rising, using the built-in `smoke_main.dds` soft puff (not the 4-point sparkle). Rate 12, 8 or 5 per second by tier.
- **Light:** a PointLight breathing ±25%, no shadows. Range 16, 14 or 10.
- **Hum:** APMOfficial "Mid-Tone Drone 51" (1843755486), looped, volume 0.28, RollOff 6..55 studs, on the FrontierSfx group so it follows the SFX setting. Pitch is 0.90 to 1.08, picked per zone. It plays within 70 studs of the camera.
- **States:**
  - `Sealed`: grey, discs at 0.15 speed, no motes, no hum, dim light (no light on Low).
  - `Open = false`: nothing.
  - An attribute change, a quality change or a late-streaming `PortalSurface` rebuilds the gate.
- **Budget:**
  - Everything switches off past 240 studs from the camera (checked every 0.5 s).
  - One Heartbeat loop at the tier rate animates only the active portals.
  - Worst case, 4 active gates on High: 8 SurfaceGuis of about 10 frames each, 4 emitters (about 48 particles), 4 lights and 1-2 hums.
- Preview: `concepts/28-portal-vfx/portal-vortex.png`. It's a still of a moving effect, so it reads flatter than it plays.

### PortalVfx upgrade: depth, rim, stream, charge (2026-12-16)

The coordinator said the banded discs looked flat. PortalVfx was rewritten; see its header for the full spec. Changes:

- **Well:** 7 stacked discs that fall from a bright rim (tone +0.35) to a dark centre (tone -0.73), under the swirls, with a small pulsing light at the very centre.
- **Swirls:** 2 layers turning at 22 and -38 deg/s (1 layer on Low).
  - `SWIRL_IMAGE`: G's spiral, white on transparent, tinted per layer. Requested from G; the id is still to be set.
  - Until it arrives, the banded fallback is used.
- **Rim glow:** Beams along the arch outline from `PortalSurface.ArchTop` ("Round" is the default, "Flat" also works).
  - A round top is two quarter-arcs drawn as cubic beziers: CurveSize = 0.5523 r, with the attachments' X axes along the direction of travel.
  - High draws a thin bright line plus a wide faint halo; Med and Low draw the line only.
- **Inward stream:** 10, 8 or 6 attachment emitters spaced evenly by arc length along the outline. Each one's Acceleration points at the surface centre, with a = 2d / 1.4^2, so motes start at rest, speed up and shrink to nothing at the centre.
  - Totals: 24, 14 or 7 per second.
  - ZOffset 1, so the motes draw in front of the well from either side.
  - `MOTE_IMAGE` is G's 6+ point star orb; until then, `smoke_main`.
- **Charge (0..1, eased at 4/s):**
  - Holding the `ZonePortalPrompt` sets 0.35 (`ProximityPromptService` PromptButtonHoldBegan/Ended).
  - Notify "Zone" `Countdown` (PlaceKey, StartsAt), heard through `PartyController.ZoneEvent` (EffectsController now passes the registry to `PortalVfx.Start`), ramps to 1 by StartsAt, on the gate of that Place nearest the player.
  - `CountdownEnded` and `Failed` let it settle.
  - Effects of charge: spin x(1 + 2.5c), core x(1 + 0.8c), rim ring and beams brighter, SurfaceGui Brightness 1.6 to 3.0, stream rate x(1 + 2c), light x(1 + 1.5c), hum pitch +12% and volume +60%.
- **Teleport burst:** `Teleporting` emits 60, 40 or 24 motes outward from the surface, flashes the light (+6) and the well, pops the core, and holds full charge for 3 s.
- **Not done yet:** a CanvasGroup arch clip was not used, because Studio was closed and I couldn't check that it renders inside a SurfaceGui. G instead sets the surface back so the stone covers its corners. Revisit in Studio.
- **Previews (HTML mock):** `concepts/28-portal-vfx/portal-idle.png` and `portal-charged.png`.
- Selene passes (0 errors, 0 warnings) on every file changed for zones and VFX.

### Portal beacons (light pillars, hub plan section 3; 2026-12-16)

Lives in `PortalVfx` (same colours and gate states; it reads the gate's Charge and Flash).

**Anchor:** a part tagged `PortalBeacon` at the pillar's foot.
- Place comes from the `Place` attribute, or from the ZonePortal or DungeonEntrance gate the part sits inside.
- Optional attributes: `Height` (default 180), `RingSize` (16), `Ring = false`, `Color` (overrides the Places colour).
- The anchor must be in a Persistent model, or it streams out far from the player.

**Pillar:**
- Core Beam: 4 to 2.5 wide, texture `smoke_main` scrolling up at 0.35, transparency 0.1 to 1 at the top.
- Halo Beam: 14 to 8 wide (12 on Med, 10 on Low), transparency 0.7 to 1.
- Rising motes at 82% height: 4, 3 or 1.5 per second.
- A Neon ground ring (Cylinder, 0.2 x 16 x 16) where a ray down from the anchor hits. The ray ignores the anchor, its gate and the character, so an anchor above the arch still rings the ground.

**Animation:**
- Always on, with no range cutoff, updated at 10 Hz.
- Brightness factor = pulse (±12%) x night (x1.4 when ClockTime < 6 or > 18.5) x (1 + 0.8 charge + 1.5 flash) of its gate.
- Sealed: grey, transparency +0.35, no scroll, no motes, ring 0.85. Open = false: none.
- A rebuild runs when the gate's Open or Sealed changes.

**Budget for 4 pillars:** 8 beams, 4 emitters (about 20 particles alive), 4 parts, and 8 NumberSequences rebuilt every 0.1 s.

**Ruins is violet everywhere** (hub plan, section 2):
- ZoneInfo's fallback and ZoneArt's Ruins palette (violet dusk) are updated.
- `Data/Places.AncientRuins.Color` is still orange (235,170,70), and it wins in game. The coordinator needs to change it to (150,100,220).

Previews: `concepts/29-portal-beacons/beacons-day.png` and `beacons-night.png`; Ruins loading screen re-rendered.

**Follow-up from the coordinator, 2026-12-16:**
- **Ruins colour:** it is 150,100,220 everywhere. That's the Places value, and I matched my ZoneInfo fallback, the ZoneArt palette and the mocks to it.
- **Charge brightness:** a fully charged gate keeps its zone colour and no longer washes out to white.
  - Well brightness at full charge: 1.6 to 2.1 (was 3.0). The light rises x2.0 (was x2.5).
  - The core dots are tinted (tone 0.4 and 0.7) and now grow x1.45 (was x1.8).
  - The coloured rim ring, beams and stream carry the charge instead.

### G's textures wired, HorizonVfx built (2026-12-16)

**PortalVfx textures:**
- `SWIRL_IMAGE` 102161461239007; `MOTE_IMAGE` 139439831728073.
- Burst spark 128814421242578; beacon core smoke 96209249526060.
- G's PortalSurface is tinted glass (so the gate reads in Edit mode). The client sets its `LocalTransparencyModifier` to 1 and draws the well in its place, so an unopened gate shows an empty arch.

**`Controllers/HorizonVfx.luau` (new; started from EffectsController:Start):**
- Covers G's 19 anchors (models/town/horizon/Horizon.json "vfx"), plus HorizonBob islands and a dusk/night shooting star. The file header has the contract and budget.
- High uses 7 emitters (about 350 particles alive), 11 beams and 4 lights. Low uses 4 emitters (about 90 alive) and 5 beams, with no lights, no light shafts, a still aurora and at most 3 bobbing islands.
- Range cutoff is 4,000 studs, not the planned 1,500, because the horizon sits 700 to 2,600 studs out. The other pause rules are as planned: behind the camera, indoors (an `Indoor` tag or a roof within 20 studs) or before ClientReady.
- Canopy, VolcanoGlow and Runes pulse the Neon parts named MoonwoodGlow, LavaGlow and RuneGlyphs in their model by darkening their colour locally. Runes only use the parts inside the anchor's box. The original colours are restored on destroy.

**Still to check in Studio:**
- Aurora curtain: does it stand vertical with its bright edge down? Assumes a FaceCamera-off beam faces its attachments' Y axis; flip `AURORA_FLIP` if the edge is up.
- Waterfall: does the texture scroll downwards? Negate `WATERFALL_SPEED` if not.
- Bird and cloud scale at 700 to 1,300 studs.

**DeepLevels (I, 2026-12-16):** `ZoneInfo.levelText` appends " \u{B7} deep a-b" when the Place has `DeepLevels`. That reaches the ZoneBanner pill, the arrival title, the NpcMarkers gate billboards and the TravelPanel headers. ZoneArt hard-codes the Forest subtitle. Level colours still use `Levels` only.

### First in-game capture (2026-12-16, H's staged Forest gate, Greenhaven Play; stopped, not saved)

Frames are in `concepts/28-portal-vfx/ingame/`.

**Gate fill mesh:** G's gate has a Neon `Glow` mesh filling the opening, which covered the whole well.
- PortalVfx now hides `PortalFill` locally, or `Glow` until G splits the fill out of it as `PortalFill`.
- With it hidden, the vortex reads as designed.

**Textures:** G's mote, spark and smoke ids fail on ParticleEmitters and Beams ("No asset content representation found"). The swirl works in an ImageLabel.
- PortalVfx and HorizonVfx use `smoke_main` until G re-uploads them as Image assets.

**Not captured:** a prompt hold triggered from a script didn't start the server countdown, so the charge state and burst still need a capture with a real hold.

**Studio capture tips:**
- Moving the character with a script works.
- The Studio MCP plugin resets a Scriptable camera after `execute_luau`, so pass `camera_position` and `look_at_position` to `screen_capture` instead.

### Marker fix, waterfall close-ups, sprint client, compass strip (2026-12-16)

**Gate marker:** the "Greenhaven" text in the capture frames was the HUD zone pill, not the gate marker. The marker reads the gate's own `Place`, but `GetBoundingBox` included the invisible PortalBeacon floating over the arch, which pushed the marker about 20 studs up and out of frame. `NpcMarkers.topOffset` now measures visible parts only (`Transparency < 1`).

**Waterfalls (HorizonVfx), close-up level of detail within NEAR_RANGE = 650:**
- A third sheet layer, spray at the lip, a mist cloud where the sheet fades out, and a faint water loop (ProSoundEffects "Waterfall Cu 2", 9120550276, licensed; RollOff 40..650, FrontierSfx).
- A daytime rainbow: 3 FaceCamera arcs (red, green, violet), shown only on the nearest close-up waterfall.
- Budget with 3 near islands on High: 16 emitters (~490 particles), 23 beams, 3 sounds. Far waterfalls are unchanged.

**Sprint, client side (`Controllers/SprintController.luau`, started by InputController):**
- Input: roll-into-run (keep holding Shift 0.35 s after its dodge), double-tap W, or hold Left Ctrl; gamepad L3 toggles; mobile has a Sprint toggle above the thumbstick (MobileControls).
- Roblox's shift-lock moved to Right Ctrl.
- The client sends Net `Sprint(on)` intent, wrapped in pcall until A adds the remote.
- The look (FOV +5 eased through `HitFeel.StepSprintFov`, dust at the feet) follows the `Sprinting` attribute while moving and on the ground. It pauses 0.6 s on Attack, Heavy, Dodge or Skill, and while Block is held.
- `HitFeel.Kick` now springs back to rest FOV plus the sprint offset, so the two don't fight.
- Server side: A (CharacterService) per the contract in the A thread. B calls `CharacterService:SuppressSprint`.

**Compass strip (`UI/CompassStrip.luau`, mounted by UIController and wrapped in pcall):**
- PC: 360 x 18 at y 36. Touch: 170 x 16 at the top.
- Shows the 8 points, gate diamonds in zone colours, gold party dots (a streamed character or I's `PartyPositions` feed, which goes stale after 3 s) and white dots for players within 250 studs.
- Hidden in the dungeon and while the top-centre is reserved.

**Not run in Play yet:** sprint, the compass and the waterfall close-ups wait for H to say Studio is clear for a smoke check.

**Bow aim and sprint (B):** CombatController sends Action `AimStart` when an AimSpeed charge starts, and `AimEnd` when that charge ends with no shot. An early-release Attack sends `AimEnd` before itself; a Heavy clears the hold server-side. The server holds SuppressSprint in between. Both names are waiting on the coordinator to add them to ACTIONS in Net/Definitions.

**Play smoke check (2026-12-16; H told before and after; nothing saved; the horizon was cloned in the Play datamodel only):**
- No client errors; ClientReady is set. The compass strip shows under the pill with letters, and a violet gate diamond scrolls with the camera. SprintDust is attached; sprint stays off until A's remote lands ("Net remote Sprint is not defined yet").
- All 21 horizon anchors start, and near/far switching works (IslandA near: 3 emitters on; IslandB far: off).
- **Fixed: the aurora lay flat.** A test beam showed that a FaceCamera-off beam spreads its width along the attachments' **Y** axis, not across it. The aurora now uses the part's Y, and its sway turns about the vertical. In Play it now reads as an upright band, but small and dim from town at about 3,000 studs. That needs tuning with G: bring it closer or make it bigger and brighter.
- Not settled in stills: which way the waterfall texture scrolls (needs a video), and the rainbow (the close-up shot was at night).
- A stray "rbxassetid://203785492: Asset type does not match" appears 3 times. It isn't in src, so it comes from place content.

**G's textures back on, Glow kept lit, Glint and Lightning (2026-12-16):**
- **Textures:** G's mote, spark and smoke (Images) preload fine on a ParticleEmitter or ImageLabel in Edit. A bare string preload reports Failure, so don't use that as a check. Restored in PortalVfx (MOTE_IMAGE, SPARK_IMAGE, BEACON_TEXTURE) and in HorizonVfx TEX.
- **Gate Glow:** G's Glow mesh, revision 2, is open in the middle, so PortalVfx now hides only a `PortalFill` part (none exist today). Gems, trim and rim stay lit.
- **HorizonVfx Glint (W_CitadelGlint):** one Spark flash (0 -> 30 -> 0 over 0.4 s) every 6-12 s by day. Its emitter is not continuous, so it doesn't count toward the budget.
- **HorizonVfx Lightning (W_Lightning):**
  - One straight bolt between G's Top and Bottom attachments: 3 chained segments on High/Med, 1 on Low.
  - Inner points jitter at most 15 studs and the ends stay fixed. It is never forked or branched.
  - Width 12, on for 0.15 s with a blink.
  - Sky flash: a local ColorCorrectionEffect "HorizonLightningFlash" (Brightness 0.08 fading over 0.4 s), separate from H's.
  - Strikes every 40-90 s at dusk and night only, so its 3 beams never coincide with the daytime rainbow.
- **Not yet seen in Play:** both new effects and the restored textures.

**Play test: sprint end to end, waterfall, rainbow (2026-12-16; H told; nothing saved; horizon cloned in Play only):**
- **Sprint (real key input):**
  - Holding Left Ctrl sets WalkSpeed 26 with `Sprinting` true, FOV 70 -> 75, and dust on.
  - An attack click gives 16 for about 0.4 s, then 26 again.
  - Holding block (Q) gives 16 and Sprinting false; releasing it brings back 26 straight away.
  - Release gives 16.
  - SpeedFlags stays nil (0) over 5 s of sprinting.
  - Not tested: Bow aim (the test character has no Bow; switching school would touch saved data), roots (needs a live CharacterService call), double-tap W and roll-into-run.
  - The validator fired once, as expected, on my own server-side test teleport: "moved 915.6 studs in 1.01 s".
- **Waterfall at noon from about 350 studs:** the near set is on (spray, mist, cloud, sound playing) and the rainbow shows as a soft arc around the falling water.
- **Scroll direction checked:** a test beam showed that a positive TextureSpeed moves the texture from Attachment0 toward Attachment1, so the waterfalls run downhill as built.
- **Aurora V edge (AURORA_FLIP):** still not settled; a daylight test was unreadable.
- Note: the MCP plugin resets a Scriptable camera, and the MCP video capture needs ffmpeg, which isn't installed. Timed stills of a slow Stretch beam worked instead.

**ridge_goat gait and aurora layout (2026-12-16):**
- **MonsterAnimator GAITS `ridge_goat`** (G's values, to tune by eye): Trot, Stride 0.9, Bob 0.07, Pitch 4.5 deg, Roll 1.5 deg, Breath 0.014. That's a shorter stride than the wolf (1.3), so it takes quicker, choppier steps, with more head nod and less roll. Not yet seen in Play.
- **Aurora:** G moved both curtains behind the western ridges, one on each side of the W peak:
  - Aurora1 at 302 deg, 2,300 out, y 1,150;
  - Aurora2 at 236 deg, 2,450 out, y 1,180;
  - both 2,048 x 1,000, covering about 15-35 deg of elevation.

  No code change was needed. The night capture (also needed for the AURORA_FLIP edge) waits for a Studio slot from H, who owns Greenhaven during the round-town rebuild.

**Night aurora capture (2026-12-16; H's slot; nothing saved):**
- G's new layout (one curtain on each side of the W peak, about 15-35 deg up) sits well in the frame.
- **Fixed in code:**
  - The curtains were near-invisible at 2,300+ studs because the Atmosphere haze washed them out: `AURORA_BRIGHTNESS = 4` (Beam.Brightness).
  - The texture's bright edge came out on top: `AURORA_FLIP = true`, so the bright lower edge now has rays rising from it. Checked by overriding the attachments live.
- The sway now turns about the attachments' Y (vertical either way).
- Asked G (optional) to fade the texture's top and U ends, so the SW sheet loses its straight panel edges.
- No ridge_goat spawns in Greenhaven, so the gait still waits for an Iron Hills test.
- Note: the effects pause while the real camera faces away. The MCP screen_capture camera doesn't count, so turn the client camera first, wait about 1 s, then capture.
- **Aurora v2 texture** (G, 125014813475082): the top and U ends fade, the bright lower edge is unchanged, and the flip stays. The curtain still tiles about once and scrolls, so the faded U ends drift across it as soft gaps between rays, which is intended.
- **G's near sky islands** (SkyIslandA, B, C, staged in ServerStorage): HorizonVfx picks them up with no change.
  - The hero fall is about 230-330 studs from the plaza, inside NEAR_RANGE (650), so its close-up set and rainbow run from town. SkyIslandB's small fall (4 wide) scales with its width.
  - Low tier: bobbing islands are now sorted biggest first (model extents), so the 3 kept are the large ones (SkyIslandA plus the far islands), not an arbitrary 3.
- **Coordinator follow-up (hero fall):**
  - SkyIslandA's fall is 230-330 studs from the plaza and N avenue, inside NEAR_RANGE 650, so no change was needed.
  - Low bob cap: re-sorted every 5 s by distance from the camera (replacing the size sort), so the islands nearest the camera keep bobbing; a far one that drops out holds its height.
  - Close-up waterfall sounds now follow distance only (`setNearSounds`), so turning away no longer cuts the sound.

**Hero island capture (2026-12-16; H's window; nothing saved; shots in concepts/25-town/islands/ingame/):**
- The near set runs from town: SkyIslandA's fall gets spray, mist, cloud, a playing sound and the rainbow; SkyIslandB's fall gets its near set too.
- **From the plaza/spawn (-230, 242):** the fall is hidden by roofs and the obelisk; only the island top shows (01). Passed to H/G as a layout note.
- **From the N avenue:** the fall reads well, running down the cliff face with the rainbow at its base (02).
- **From the Viewpoint (~95 studs):** the rainbow read as flat solid stripes over the dark rock, and the mist bloomed into a white blob (03). Fixed and checked live (04, 05):
  - Rainbow bands are wider (0.18 r), so the colours overlap and blend.
  - Rainbow opacity scales with camera distance: 0 under 40 studs, full from 150 (`RAINBOW_NEAR` / `RAINBOW_FULL`), so the Viewpoint gets about half.
  - Mist and cloud are grey-white (`MIST`, under the Bloom threshold) with LightInfluence 1; the cloud peaks at 0.78 transparency and the mist at 0.65.
- **Rainbow removed** (owner: too much): the arcs, their Update, the nearest-fall pick, RAINBOW_NEAR/FULL and the a.Rainbow state are all deleted from HorizonVfx, with no beams built. Spray, mist, cloud and sound are unchanged. The High peak with 3 near falls is now 20 beams.

**Spinner for windmill sails (2026-12-16; `Controllers/Spinner.luau`, started by EffectsController):**
- Tag `Spin` on an anchored BasePart (turns about its centre) or a Model (turns about its pivot).
- `Axis`: "X", "Y" or "Z" in the part's or pivot's own frame, or a Vector3; default "Z". `RPM`: default 4, negative to reverse.
- Local only. Turns within 600 studs of the camera (checked every 0.5 s), every frame on High and Med via BulkMoveTo for parts and PivotTo for models. On Low it stops where it is. Attribute changes apply live.
- Contract sent to G. G or H split and tag the sails in Greenhaven and the Meadow. Not yet seen in Play.
- **Spinner `SpinRange`** (optional per instance, default 600): the windmill seen from the Meadow camp sat right on 600, so H or G set it to about 1000 there. It re-reads live; the Low pause is kept.
- The Meadow console warning "86603724386143 no asset content representation" (x9) is not in src, models or default.project.json, and no client code builds that id. Most likely a Decal-type id used as an Image or mesh texture in place content.

**Stage 1: monster deaths and flying rewards (2026-12-23; code only, NOT tested in Studio):**
- **`Controllers/DeathBurst.luau`** (new; replaces `EffectsController:DeathPuff`):
  - The body flashes (a glowing copy of its visible parts), then breaks up into 6-point sparks and leaf-like flecks in the zone colour, which spread, rise and fade in about 1 s.
  - Bosses: 2.6 times the count, bigger, about 2 s, with a second spark wave.
  - Skinnable animals: 60% of the flecks, starting on the upper half of the body and only rising. Nothing touches the carcass or its prompt.
  - Low tier, or a model that is already gone: one soft round glow instead of the copy.
  - Flecks alive at once: 120 / 70 / 28 (High / Med / Low). ClientSettings.Shake Reduced or Off softens the flash.
- **`Controllers/RewardFlight.luau`** (new): XP motes, coins and item tokens pop out, hang, then fly to the character's chest.
  - Fliers at once: 60 / 36 / 16. Past half the cap each reward sends one flier; at the cap the toast shows at once.
  - Toasts show as the coin or item lands, at the latest 2.2 s after the loot arrives (DEADLINE). The HUD numbers and XP fill are always the server's; a landing only pulses the XP line or the coin.
  - Item tokens show initials in the rarity colour, like the inventory, because Data/Items has no icons. They use `def.Icon` once it exists.
- **Where rewards start** (updated 2026-12-23, after the server field landed): see "Position on loot" below.
- **Review of the CharacterAnimator hook in Slash:** see the report to the coordinator. The main point: extra Heavy or Skill hits call Slash again, which restarts the clip. Fixed below. (The delay on later hits, first reported as wrong, is right.)
- **To check in Play:**
  - whether `payload.Model` still resolves when MonsterDied arrives (the copy flash) or the glow is always used;
  - sparks appear at the new spot when an emitter is reused;
  - the flecks read as leaves; coins against the Meadow's gold flecks, XP motes against the Forest's green ones;
  - wolf or rabbit: carcass and Skin prompt readable straight away;
  - toasts land with the coins, also when you die mid-flight, and once each;
  - several kills at once, a boss kill, a party member's kill, a max-level kill (no XP), a shop sale;
  - phone emulation (Low): token size and frame time.

**Stage 1: ambient life and nature sounds (2026-12-23; code only, NOT tested in Studio):**
- **`Controllers/AmbientLife.luau`** (new; started by EffectsController). Works from tags in any Place; the full contract is in its header. Agreed with H, whose 11 boxes are in `meadow_slice_layout.json` under `ambient`.
  - `Sway` (SwayAngle, SwayPeriod, SwayRange): plants lean about their pivot, gusts run downwind (`workspace.GlobalWind`). The nearest 120 on High and 50 on Med, at 30 / 15 Hz; off on Low. Parts with collision stay still.
  - `Ambient` + `Effect`: Butterflies, BirdFlock, BirdsTakeoff, Leaves, Sound (Count, Color, Trigger, Fall, Sound, Near, Far, Volume).
  - One part pool for creatures and leaves: 120 / 80 / 40 parts (High / Med / Low). Butterflies, birds and birdsong rest at night.
  - One voice per sound name, placed at the nearest point of the nearest box, so the three stream boxes make one sound.
- **`HorizonVfx` Waterfall options** (for G's modelled falls): `WaterSheet` = false drops our falling water and keeps mist, spray, cloud and sound; `SoundVolume` (default 0.35); `SoundFar` (default 650). Without them nothing changes for the existing falls.
- **Sound ids** (`SoundLibrary.Ambient`, and `Sfx.BirdTakeoff`). All ProSoundEffects, free, chosen by description only; nobody has listened to them:

| Key | Asset id | Name | Note |
|---|---|---|---|
| Waterfall | 9120550276 | Waterfall Cu 2 | 55.6 s, already used by HorizonVfx |
| Stream | 9119646356 | Stream Bed 2 | 41.7 s, not marked as a loop: listen for the seam |
| Birds | 9112831292 | Morning Birds 1 | 36 s loop, chirping only |
| Wind | 9112777807 | Farmland Presence 1 | 36 s loop; wind through vines with light insects and very distant traffic. No clean wind found in the partner libraries |
| BirdTakeoff | 9113444620 | Bird Wing Flaps Pigeon Two 1 | 2.1 s |

- **To check in Play:**
  - sway: pivots at the base, no jump when plants start or stop, whole trees only if G splits crowns from trunks;
  - butterflies, flock and leaves read well at their real distance; the flock clears the oak crown;
  - ford birds sit on the ground, fly away from the player, come back later;
  - sounds: levels against the music, loop seams, falls loud within about 40 studs, stream following along the bank;
  - falls with `WaterSheet` = false: mist and spray sit right on G's model;
  - phone (Low): no sway, frame time at view 4; Med and High frame time with 120 plants moving.

**Position on loot, death clip order, repeated Slash (2026-12-23; code only, NOT tested in Studio):**
- **Position on loot:** kill loot now flies from the server's `Position`. Loot without one (shop, gathering, chest, skinning) shows its toast at once again. XP has no position: it waits 0.05 s and leaves with the loot of the same kill. Only XP from a kill that dropped nothing is still matched by guess.
- **Death clip order** (B's handover, my timing): B plays the clip on a local copy (the "actor") and hides the server's Corpse until it ends; B calls `HitFeel.Flash(actor, nil, 0.16)`, then the sparks and flecks rise when the body lands. My standing flash copy is skipped. Rewards still pop at the kill. The carcass part and Skin prompt are untouched.
  - `DeathBurst.Play(payload, clipDelay?)`. EffectsController asks `MonsterAnimator:DeathDelay(payload)` (seconds, or nil for no clip) if the method exists; until B adds it, every death looks as before.
- **Repeated Slash:** only strike 1 of a Heavy or Skill starts the body clip; later strikes draw their arc and sound, each on its own server hit (HitDelay + HitInterval).
- **To check in Play:** two kills in one swing send each monster's loot from its own body; shop and gathering toasts are instant; the Sword Heavy and every skill look unchanged; with B's wolf, one body only, flash on it, flecks after it lands, Skin prompt usable during the clip.
- **State:** B's actor handover is accepted; B still has to add `DeathDelay` and the flash call. When there is no clip, the flash copy now keeps Bones, so a rigged body flashes in its pose (untested). B added the same strike-1 guard inside `CharacterAnimator:PlaySwing`; the two agree, so either one can go later.

**Posture bar, Break moment and synergies (2026-12-23; code only, NOT tested in Studio):**
- **`UI/PostureBar.luau`** (new): one thin bar for the nameplates of elites and bosses, the world boss strip and the dungeon strip. Pale gold, bright from 75%. While `ExposedUntil` is ahead it turns into the countdown and drains to empty.
  - Nameplates of elites and bosses are 7 taller. In both strips the HP bar is a little thinner to make room, and the label reads "Exposed 3.2".
- **`Controllers/BreakMoment.luau`** (new): "BREAK" over the monster, a draining bar, seconds left and the damage bonus. Above the nameplate; at the middle of the body for bosses taller than 9 studs.
  - `Effect("PostureBreak")` is unreliable, so `ExposedUntil` is the backup: without the effect the same countdown shows as "EXPOSED". A boss's own Exposed window shows that way too.
  - EffectsController adds a gold flash, a star spark, speed lines, ground cracks, the sound, and a shake and kick within 60 studs (the Shake setting applies).
  - Sound `PostureBreak`: the parry clash 9119747138 pitched down to 0.6-0.66. No new asset; not listened to.
- **Specialization panel:** a fifth entry, Synergies. School buttons went from 56 to 48 tall so all five fit. Six rows: both schools' mastery, the text, and Select / Active / Locked. Tap to choose, tap the active one to turn it off. A refusal shows its reason in the line above the list for 4 s, or as a hint if the panel is closed.
- **`UI/SynergyBadge.luau`** (new): the active synergy left of the PC skill bar, and in the free corner above Swap on phones. Two letters and an edge in each school's colour, since there is no synergy art yet.
  - Duelist ready: the badge lights up, says CRIT and drains until the crit is used or runs out; "Crit ready" pops over our own head.
- **Toast** for each id in MasteryUp `Synergies`.
- **Not done:** B's optional weak-point flash (`Hit.WeakPoint`) and synergy flourish (`Hit.Synergy`).
- **To check in Play:**
  - Posture fills, decays and breaks on slime_king, ancient_spider, the Warden and the Guardian; the drain ends with the window;
  - BREAK and the nameplate don't overlap at near and far range, nor cover damage numbers on tall bosses;
  - both strips on a phone: HP and Posture still easy to tell apart, "Exposed 3.2" not cut off;
  - choosing, switching off, refused in combat, locked; the panel at phone size;
  - the Duelist cue after a parry and a perfect dodge, and that it clears on the crit;
  - PostureBreak sound level.

**Monster Specials: Thorn projectile and marked wind-ups (2026-12-23; code only, NOT tested in Studio):**
- **`Thorn` style in ProjectileVisuals:** a dark wedge with its sharp edge forward (0.34 x 0.5 x 2.4), a short sickly-green trail, a faint green light and a green impact flash. New style options: Wedge, Solid, TrailTime, Glow. The other projectiles look the same as before.
- **Special wind-ups** (payload `Special`): the ground marker is violet instead of red, and the attack's name shows over the monster for the wind-up, within 70 studs. Normal attacks stay red with no name. `AttackKind` is not used by the client effects.
- Merged two identical branches in ProjectileVisuals, which cleared the old selene error there.
- **To check in Play:** the thorn flies sharp end first and is visible in the dark forest and on a phone; violet reads clearly against grass, snow and the Ruins floor, next to red; names don't overlap the nameplate; a parried or killed monster doesn't keep its name on screen.

**Play test in the Meadow (2026-12-23; nothing saved in the Place, test profile reset to level 1 / 100 gold):**
- **How it was tested:** kills, Break and level-ups were driven by a temporary server script; effects were frozen at chosen moments for stills. The computer was overloaded (Blender and two Studios), so motion and frame rate could not be judged properly.
- **MCP capture limit:** `screen_capture` leaves out BillboardGuis with AlwaysOnTop (damage numbers, BREAK, attack names, prompts). They were checked with AlwaysOnTop off on live copies.
- **Fixed:**
  - `MonsterDied.Model` was nil on the client, so the body flash never played. DeathBurst now takes the body from the models removed in the last second (`bodyOf`).
  - Burst too thin: more and bigger flecks and sparks (20 / 12 / 7 flecks per kill, caps 150 / 84 / 36).
  - The coin was a flat yellow blob: now a drawn, spinning coin. XP motes read as cyan: now emerald. Item token lighter.
  - Special markers read as pink: deeper violet.
  - BREAK ran into the zone pill on short screens: now just under the nameplate.
  - A dead monster's ground marker stayed: it now fades with the monster (`dropWithSource`).
  - Flock too small to see: 2.3 instead of 1.25. Birds and Wind files are very quiet: volumes 1.1 and 1.2.
  - Pools are filled a few seconds after joining, so the first kill doesn't build everything at once.
- **Passed:** loot flies from the right body with four wolves at once; toasts land; carcass readable and Skin prompt live within 10 studs; Posture fills and breaks; countdown; Pounce fired by the real AI with its name and marker; synergy choose, locked, in-combat refusal, unlock toast, badge, Duelist cue; no level drop at any loop seam; phone (Galaxy A06, Low): panel, badge, toasts and buttons don't overlap.
- **Cost:** about 1 ms of script or less per kill on this machine (median). Not a phone number.
- **Still open:** real phone frame rate; listening by ear; Break by parries; Belly Flop from the real AI; falling leaves and sway (nothing tagged yet); High frame rate in motion.
- **Sounds for I** (SoundLibrary): NoteStone 9126072040, Splash 9125702987, FireLight 9112780561 (first 1.4 s only), Horn 9113888382 (a conch pitched down). NoteFrog is empty.

**Boss presentation (2026-12-23; code only, NOT tested in Studio; brief: B-to-C-boss-feel.md):**
- **Intro:** `UI/BossCard.luau` (new) shows the name and subtitle upper centre; the dungeon and world boss banners wait until it ends. The camera push is `HitFeel.Push`: field of view only (8 degrees), scaled by the Shake setting, within 120 studs. It never moves or locks the camera.
- **Death:** `Controllers/BossFx.luau` (new) topples the server's still copy (found by its `DeathShow` attribute, since "BossDefeated" is unreliable): it sways, falls, lands at 1.25 s with a thud, cracks and shake, then fades while the death burst rises. Players within 90 studs get a 0.3 s hit-stop and a small zoom. A client can't slow the world down, so "slow motion" is that hit-stop on our own character.
- **Loot after the fall:** `RewardFlight.Hold`. It also starts by itself when a tagged Boss is at 0 Health, because loot can arrive before the effects. The world boss reward has no Position and is held too.
- **Sounds:** one key per boss move, from partner-library sounds (four files new to the library: 9119042093, 9120817644, 9120965080, and the conch 9113888382 reused), told apart by pitch. Nobody has listened to them. No roar found: BossDeath keeps the placeholder, plus a rock fall at impact.
- **Last Stand ring:** red from 16 studs to 90 (drawn), a green bright-edged safe band from 6 to 16. The band's inner edge is a fixed share (0.375) of the ring's radius, because the payload doesn't carry it: change `SAFE_BAND_FROM` if Dungeons.LastStand changes.
- **Shield stance:** a pale-blue wall over the guarded angle while `ShieldUntil` is ahead; bigger clang for `GuardBlock` with `Shield`.
- **Weak attack** after a Break: washed-out red marker. RingWave stays amber.
- **Root Prison:** `UI/StruggleButton.luau` (new), 112 round, tap or hold, E / Space / gamepad A; the ring eases toward the server's value.
- **World boss strip:** "Reward secured" tick, name in red while Enraged, events Wall2 and Enrage. The enrage line shows once: the world boss through its Notify, the Warden through BossCard.
- **To check in Play:** intro card on PC and phone; push with Shake Full / Reduced / Off; the fall direction and ground contact for both bosses; toasts after the fall, once each; the ring meets the 6-stud disc and the band reads as safe; shield wall follows the boss and matches the real guard angle; struggle by tap, hold and gamepad; sounds told apart; banner after the card; part count of the ring on a phone (about 150 parts for 1.2 s).

**Armour UI (2026-12-23; code only, NOT tested in Studio; note: A-armor-patches/UI-NOTE-C.md):**
- **Character panel:** 684 wide (was 600) with a column of four slots (Helmet, Chest, Boots, Accessory). A worn piece shows initials in its rarity colour, a border in its quality colour and its +level. Clicking opens the inventory on that piece; an empty slot opens the Armor tab filtered to it. All stats now include armour; the four main ones also show the armour part in green.
- **Inventory:** Armor tab; the Weapons tab label is now "Arms" (it said "Gear"). One Equip / Unequip button. Stats as DEF / HP / STA / STR / AGI / INT, three to a line, with green or red differences against the worn piece. Worn pieces are marked E.
- **Forge:** the Craft list has headers: weapons, then Heavy, Light and Arcane armor with the school each suits. Craft and Enhance show armour stats; Enhance now previews the next level for weapons too.
- **Shop** sell tab shows armour stats. **Settings:** "Hide my armor", side by side with Hit-stop so the window still fits a phone.
- `ItemInfo`: isArmor, armorStats, armorPiece, gearStats, statParts, statText. `equippedSlot` also returns armour slots, so Sell and Dismantle block worn pieces.
- TradePanel, QuestInfo and PlayerMenu needed nothing: they show no damage for armour.
- **Finding for A and the coordinator:** armour bonuses are rounded to whole numbers, so many Enhance levels change nothing. At Standard quality a base stat of 2 grows only at +5, and one of 1 only at +10. The Forge says "no change at this level".
- **To check in Play:** the 684 panel on a phone; equip, swap, unequip, refused in combat; a comparison across two sets (up to six stats); long names in the Forge headers; Hide my armor round trip.

**Mount hooks for I (2026-12-23; code only):** hold D-pad Down = `ToggleMount` (its tap, the potion, now fires on release); touch Mount button right of Sprint, shown while `MountReady` or riding; SprintController leaves FOV and dust alone while the character attribute `Mounted` is set; `MountCall` 9113442509 (a goat bleat); `Hoof` is a stand-in body thud (9113525643), no single hoof step found.

**Awakening, look screen, Origin button, world lines (2026-12-23; see "Tested" at the end of this block):**
- **Armour stats:** at most one decimal, no trailing ".0" (`ItemInfo.statNumber`), in the inventory, forge, shop and character panel. Differences under 0.05 are float noise and are not shown. "No change at this level" stays for the few levels where nothing moves.
- **Full-screen pages:** `UI/FullScreen.luau` is the shell: its own ScreenGui one layer above the HUD, opaque to the edges of the display, a `Safe` frame equal to the main canvas, a short curtain instead of a hard cut, world prompts off while it is open. UIController treats a page as a menu (`Menus.Awakening`, `Menus.Look`). Server "Message" lines go on the open page, because the toasts are behind it.
- **`UI/HeroStage.luau`:** the hero in a ViewportFrame: plinth, optional old stone with veins that fill with light, glow, drifting motes, drag or right stick to turn. Any character model works: it clones the character, reads its joints (Motor6D, Weld, WeldConstraint, AnimationConstraint) once, then places every part itself with a small at-ease pose. A body with Bones inside a mesh would stand in its rest pose.
- **`UI/AwakeningScreen.luau`** (texts: E-Opening-Texts.md section 2; lines and numbers: `UI/OriginInfo.luau` from Data/Origins):
  - Intro, Reveal, Choose, Confirm, Done, Odds. One slow light and one low note, the same for every rarity.
  - The server rolls all three first draws at once; "Draw again" shows the next one. Leaving at any point loses nothing.
  - Later draws: Keep mine / Take new; a repeat says "The same blood answers."
  - My own texts, for E to check: the token intro ("The stone knows you: ..."), the repeat line, "You still have N free draws." in the confirm.
  - Not built: the choice of trait colour variants (`OriginSetVariant`). Data has no variant colours and the trait art does not exist yet.
- **`UI/LookScreen.luau` + `UI/LookPreview.luau`:** hair, hair colour, face, eyes, skin, outfit, tried on locally, sent once with Save (`SetLook`). Shown without armour and weapons. Opens after the first Awakening and from a `LookMirror` part.
  - The Face and Eyes tabs are hidden until Data/Looks has their artwork (`Texture` / `FaceId` / `Eyes`, or a hero part with LookTint "Eyes"): today every choice there would look the same.
  - The client can't see ServerStorage, so real hair and outfit models can't be previewed from there. LookPreview reads `ReplicatedStorage.Assets.Hair / Outfits` first (A's asset format), else the block stand-ins copied from CharacterService.
- **Prompts made on the client** (InteractionController): "Touch the stone" / "Awaken again" at the `area_obelisk` QuestArea, "Change your look" at parts tagged `LookMirror`. H needs to place both. The obelisk prompt is off for an awakened hero without a token.
- **Origin button** (`UI/OriginSlot.luau`, `CombatController:_origin`, `GetOrigin`, `GetOriginCooldown`): R or 5; gamepad hold R3 for 0.3 s (a tap still locks a target, now on release); phones: the corner above Swap, with the synergy badge moved left of it. Hidden before the Awakening. The cooldown is the server's `OriginReadyAt`.
  - Moonveil sets `SmokeUntil` like the Daggers' Smoke, which made the client add Smoke's speed: `veilUntil` prevents it.
- **`Controllers/OriginFx.luau`:** a ring and motes per cast in the bloodline's colour, a glow for Second Wind and Kindle, Moonveil's fade, Kindle's fire burst (`Hit.Kindle`), Bramble Snare's roots (`RootUntil` on the monster), projectile style `Bramble`.
- **`UI/WorldLines.luau`:** rumour bubbles and caption scenes from Data/Lines. "Once per profile" uses `Dungeon[id].Clears == 0` and `WorldBosses[id].Kills == 0`, plus once per session. The bubble sits above the name marker.
- **Tested in Play (Greenhaven, 2026-12-24; a temporary script opened pages and called the buttons' functions; test profile put back each time):**
  - Awakening: intro, reveal, choose, odds and done pages; a real server draw and choice; the look screen opening by itself after it; Save changing the real character; the "New ability" toast. Read at PC size and at the phone canvas.
  - All seven Origin abilities cast from the button code (cooldowns cut to 1 s for the test): effects arrive, Gust Step and Blink (14 studs) move, Moonveil fades and gives no speed.
  - Bubble over Tom, captions on PC and phone, the touch cluster with the Origin button on a simulated Galaxy A06.
- **Changed after a look in Play:** the stone (was a flat slab with bars, now a tapering stone with wandering veins), the glow (was banded), the guarantee counters (they counted draws the player had not seen yet), bubble width, the Kindle counter that stayed on after the buff ran out.
- **Bug found by the click test:** the obelisk and mirror prompts were placed far from their part, because `WorldCFrame` was set before the parent. Fixed in code, **not run since**: both Studios were closed at 00:15.
- **NOT tested:**
  - the prompt fix; the whole Awakening by real clicks and by gamepad; the token draws (Keep mine / Take new, same blood) and the FateToken toast;
  - the last visual changes: wider stone, bottom fade, cooldown moved into the ability line;
  - Kindle and Bramble Snare on a monster; Origin casts seen by a second player; armour stats with decimals; the boss presentation in Ancient Ruins; anything by ear; a real phone.
- **To know:** ProximityPrompts show one per key, so the town Waystone's prompt (12 studs) can win over the obelisk's when the player stands between them.

**End of the night (2026-12-24), state for the push:**
- Everything above compiles. Nothing is half-built and no Play of mine is running; my test scripts lived only inside Play.
- **What players can reach:** the Awakening and the look screen only open from their prompts, which need the `area_obelisk` part and a `LookMirror` part in the map (H has not placed them as far as I know). The Origin button stays hidden until a hero has an origin. The rumour bubbles, captions and armour decimals are live.
- **Fixed last, not run:** every short hint ("Not enough stamina" and the like) raised an error, because the label `Toasts.Hint` hid the method `Toasts:Hint` (found by B). The label is now `HintLabel`. No hint could show before this.
- **Next, in this order:**
  1. **Greenhaven Play, about 10 minutes (first thing next time):** the obelisk prompt, the whole Awakening by real clicks, token draws, the last look of the stone, a hint on screen.
  2. Ancient Ruins Play: the boss presentation against the real Warden. That test profile is marked Hearthfolk and has 4 test armour pieces from A (`OriginService:DevReset` clears the origin), so the armour screens can be checked there too.
  3. Meadow Play: Kindle and Bramble Snare on a monster.
  4. **Body style on the look screen (owner's decision):** players choose "Hero" or "Classic" (blocky), same size and stats. No data yet, nothing built. Place kept for it: the title row, right of "Your look" (about 200 x 40 units before the close button), as a two-way switch above the tabs. HeroStage already takes either body.
  5. **Sword Heavy (from B animation):** it is a Shield Bash, but `EffectsController:Slash` draws a 150-degree sword arc. Replace it with a short forward shockwave from the shield at HitDelay 0.35.
  6. **Max health (from A):** the Humanoid's MaxHealth now includes Stonekin's +3 %. The character panel computes health itself, so it shows less for a Stonekin: read it from the Humanoid.
- **Done (coordinator, 2026-12-24, not run yet):** Moonveil has its own `VeilUntil` and Buff kind "Veil"; the SmokeUntil workarounds are gone from CombatController and EffectsController.
