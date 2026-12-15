-- Daily quest board (a QuestBoard prompt through InteractionController): today's daily quests from
-- Profile.Quests.Daily.Offered with Accept, progress and Complete. Same layout as the NPC quest dialog.

local QuestDialog = require(script.Parent:WaitForChild("QuestDialog"))

local DailyBoard = {}

function DailyBoard.new(gui: ScreenGui, registry)
	return QuestDialog.new(gui, registry, { Board = true })
end

return DailyBoard
