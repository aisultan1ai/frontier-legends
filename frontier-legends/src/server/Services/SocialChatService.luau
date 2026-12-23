--!strict
-- Social odds and ends on a Greenhaven server (CONTRACTS "Slice 8"; design: J-social.md §2.7, §3).
--   * Party chat: one TextChannel per real party (2+ members), named "Party" with a PartyId attribute, under
--     TextChatService.SocialChannels. Members are added and removed as PartyService.Changed fires. Roblox's own
--     filtering applies; the client's chat tabs show the channels the player belongs to.
--   * Guild chat: one TextChannel per guild with members on this server, named "Guild" with a GuildId attribute.
--     GuildService calls :SyncGuilds() whenever a member joins, leaves or changes guild here.
--   * SetSocialSetting(key, on): Settings.Social opt-outs (Trades, GuildInvites, PartyInvites).
--   * Inspect(userId): a read-only, server-built card of another player on this server (InspectResult).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))

local FOLDER_NAME = "SocialChannels"
local RESYNC_INTERVAL = 5 -- safety net: re-check every channel's members this often

local ItemDefs: { [string]: any } = Weapons.Items :: any

local SocialChatService = {}

local PlayerData: any = nil
local Registry: { [string]: any } = {}

local folder: Folder? = nil
-- kind ("Party" | "Guild") -> group id -> channel
local channels: { [string]: { [string]: TextChannel } } = { Party = {}, Guild = {} }
local pendingAdds: { [TextChannel]: { [number]: boolean } } = {}

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = TextChatService:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = TextChatService
	folder = created
	return created
end

local function sourcesOf(channel: TextChannel): { [number]: TextSource }
	local list = {}
	for _, child in channel:GetChildren() do
		if child:IsA("TextSource") then
			list[child.UserId] = child
		end
	end
	return list
end

-- Makes `channel`'s members exactly `userIds` (adds yield, so they run in their own threads).
local function setMembers(channel: TextChannel, userIds: { [number]: boolean })
	local current = sourcesOf(channel)
	for userId, source in current do
		if not userIds[userId] then
			source:Destroy()
		end
	end
	local pending = pendingAdds[channel]
	if not pending then
		pending = {}
		pendingAdds[channel] = pending
	end
	for userId in userIds do
		if not current[userId] and not pending[userId] then
			pending[userId] = true
			task.spawn(function()
				local ok, err = pcall(channel.AddUserAsync, channel, userId)
				pending[userId] = nil
				if not ok then
					warn(("[SocialChat] AddUserAsync %d to %s failed: %s"):format(userId, channel.Name, tostring(err)))
				end
			end)
		end
	end
end

-- Brings the channels of one kind in line with `groups` (group id -> member userIds).
local function sync(kind: string, groups: { [string]: { [number]: boolean } })
	local byId = channels[kind]
	for id, channel in byId do
		if not groups[id] then
			byId[id] = nil
			pendingAdds[channel] = nil
			channel:Destroy()
		end
	end
	for id, members in groups do
		local channel = byId[id]
		if not channel or not channel.Parent then
			local created = Instance.new("TextChannel")
			created.Name = kind -- the tab label
			created:SetAttribute(kind .. "Id", id)
			created.Parent = getFolder()
			byId[id] = created
			channel = created
		end
		setMembers(channel :: TextChannel, members)
	end
end

local function syncParties()
	local party = Registry.PartyService
	if not party or type(party.GetParty) ~= "function" then
		return
	end
	local groups: { [string]: { [number]: boolean } } = {}
	for _, player in Players:GetPlayers() do
		local ok, info = pcall(party.GetParty, party, player)
		if ok and type(info) == "table" and type(info.Id) == "string" then
			local members = groups[info.Id]
			if not members then
				members = {}
				groups[info.Id] = members
			end
			members[player.UserId] = true
		end
	end
	sync("Party", groups)
end

-- Guild channels follow the GuildId attribute GuildService keeps on each player here.
function SocialChatService:SyncGuilds()
	local groups: { [string]: { [number]: boolean } } = {}
	for _, player in Players:GetPlayers() do
		local guildId = player:GetAttribute("GuildId")
		if type(guildId) == "string" and guildId ~= "" then
			local members = groups[guildId]
			if not members then
				members = {}
				groups[guildId] = members
			end
			members[player.UserId] = true
		end
	end
	sync("Guild", groups)
end

-- The guild chat channel on this server, if any member is here (GuildService posts system lines through it).
function SocialChatService:GuildChannel(guildId: string): TextChannel?
	return channels.Guild[guildId]
end

-- Settings and Inspect ---------------------------------------------------------------------------------------------

local function onSetSocialSetting(player: Player, key: string, on: boolean)
	local data = PlayerData:Get(player)
	if not data then
		return
	end
	if type(data.Settings) ~= "table" then
		data.Settings = {}
	end
	if type(data.Settings.Social) ~= "table" then
		data.Settings.Social = { Trades = true, GuildInvites = true, PartyInvites = true }
	end
	if data.Settings.Social[key] == on then
		return
	end
	data.Settings.Social[key] = on
	PlayerData:Replicate(player, "Settings")
end

