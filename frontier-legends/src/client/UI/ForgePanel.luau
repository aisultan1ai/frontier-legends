-- Forge (opened by the Forge ProximityPrompt through InteractionController): Smelt, Craft and Enhance tabs,
-- Dismantle with a confirm dialog, the Blacksmith level and XP. Disabled buttons say why. The Craft list is grouped under
-- headers: weapons, then one group per armour set. Enhance shows what the next level gives.
-- The client only shows requirements from shared data; ForgeService checks everything again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Armor = require(Data:WaitForChild("Armor")) :: any
local Balance = require(Data:WaitForChild("Balance"))
local Recipes = require(Data:WaitForChild("Recipes"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local LIST_W = 250
local DETAIL_X = LIST_W + 12
local DETAIL_W = 676 - DETAIL_X
local ACTION_Y = 192
local MAX_SMELT = 50 -- Net validation allows 1..50

local TABS = { "Smelt", "Craft", "Enhance" }

local ForgePanel = {}
ForgePanel.__index = ForgePanel

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

local function percent(chance: number): string
	return string.format("%d%%", math.floor(chance * 100 + 0.5))
end

function ForgePanel.new(gui: ScreenGui, registry)
	local self = setmetatable({}, ForgePanel)
	self.State = registry.StateController
	self.IsOpen = false
	self.Tab = "Smelt"
	self.Selected = { Smelt = Recipes.SmeltOrder[1], Craft = Recipes.CraftOrder[1], Enhance = nil }
	self.SmeltCount = 1

	self.Window = Widgets.window(gui, {
		Name = "Forge",
		Title = "Forge",
		OnClose = function()
			self:Close()
		end,
	})
	self.Backdrop = self.Window.Backdrop
	self.Window.Title.Size = UDim2.new(0, 92, 1, 0)

	self:_buildHeader()
	self:_buildBody()

	self.State.Changed:Connect(function(key)
		local shown = key == "Inventory" or key == "Gold" or key == "Professions" or key == "Loadout" or key == "Armor"
		if self.IsOpen and (key == "*" or shown) then
			self:Refresh()
		end
	end)
	return self
end

-- Layout -----------------------------------------------------------------------------------

function ForgePanel:_buildHeader()
	local header = self.Window.Header
	self.Tabs = Widgets.tabs({
		Parent = header,
		Position = UDim2.fromOffset(112, 0),
		Names = TABS,
		Width = 92,
		OnSelect = function(name)
			self.Tab = name
			self:Refresh()
		end,
	})

	local smith = Theme.create("Frame", {
		Name = "Blacksmith",
		Position = UDim2.fromOffset(410, 0),
		Size = UDim2.fromOffset(222, Widgets.HeaderHeight),
		BackgroundTransparency = 1,
		Parent = header,
	})
	self.SmithLabel = Theme.label({
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 24),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = smith,
	})
	self.SmithXP = Theme.label({
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 24),
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = smith,
	})
	local track = Theme.create("Frame", {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = Theme.Color.Track,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = smith,
	})
	self.SmithFill = Theme.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Color.Emerald,
		BorderSizePixel = 0,
		Parent = track,
	})
end

