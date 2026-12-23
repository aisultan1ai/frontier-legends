-- Notifications: level-up banner, loot feed ("+3 Gold", "+1 Slime Gel"), forge results, mastery, quest events,
-- the daily login reward, server messages and short hints
-- (e.g. "Not enough stamina"). Fed by Notify(kind, payload) and by CombatController.Rejected via UIController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Skills = require(Shared:WaitForChild("Data"):WaitForChild("Skills")) :: any
local OriginInfo = require(script.Parent:WaitForChild("OriginInfo"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))
local LoginRewardPopup = require(script.Parent:WaitForChild("LoginRewardPopup"))
local Controllers = script.Parent.Parent:WaitForChild("Controllers")
local SoundController = require(Controllers:WaitForChild("SoundController"))
local RewardFlight = require(Controllers:WaitForChild("RewardFlight"))

local TOAST_LIFETIME = 3
local MAX_TOASTS = 4
local HINT_LIFETIME = 1.4
local BANNER_LIFETIME = 2.6
local COLUMN_WIDTH = 260
local RARE_STING = { Rare = true, Epic = true, Legendary = true } -- loot rarities that get the sting

local Toasts = {}
Toasts.__index = Toasts

-- opts: Touch (bool), Dungeon (bool: the dungeon place)
function Toasts.new(gui: ScreenGui, opts: { [string]: any }?)
	local self = setmetatable({}, Toasts)
	self._order = 0
	self._entries = {} -- oldest first
	self._loot = {} -- [itemId] = entry still on screen (amounts add up)
	self._messages = {} -- [text] = entry still on screen (no duplicates)

	-- Toast column, top-center but never over the player card (x 8..240). Mouse/gamepad: under the status chips
	-- (y 50), left of the top-right quest tracker. Touch: the top strip right of the menu row and the chips
	-- (x >= 438 for the 5-button row, 492 for 6, set by SetMinLeft; the column narrows to fit the canvas), at most
	-- 3 toasts so the stack (y 8..110) stays above the touch cluster (top row at y ~123). In the dungeon place (opts.Dungeon) the phone's top strip y 8..56 belongs to
	-- the DungeonHud (strip + Leave, 48 tall), so touch toasts start at y 60, at most 2 (one-line toasts end at
	-- y ~122, just above the cluster). Notify("Dungeon") is DungeonHud's banner, so it is not a toast (unknown kinds
	-- are ignored below).
	local touch = opts ~= nil and opts.Touch == true
	local dungeon = opts ~= nil and opts.Dungeon == true
	self._maxToasts = if touch then (if dungeon then 2 else 3) else MAX_TOASTS
	self._baseMax = self._maxToasts
	local columnWidth = COLUMN_WIDTH
	local top = if touch then (if dungeon then 60 else Theme.Layout.Margin) else 50 -- PC: under the chips (y 8..42)
	self._touch = touch
	self._baseTop = top
	self._top = top
	self._minLeft = if touch then 438 else Theme.cardRight() + 12 -- touch: UIController moves it past the chips
	self._columnWidth = columnWidth
	self.Column = Theme.create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, top),
		Size = UDim2.fromOffset(columnWidth, 180),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = gui,
	})
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	local function layoutColumn()
		local canvasWidth = Theme.canvasSize(gui).X
		local minLeft = self._minLeft
		-- Phones: narrow the column (down to 200) rather than run off the right edge when it starts far right.
		local width = if touch
			then math.clamp(canvasWidth - Theme.Layout.Margin - minLeft, 200, COLUMN_WIDTH)
			else COLUMN_WIDTH
		self._columnWidth = width
		self.Column.Size = UDim2.fromOffset(width, 180)
		local center = math.max(canvasWidth / 2, minLeft + width / 2)
		self.Column.Position = UDim2.new(0, math.floor(center), 0, self._top)
	end
	self._layoutColumn = layoutColumn
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutColumn)
	if uiScale then
		uiScale:GetPropertyChangedSignal("Scale"):Connect(layoutColumn)
	end
	layoutColumn()
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = self.Column,
	})

	-- Hint line, lower middle of the screen (above the skill bar on PC, left of the touch cluster on phones).
	self.HintLabel = Theme.label({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		-- Mouse/gamepad: just above the skill bar (46 tall at y -8). Touch: clear of the thumbstick and the cluster.
		Position = UDim2.new(0.5, 0, 1, if touch then -92 else -(Theme.Layout.Margin + Theme.Layout.SkillSlot + 12)),
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.2,
		TextSize = Theme.TextSize.Small + 2,
		TextColor3 = Theme.Color.Text,
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})
	Theme.padding(self.HintLabel, 14, 14, 0, 0)
	Theme.corner(self.HintLabel)
	Theme.stroke(self.HintLabel, Theme.Color.GoldDim, 0.3, 1)
	self._hintToken = 0

	-- Level-up banner, center-upper screen.
	local banner = Theme.create("Frame", {
		Name = "LevelUpBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromOffset(420, 92),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 15,
		Parent = gui,
	})
	Theme.create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = Theme.create("Frame", {
			Name = "Shade",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Color.Panel,
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			ZIndex = 15,
			Parent = banner,
		}),
	})
	for _, y in { 0, 1 } do
		local line = Theme.line({
			AnchorPoint = Vector2.new(0.5, y),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundTransparency = 0,
			ZIndex = 16,
			Parent = banner,
		})
		Theme.create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = line,
		})
	end
	self.BannerTitle = Theme.title({
		Name = "Title",
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.new(1, 0, 0, 48),
		TextSize = Theme.TextSize.Huge,
		Text = "Level Up",
		ZIndex = 16,
		Parent = banner,
	})
	self.BannerText = Theme.label({
		Name = "Detail",
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 0, 28),
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		ZIndex = 16,
		Parent = banner,
	})
	self.Banner = banner
	self._bannerToken = 0

	return self
