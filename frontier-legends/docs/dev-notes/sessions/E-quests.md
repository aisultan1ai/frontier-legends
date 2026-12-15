# Session E (quests): what the client can rely on

Files: src/shared/Data/Quests.luau (content), src/server/Services/QuestService.luau.

- **Schema extension:** a `Kill` objective may carry `School = "Sword" | "Daggers" | "Bow" | "Staff"`. Only kills made
  with a weapon of that school in the Primary slot count. Used by the 4 "quest 2" school quests. QuestInfo.objectiveText
  could append " with " .. Weapons.Schools[School].Name (the server's Progress toast already says "Defeat Wild Wolf with Sword & Shield 2/4").
- Profile `Quests.Active[id].Progress` is a plain array, one number per objective, all initialised to 0 on accept.
  Counts for Kill/Gather/Collect/Craft/Skin/UseItem; mastery level reached (capped at the goal) for Mastery;
  0/1 for Enhance, Talk, Reach, Travel, Equip. Mastery/Equip/Enhance latch once done. Collect follows the inventory
  (server rechecks every second and at turn-in). This matches QuestInfo.progress.
- `Notify("Quest")` payloads:
  - Accepted: Text = quest Name. Completed: Text = quest Name (sent before the rewards, so LevelUp toasts follow it).
  - Progress: Text = e.g. "Defeat Wild Wolf 3/5", "Bring Slime Gel 2/6", "Sword & Shield Mastery 2/2", "Reach Meadow (done)".
    Max 1/s per quest; a change inside the second is sent when the second ends.
  - Ready: Text = "Ready to turn in: <Name> (<NPC name>)". Not re-sent on rejoin for quests already ready.
- Abandon sends `Notify("Message", { Text = "Quest abandoned: <Name>" })` (no Quest event).
- Errors are `Notify("Message")`: "Move closer to Borin.", "Requires level 4.", "Your quest log is full (10 quests).",
  "Bring 3 × Slime Gel.", "Your inventory is full. Make room for the reward.", "Main quests can't be abandoned.", etc.
- Prompts: NPC prompt named "NpcPrompt" (ActionText "Talk", ObjectText = Npcs[id].Name, attributes Interaction = "Npc",
  NpcId) on the tagged part (Model: PrimaryPart or first BasePart). Board prompt "QuestBoardPrompt" (ActionText
  "Daily Quests", ObjectText "Quest Board", Interaction = "QuestBoard"). HoldDuration 0, distance Balance.Interact.Distance.
- TalkTo(npcId) is honoured within Interact.Distance + 4 of that NPC. Talk progress arrives as a Quests Delta a frame
  later, so an open dialog should re-render on the `Quests` key (QuestDialog already does).
- Daily roll: on profile load, on the board prompt, on AcceptQuest, and every second (day change while online).
  Only quests whose Level ≤ the player's level at roll time are offered. Dailies left active from an earlier day
  stay active and can still be turned in.
- In Studio only, if the map has no part for an NPC id (or no QuestBoard), the proximity check passes with a warning.
