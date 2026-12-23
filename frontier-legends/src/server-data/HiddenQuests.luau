--!strict
-- Reveal rules for hidden quest chains (GDD 10.1, 14.2). Server-only (ServerStorage.Data), so clients can't read
-- what starts a secret. The quest text itself is in Shared.Data.Quests (owner 2026-12-15).
--
-- HiddenQuests[questId] = {
--   At = npcId,                          -- talking to this NPC (TalkTo, in reach) checks the rules
--   Level = n?,                          -- character level needed
--   DungeonClears = { [dungeonId] = n }?, -- profile Dungeon[dungeonId].Clears needed
--   Hints = { Level = text?, DungeonClears = text? }, -- Message for the first rule that fails
-- }
-- The quest must be Type = "Hidden", have no Requires, and have Giver = At. When every rule holds and the quest is
-- neither active nor completed, QuestService starts it on the spot (no Accept button). Abandoning it lets the same
-- NPC start it again.

export type Rule = {
	At: string,
	Level: number?,
	DungeonClears: { [string]: number }?,
	Hints: { Level: string?, DungeonClears: string? }?,
}

local HiddenQuests: { [string]: Rule } = {
	-- "Heart of the Forest" (Serdtse lesa): the Warden's fall in the Ancient Ruins stirs something under the roots.
	heart_whispers = {
		At = "npc_heartwood",
		Level = 15,
		DungeonClears = { ancient_ruins = 1 },
		Hints = {
			Level = "The bark is cold. Whatever sleeps here does not hear you.",
			DungeonClears = "Something stirs far below the roots... but not for you, not yet.",
		},
	},
}

return HiddenQuests
