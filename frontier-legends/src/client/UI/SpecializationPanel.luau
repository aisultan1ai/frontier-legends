-- Specialization panel (GDD 3.3, 4.1-4.4, 4.6): the four weapon schools with their mastery level and XP bar,
-- the selected school's four skills (unlock level and a short description built from Data/Skills) and its passive,
-- plus the synergy note. Opened with K, D-pad up held, or the HUD button; one menu at a time (UIController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Skills = require(Data:WaitForChild("Skills"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))

local SCHOOL_W = 200
local SCHOOL_H = 56
local DETAIL_X = SCHOOL_W + 12
local DETAIL_W = 676 - DETAIL_X
local INFO_H = 26
local SYNERGY_TEXT = "Synergies unlock at Mastery 10 in two schools (coming soon)."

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
		if self.IsOpen and (key == "*" or key == "Mastery" or key == "Loadout" or key == "Inventory") then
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
		Padding = UDim.new(0, 4),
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
			Position = UDim2.fromOffset(10, 6),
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
			Position = UDim2.new(1, -10, 0, 4),
			Size = UDim2.fromOffset(56, 28),
			Font = Theme.Font.Bold,
			TextSize = Theme.TextSize.Number,
			TextColor3 = Theme.Color.Gold,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = button,
		})
		local track = Theme.create("Frame", {
			Name = "XP",
			Position = UDim2.fromOffset(10, 40),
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

function SpecializationPanel:Refresh()
	local equippedSchool = self.Combat:GetSchool()
	local selected = self.Selected or equippedSchool
	if not Weapons.Schools[selected] then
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
	order += 1
	local synergy = Theme.label({
		Name = "Synergy",
		Size = UDim2.new(1, 0, 0, 48),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = SYNERGY_TEXT,
		LayoutOrder = order,
		Parent = self.List,
	})
	Theme.padding(synergy, 10, 10, 0, 0)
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
