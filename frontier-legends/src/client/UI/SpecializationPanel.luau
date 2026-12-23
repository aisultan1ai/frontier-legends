-- Specialization panel (GDD 3.3, 4.1-4.4, 4.6): the four weapon schools with their mastery level and XP bar,
-- the selected school's four skills (unlock level and a short description built from Data/Skills) and its passive,
-- plus a fifth entry, Synergies (GDD 4.6): the six school pairs with both schools' mastery, what they do, and the one
-- active choice. Tapping an unlocked one sends SetSynergy, tapping the active one turns it off; the server answers with
-- Notify "Synergy" (UIController -> :SynergyResult) and a refusal shows its reason in the line on top.
-- Opened with K, D-pad up held, or the HUD button; one menu at a time (UIController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Skills = require(Data:WaitForChild("Skills"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local SynergyBadge = require(script.Parent:WaitForChild("SynergyBadge"))

local SCHOOL_W = 200
local SCHOOL_H = 48 -- four schools and Synergies: 5 x 48 + 4 x 2 = 248, the body's height
local SCHOOL_GAP = 2
local DETAIL_X = SCHOOL_W + 12
local DETAIL_W = 676 - DETAIL_X
local INFO_H = 26
local SYNERGIES = "Synergies" -- self.Selected for the synergy page (not a school key)
local SYNERGY_ROW_H = 68
local SYNERGY_INFO = "One active, works with any weapon. Tap again to turn off."
local ANSWER_TIMEOUT = 3 -- seconds a choice waits for the server before the row works again
local REASON_TIME = 4
local REASONS = {
	InCombat = "Not during combat. Step away for a moment first.",
	Locked = "Both schools need Mastery 10 first.",
	NoProfile = "Still loading your progress. Try again shortly.",
	Unknown = "This synergy isn't available yet.",
}

local SpecializationPanel = {}
SpecializationPanel.__index = SpecializationPanel

local function percent(multiplier: number): string
	return string.format("%d%%", math.floor(multiplier * 100 + 0.5))
end

local function seconds(value: number): string
	return if value % 1 == 0 then string.format("%d s", value) else string.format("%.1f s", value)
end

-- Short description of a skill from its data (kept under ~45 characters so it fits one row).
function SpecializationPanel.describe(def: any): string
	local kind = def.Kind
	local parts = {}
	if kind == "Melee" then
		if def.Backstab then
			table.insert(parts, string.format("%s from behind, %s in front", percent(def.Backstab.Back or 1), percent(def.Backstab.Front or 1)))
		elseif def.Hits and def.Hits > 1 then
			table.insert(parts, string.format("%d strikes of %s", def.Hits, percent(def.Multiplier or 1)))
		else
			table.insert(parts, percent(def.Multiplier or 1) .. " strike")
		end
		if def.BreaksBlock then
			table.insert(parts, "breaks block")
		end
		if def.Stun then
			table.insert(parts, "stun " .. seconds(def.Stun))
		end
	elseif kind == "Dash" then
		if def.BehindTarget then
			table.insert(parts, "Dash behind a target, " .. percent(def.Multiplier or 1))
		else
			table.insert(parts, string.format("Dash %d studs, %s", def.Distance or 0, percent(def.Multiplier or 1)))
		end
		if def.Stun then
			table.insert(parts, "stun " .. seconds(def.Stun))
		end
	elseif kind == "Counter" then
		table.insert(parts, string.format("Block the next hit, counter %s", percent(def.CounterMultiplier or 1)))
	elseif kind == "Buff" then
		local effects = {}
		if def.DamageTakenMultiplier then
			table.insert(effects, string.format("-%s damage taken", percent(1 - def.DamageTakenMultiplier)))
		end
		if def.Taunt then
			table.insert(effects, "taunt")
		end
		if def.SpeedBonus then
			table.insert(effects, string.format("+%s speed", percent(def.SpeedBonus)))
		end
		if def.DropAggro then
			table.insert(effects, "enemies lose you")
		end
		table.insert(parts, seconds(def.Duration or 0) .. ": " .. table.concat(effects, ", "))
	elseif kind == "Projectile" then
		if def.Count and def.Count > 1 then
			table.insert(parts, string.format("%d shots of %s", def.Count, percent(def.Multiplier or 1)))
		else
			table.insert(parts, percent(def.Multiplier or 1) .. " shot")
		end
		if def.Pierce == math.huge then
			table.insert(parts, "pierces all")
		elseif def.Pierce then
			table.insert(parts, string.format("pierces %d", def.Pierce))
		end
		if def.Explode then
			table.insert(parts, string.format("blast %d studs", def.Explode))
		end
		if def.Burn then
			table.insert(parts, "burns")
		end
		if def.Slow then
			table.insert(parts, string.format("slows %s", percent(def.Slow.Amount or 0)))
		end
		if def.Mark then
			table.insert(parts, string.format("mark +%s damage", percent(def.Mark.Bonus or 0)))
		end
		if def.Chain then
			table.insert(parts, string.format("chains to %d", def.Chain.Count or 0))
		end
	elseif kind == "Heal" then
		table.insert(parts, string.format("Heal %s + %d per Int, %d studs", percent(def.HealPercent or 0), def.PerIntelligence or 0, def.Radius or 0))
	end
	return table.concat(parts, ", ")
end

function SpecializationPanel.describePassive(def: any): string
	if def.ParryStamina then
		return string.format("A parry restores %d Stamina", def.ParryStamina)
	elseif def.CritCooldownCut then
		return string.format("Crits cut skill cooldowns by %s", seconds(def.CritCooldownCut))
	elseif def.FarCritBonus then
		return string.format("+%s crit damage beyond %d studs", percent(def.FarCritBonus), def.FarDistance or 0)
	elseif def.EveryNth then
		return string.format("Every %d basic bolts: +%d Mana", def.EveryNth, def.Mana or 0)
	end
	return ""
end

function SpecializationPanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, SpecializationPanel)
	self.State = registry.StateController
	self.Combat = registry.CombatController
	self.IsOpen = false
	self.Selected = nil :: string?

	self.Window = Widgets.window(gui, {
		Name = "Specialization",
		Title = "Mastery",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self:_buildBody()

	self.State.Changed:Connect(function(key)
		local shown = key == "*" or key == "Mastery" or key == "Loadout" or key == "Inventory" or key == "Synergy"
		if self.IsOpen and shown then
			self:Refresh()
		end
	end)
	return self
end

-- Mastery level and XP of a school (level 1, 0 XP until the profile says otherwise).
function SpecializationPanel:_mastery(school: string): (number, number)
	local mastery = self.State:Get("Mastery")
	local entry = if typeof(mastery) == "table" then mastery[school] else nil
	local level = if typeof(entry) == "table" and typeof(entry.Level) == "number" then entry.Level else 1
	local xp = if typeof(entry) == "table" and typeof(entry.XP) == "number" then entry.XP else 0
	return level, xp
end

-- Layout -------------------------------------------------------------------------------

function SpecializationPanel:_buildBody()
	local body = self.Window.Body
	local column = Theme.create("Frame", {
		Name = "Schools",
		Size = UDim2.fromOffset(SCHOOL_W, 248),
		BackgroundTransparency = 1,
		Parent = body,
	})
	Theme.create("UIListLayout", {
		Padding = UDim.new(0, SCHOOL_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = column,
	})
	self.SchoolButtons = {}
	for order, school in Weapons.SchoolOrder do
		local def = Weapons.Schools[school]
		local button = Theme.create("TextButton", {
			Name = school,
			Size = UDim2.fromOffset(SCHOOL_W, SCHOOL_H),
			BackgroundColor3 = Theme.Color.PanelRaised,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = order,
			Parent = column,
		})
		local stroke = Theme.stroke(button, Theme.Color.Emerald, 1, 1)
		-- Emerald edge on the equipped school.
		local equipped = Theme.create("Frame", {
			Name = "Equipped",
			Size = UDim2.new(0, 3, 1, 0),
			BackgroundColor3 = Theme.Color.Emerald,
			BorderSizePixel = 0,
			Visible = false,
			Parent = button,
		})
		Theme.label({
			Name = "Name",
			Position = UDim2.fromOffset(10, 5),
			Size = UDim2.new(1, -70, 0, 24),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Body,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = def.Name,
			Parent = button,
		})
		local level = Theme.label({
			Name = "Level",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 3),
			Size = UDim2.fromOffset(56, 28),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			TextColor3 = Theme.Color.Gold,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = button,
		})
		local track = Theme.create("Frame", {
			Name = "XP",
			Position = UDim2.fromOffset(10, 35),
			Size = UDim2.new(1, -20, 0, 5),
			BackgroundColor3 = Theme.Color.Track,
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			Parent = button,
		})
		local fill = Theme.create("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = Theme.Color.Emerald,
			BorderSizePixel = 0,
			Parent = track,
		})
		button.Activated:Connect(function()
			self.Selected = school
			self:Refresh()
		end)
		self.SchoolButtons[school] = { Button = button, Stroke = stroke, Equipped = equipped, Level = level, Fill = fill }
	end

	self:_buildSynergyButton(column, #Weapons.SchoolOrder + 1)

	local details = Theme.create("Frame", {
		Name = "Details",
		Position = UDim2.fromOffset(DETAIL_X, 0),
		Size = UDim2.fromOffset(DETAIL_W, 248),
		BackgroundTransparency = 1,
		Parent = body,
	})
	self.InfoLabel = Theme.label({
		Name = "Info",
		Size = UDim2.new(1, 0, 0, INFO_H),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		RichText = true,
		Parent = details,
	})
	self.List = Widgets.list({
		Parent = details,
		Position = UDim2.fromOffset(0, INFO_H + 4),
		Size = UDim2.fromOffset(DETAIL_W, 248 - INFO_H - 4),
	})
	self:_buildSynergyList(details)
end

-- Synergies ----------------------------------------------------------------------------

-- The fifth entry of the left column: "Synergies" and the active one's name.
function SpecializationPanel:_buildSynergyButton(column: Instance, order: number)
	local button = Theme.create("TextButton", {
		Name = SYNERGIES,
		Size = UDim2.fromOffset(SCHOOL_W, SCHOOL_H),
		BackgroundColor3 = Theme.Color.PanelRaised,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		Parent = column,
	})
	local stroke = Theme.stroke(button, Theme.Color.Emerald, 1, 1)
	Theme.label({
		Name = "Name",
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = SYNERGIES,
		Parent = button,
	})
	local active = Theme.label({
		Name = "Active",
		Position = UDim2.fromOffset(10, 26),
		Size = UDim2.new(1, -20, 0, 17),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = button,
	})
	button.Activated:Connect(function()
		self.Selected = SYNERGIES
		self:Refresh()
	end)
	self.SynergyButton = { Button = button, Stroke = stroke, Active = active }
end

-- Six fixed rows, updated in place (so a choice never resets the scroll position):
--   Duelist                                  Select
--   Sword & Shield 10/10  +  Dual Daggers 7/10
--   A parry or perfect dodge makes your next hit critical.
function SpecializationPanel:_buildSynergyList(details: Instance)
	self.SynergyRows = {}
	self.SynergyList = Widgets.list({
		Parent = details,
		Name = "SynergyList",
		Position = UDim2.fromOffset(0, INFO_H + 4),
		Size = UDim2.fromOffset(DETAIL_W, 248 - INFO_H - 4),
	})
	self.SynergyList.Visible = false
	for order, id in (Skills :: any).SynergyOrder or {} do
		local def = (Skills :: any).Synergies[id]
		local button = Theme.create("TextButton", {
			Name = id,
			Size = UDim2.new(1, 0, 0, SYNERGY_ROW_H),
			BackgroundColor3 = Theme.Color.PanelRaised,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = order,
			Parent = self.SynergyList,
		})
		local stroke = Theme.stroke(button, Theme.Color.Emerald, 1, 1)
		local title = Theme.label({
			Name = "Title",
			Position = UDim2.fromOffset(10, 4),
			Size = UDim2.new(1, -110, 0, 22),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Body,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = def.Name,
			Parent = button,
		})
		local right = Theme.label({
			Name = "State",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 4),
			Size = UDim2.fromOffset(90, 22),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Caption,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = button,
		})
		local schools = Theme.label({
			Name = "Schools",
			Position = UDim2.fromOffset(10, 26),
			Size = UDim2.new(1, -20, 0, 18),
			TextSize = Theme.TextSize.Small,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			RichText = true,
			Parent = button,
		})
		Theme.label({
			Name = "Text",
			Position = UDim2.fromOffset(10, 45),
			Size = UDim2.new(1, -20, 0, 18),
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Color.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = def.Text or "",
			Parent = button,
		})
		button.Activated:Connect(function()
			self:_chooseSynergy(id)
		end)
		self.SynergyRows[id] = { Button = button, Stroke = stroke, Title = title, Right = right, Schools = schools }
	end
end

-- The line above the list: a refusal for REASON_TIME seconds, else the standing explanation.
function SpecializationPanel:_showReason(text: string)
	self._reason = text
	self._reasonToken = (self._reasonToken or 0) + 1
	local token = self._reasonToken
	self:Refresh()
	task.delay(REASON_TIME, function()
		if self._reasonToken == token then
			self._reason = nil
			if self.IsOpen then
				self:Refresh()
			end
		end
	end)
end

function SpecializationPanel:_chooseSynergy(id: string)
	if self._pending then
		return -- one question at a time; the remote is rate limited
	end
	local def = (Skills :: any).Synergies[id]
	if not SynergyBadge.isUnlocked(self.State, def) then
		self:_showReason(string.format("%s needs Mastery %d in both schools.", def.Name, def.Mastery or 10))
		return
	end
	local active = SynergyBadge.active(self.State)
	-- pcall: Net asserts on a remote it does not know (an older server).
	if not pcall(Net.send, "SetSynergy", if active == id then "" else id) then
		self:_showReason(REASONS.Unknown)
		return
	end
	self._pending = id
	self._reason = nil
	self._pendingToken = (self._pendingToken or 0) + 1
	local token = self._pendingToken
	task.delay(ANSWER_TIMEOUT, function()
		if self._pending and self._pendingToken == token then
			self._pending = nil
			if self.IsOpen then
				self:_showReason("No answer from the server. Try again.")
			end
		end
	end)
	self:Refresh()
end

-- Notify("Synergy", { Id, Ok, Reason }). Returns a refusal text the caller should show when this panel is closed.
function SpecializationPanel:SynergyResult(payload: { [string]: any }): string?
	self._pending = nil
	local text = if payload.Ok == true then nil else (REASONS[payload.Reason] or REASONS.Unknown)
	if not self.IsOpen then
		return text
	end
	if text then
		self:_showReason(text)
	else
		self:Refresh()
	end
	return nil
end

-- Refresh ------------------------------------------------------------------------------

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

-- Escapes text for a RichText label (school names contain "&").
local function escape(text: string): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	return escaped
end

function SpecializationPanel:_refreshSynergies(shown: boolean)
	local activeId, activeDef = SynergyBadge.active(self.State)
	local entry = self.SynergyButton
	entry.Active.Text = if activeDef then "Active: " .. activeDef.Name else "None active"
	entry.Active.TextColor3 = if activeDef then Theme.Color.Emerald else Theme.Color.TextDim
	entry.Stroke.Transparency = if shown then 0 else 1
	entry.Button.BackgroundTransparency = if shown then 0.2 else 0.55
	self.SynergyList.Visible = shown
	self.List.Visible = not shown
	if not shown then
		return
	end
	self.InfoLabel.Text = if self._reason
		then string.format('<font size="15" color="%s">%s</font>', hex(Theme.Color.Gold), escape(self._reason))
		else string.format('<font size="15" color="%s">%s</font>', hex(Theme.Color.TextDim), SYNERGY_INFO)
	for id, row in self.SynergyRows do
		local def = (Skills :: any).Synergies[id]
		local need = def.Mastery or 10
		local unlocked = SynergyBadge.isUnlocked(self.State, def)
		local active = id == activeId
		local parts = {}
		for _, school in def.Schools do
			local level = self:_mastery(school)
			local color = if level >= need then Theme.Color.Emerald else Theme.Color.TextDim
			local name = Weapons.Schools[school] and Weapons.Schools[school].Name or school
			table.insert(
				parts,
				string.format('<font color="%s">%s %d/%d</font>', hex(color), escape(name), math.min(level, need), need)
			)
		end
		row.Schools.Text = table.concat(parts, "  +  ")
		row.Title.TextColor3 = if active
			then Theme.Color.Gold
			elseif unlocked then Theme.Color.Text
			else Theme.Color.TextDim
		row.Right.Text = if self._pending == id
			then "..."
			elseif active then "Active"
			elseif unlocked then "Select"
			else "Locked"
		row.Right.TextColor3 = if active
			then Theme.Color.Emerald
			elseif unlocked then Theme.Color.Gold
			else Theme.Color.GoldDim
		row.Stroke.Transparency = if active then 0 else 1
		row.Button.BackgroundTransparency = if active then 0.2 else 0.55
	end
end

function SpecializationPanel:Refresh()
	local equippedSchool = self.Combat:GetSchool()
	local selected = self.Selected or equippedSchool
	local synergies = selected == SYNERGIES
	if not synergies and not Weapons.Schools[selected] then
		selected = Weapons.SchoolOrder[1]
	end
	self.Selected = selected
	local maxLevel = Balance.Mastery.MaxLevel

	for school, entry in self.SchoolButtons do
		local level, xp = self:_mastery(school)
		entry.Level.Text = "Lv " .. level
		local ratio = if level >= maxLevel then 1 else math.clamp(xp / Balance.MasteryXPToNext(level), 0, 1)
		entry.Fill.Size = UDim2.fromScale(ratio, 1)
		entry.Equipped.Visible = school == equippedSchool
		local active = school == selected
		entry.Stroke.Transparency = if active then 0 else 1
		entry.Button.BackgroundTransparency = if active then 0.2 else 0.55
	end
	self:_refreshSynergies(synergies)
	if synergies then
		return self.SynergyButton.Button
	end

	local level, xp = self:_mastery(selected)
	local schoolDef = Weapons.Schools[selected]
	local progress = if level >= maxLevel
		then "max level"
		else string.format("%s / %s XP", Theme.formatNumber(math.floor(xp)), Theme.formatNumber(Balance.MasteryXPToNext(level)))
	self.InfoLabel.Text = string.format(
		'<b>%s</b>  <font color="%s">Mastery %d  -  %s%s</font>',
		escape(schoolDef.Name),
		hex(Theme.Color.TextDim),
		level,
		progress,
		if selected == equippedSchool then "  -  equipped" else ""
	)

	Widgets.clear(self.List)
	local order = 0
	local first = nil
	for _, def in (Skills :: any)[selected] or {} do
		order += 1
		local unlocked = level >= (def.Mastery or 1)
		local button = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = def.Name,
			TitleColor = if unlocked then Theme.Color.Text else Theme.Color.TextDim,
			Subtitle = SpecializationPanel.describe(def),
			Right = if unlocked then "Ready" else "Lv " .. (def.Mastery or 1),
			RightColor = if unlocked then Theme.Color.Emerald else Theme.Color.GoldDim,
		})
		first = first or button
	end
	local passive = (Skills :: any).Passives and (Skills :: any).Passives[selected]
	if passive then
		order += 1
		local unlocked = level >= (passive.Mastery or Balance.Mastery.PassiveLevel)
		Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = "Passive: " .. passive.Name,
			TitleColor = if unlocked then Theme.Color.Gold else Theme.Color.TextDim,
			Subtitle = SpecializationPanel.describePassive(passive),
			Right = if unlocked then "Active" else "Lv " .. (passive.Mastery or Balance.Mastery.PassiveLevel),
			RightColor = if unlocked then Theme.Color.Emerald else Theme.Color.GoldDim,
		})
	end
	return self.SchoolButtons[selected].Button or first
end

-- Panel ------------------------------------------------------------------------------------

function SpecializationPanel:Open()
	self.IsOpen = true
	self.Selected = nil -- start on the equipped school
	local first = self:Refresh()
	self.Window:Open(first)
end

function SpecializationPanel:Close()
	self.IsOpen = false
	self.Window:Close()
end

function SpecializationPanel:Toggle()
	if self.IsOpen then
		self:Close()
	else
		self:Open()
	end
end

return SpecializationPanel
