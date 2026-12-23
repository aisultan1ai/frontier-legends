-- Social markers (J-social.md §2.9, §3.2, §3.3; mock-up concepts/23-social/player-menu.png):
--   * Overhead: a small [TAG] in the guild's first colour (your own guild a little brighter) and, for party members,
--     a diamond (emerald; gold for the leader). Up to Social.MaxTags players within Social.TagRange, nearest first.
--   * Edge arrows: a party member off screen and farther than Social.ArrowMinDistance gets a chevron on the screen
--     edge pointing to them, with name and distance. At most Social.MaxArrows; hidden while a menu is open.
--   * Starts GuildBoard (the Guild Board and the banner stands in the Guild Quarter).
-- UIController mounts it in a full-canvas slot below the panels: SocialMarkers.new(slot, registry, { Touch }).
-- Shapes are diamonds and chevrons only, never a cross.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local player = Players.LocalPlayer
local SOCIAL = Balance.Social
local TAG_INTERVAL = 0.25
local ARROW_MARGIN = 36
local ARROW_W = 150

local SocialMarkers = {}
SocialMarkers.__index = SocialMarkers

local function rootOf(other: Player): BasePart?
	local character = other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function headOf(other: Player): BasePart?
	local character = other.Character
	local head = character and character:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else rootOf(other)
end

local function brighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

function SocialMarkers.new(slot: Frame, registry, opts: { [string]: any }?)
	local self = setmetatable({}, SocialMarkers)
	self.Slot = slot
	self.Registry = registry
	self.Touch = opts and opts.Touch == true
	self.Tags = {} :: { [Player]: { Gui: BillboardGui, Tag: TextLabel, Diamond: Frame } }
	self.Arrows = {} :: { { Holder: Frame, Pointer: Frame, Label: TextLabel } }

	for index = 1, SOCIAL.MaxArrows do
		self.Arrows[index] = self:_makeArrow(index)
	end
	Players.PlayerRemoving:Connect(function(leaving)
		local entry = self.Tags[leaving]
		if entry then
			entry.Gui:Destroy()
			self.Tags[leaving] = nil
		end
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		self:_updateArrows()
		acc += dt
		if acc >= TAG_INTERVAL then
			acc = 0
			self:_updateTags()
		end
	end)

	local board = script.Parent:FindFirstChild("GuildBoard")
	if board and board:IsA("ModuleScript") then
		local ok, err = pcall(function()
			(require(board) :: any).start(registry)
		end)
		if not ok then
			warn("[SocialMarkers] GuildBoard failed to start: " .. tostring(err))
		end
	end
	return self
end

-- Party helpers ------------------------------------------------------------------------------------------------------

-- userId -> "Leader" | "Member" for my party (empty when not in one).
function SocialMarkers:_party(): { [number]: string }
	local result = {}
	local party = self.Registry.PartyController
	local state = party and party.Party
	if typeof(state) ~= "table" or typeof(state.Members) ~= "table" then
		return result
	end
	for _, member in state.Members do
		if typeof(member) == "table" and typeof(member.UserId) == "number" then
			result[member.UserId] = if member.UserId == state.Leader then "Leader" else "Member" -- PartyView.Leader = userId
		end
	end
	return result
end

-- Overhead tags ------------------------------------------------------------------------------------------------------

function SocialMarkers:_makeTag(other: Player)
	local gui = Theme.create("BillboardGui", {
		Name = "SocialTag_" .. other.UserId,
		Size = UDim2.fromOffset(140, 22),
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		LightInfluence = 0,
		MaxDistance = SOCIAL.TagRange,
		ResetOnSpawn = false,
		Enabled = false,
	})
	local holder = Theme.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = holder,
	})
	local diamondCell = Theme.create("Frame", {
		Name = "DiamondCell",
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = holder,
	})
	local diamond = Theme.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(9, 9),
		Rotation = 45,
		BorderSizePixel = 0,
		Parent = diamondCell,
	})
	Theme.stroke(diamond, Theme.Color.PanelDeep, 0.3, 1)
	local tag = Theme.label({
		Name = "Tag",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		Font = Theme.Font.Bold,
		TextSize = 15,
		LayoutOrder = 2,
		Parent = holder,
	})
	Theme.textStroke(tag, 0.35, 1)
	gui.Parent = player:WaitForChild("PlayerGui")
	local entry = { Gui = gui, Tag = tag, Diamond = diamond, DiamondCell = diamondCell }
	self.Tags[other] = entry :: any
	return entry
end