end

-- Toast entries ------------------------------------------------------------------

function Toasts:_fade(entry)
	if entry.Dead then
		return
	end
	entry.Dead = true
	local index = table.find(self._entries, entry)
	if index then
		table.remove(self._entries, index)
	end
	if entry.LootId and self._loot[entry.LootId] == entry then
		self._loot[entry.LootId] = nil
	end
	if entry.Message and self._messages[entry.Message] == entry then
		self._messages[entry.Message] = nil
	end
	Theme.tween(entry.Frame, 0.25, { BackgroundTransparency = 1 })
	Theme.tween(entry.Label, 0.25, { TextTransparency = 1 })
	Theme.tween(entry.Stroke, 0.25, { Transparency = 1 })
	Theme.tween(entry.Accent, 0.25, { BackgroundTransparency = 1 })
	task.delay(0.3, function()
		entry.Frame:Destroy()
	end)
end

-- (Re)starts the entry's lifetime.
function Toasts:_schedule(entry)
	entry.Token += 1
	local token = entry.Token
	task.delay(TOAST_LIFETIME, function()
		if entry.Token == token then
			self:_fade(entry)
		end
	end)
end

function Toasts:Push(text: string, color: Color3?, accent: Color3?)
	self._order += 1
	local frame = Theme.create("Frame", {
		Name = "Toast",
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		BorderSizePixel = 0,
		LayoutOrder = self._order,
		Parent = self.Column,
	})
	Theme.corner(frame)
	local stroke = Theme.stroke(frame, Theme.Color.GoldDim, 0.35, 1)
	Theme.padding(frame, 16, 14, 0, 0)
	local accentBar = Theme.create("Frame", {
		Name = "Accent",
		Position = UDim2.new(0, -16, 0, 0),
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = accent or Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = frame,
	})
	local label = Theme.label({
		Name = "Text",
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.XY,
		TextSize = Theme.TextSize.Small + 2,
		TextColor3 = color or Theme.Color.Text,
		TextWrapped = true,
		Text = text,
		Parent = frame,
	})
	-- Long lines wrap inside the toast column instead of spilling over the status block or the tracker.
	Theme.create("UISizeConstraint", {
		MaxSize = Vector2.new((self._columnWidth or COLUMN_WIDTH) - 30, math.huge),
		Parent = label,
	})

	local entry = { Frame = frame, Label = label, Stroke = stroke, Accent = accentBar, Token = 0, Dead = false }
	table.insert(self._entries, entry)
	while #self._entries > (self._maxToasts or MAX_TOASTS) do
		self:_fade(self._entries[1])
	end
	self:_schedule(entry)
	return entry
end

function Toasts:Message(text: string)
	local existing = self._messages[text]
	if existing and not existing.Dead then
		self:_schedule(existing)
		return
	end
	local entry = self:Push(text, Theme.Color.Text, Theme.Color.Gold)
	entry.Message = text
	self._messages[text] = entry
end