function ForgePanel:_buildBody()
	local body = self.Window.Body
	self.List = Widgets.list({
		Parent = body,
		Size = UDim2.fromOffset(LIST_W, 248),
	})

	local details = Theme.create("Frame", {
		Name = "Details",
		Position = UDim2.fromOffset(DETAIL_X, 0),
		Size = UDim2.fromOffset(DETAIL_W, 248),
		BackgroundTransparency = 1,
		Parent = body,
	})
	self.Details = details

	self.NameLabel = Theme.label({
		Name = "ItemName",
		Size = UDim2.new(1, 0, 0, 26),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = details,
	})
	self.Lines = {}
	for i = 1, 6 do
		self.Lines[i] = Theme.label({
			Name = "Line" .. i,
			Position = UDim2.fromOffset(0, 28 + (i - 1) * 24),
			Size = UDim2.new(1, 0, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			RichText = true,
			Parent = details,
		})
	end

	self.Stepper = Widgets.stepper({
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		OnChanged = function(value)
			self.SmeltCount = value
			if self.IsOpen and self.Tab == "Smelt" then
				self:_refreshSmeltDetails()
			end
		end,
	})
	self.MainAction = Widgets.action({
		Name = "Main",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = DETAIL_W,
		Text = "",
		OnClick = function()
			self:_onMain()
		end,
	})
	self.DismantleAction = Widgets.action({
		Name = "Dismantle",
		Parent = details,
		Position = UDim2.fromOffset(0, ACTION_Y),
		Width = 150,
		Text = "Dismantle",
		Color = Theme.Color.Danger,
		OnClick = function()
			self:_dismantle()
		end,
	})
end

local function placeMain(self, x: number)
	self.MainAction.Button.Position = UDim2.fromOffset(x, ACTION_Y)
	self.MainAction.Button.Size = UDim2.fromOffset(DETAIL_W - x, Widgets.Touch)
end

-- Shared helpers ---------------------------------------------------------------------------

function ForgePanel:_blacksmith(): number
	local level = ItemInfo.professionLevel(self.State.Data, "Blacksmith")
	return level
end

-- Input lines "Iron Ore   3 / 4" with have/need colours. Returns the first missing input text or nil.
function ForgePanel:_showInputs(startLine: number, inputs: { [string]: number }, multiplier: number): (string?, number)
	local data = self.State.Data
	local missing: string? = nil
	local line = startLine
	for _, input in ItemInfo.sortedInputs(inputs, multiplier) do
		local have = ItemInfo.countStack(data, input.Id)
		local enough = have >= input.Need
		local color = if enough then Theme.Color.Emerald else Theme.Color.Danger
		if self.Lines[line] then
			self.Lines[line].Text = string.format(
				'%s  <font color="%s"><b>%s / %s</b></font>',
				ItemInfo.stackName(input.Id),
				hex(color),
				Theme.formatNumber(have),
				Theme.formatNumber(input.Need)
			)
		end
		line += 1
		if not enough and not missing then
			missing = string.format("Need %d %s", input.Need, ItemInfo.stackName(input.Id))
		end
	end
	return missing, line
end

function ForgePanel:_clearDetails()
	self.NameLabel.Text = ""
	self.NameLabel.TextColor3 = Theme.Color.Text
	for _, label in self.Lines do
		label.Text = ""
	end
	self.Stepper:SetVisible(false)
	self.DismantleAction:SetVisible(false)
	self.MainAction:SetVisible(true)
	placeMain(self, 0)
end

-- How many times a smelt recipe can run with the current stacks.
function ForgePanel:_smeltMax(recipe: any): number
	local data = self.State.Data
	local max = MAX_SMELT
	for id, need in recipe.Inputs do
		max = math.min(max, math.floor(ItemInfo.countStack(data, id) / need))
	end
	return math.max(0, max)
end

-- Smelt --------------------------------------------------------------------------------------

function ForgePanel:_refreshSmeltDetails()
	self:_clearDetails()
	local recipe = Recipes.Smelt[self.Selected.Smelt]
	if not recipe then
		self.Lines[1].Text = "Select a recipe"
		self.MainAction:Set(false, "Smelt")
		return
	end
	local level = self:_blacksmith()
	local max = self:_smeltMax(recipe)
	local count = math.clamp(self.SmeltCount, 1, math.max(1, max))
	self.SmeltCount = count

	self.NameLabel.Text = string.format("%s  x%d", ItemInfo.stackName(recipe.Output), (recipe.OutputCount or 1) * count)
	self.Lines[1].Text = string.format("Blacksmith %d  -  +%d XP each", recipe.Blacksmith, recipe.XP or 0)
	local missing = self:_showInputs(2, recipe.Inputs, count)

	self.Stepper:SetVisible(true)
	self.Stepper:SetQuiet(count, math.max(1, max))
	local stepperWidth = 3 * Widgets.Touch + 48 + 12
	placeMain(self, stepperWidth + 8)

	if level < recipe.Blacksmith then
		self.MainAction:Set(false, "Blacksmith " .. recipe.Blacksmith)
	elseif missing then
		self.MainAction:Set(false, missing)
	else
		self.MainAction:Set(true, "Smelt")
	end
end

function ForgePanel:_buildSmeltList()
	local level = self:_blacksmith()
	local first = nil
	for order, recipeId in Recipes.SmeltOrder do
		local recipe = Recipes.Smelt[recipeId]
		if recipe then
			local locked = level < recipe.Blacksmith
			local inputs = {}
			for _, input in ItemInfo.sortedInputs(recipe.Inputs, 1) do
				table.insert(inputs, string.format("%d %s", input.Need, ItemInfo.stackName(input.Id)))
			end
			local max = self:_smeltMax(recipe)
			local button, setSelected = Widgets.row({
				Parent = self.List,
				LayoutOrder = order,
				Title = ItemInfo.stackName(recipe.Output),
				TitleColor = if locked then Theme.Color.TextDim else Theme.Color.Text,
				Subtitle = if locked then "Blacksmith " .. recipe.Blacksmith else table.concat(inputs, ", "),
				Right = if max > 0 and not locked then "x" .. max else nil,
				RightColor = Theme.Color.Emerald,
				OnSelect = function()
					self.Selected.Smelt = recipeId
					self.SmeltCount = 1
					self:Refresh()
				end,
			})
			setSelected(recipeId == self.Selected.Smelt)
			first = first or button
		end
	end
	return first
end

-- Craft --------------------------------------------------------------------------------------

function ForgePanel:_refreshCraftDetails()
	self:_clearDetails()
	local recipe = Recipes.Craft[self.Selected.Craft]
	local def = recipe and (Weapons.Items :: any)[recipe.Output]
	if not recipe or not def then
		self.Lines[1].Text = "Select a recipe"
		self.MainAction:Set(false, "Craft")
		return
	end
	local data = self.State.Data
	local level = self:_blacksmith()
	local fee = math.floor((def.Value or 0) * Balance.Forge.CraftFeeRatio)
	local gold = ItemInfo.gold(data)

	self.NameLabel.Text = def.Name
	self.NameLabel.TextColor3 = ItemInfo.rarityColor(def.Rarity)
	local levelColor = if level >= recipe.Blacksmith then Theme.Color.Emerald else Theme.Color.Danger
	self.Lines[1].Text = string.format(
		'%s  -  <font color="%s">Blacksmith %d</font> (you %d)',
		if ItemInfo.isArmor(def)
			then ItemInfo.statText(ItemInfo.armorStats(def, nil))
			else string.format("Damage <b>%d</b>", def.BaseDamage or 0),
		hex(levelColor),
		recipe.Blacksmith,
		level
	)
	local missing, nextLine = self:_showInputs(2, recipe.Inputs, 1)
	local feeColor = if gold >= fee then Theme.Color.Emerald else Theme.Color.Danger
	if self.Lines[nextLine] then
		self.Lines[nextLine].Text = string.format('Fee  <font color="%s"><b>%s Gold</b></font>', hex(feeColor), Theme.formatNumber(fee))
	end
	local guaranteed, chance = Formulas.CraftQuality(level, recipe.Blacksmith, ItemInfo.anyUncommon(recipe.Inputs))
	local better = Formulas.NextQuality(guaranteed)
	local qualityText = string.format(
		'Quality <font color="%s">%s</font>',
		hex(ItemInfo.qualityColor(guaranteed)),
		guaranteed
	)
	if better ~= guaranteed then
		qualityText ..= string.format(
			'  -  %s chance of <font color="%s">%s</font>',
			percent(chance),
			hex(ItemInfo.qualityColor(better)),
			better
		)
	end
	if self.Lines[nextLine + 1] then
		self.Lines[nextLine + 1].Text = qualityText
	end

	local stacks, items, capacity = ItemInfo.inventory(data)
	local used = 0
	for _ in stacks do
		used += 1
	end
	for _ in items do
		used += 1
	end

	if level < recipe.Blacksmith then
		self.MainAction:Set(false, "Blacksmith " .. recipe.Blacksmith)
	elseif missing then
		self.MainAction:Set(false, missing)
	elseif gold < fee then
		self.MainAction:Set(false, string.format("Need %s Gold", Theme.formatNumber(fee)))
	elseif used >= capacity then
		self.MainAction:Set(false, "Inventory full")
	else
		self.MainAction:Set(true, "Craft")
	end
end

-- Recipe ids of Recipes.CraftOrder by group: weapons first, then each armour set (both tiers together).
local SET_ORDER = { "Heavy", "Light", "Arcane" }
local function craftGroups(): { { Title: string, Ids: { string } } }
	local weapons = { Title = "Weapons", Ids = {} }
	local groups = { weapons }
	local sets = {}
	for _, set in SET_ORDER do
		local info = Armor.Sets[set]
		if info then
			local school = Weapons.Schools[info.Suits]
			local suits = if school then "  -  suits " .. school.Name else ""
			sets[set] = { Title = info.Name .. " armor" .. suits, Ids = {} }
			table.insert(groups, sets[set])
		end
	end
	for _, recipeId in Recipes.CraftOrder do
		local recipe = Recipes.Craft[recipeId]
		local def = recipe and (Weapons.Items :: any)[recipe.Output]
		if def then
			local group = if ItemInfo.isArmor(def) then sets[def.Set] else nil
			table.insert((group or weapons).Ids, recipeId)
		end
	end
	return groups
end

-- Base stats of a craftable piece without the RichText tags (row subtitles are plain text).
local function plainStats(def: any): string
	return (string.gsub(ItemInfo.statText(ItemInfo.armorStats(def, nil)), "</?b>", ""))
end

function ForgePanel:_buildCraftList()
	local level = self:_blacksmith()
	local first = nil
	local ordered: { any } = {} -- recipe ids, and { Title } for a header
	for _, group in craftGroups() do
		if #group.Ids > 0 then
			table.insert(ordered, { Title = group.Title })
			for _, recipeId in group.Ids do
				table.insert(ordered, recipeId)
			end
		end
	end
	for order, recipeId in ordered do
		if typeof(recipeId) == "table" then
			Theme.label({
				Name = "Header",
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, 26),
				Font = Theme.Font.Bold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Color.Gold,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = recipeId.Title,
				Parent = self.List,
			})
			continue
		end
		local recipe = Recipes.Craft[recipeId]
		local def = recipe and (Weapons.Items :: any)[recipe.Output]
		if recipe and def then
			local locked = level < recipe.Blacksmith
			local button, setSelected = Widgets.row({
				Parent = self.List,
				LayoutOrder = order,
				Title = def.Name,
				TitleColor = if locked then Theme.Color.TextDim else ItemInfo.rarityColor(def.Rarity),
				Subtitle = if locked
					then "Blacksmith " .. recipe.Blacksmith
					elseif ItemInfo.isArmor(def) then plainStats(def)
					else string.format("Damage %d", def.BaseDamage or 0),
				OnSelect = function()
					self.Selected.Craft = recipeId
					self:Refresh()
				end,
			})
			setSelected(recipeId == self.Selected.Craft)
			first = first or button
		end
	end
	return first