function SocialMarkers:_updateTags()
	local mine = rootOf(player)
	local party = self:_party()
	local myGuild = player:GetAttribute("GuildId")
	local candidates = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local root = rootOf(other)
			local tag = other:GetAttribute("GuildTag")
			local hasTag = typeof(tag) == "string" and tag ~= ""
			if root and mine and (hasTag or party[other.UserId]) then
				local distance = (root.Position - mine.Position).Magnitude
				if distance <= SOCIAL.TagRange then
					table.insert(candidates, { Player = other, Distance = distance })
				end
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.Distance < b.Distance
	end)
	local shown: { [Player]: boolean } = {}
	for index, candidate in candidates do
		if index > SOCIAL.MaxTags then
			break
		end
		local other = candidate.Player
		shown[other] = true
		local entry = self.Tags[other] or self:_makeTag(other)
		entry.Gui.Adornee = headOf(other)
		local tag = other:GetAttribute("GuildTag")
		if typeof(tag) == "string" and tag ~= "" then
			local color = Balance.Guild.Colors[tonumber(other:GetAttribute("GuildC1")) or 1] or Theme.Color.Gold
			local own = myGuild ~= nil and other:GetAttribute("GuildId") == myGuild
			entry.Tag.Text = ("[%s]"):format(tag)
			entry.Tag.TextColor3 = if own then brighten(color, 0.35) else color
			entry.Tag.Visible = true
		else
			entry.Tag.Visible = false
		end
		local role = party[other.UserId]
		entry.DiamondCell.Visible = role ~= nil
		entry.Diamond.BackgroundColor3 = if role == "Leader" then Theme.Color.Gold else Theme.Color.Emerald
		entry.Gui.Enabled = true
	end
	for other, entry in self.Tags do
		if not shown[other] then
			entry.Gui.Enabled = false
		end
	end
end

-- Edge arrows --------------------------------------------------------------------------------------------------------

function SocialMarkers:_makeArrow(index: number)
	local holder = Theme.create("Frame", {
		Name = "PartyArrow" .. index,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(ARROW_W, 40),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.Slot,
	})
	-- A chevron: two short bars meeting at the tip (">"), turned toward the member.
	local pointer = Theme.create("Frame", {
		Name = "Pointer",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(20, 20),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	for _, rotation in { 45, -45 } do
		local bar = Theme.create("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -3, 0.5, if rotation > 0 then -4 else 4),
			Size = UDim2.fromOffset(12, 4),
			Rotation = rotation,
			BackgroundColor3 = Theme.Color.Emerald,
			BorderSizePixel = 0,
			Parent = pointer,
		})
		Theme.stroke(bar, Theme.Color.PanelDeep, 0.4, 1)
	end
	local text = Theme.label({
		Name = "Label",
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 16),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Emerald,
		Parent = holder,
	})
	Theme.textStroke(text, 0.3, 1)
	return { Holder = holder, Pointer = pointer, Label = text }
end

function SocialMarkers:_hideArrows()
	for _, arrow in self.Arrows do
		arrow.Holder.Visible = false
	end
end

function SocialMarkers:_updateArrows()
	local ui = self.Registry.UIController
	local camera = workspace.CurrentCamera
	local mine = rootOf(player)
	if not camera or not mine or (ui and ui.Menus and ui:IsAnyMenuOpen()) then
		self:_hideArrows()
		return
	end
	local gui = self.Slot:FindFirstAncestorOfClass("ScreenGui")
	local uiScale = gui and gui:FindFirstChildOfClass("UIScale")
	local scale = if uiScale then math.max(uiScale.Scale, 0.01) else 1
	local size = self.Slot.AbsoluteSize / scale
	local origin = self.Slot.AbsolutePosition
	local center = size / 2

	local targets = {}
	for userId in self:_party() do
		local other = Players:GetPlayerByUserId(userId)
		local root = other and other ~= player and rootOf(other)
		if root then
			local distance = (root.Position - mine.Position).Magnitude
			if distance > SOCIAL.ArrowMinDistance then
				local point, onScreen = camera:WorldToScreenPoint(root.Position)
				local local2 = (Vector2.new(point.X, point.Y) - origin) / scale
				local inside = onScreen
					and point.Z > 0
					and local2.X >= 0
					and local2.Y >= 0
					and local2.X <= size.X
					and local2.Y <= size.Y
				if not inside then
					local direction = local2 - center
					if point.Z < 0 then
						direction = -direction -- behind the camera: the projection is mirrored
					end
					if direction.Magnitude < 1 then
						direction = Vector2.new(0, 1)
					end
					table.insert(targets, { Player = other, Distance = distance, Direction = direction.Unit })
				end
			end
		end
	end
	table.sort(targets, function(a, b)
		return a.Distance < b.Distance
	end)
	for index, arrow in self.Arrows do
		local target = targets[index]
		if not target then
			arrow.Holder.Visible = false
		else
			local halfX = math.max(1, center.X - ARROW_MARGIN - ARROW_W / 2)
			local halfY = center.Y - ARROW_MARGIN
			local dir = target.Direction
			local t = math.min(
				if math.abs(dir.X) > 1e-3 then halfX / math.abs(dir.X) else math.huge,
				if math.abs(dir.Y) > 1e-3 then halfY / math.abs(dir.Y) else math.huge
			)
			local position = center + dir * t
			arrow.Holder.Position = UDim2.fromOffset(position.X, position.Y)
			arrow.Pointer.Rotation = math.deg(math.atan2(dir.Y, dir.X))
			arrow.Label.Text = ("%s  %d"):format(target.Player.DisplayName, math.floor(target.Distance + 0.5))
			arrow.Holder.Visible = true
		end
	end
end

return SocialMarkers