-- Loot line; repeated drops of the same thing while the line is visible add up.
function Toasts:Loot(id: string, count: number)
	local def = if id ~= "Gold" then Items[id] else nil
	SoundController:Play(if def and RARE_STING[def.Rarity] then "RareLoot" else "Loot")
	local name = if id == "Gold" then "Gold" else (def and def.Name or id)
	local color = if id == "Gold" then Theme.Color.Gold else Theme.Color.Text
	local existing = self._loot[id]
	if existing and not existing.Dead then
		existing.Count += count
		existing.Label.Text = string.format("+%s %s", Theme.formatNumber(existing.Count), name)
		self:_schedule(existing)
		return
	end
	local entry = self:Push(string.format("+%s %s", Theme.formatNumber(count), name), color, color)
	entry.LootId = id
	entry.Count = count
	self._loot[id] = entry
end

-- Forge result line: success in emerald, failure in muted red (ForgeService writes the text).
local MUTED_RED = Color3.fromRGB(196, 96, 96)

function Toasts:ForgeResult(payload: { [string]: any })
	local success = payload.Success == true
	local text = payload.Text
	if typeof(text) ~= "string" or text == "" then
		local op = if typeof(payload.Op) == "string" then payload.Op else "Forge"
		text = if success then op .. " succeeded" else op .. " failed"
	end
	local color = if success then Theme.Color.Emerald else MUTED_RED
	self:Push(text, color, color)
end

-- Mastery level-up line: "Sword Mastery 5 - Shield Charge unlocked".
function Toasts:MasteryUp(payload: { [string]: any })
	local school = if typeof(payload.School) == "string" then payload.School else "Weapon"
	local level = if typeof(payload.Level) == "number" then payload.Level else nil
	local text = if level then string.format("%s Mastery %d", school, level) else school .. " Mastery up"
	if typeof(payload.Unlocked) == "string" and payload.Unlocked ~= "" then
		text ..= " - " .. payload.Unlocked .. " unlocked"
	end
	self:Push(text, Theme.Color.Emerald, Theme.Color.Gold)
	-- Synergy ids this level unlocked (GDD 4.6).
	if typeof(payload.Synergies) == "table" then
		for _, id in payload.Synergies do
			local def = if typeof(id) == "string" and Skills.Synergies then Skills.Synergies[id] else nil
			if def then
				local note = "Synergy unlocked: " .. def.Name .. ". Choose it in Mastery"
				self:Push(note, Theme.Color.Gold, Theme.Color.Emerald)
			end
		end
	end
end

-- Quest events: "Quest accepted: First Steps", "Wolves 3/5", "Ready to turn in: ...", "Quest complete: ...".
function Toasts:Quest(payload: { [string]: any })
	local def = QuestInfo.get(payload.QuestId)
	local name = if def and def.Name then def.Name elseif typeof(payload.QuestId) == "string" then payload.QuestId else "Quest"
	local text = if typeof(payload.Text) == "string" and payload.Text ~= "" then payload.Text else nil
	local event = payload.Event
	if event == "Accepted" then
		self:Push("Quest accepted: " .. name, Theme.Color.Gold, Theme.Color.Gold)
	elseif event == "Progress" then
		self:Push(text or (name .. " updated"), Theme.Color.Text, Theme.Color.GoldDim)
	elseif event == "Ready" then
		local turnIn = if def then QuestInfo.npcName(QuestInfo.turnInNpc(def)) else nil
		self:Push(
			text or ("Ready to turn in: " .. name .. (if turnIn then " (" .. turnIn .. ")" else "")),
			Theme.Color.Emerald,
			Theme.Color.Emerald
		)
	elseif event == "Completed" then
		SoundController:Play("QuestComplete")
		self:Push("Quest complete: " .. name, Theme.Color.Gold, Theme.Color.Emerald)
	elseif text then
		self:Message(text)
	end
end

-- Daily login reward line (the popup shows the full 7-day track).
function Toasts:LoginReward(payload: { [string]: any })
	local day = if typeof(payload.Day) == "number" then payload.Day else 1
	local lines = LoginRewardPopup.rewardLines(payload.Reward)
	local text = string.format("Daily reward, day %d", day)
	if #lines > 0 then
		text ..= ": " .. table.concat(lines, ", ")
	end
	self:Push(text, Theme.Color.Gold, Theme.Color.Emerald)
end

-- Banner and hint --------------------------------------------------------------

function Toasts:LevelUp(level: number?)
	self._bannerToken += 1
	local token = self._bannerToken
	self.BannerTitle.Text = if level then "Level " .. level else "Level Up"
	self.BannerText.Text = string.format("+%d stat points to spend", Balance.Stats.PointsPerLevel)
	local banner = self.Banner
	banner.Visible = true
	banner.Size = UDim2.fromOffset(300, 92)
	Theme.tween(banner, 0.35, { Size = UDim2.fromOffset(420, 92) }, Enum.EasingStyle.Quart)
	task.delay(BANNER_LIFETIME, function()
		if self._bannerToken == token then
			banner.Visible = false
		end
	end)