end

-- Enhance and dismantle ----------------------------------------------------------------------

function ForgePanel:_weapons(): { any }
	local list = {}
	for _, entry in ItemInfo.entries(self.State.Data) do
		if entry.Kind == "Item" then
			table.insert(list, entry)
		end
	end
	return list
end

-- What enhancing to `target` changes: "Damage 10.0 > 10.5", or the armour stats that go up. Armour bonuses are whole
-- numbers, so a level can leave them all where they are; the line says so instead of promising more.
local function enhancePreview(entry: any, target: number): string
	local def, instance = entry.Def, entry.Instance or {}
	if not ItemInfo.isArmor(def) then
		local nextInstance = { Quality = instance.Quality, Enhance = target }
		return string.format(
			'Damage %.1f > <font color="%s"><b>%.1f</b></font>',
			ItemInfo.weaponDamage(def, instance),
			hex(Theme.Color.Emerald),
			ItemInfo.weaponDamage(def, nextInstance)
		)
	end
	local now, after = ItemInfo.armorStats(def, instance), ItemInfo.armorStats(def, instance, target)
	for stat, value in after do
		if math.abs(value - (now[stat] or 0)) >= 0.05 then
			return table.concat(ItemInfo.statParts(after, now), "   ")
		end
	end
	local note = string.format('   <font color="%s">no change at this level</font>', hex(Theme.Color.TextDim))
	return ItemInfo.statText(now) .. note
