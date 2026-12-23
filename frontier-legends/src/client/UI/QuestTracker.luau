-- Quest tracker on the HUD: up to 3 active quests (Main first) with their objectives and progress.
-- Mouse/gamepad: top-right (236 wide), clear of the card, the chips and the toast column. Touch: compact (2 quests,
-- one line each, clipped) on the left under the phone card's menu row (x 8..228, y 132..~176), clear of the toasts
-- in the top strip and of the touch cluster; it does not take input, so the thumbstick still works under it.
-- Hidden while a menu is open (UIController calls :SetHidden).
-- Slice 9: when a quest's next step is in another Place, a line in that zone's colour says how to get there
-- ("Whispering Forest - East gate"; on phones it replaces the objective text).

local Theme = require(script.Parent:WaitForChild("Theme"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local MAX_QUESTS = 3
local MAX_QUESTS_TOUCH = 2
local MAX_OBJECTIVES = 3
local WIDTH = 236
local WIDTH_TOUCH = 220
local TOUCH_TOP = 132 -- under the phone card (y 8..68) and the menu row (y 76..124)
local TEXT = 14 -- objectives
local TITLE_TEXT = 15 -- quest names (mouse/gamepad)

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
		Position = if self.Touch
			then UDim2.fromOffset(Theme.Layout.Margin, TOUCH_TOP)
			else UDim2.new(1, -Theme.Layout.Margin, 0, Theme.Layout.Margin),
		Size = UDim2.fromOffset(if self.Touch then WIDTH_TOUCH else WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	Theme.padding(frame, 10, 8, 5, 5)
	-- Thin gold edge on the left (the offsets undo the padding).
	Theme.create("Frame", {
		Name = "Edge",
		Position = UDim2.fromOffset(-10, -5),
		Size = UDim2.new(0, 2, 1, 10),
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
		TextSize = TEXT,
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
			local titleColor = if def.Type == "Main"
				then Theme.Color.Gold
				elseif def.Type == "Hidden" then QuestInfo.HIDDEN_COLOR
				else Theme.Color.Text
			local name = escape(def.Name or id)
			local place = QuestInfo.nextPlace(data, id)
			local route = ZoneInfo.route(place)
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
				local detailColor = if ready then Theme.Color.Emerald else Theme.Color.TextDim
				if route then
					detail = "> " .. route
					detailColor = ZoneInfo.color(place)
				end
				table.insert(lines, string.format(
					'<font color="%s"><b>%s</b></font>  <font color="%s">%s</font>',
					hex(titleColor),
					name,
					hex(detailColor),
					escape(detail)
				))
			else
				table.insert(lines, string.format('<font color="%s" size="%d"><b>%s</b></font>', hex(titleColor), TITLE_TEXT, name))
				if route then
					table.insert(lines, string.format('<font color="%s">  &gt; %s</font>', hex(ZoneInfo.color(place)), escape(route)))
				end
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
