--!strict
-- Server-wide gameplay events for quests, Codex and analytics (GDD 10, 16.1).
-- Services fire what happened; listeners (QuestService) decide what it means. Never yields the caller.
--   GameEvents.Fire(player, kind, id, count?)
--   kinds: "Kill" (monsterId), "Gather" (itemId, count), "Craft" (itemId), "UseItem" (itemId), "Skin" (monsterId),
--          "Enhance" (itemId, count = new enhance level), "Talk" (npcId), "Reach" (areaId), "Travel" (waystoneId),
--          "DungeonClear" (dungeonId; Slice 6, fired by DungeonService per player when they open the chest),
--          "QuestComplete" (questId; QuestService, every turn-in, after Completed is set and saved),
--          "WorldBossKill" (monsterId; WorldBossService, every player who qualified for the reward),
--          "Origin" (originId; OriginService, every confirmed origin)
--   GameEvents.Connect(function(player, kind, id, count) ... end) -> connection with :Disconnect()

local GameEvents = {}

type Listener = (Player, string, string, number) -> ()

local listeners: { Listener } = {}

function GameEvents.Fire(player: Player, kind: string, id: string, count: number?)
	local n = count or 1
	for _, listener in table.clone(listeners) do
		task.spawn(listener, player, kind, id, n)
	end
end

function GameEvents.Connect(listener: Listener)
	table.insert(listeners, listener)
	return {
		Disconnect = function()
			local index = table.find(listeners, listener)
			if index then
				table.remove(listeners, index)
			end
		end,
	}
end

return GameEvents