end

-- Why an item cannot be dismantled (nil when it can).
local function dismantleBlock(entry: any): string?
	if entry.Equipped then
		return "Equipped"
	end
	if entry.Instance and entry.Instance.Bound then
		return "Bound"
	end
	if not ItemInfo.craftRecipeFor(entry.Id) then
		return "Can't dismantle"
	end
	return nil
end

function ForgePanel:_refreshEnhanceDetails()
	self:_clearDetails()
	local entry = ItemInfo.findEntry(self.State.Data, self.Selected.Enhance)
	if not entry or entry.Kind ~= "Item" then
		self.Lines[1].Text = if #self:_weapons() > 0 then "Select an item" else "No weapons or armor"
		self.MainAction:Set(false, "Enhance")
		return
	end
	local data = self.State.Data
	local instance = entry.Instance or {}
	local current = if typeof(instance.Enhance) == "number" then instance.Enhance else 0
	local fails = if typeof(instance.EnhanceFails) == "number" then instance.EnhanceFails else 0
	local target = current + 1
	local forge = Balance.Forge

	self.NameLabel.TextColor3 = ItemInfo.rarityColor(entry.Rarity)
	local stoneId = forge.EnhanceStone
	local haveStones = ItemInfo.countStack(data, stoneId)
	local gold = ItemInfo.gold(data)

	local mainText, mainEnabled
	if target > forge.EnhanceMax then
		self.NameLabel.Text = string.format("%s +%d", entry.Name, current)
		self.Lines[1].Text = "Maximum enhancement reached"
		mainText, mainEnabled = "Max level", false
	else
		self.NameLabel.Text = string.format("%s +%d > +%d", entry.Name, current, target)
		local goldCost, stones, chance = Formulas.EnhanceCost(target, fails)
		local chanceText = string.format("Chance <b>%s</b>", percent(chance))
		if fails > 0 and chance < 1 then
			chanceText ..= string.format(
				'  <font color="%s">(+%s from %d failed tries)</font>',
				hex(Theme.Color.Emerald),
				percent(forge.FailBonus * fails),
				fails
			)
		end
		self.Lines[1].Text = chanceText
		local goldColor = if gold >= goldCost then Theme.Color.Emerald else Theme.Color.Danger
		self.Lines[2].Text = string.format('Gold  <font color="%s"><b>%s</b></font>', hex(goldColor), Theme.formatNumber(goldCost))
		local stoneColor = if haveStones >= stones then Theme.Color.Emerald else Theme.Color.Danger
		self.Lines[3].Text = string.format(
			'%s  <font color="%s"><b>%d / %d</b></font>',
			ItemInfo.stackName(stoneId),
			hex(stoneColor),
			haveStones,
			stones
		)
		self.Lines[4].Text = enhancePreview(entry, target)
		self.Lines[5].Text = string.format('<font color="%s">A failed try never destroys or downgrades the item.</font>', hex(Theme.Color.TextDim))
		if gold < goldCost then
			mainText, mainEnabled = string.format("Need %s Gold", Theme.formatNumber(goldCost)), false
		elseif haveStones < stones then
			mainText, mainEnabled = string.format("Need %d stone%s", stones, if stones == 1 then "" else "s"), false
		else
			mainText, mainEnabled = "Enhance", true
		end
	end

	-- Dismantle preview.
	local recipe = ItemInfo.craftRecipeFor(entry.Id)
	if recipe then
		local returns = {}
		for _, input in ItemInfo.sortedInputs(recipe.Inputs, 1) do
			local back = math.floor(input.Need * forge.Dismantle.ReturnRatio)
			if back > 0 then
				table.insert(returns, string.format("%d %s", back, ItemInfo.stackName(input.Id)))
			end
		end
		self.Lines[6].Text = string.format(
			'<font color="%s">Dismantle: %s</font>',
			hex(Theme.Color.TextDim),
			if #returns > 0 then table.concat(returns, ", ") else "nothing back"
		)
	end

	self.DismantleAction:SetVisible(true)
	local blocked = dismantleBlock(entry)
	self.DismantleAction:Set(blocked == nil, blocked or "Dismantle")
	placeMain(self, 158)
	self.MainAction:Set(mainEnabled, mainText)