end

-- Phones: the toast column starts at x >= `left` (right of the menu row's status chips; HUD.ChipsRight + 8).
function Toasts:SetMinLeft(left: number)
	self._minLeft = left
	self._layoutColumn()
end

-- The world boss strip (WorldBossHud) takes the phone's top strip y 8..56 while it shows: the toasts move to y 60,
-- at most 2, as in the dungeon. PC toasts already start under the strip (y 50), so nothing changes there.
function Toasts:SetTopReserved(reserved: boolean)
	-- Slice 9: the zone pill shares the top-center with the world boss strip (UIController sets this).
	if self.OnTopReserved then
		self.OnTopReserved(reserved)
	end
	if not self._touch then
		return
	end
	self._top = if reserved then math.max(self._baseTop, 60) else self._baseTop
	self._maxToasts = if reserved then math.min(self._baseMax, 2) else self._baseMax
	while #self._entries > self._maxToasts do
		self:_fade(self._entries[1])
	end
	self._layoutColumn()
end

-- Slice 8: Notify("Trade" | "Guild", { Event, Text }). Good news gets a gold accent (trade) or green (guild), the
-- rest a dim one; "Kicked" and "Disbanded" are red. Invite popups with Accept/Decline are J's (PartyFrames style).
local SOCIAL_BAD = { Declined = true, Cancelled = true, Left = true }
local SOCIAL_DANGER = { Kicked = true, Disbanded = true }

function Toasts:Social(kind: string, payload: { [string]: any })
	local text = payload.Text
	if typeof(text) ~= "string" or text == "" then
		return
	end
	local event = payload.Event
	local accent = if kind == "Trade" then Theme.Color.Gold else Theme.Color.Emerald
	local color = Theme.Color.Text
	if SOCIAL_DANGER[event] then
		accent = Theme.Color.Danger
	elseif SOCIAL_BAD[event] then
		accent = Theme.Color.TextDim
		color = Theme.Color.TextDim
	end
	self:Push(text, color, accent)
end

function Toasts:Hint(text: string)
	self._hintToken += 1
	local token = self._hintToken
	self.HintLabel.Text = text
	self.HintLabel.Visible = true
	task.delay(HINT_LIFETIME, function()
		if self._hintToken == token then
			self.HintLabel.Visible = false
		end
	end)
end

-- Notify(kind, payload) from the server.
function Toasts:HandleNotify(kind: any, payload: any)
	if typeof(payload) ~= "table" then
		payload = {}
	end
	if kind == "LevelUp" then
		self:LevelUp(if typeof(payload.Level) == "number" then payload.Level else nil)
	elseif kind == "Loot" then
		-- After a kill (Position is set) the lines show as their coins and items land; otherwise at once.
		local lines = {}
		if typeof(payload.Gold) == "number" and payload.Gold > 0 then
			table.insert(lines, { Id = "Gold", Count = payload.Gold })
		end
		if typeof(payload.Items) == "table" then
			for _, item in payload.Items do
				if typeof(item) == "table" then
					local id = item.Id or item[1]
					local count = item.Count or item[2] or 1
					if typeof(id) == "string" and typeof(count) == "number" and count > 0 then
						table.insert(lines, { Id = id, Count = count })
					end
				end
			end
		end
		RewardFlight.Loot(lines, function(id, count)
			self:Loot(id, count)
		end, if typeof(payload.Position) == "Vector3" then payload.Position else nil)
	elseif kind == "Message" then
		if typeof(payload.Text) == "string" and payload.Text ~= "" then
			self:Message(payload.Text)
		end
	elseif kind == "ForgeResult" then
		self:ForgeResult(payload)
	elseif kind == "MasteryUp" then
		self:MasteryUp(payload)
	elseif kind == "Quest" then
		self:Quest(payload)
	elseif kind == "LoginReward" then
		self:LoginReward(payload)
	elseif kind == "FateToken" then
		local tokens = tonumber(payload.Tokens) or 0
		local most = OriginInfo.maxTokens()
		self:Push(string.format("Awakening token earned (%d/%d)", tokens, most), Theme.Color.Gold, Theme.Color.Gold)
		if tokens >= most then
			self:Message(string.format("You hold %d tokens. Use one at the obelisk.", tokens))
		end
	elseif kind == "Trade" or kind == "Guild" then
		self:Social(kind, payload)
	end
	-- "Zone" (Slice 9) is not a toast: PortalPanel shows confirms, charges and countdowns.
end

return Toasts
