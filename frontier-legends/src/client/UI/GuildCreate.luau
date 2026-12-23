-- Found a guild (the Guild Registry desk next to Guildmaster Rhea): J-social.md §2.2, §4.5; mock-up
-- concepts/23-social/guild-create.png. UIController registers it as Menus.GuildCreate (INTERACTION_MENUS
-- GuildRegistrar), so it closes when the player walks away.
--   left    name and tag fields with their rules, then the requirements (level, Gold, not in a guild, cooldown)
--   middle  two colour pickers (Balance.Guild.Colors, 12 swatches each); the same colour can't be picked twice
--   right   live preview (a banner in the two colours on a two-post stand, the [TAG] plate) and Create
-- No emblem shapes in v1. The server checks everything again (filter, name and tag claims, Gold).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent:WaitForChild("Widgets"))
local ItemInfo = require(script.Parent:WaitForChild("ItemInfo"))

local CONFIG = Balance.Guild
local LEFT_W = 230
local MID_X = 242
local RIGHT_X = 528
local RIGHT_W = 676 - RIGHT_X
local SWATCH = 40
local SWATCH_GAP = 2
local FIELD_H = 44

local GuildCreate = {}
GuildCreate.__index = GuildCreate

local function nameProblem(name: string): string?
	if #name < CONFIG.NameMin then
		return "Enter a name"
	end
	if #name > CONFIG.NameMax then
		return "Name too long"
	end
	if not string.match(name, "^%a[%a%d ]*$") or string.find(name, "  ", 1, true) or string.sub(name, -1) == " " then
		return "Check the name"
	end
	return nil
end

local function tagProblem(tag: string): string?
	if #tag < CONFIG.TagMin then
		return "Enter a tag"
	end
	if #tag > CONFIG.TagMax or not string.match(tag, "^[%u%d]+$") then
		return "Check the tag"
	end
	return nil
end

local function field(parent: Instance, y: number, width: number, placeholder: string, maxLength: number): TextBox
	local frame = Theme.create("Frame", {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.fromOffset(width, FIELD_H),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		Parent = parent,
	})
	Theme.corner(frame)
	Theme.stroke(frame, Theme.Color.GoldDim, 0.4, 1)
	local box = Theme.create("TextBox", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = frame,
	})
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > maxLength then
			box.Text = string.sub(box.Text, 1, maxLength)
		end
	end)
	return box
end

local function caption(parent: Instance, x: number, y: number, width: number, text: string, color: Color3?): TextLabel
	return Theme.label({
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 18),
		TextSize = Theme.TextSize.Small,
		TextColor3 = color or Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		Parent = parent,
	})
end

function GuildCreate.new(gui: ScreenGui, registry)
	local self = setmetatable({}, GuildCreate)
	self.State = registry.StateController
	self.Social = registry.SocialController
	self.IsOpen = false
	self.C1 = 1
	self.C2 = 2

	self.Window = Widgets.window(gui, {
		Name = "GuildCreate",
		Title = "Found a Guild",
		OnClose = function()
			self:Close()
		end,
	})
	self.Window.Title.Size = UDim2.new(0, 300, 1, 0)
	self.Backdrop = self.Window.Backdrop
	self:_build()

	self.State.Changed:Connect(function(key)
		if self.IsOpen and (key == "*" or key == "Level" or key == "Gold" or key == "Guild") then
			self:Refresh()
		end
	end)
	if self.Social then
		self.Social.GuildChanged:Connect(function(view)
			-- Founded (or joined meanwhile): the registry has done its job.
			if view and self.IsOpen then
				self:Close()
			end
		end)
	end
	return self
end