end

function ForgePanel:_buildEnhanceList()
	local first = nil
	local weapons = self:_weapons()
	if not ItemInfo.findEntry(self.State.Data, self.Selected.Enhance) then
		self.Selected.Enhance = if weapons[1] then weapons[1].Key else nil
	end
	for order, entry in weapons do
		local quality = entry.Instance and entry.Instance.Quality or "Standard"
		local button, setSelected = Widgets.row({
			Parent = self.List,
			LayoutOrder = order,
			Title = ItemInfo.displayName(entry),
			TitleColor = ItemInfo.rarityColor(entry.Rarity),
			Subtitle = if entry.Equipped then quality .. "  -  " .. entry.Equipped else quality,
			OnSelect = function()
				self.Selected.Enhance = entry.Key
				self:Refresh()
			end,
		})
		setSelected(entry.Key == self.Selected.Enhance)
		first = first or button
	end
	return first
end

-- Actions --------------------------------------------------------------------------------------

function ForgePanel:_onMain()
	if self.Tab == "Smelt" then
		local recipeId = self.Selected.Smelt
		if recipeId then
			Net.send("Smelt", recipeId, math.clamp(self.SmeltCount, 1, MAX_SMELT))
		end
	elseif self.Tab == "Craft" then
		local recipeId = self.Selected.Craft
		if recipeId then
			Net.send("Craft", recipeId)
		end
	elseif self.Tab == "Enhance" then
		local entry = ItemInfo.findEntry(self.State.Data, self.Selected.Enhance)
		if entry and entry.Guid then
			Net.send("Enhance", entry.Guid)
		end
	end
