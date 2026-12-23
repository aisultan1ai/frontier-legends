# How the world lines appear (E for C, 2026-12-23)

The data is in `src/shared/Data/Lines.luau` (E's, pure data). The numbers below are in `Lines.Settings`, so tune them there, not in code.

Small-game hints are not part of this: they are I's toasts, `ZoneEvents.Activities` HintText/DoneText.

## Speech bubbles (Rumors, Moments)
- **Who speaks:** an NPC from Data/Npcs, or a patron model tagged `TavernPatron` (`Who = "tavern_patron"`; H places them in the tavern).
- **When a row applies:** using `Quests.Completed` for the local player:
  - `After` must be completed;
  - `Before` must not be completed;
  - `Stage` means the After/Before pair from `Lines.Stages`;
  - for Moments, `Active` means the quest is in the log, and `BossUp` means that world boss is awake (its replicated state).
- **One bubble at a time:** at most one bubble near the player.
  - The speaker is the closest one within `BubbleRange` (14 studs) that has a matching row.
  - At least `BubbleGap` (6 s) between any two bubbles.
  - The same speaker speaks again only after `BubbleCooldown` (25 s).
  - Pick at random, never the same line twice in a row.
- **Look:**
  - A small opaque panel above the head, in the Theme's style, with no dimming.
  - It stays for `BubbleSeconds` (4 s), then fades.
  - Phone: it fits in 2 lines at 14 px (every text is 60 characters or less).
- **Skippable:** tap the bubble to close it.
- **No bubbles while:**
  - the player is in combat (`CombatQuiet`, 5 s after the last hit dealt or taken);
  - a dialog or panel is open, or a caption scene is running.
- **Priority:** an NPC the player is talking to never shows a bubble. The quest dialog comes first.

## Caption scenes (Scenes)
- **Start:** the event in `Trigger`:
  - `DungeonFirstRun` / `DungeonBossFirst` from the dungeon arrival / boss kill;
  - `WorldBossFirstWake` from the world-boss Announce notify, sent to players in that boss's Place (others get the scene's `Elsewhere` line as a toast);
  - `WorldBossFirstKill` on the player's first kill.
- **Once per profile:** keep a local Seen set. A repeat after a rejoin is harmless.
- **Look:**
  - lower third of the screen, one line at a time, `CaptionSeconds` (2.5 s) each;
  - an opaque bar, no screen dimming, no camera lock;
  - the player can still move.
- **Never during a fight:** if the player is in combat, wait until `CombatQuiet` has passed. If the wait runs past 30 s, drop the scene.
- **Always skippable:** a "Skip" button, plus tapping the bar to go to the next line.
- **Never over a dialog or the death screen.** Close any bubble when a scene starts.

## Translation
All words are in Lines tables. Keep the client free of hard-coded line text.

## Not needed from C
- QuestService checks every `Who`, quest id, Stage and Dungeon in Lines at server start and warns on typos.
- Nothing changes on the server for bubbles or captions, except one hook: a notify for `WorldBossFirstWake` and `WorldBossFirstKill` from WorldBossService (B), if C can't read them from the existing boss notifies.
