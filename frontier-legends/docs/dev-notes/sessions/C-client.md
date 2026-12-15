# Session C (client): what the client assumes from the server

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