local function onInspect(player: Player, userId: number)
	local target = Players:GetPlayerByUserId(userId)
	if not target then
		return
	end
	local data = PlayerData:Get(target)
	if not data then
		return
	end
	local result: { [string]: any } = {
		UserId = target.UserId,
		Name = target.DisplayName,
		Level = tonumber(data.Level) or 1,
	}
	local loadout = data.Loadout
	local inventory = data.Inventory
	local guid = type(loadout) == "table" and loadout.Primary or nil
	local item = if type(guid) == "string" and type(inventory) == "table" and type(inventory.Items) == "table"
		then inventory.Items[guid]
		else nil
	local def = if type(item) == "table" then ItemDefs[item.Id] else nil
	if type(item) == "table" and def then
		result.Weapon = item.Id
		result.Enhance = tonumber(item.Enhance) or 0
		result.Quality = item.Quality
		result.Tier = def.Tier
		result.School = def.School
	end
	if type(data.Mastery) == "table" then
		local mastery = {}
		for _, school in Weapons.SchoolOrder do
			local entry = data.Mastery[school]
			if type(entry) == "table" and type(entry.Level) == "number" then
				mastery[school] = entry.Level
			end
		end
		result.Mastery = mastery
	end
	local guilds = Registry.GuildService
	if guilds and type(guilds.PublicInfo) == "function" then
		local ok, info = pcall(guilds.PublicInfo, guilds, target)
		if ok and type(info) == "table" then
			result.Guild = info
		end
	end
	Net.fire("InspectResult", player, result)
end

-- Lifecycle --------------------------------------------------------------------------------------------------------

-- STUDIO-ONLY dev setup for local-server test players ---------------------------------------------------------------
-- Test > Clients and Servers > Local Server gives Player1, Player2, ... with negative UserIds and fresh level-1
-- profiles. So trade and guilds can be tried at once, each one gets, on load: level DEV_LEVEL (through
-- CharacterService:AddXP, so stats and points follow), Gold topped up to DEV_GOLD, two unbound tradeable weapons and
-- DEV_ORE_COUNT ore. Runs only while the profile is below DEV_LEVEL, so a kept Studio profile isn't topped up twice.
-- Never runs on a live server (IsStudio) or for a real account (UserId > 0).
local DEV_LEVEL = 12
local DEV_GOLD = 5000
local DEV_ORE = "ore_iron"
local DEV_ORE_COUNT = 10
local DEV_WEAPONS = {
	{ "wpn_sword_silver", "wpn_bow_oak" }, -- Player1 (UserId -1)
	{ "wpn_daggers_silver", "wpn_staff_apprentice" }, -- Player2 (UserId -2), and so on alternating
}

local function devSetup(player: Player, data: any)
	if not RunService:IsStudio() or player.UserId >= 0 or type(data) ~= "table" then
		return
	end
	local level = tonumber(data.Level) or 1
	if level >= DEV_LEVEL then
		return
	end
	local character = Registry.CharacterService
	local economy = Registry.EconomyService
	local inventory = Registry.InventoryService
	local ok, err = pcall(function()
		if character and type(character.AddXP) == "function" then
			local need = -(tonumber(data.XP) or 0)
			for l = level, DEV_LEVEL - 1 do
				need += Balance.XPToNext(l)
			end
			if need > 0 then
				character:AddXP(player, need)
			end
		end
		local gold = tonumber(data.Gold) or 0
		if economy and gold < DEV_GOLD then
			economy:AddGold(player, DEV_GOLD - gold, "StudioDevSetup")
		end
		if inventory then
			for _, itemId in DEV_WEAPONS[((-player.UserId - 1) % #DEV_WEAPONS) + 1] do
				inventory:CreateItem(player, itemId, { Bound = false })
			end
			inventory:AddStack(player, DEV_ORE, DEV_ORE_COUNT)
		end
	end)
	if ok then
		print(("[Trade] dev setup for %s (Studio test player: level %d, %d Gold, 2 weapons, %d %s)"):format(
			player.Name,
			tonumber(data.Level) or 0,
			tonumber(data.Gold) or 0,
			DEV_ORE_COUNT,
			DEV_ORE
		))
	else
		warn(("[Trade] dev setup for %s failed: %s"):format(player.Name, tostring(err)))
	end
end

function SocialChatService:Init(registry: { [string]: any })
	Registry = registry
	PlayerData = registry.PlayerDataService
end

function SocialChatService:Start()
	if RunService:IsStudio() and PlayerData and PlayerData.Loaded then
		PlayerData.Loaded:Connect(function(player: Player, data: any)
			-- After the other Loaded handlers (loadout, stats) have run.
			task.delay(1, function()
				if player.Parent then
					devSetup(player, PlayerData:Get(player) or data)
				end
			end)
		end)
	end
	Net.on("SetSocialSetting", onSetSocialSetting)
	Net.on("Inspect", onInspect)
	local party = Registry.PartyService
	if party and party.Changed then
		party.Changed:Connect(function()
			task.defer(syncParties)
		end)
	end
	Players.PlayerRemoving:Connect(function()
		task.defer(syncParties)
		task.defer(function()
			SocialChatService:SyncGuilds()
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(RESYNC_INTERVAL)
			local ok, err = pcall(function()
				syncParties()
				SocialChatService:SyncGuilds()
			end)
			if not ok then
				warn("[SocialChat] resync failed: " .. tostring(err))
			end
		end
	end)
end

return SocialChatService
