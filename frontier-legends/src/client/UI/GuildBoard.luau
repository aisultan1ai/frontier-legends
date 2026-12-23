-- Guild Quarter props, built on each client from replicated player attributes (no remote): J-social.md §2.8;
-- sheet concepts/23-social/guild-quarter.png. Started by SocialMarkers.
--   * GuildBoard (tagged part): a SurfaceGui listing the guilds with members on this server: [TAG], name colours and
--     how many are here. Optional attribute BoardFace (an Enum.NormalId name, default "Front").
--   * GuildBanner (tag and attribute Slot 1..6 on the Model; children "Cloth", UsePartColor, and "Plate", a brass
--     plate on the cloth front, LookVector = front): the top 6 guilds here (most members, then tag) colour the cloth
--     and put [TAG] on the plate; an empty stand keeps its original ivory cloth and a blank plate.
--   Layout (H, Greenhaven v47): slots 1-3 north row facing south, 4-6 south row facing north, 1 and 4 by the door.
-- Guild names are not in the attributes, so the board shows tags; the player menu and the panel show names.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local player = Players.LocalPlayer
local REFRESH = 2
local MAX_ROWS = 12
local BANNERS = 6

local GuildBoard = {}

local started = false
local boards: { [Instance]: { Gui: SurfaceGui, List: Frame } } = {}
local bannerColors: { [BasePart]: Color3 } = {} -- original cloth colours

type GuildEntry = { Id: string, Tag: string, C1: number, C2: number, Count: number }

local function guildsHere(): { GuildEntry }
	local byId: { [string]: GuildEntry } = {}
	for _, other in Players:GetPlayers() do
		local id = other:GetAttribute("GuildId")
		local tag = other:GetAttribute("GuildTag")
		if typeof(id) == "string" and id ~= "" and typeof(tag) == "string" then
			local entry = byId[id]
			if not entry then
				entry = {
					Id = id,
					Tag = tag,
					C1 = tonumber(other:GetAttribute("GuildC1")) or 1,
					C2 = tonumber(other:GetAttribute("GuildC2")) or 2,
					Count = 0,
				}
				byId[id] = entry
			end
			entry.Count += 1
		end
	end
	local list = {}
	for _, entry in byId do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		if a.Count ~= b.Count then
			return a.Count > b.Count
		end
		return a.Tag < b.Tag
	end)
	return list
end

local function color(index: number): Color3
	return Balance.Guild.Colors[index] or Theme.Color.Gold
end

local function partOf(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	elseif instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- Board ------------------------------------------------------------------------------------------------------------

local function buildBoard(instance: Instance)
	local part = partOf(instance)
	if not part or boards[instance] then
		return
	end
	local faceName = instance:GetAttribute("BoardFace")
	local face = if typeof(faceName) == "string" and (Enum.NormalId :: any)[faceName]
		then (Enum.NormalId :: any)[faceName]
		else Enum.NormalId.Front
	local gui = Theme.create("SurfaceGui", {
		Name = "GuildBoardGui",
		Adornee = part,
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		LightInfluence = 0.4,
		ResetOnSpawn = false,
	})
	local frame = Theme.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Panel,
		BorderSizePixel = 0,
		Parent = gui,
	})
	Theme.stroke(frame, Theme.Color.Gold, 0.2, 3)
	Theme.create("UIPadding", {
		PaddingLeft = UDim.new(0.05, 0),
		PaddingRight = UDim.new(0.05, 0),
		PaddingTop = UDim.new(0.04, 0),
		PaddingBottom = UDim.new(0.04, 0),
		Parent = frame,
	})
	Theme.title({
		Size = UDim2.fromScale(1, 0.14),
		TextScaled = true,
		Text = "Guilds in Greenhaven",
		Parent = frame,
	})
	Theme.line({
		Position = UDim2.fromScale(0, 0.16),
		Size = UDim2.new(1, 0, 0, 2),
		Parent = frame,
	})
	local list = Theme.create("Frame", {
		Name = "List",
		Position = UDim2.fromScale(0, 0.2),
		Size = UDim2.fromScale(1, 0.8),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Theme.create("UIListLayout", {
		Padding = UDim.new(0.01, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = list,
	})
	gui.Parent = player:WaitForChild("PlayerGui")
	boards[instance] = { Gui = gui, List = list }
end

local function refreshBoard(entry: { Gui: SurfaceGui, List: Frame }, guilds: { GuildEntry })
	for _, child in entry.List:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	if #guilds == 0 then
		Theme.label({
			Size = UDim2.fromScale(1, 0.12),
			TextScaled = true,
			TextColor3 = Theme.Color.TextDim,
			Text = "No guild members on this server yet.",
			Parent = entry.List,
		})
		return
	end
	for order, guild in guilds do
		if order > MAX_ROWS then
			break
		end
		local row = Theme.create("Frame", {
			Size = UDim2.fromScale(1, 0.075),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = entry.List,
		})
		local swatch = Theme.create("Frame", {
			Size = UDim2.fromScale(0.06, 0.8),
			Position = UDim2.fromScale(0, 0.1),
			BackgroundColor3 = color(guild.C1),
			BorderSizePixel = 0,
			Parent = row,
		})
		Theme.create("Frame", {
			Position = UDim2.fromScale(0, 0.4),
			Size = UDim2.fromScale(1, 0.2),
			BackgroundColor3 = color(guild.C2),
			BorderSizePixel = 0,
			Parent = swatch,
		})
		Theme.label({
			Position = UDim2.fromScale(0.1, 0),
			Size = UDim2.fromScale(0.6, 1),
			Font = Theme.Font.Bold,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = color(guild.C1),
			Text = ("[%s]"):format(guild.Tag),
			Parent = row,
		})
		Theme.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.3, 1),
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = Theme.Color.TextDim,
			Text = ("%d here"):format(guild.Count),
			Parent = row,
		})
	end