function GuildCreate:_build()
	local body = self.Window.Body

	-- Left: name, tag, requirements.
	caption(body, 0, 0, LEFT_W, "Name")
	self.NameBox = field(body, 20, LEFT_W, "Iron Wolves", CONFIG.NameMax)
	caption(
		body,
		0,
		66,
		LEFT_W,
		("%d-%d letters, digits, single spaces"):format(CONFIG.NameMin, CONFIG.NameMax),
		Theme.Color.TextDim
	)
	caption(body, 0, 90, LEFT_W, "Tag")
	self.TagBox = field(body, 110, 110, "IRWF", CONFIG.TagMax)
	caption(body, 118, 122, LEFT_W - 118, ("%d-%d letters or digits"):format(CONFIG.TagMin, CONFIG.TagMax), Theme.Color.TextDim)
	self.Requirements = Theme.label({
		Position = UDim2.fromOffset(0, 162),
		Size = UDim2.fromOffset(LEFT_W, 86),
		TextSize = Theme.TextSize.Small,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		Parent = body,
	})

	self.NameBox:GetPropertyChangedSignal("Text"):Connect(function()
		self:Refresh()
	end)
	self.TagBox:GetPropertyChangedSignal("Text"):Connect(function()
		local upper = string.upper(self.TagBox.Text)
		if upper ~= self.TagBox.Text then
			self.TagBox.Text = upper
			return
		end
		self:Refresh()
	end)

	-- Middle: colours.
	caption(body, MID_X, 0, 276, "Banner colour")
	self.Picker1 = Widgets.swatches({
		Parent = body,
		Position = UDim2.fromOffset(MID_X, 20),
		Colors = CONFIG.Colors,
		Names = CONFIG.ColorNames,
		Size = SWATCH,
		Gap = SWATCH_GAP,
		Selected = self.C1,
		OnSelect = function(index)
			self.C1 = index
			self:Refresh()
		end,
	})
	caption(body, MID_X, 112, 276, "Band and tag colour")
	self.Picker2 = Widgets.swatches({
		Parent = body,
		Position = UDim2.fromOffset(MID_X, 132),
		Colors = CONFIG.Colors,
		Names = CONFIG.ColorNames,
		Size = SWATCH,
		Gap = SWATCH_GAP,
		Selected = self.C2,
		OnSelect = function(index)
			self.C2 = index
			self:Refresh()
		end,
	})
	self.ColorNames = Theme.label({
		Position = UDim2.fromOffset(MID_X, 222),
		Size = UDim2.fromOffset(276, 20),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = body,
	})

	-- Right: preview (two posts and a top beam, the cloth hangs from the beam) and Create.
	local stand = Theme.create("Frame", {
		Name = "Preview",
		Position = UDim2.fromOffset(RIGHT_X + (RIGHT_W - 64) / 2, 4),
		Size = UDim2.fromOffset(64, 92),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local wood = Color3.fromRGB(107, 90, 58)
	for _, x in { 0, 60 } do
		Theme.create("Frame", {
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(4, 92),
			BackgroundColor3 = wood,
			BorderSizePixel = 0,
			Parent = stand,
		})
	end
	Theme.create("Frame", {
		Size = UDim2.fromOffset(64, 4),
		BackgroundColor3 = Color3.fromRGB(138, 116, 74),
		BorderSizePixel = 0,
		Parent = stand,
	})
	self.Cloth = Theme.create("Frame", {
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.fromOffset(48, 72),
		BorderSizePixel = 0,
		Parent = stand,
	})
	self.Band = Theme.create("Frame", {
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 10),
		BorderSizePixel = 0,
		Parent = self.Cloth,
	})
	self.PreviewTag = Theme.label({
		Position = UDim2.fromOffset(RIGHT_X, 100),
		Size = UDim2.fromOffset(RIGHT_W, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Body,
		Parent = body,
	})
	self.PreviewName = Theme.label({
		Position = UDim2.fromOffset(RIGHT_X, 122),
		Size = UDim2.fromOffset(RIGHT_W, 20),
		TextSize = Theme.TextSize.Small,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = body,
	})
	self.Cost = Theme.label({
		Position = UDim2.fromOffset(RIGHT_X, 150),
		Size = UDim2.fromOffset(RIGHT_W, 22),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Gold,
		Text = Theme.formatNumber(CONFIG.CreateCost) .. " Gold",
		Parent = body,
	})
	self.CreateButton = Widgets.action({
		Parent = body,
		Position = UDim2.fromOffset(RIGHT_X, 192),
		Width = RIGHT_W,
		Text = "Found guild",
		Color = Theme.Color.Gold,
		OnClick = function()
			self:_create()
		end,
	})
end

function GuildCreate:_values(): (string, string)
	local name = string.gsub(self.NameBox.Text, "^%s+", "")
	name = string.gsub(name, "%s+$", "")
	return name, string.upper(self.TagBox.Text)
end

-- The first reason Create is unavailable (short, for the button), or nil.
function GuildCreate:_blocker(): string?
	local data = self.State.Data
	local level = if data and typeof(data.Level) == "number" then data.Level else 1
	local guild = data and data.Guild
	if self.Social and self.Social.Guild or (typeof(guild) == "table" and typeof(guild.Id) == "string" and guild.Id ~= "") then
		return "Already in a guild"
	end
	if level < CONFIG.CreateLevel then
		return ("Needs level %d"):format(CONFIG.CreateLevel)
	end
	if ItemInfo.gold(data) < CONFIG.CreateCost then
		return "Not enough Gold"
	end
	local leftAt = typeof(guild) == "table" and tonumber(guild.LeftAt) or 0
	if leftAt + CONFIG.RejoinCooldown > os.time() then
		return "Recently left a guild"
	end
	local name, tag = self:_values()
	return nameProblem(name) or tagProblem(tag) or (if self.C1 == self.C2 then "Pick two colours" else nil)
end

function GuildCreate:Refresh()
	local data = self.State.Data
	local level = if data and typeof(data.Level) == "number" then data.Level else 1
	local gold = ItemInfo.gold(data)
	local function line(ok: boolean, text: string): string
		local color = if ok then "#2ECC8C" else "#A09E96"
		return ('<font color="%s">%s</font>  %s'):format(color, if ok then "◆" else "◇", text)
	end
	local guild = data and data.Guild
	local leftAt = typeof(guild) == "table" and tonumber(guild.LeftAt) or 0
	local wait = leftAt + CONFIG.RejoinCooldown - os.time()
	local notInGuild = not (self.Social and self.Social.Guild)
	self.Requirements.Text = table.concat({
		line(level >= CONFIG.CreateLevel, ("Level %d (you: %d)"):format(CONFIG.CreateLevel, level)),
		line(gold >= CONFIG.CreateCost, ("%s Gold (you: %s)"):format(Theme.formatNumber(CONFIG.CreateCost), Theme.formatNumber(gold))),
		line(notInGuild, "Not in a guild"),
		line(wait <= 0, if wait > 0 then ("Rejoin wait: %d h left"):format(math.ceil(wait / 3600)) else "No rejoin wait"),
	}, "\n")

	self.Picker1:SetDisabled(self.C2)
	self.Picker2:SetDisabled(self.C1)
	local c1 = CONFIG.Colors[self.C1] or Theme.Color.Gold
	local c2 = CONFIG.Colors[self.C2] or Theme.Color.Text
	self.Cloth.BackgroundColor3 = c1
	self.Band.BackgroundColor3 = c2
	local names = CONFIG.ColorNames or {}
	self.ColorNames.Text = ("%s and %s"):format(tostring(names[self.C1] or self.C1), tostring(names[self.C2] or self.C2))
	local name, tag = self:_values()
	self.PreviewTag.Text = ("[%s]"):format(if tag ~= "" then tag else "TAG")
	self.PreviewTag.TextColor3 = c2
	self.PreviewName.Text = if name ~= "" then name else "Your guild"

	local blocker = self:_blocker()
	self.CreateButton:Set(blocker == nil, blocker or "Found guild")
end

function GuildCreate:_create()
	if self:_blocker() or not self.Social then
		return
	end
	local name, tag = self:_values()
	Widgets.confirm(
		self.Window,
		"Found a guild",
		("Found %s [%s] for %s Gold? The name and tag can't be changed later."):format(
			name,
			tag,
			Theme.formatNumber(CONFIG.CreateCost)
		),
		"Found",
		function()
			self.Social:GuildCreate(name, tag, self.C1, self.C2)
		end
	)
end

function GuildCreate:Open(_info: any)
	self.IsOpen = true
	if self.C1 == self.C2 then
		self.C2 = (self.C1 % #CONFIG.Colors) + 1
	end
	self.Picker1:Set(self.C1)
	self.Picker2:Set(self.C2)
	self:Refresh()
	self.Window:Open()
end

function GuildCreate:Close()
	self.IsOpen = false
	self.Window:Close()
end

return GuildCreate
