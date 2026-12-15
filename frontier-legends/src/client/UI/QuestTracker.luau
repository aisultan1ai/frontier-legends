-- Quest tracker on the HUD: up to 3 active quests (Main first) with their objectives and progress.
-- Mouse/gamepad: top-right (x 595..845 of the 853-wide canvas at 1280 x 720), clear of the left column and the chips. Touch: compact (2 quests, one line each) in the top
-- strip between the status block (x 8..300) and the touch buttons (Swap / Target start at y ~62).
-- Hidden while a menu is open (UIController calls :SetHidden).

local Theme = require(script.Parent:WaitForChild("Theme"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))

local MAX_QUESTS = 3
local MAX_QUESTS_TOUCH = 2
local MAX_OBJECTIVES = 3
local WIDTH = 250
local WIDTH_TOUCH = 280

local QuestTracker = {}
QuestTracker.__index = QuestTracker

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

local function escape(text: string): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	return escaped
end

-- opts: Touch (bool)
function QuestTracker.new(gui: ScreenGui, registry, opts: { [string]: any })
	local self = setmetatable({}, QuestTracker)
	self.State = registry.StateController
	self.Touch = opts.Touch == true
	self.Hidden = false

	local frame = Theme.create("Frame", {
		Name = "QuestTracker",
		AnchorPoint = if self.Touch then Vector2.zero else Vector2.new(1, 0),
		Position = if self.Touch then UDim2.fromOffset(312, 8) else UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(if self.Touch then WIDTH_TOUCH else WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	Theme.padding(frame, 10, 8, 6, 6)
	-- Thin gold edge on the left (the offsets undo the padding).
	Theme.create("Frame", {
		Name = "Edge",
		Position = UDim2.fromOffset(-10, -6),
		Size = UDim2.new(0, 2, 1, 12),
		BackgroundColor3 = Theme.Color.Gold,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Parent = frame,
	})
	self.Frame = frame
	self.Label = Theme.label({
		Name = "Text",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		-- Touch: one line per quest, clipped at the frame's edge rather than wrapped into the buttons below.
		TextWrapped = not self.Touch,
		RichText = true,
		TextSize = Theme.TextSize.Caption,
		Parent = frame,
	})
	frame.ClipsDescendants = self.Touch
	Theme.textStroke(self.Label, 0.5, 1)

	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Quests" or key == "Inventory" or key == "Mastery" or key == "Loadout" then
			self:Refresh()
		end
	end)
	QuestInfo.Loaded:Connect(function()
		self:Refresh()
	end)
	self:Refresh()
	return self
end

function QuestTracker:Refresh()
	local data = self.State.Data
	local lines = {}
	local shown = 0
	local limit = if self.Touch then MAX_QUESTS_TOUCH else MAX_QUESTS
	for _, id in QuestInfo.activeIds(data) do
		local def = QuestInfo.get(id)
		if def then
			shown += 1
			if shown > limit then
				break
			end
			local ready = QuestInfo.isReady(data, id)
			local titleColor = if def.Type == "Main" then Theme.Color.Gold else Theme.Color.Text
			local name = escape(def.Name or id)
			if self.Touch then
				-- One line: the quest and its first unfinished objective.
				local detail = ""
				if ready then
					detail = "turn in to " .. QuestInfo.npcName(QuestInfo.turnInNpc(def))
				else
					for index in def.Objectives do
						local line, done = QuestInfo.objectiveLine(data, id, index)
						if not done then
							detail = line
							break
						end
					end
				end
				table.insert(lines, string.format(
					'<font color="%s"><b>%s</b></font>  <font color="%s">%s</font>',
					hex(titleColor),
					name,
					hex(if ready then Theme.Color.Emerald else Theme.Color.TextDim),
					escape(detail)
				))
			else
				table.insert(lines, string.format('<font color="%s" size="%d"><b>%s</b></font>', hex(titleColor), Theme.TextSize.Body, name))
				if ready then
					table.insert(lines, string.format(
						'<font color="%s">  Turn in to %s</font>',
						hex(Theme.Color.Emerald),
						escape(QuestInfo.npcName(QuestInfo.turnInNpc(def)))
					))
				else
					local count = 0
					for index in def.Objectives do
						count += 1
						if count > MAX_OBJECTIVES then
							break
						end
						local line, done = QuestInfo.objectiveLine(data, id, index)
						table.insert(lines, string.format(
							'<font color="%s">  %s %s</font>',
							hex(if done then Theme.Color.Emerald else Theme.Color.TextDim),
							if done then "+" else "-",
							escape(line)
						))
					end
				end
			end
		end
	end
	self.Label.Text = table.concat(lines, "\n")
	self.HasQuests = #lines > 0
	self.Frame.Visible = self.HasQuests and not self.Hidden
end

-- Hidden while a menu is open.
function QuestTracker:SetHidden(hidden: boolean)
	self.Hidden = hidden
	self.Frame.Visible = self.HasQuests == true and not hidden
end

return QuestTracker