end

-- Banners ----------------------------------------------------------------------------------------------------------

local function child(instance: Instance, name: string): BasePart?
	local part = instance:FindFirstChild(name, true)
	return if part and part:IsA("BasePart") then part else nil
end

local function bannerCloth(instance: Instance): BasePart?
	return child(instance, "Cloth") or (if instance:IsA("BasePart") then instance else nil)
end

local plates: { [BasePart]: TextLabel } = {}

-- The [TAG] label on the stand's brass Plate (or low on the cloth when a stand has no Plate).
local function plateFor(stand: Instance, cloth: BasePart): TextLabel
	local plate = child(stand, "Plate")
	local host = plate or cloth
	local existing = plates[host]
	if existing and existing.Parent then
		return existing
	end
	local gui = Theme.create("SurfaceGui", {
		Name = "BannerTag",
		Adornee = host,
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 50,
		LightInfluence = 0.5,
		ResetOnSpawn = false,
	})
	local label = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if plate then 0.5 else 0.7),
		Size = UDim2.fromScale(0.9, if plate then 0.8 else 0.16),
		Font = Theme.Font.Bold,
		TextScaled = true,
		Text = "",
		Parent = gui,
	})
	Theme.textStroke(label, 0.4, 1)
	gui.Parent = player:WaitForChild("PlayerGui")
	plates[host] = label
	host.Destroying:Connect(function()
		plates[host] = nil
		gui:Destroy()
	end)
	cloth.Destroying:Connect(function()
		bannerColors[cloth] = nil
	end)
	return label
end

local function refreshBanners(guilds: { GuildEntry })
	for _, stand in CollectionService:GetTagged("GuildBanner") do
		local slot = tonumber(stand:GetAttribute("Slot"))
		local cloth = bannerCloth(stand)
		if slot and cloth and slot >= 1 and slot <= BANNERS then
			if not bannerColors[cloth] then
				bannerColors[cloth] = cloth.Color
			end
			local guild = guilds[slot]
			local plate = plateFor(stand, cloth)
			if guild then
				cloth.Color = color(guild.C1)
				plate.Text = ("[%s]"):format(guild.Tag)
				plate.TextColor3 = color(guild.C2)
			else
				cloth.Color = bannerColors[cloth]
				plate.Text = ""
			end
		end
	end
end

-- Start ------------------------------------------------------------------------------------------------------------

function GuildBoard.start(_registry)
	if started then
		return
	end
	started = true
	for _, instance in CollectionService:GetTagged("GuildBoard") do
		buildBoard(instance)
	end
	CollectionService:GetInstanceAddedSignal("GuildBoard"):Connect(buildBoard)
	CollectionService:GetInstanceRemovedSignal("GuildBoard"):Connect(function(instance)
		local entry = boards[instance]
		if entry then
			entry.Gui:Destroy()
			boards[instance] = nil
		end
	end)
	task.spawn(function()
		local last = ""
		while true do
			local guilds = guildsHere()
			local parts = {}
			for _, guild in guilds do
				table.insert(parts, ("%s:%d:%d:%d"):format(guild.Tag, guild.C1, guild.C2, guild.Count))
			end
			local boardCount = 0
			for _ in boards do
				boardCount += 1
			end
			-- Streamed-in boards and stands also count as a change.
			local signature = ("%s#%d#%d"):format(
				table.concat(parts, "|"),
				#CollectionService:GetTagged("GuildBanner"),
				boardCount
			)
			if signature ~= last then
				last = signature
				for _, entry in boards do
					refreshBoard(entry, guilds)
				end
				refreshBanners(guilds)
			end
			task.wait(REFRESH)
		end
	end)
end

return GuildBoard