end

function ForgePanel:_dismantle()
	local entry = ItemInfo.findEntry(self.State.Data, self.Selected.Enhance)
	if not entry or not entry.Guid or dismantleBlock(entry) then
		return
	end
	local guid = entry.Guid
	Widgets.confirm(
		self.Window,
		"Dismantle?",
		string.format("Dismantle %s? The item is destroyed and only part of the materials come back.", ItemInfo.displayName(entry)),
		"Dismantle",
		function()
			Net.send("Dismantle", guid)
		end
	)
end

-- Panel ------------------------------------------------------------------------------------------

function ForgePanel:Refresh()
	local data = self.State.Data
	local level, xp = ItemInfo.professionLevel(data, "Blacksmith")
	self.SmithLabel.Text = "Blacksmith " .. level
	if level >= Balance.Professions.MaxLevel then
		self.SmithXP.Text = "Max"
		self.SmithFill.Size = UDim2.fromScale(1, 1)
	else
		local need = Balance.ProfessionXPToNext(level)
		self.SmithXP.Text = string.format("%s / %s XP", Theme.formatNumber(xp), Theme.formatNumber(need))
		self.SmithFill.Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1)
	end

	self.Tabs:Select(self.Tab, true)
	Widgets.clear(self.List)
	local first
	if self.Tab == "Smelt" then
		first = self:_buildSmeltList()
		self:_refreshSmeltDetails()
	elseif self.Tab == "Craft" then
		first = self:_buildCraftList()
		self:_refreshCraftDetails()
	else
		first = self:_buildEnhanceList()
		self:_refreshEnhanceDetails()
	end
	return first
end

function ForgePanel:Open()
	self.IsOpen = true
	self:Refresh()
	self.Window:Open(self.Tabs.Buttons[self.Tab])
end

function ForgePanel:Close()
	self.IsOpen = false
	self.Window:Close()
end

function ForgePanel:Toggle()
	if self.IsOpen then
		self:Close()
	else
		self:Open()
	end
end

return ForgePanel
