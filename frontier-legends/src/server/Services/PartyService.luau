--!strict
-- Parties on a Greenhaven server (GDD 12.2 "Party", 15.1; CONTRACTS "Slice 6"; design: docs/dev-notes/sessions/I-dungeon.md §1).
-- Same-server only and kept in memory: up to Balance.Party.MaxSize players, one leader, invites that expire.
-- A party exists for the players once it has 2 members. A player with open invites but no party holds a hidden
-- one-member party ("proto"), so the invite has a party id to answer; it disappears with its last invite.
-- After a group teleport (a dungeon return, a party portal trip, a Follow; Slice 6 and 9), players arriving with the
-- same TeleportData party list form their party again; late arrivals join it (TeleportData from TravelService).
--
-- Remotes: PartyInvite(userId), PartyRespond(partyId, accept), PartyLeave(), PartyKick(userId), PartyPromote(userId).
-- To clients: PartyState(PartyView?) to every member on each change, PartyInvited(payload) to the invitee.
-- API for TravelService:
--   :GetParty(player) -> PartyInfo?   (only real parties: 2+ members)
--   :SetState(partyId, state, startsAt?, kind?)  "Idle" | "Starting" | "Teleporting"; kind "Dungeon" | "Zone"
--   :Leave(player)  takes a player out of their party (travelling alone through a portal)
--   Changed: Signal(partyId, reason)   reason: "Joined" | "Left" | "Kicked" | "Promoted" | "Disbanded"

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local CONFIG = Balance.Party
local REFORM_LIFETIME = (Balance.Dungeon.TimeLimit or 2400) + (Balance.Dungeon.ExitDelay or 60) + CONFIG.ReformWait
local VIEW_REFRESH = 5 -- seconds between checks for member level / school changes in the party view
local POSITIONS_EVERY = 1 -- seconds between PartyPositions feeds (C's compass; members may be outside streaming)

type Party = {
	Id: string,
	Leader: Player,
	Members: { Player }, -- join order
	Invites: { [Player]: number }, -- invitee -> os.clock() expiry
	State: string, -- "Idle" | "Starting" | "Teleporting"
	StartsAt: number?, -- server time the countdown ends (PartyView)
	StartKind: string?, -- what the countdown is for: "Dungeon" | "Zone" (PartyView)
	LastView: string?, -- signature of the last PartyView sent, to skip identical refreshes
}

export type PartyInfo = {
	Id: string,
	Leader: Player,
	Members: { Player },
	State: string,
}

local PartyService = {
	Changed = Signal.new(), -- (partyId, reason)
}

local PlayerData: any = nil
local Registry: { [string]: any } = {}

-- True while TravelService runs a dungeon start (countdown or teleport) that includes this player. A solo start has
-- no real party, so this is what keeps a proto party's invites from being accepted mid-countdown.
local function isStarting(player: Player): boolean
	local travel = Registry.TravelService
	return travel ~= nil and travel.IsStarting ~= nil and travel:IsStarting(player) == true
end
local CharacterSvc: any = nil

local rng = Random.new()
local parties: { [string]: Party } = {}
local partyOf: { [Player]: Party } = {}
local lastInviteAt: { [Player]: { [Player]: number } } = {}

-- Party re-forming after a dungeon run: runId -> what the returning players said and who has arrived.
type Reform = { Order: { number }, Key: string, Arrived: { [number]: Player }, Party: Party?, Deadline: number }
local reforms: { [string]: Reform } = {}

-- Helpers -----------------------------------------------------------------------------------------------------

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function newId(): string
	local id
	repeat
		id = ("pty_%04x%04x"):format(rng:NextInteger(0, 0xFFFF), rng:NextInteger(0, 0xFFFF))
	until parties[id] == nil
	return id
end

local function isReal(party: Party?): boolean
	return party ~= nil and #party.Members >= 2
end

local function realParty(player: Player): Party?
	local party = partyOf[player]
	return if isReal(party) then party else nil
end

local function memberView(player: Player): { [string]: any }
	local data = PlayerData and PlayerData:Get(player)
	local level = if type(data) == "table" then tonumber(data.Level) or 1 else 1
	local school = nil
	if CharacterSvc and type(CharacterSvc.GetWeapon) == "function" then
		local ok, def = pcall(CharacterSvc.GetWeapon, CharacterSvc, player)
		if ok and type(def) == "table" then
			school = def.School
		end
	end
	if school == nil and type(data) == "table" and type(data.Loadout) == "table" and type(data.Inventory) == "table" then
		local item = data.Inventory.Items and data.Inventory.Items[data.Loadout.Primary]
		local def = item and (Weapons.Items :: any)[item.Id]
		school = def and def.School
	end
	return { UserId = player.UserId, Name = player.DisplayName, Level = level, School = school }
end

local function view(party: Party): { [string]: any }
	local members = {}
	for _, member in party.Members do
		table.insert(members, memberView(member))
	end
	return {
		Id = party.Id,
		Leader = party.Leader.UserId,
		State = party.State,
		StartsAt = party.StartsAt,
		StartKind = party.StartKind,
		Members = members,
	}
end

-- Sends PartyState to every member (nil-safe). force = send even if nothing changed.
local function broadcast(party: Party, force: boolean?)
	if not isReal(party) then
		return
	end
	local state = view(party)
	local signature = HttpService:JSONEncode(state)
	if not force and signature == party.LastView then
		return
	end
	party.LastView = signature
	for _, member in party.Members do
		if member.Parent ~= nil then
			Net.fire("PartyState", member, state)
		end
	end
end

local function clearState(player: Player)
	if player.Parent ~= nil then
		Net.fire("PartyState", player, nil)
	end
end

local function openInvites(party: Party): number
	local now = os.clock()
	local count = 0
	for invitee, expires in party.Invites do
		if expires > now and invitee.Parent ~= nil then
			count += 1
		else
			party.Invites[invitee] = nil
		end
	end
	return count
end

-- Removes a proto (one-member) party once it has no open invites.
local function collectProto(party: Party)
	if #party.Members == 1 and openInvites(party) == 0 then
		parties[party.Id] = nil
		local owner = party.Members[1]
		if partyOf[owner] == party then
			partyOf[owner] = nil
		end
	end
end

local function disband(party: Party, reason: string)
	parties[party.Id] = nil
	for _, member in party.Members do
		if partyOf[member] == party then
			partyOf[member] = nil
		end
		clearState(member)
	end
	table.clear(party.Members)
	table.clear(party.Invites)
	PartyService.Changed:Fire(party.Id, reason)
end

local function newParty(leader: Player): Party
	local party: Party = {
		Id = newId(),
		Leader = leader,
		Members = { leader },
		Invites = {},
		State = "Idle",
		StartsAt = nil,
		LastView = nil,
	}
	parties[party.Id] = party
	partyOf[leader] = party
	return party
end

-- Drops every open invite addressed to `player` (they joined a party or left the server).
local function dropInvitesTo(player: Player)
	for _, party in parties do
		if party.Invites[player] then
			party.Invites[player] = nil
			collectProto(party)
		end
	end
end

-- Adds `player` to `party`, leaving any proto party they had.
local function join(party: Party, player: Player)
	local own = partyOf[player]
	if own and own ~= party then
		-- Only a proto party can be here (callers refuse players in real parties).
		parties[own.Id] = nil
		table.clear(own.Invites)
	end
	party.Invites[player] = nil
	table.insert(party.Members, player)
	partyOf[player] = party
	dropInvitesTo(player)
	for _, member in party.Members do
		if member ~= player then
			message(member, player.DisplayName .. " joined the party.")
		end
	end
	broadcast(party, true)
	PartyService.Changed:Fire(party.Id, "Joined")
end

-- Removes `player` from their party. reason: "Left" | "Kicked" | "Disconnected" | "Teleported".
local function remove(player: Player, reason: string)
	local party = partyOf[player]
	if not party then
		return
	end
	partyOf[player] = nil
	local index = table.find(party.Members, player)
	if index then
		table.remove(party.Members, index)
	end
	if #party.Members == 0 then
		parties[party.Id] = nil
		return
	end
	if reason ~= "Teleported" then
		clearState(player)
	end
	if #party.Members < 2 then
		local last = party.Members[1]
		if reason ~= "Teleported" and party.State ~= "Teleporting" then
			message(last, "The party was disbanded.")
		end
		disband(party, "Disbanded")
		return
	end
	if party.Leader == player then
		party.Leader = party.Members[1]
		if reason ~= "Teleported" then
			message(party.Leader, "You are now the party leader.")
		end
	end
	if reason ~= "Teleported" then
		local text = if reason == "Kicked"
			then player.DisplayName .. " was removed from the party."
			else player.DisplayName .. " left the party."
		for _, member in party.Members do
			message(member, text)
		end
	end
	broadcast(party, true)
	PartyService.Changed:Fire(party.Id, if reason == "Kicked" then "Kicked" else "Left")
end

-- Remotes -------------------------------------------------------------------------------------------------------

local function onInvite(player: Player, userId: number)
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player then
		message(player, "That player is not on this server.")
		return
	end
	if not (PlayerData:Get(player) and PlayerData:Get(target)) then
		message(player, target.DisplayName .. " is still loading.")
		return
	end
	-- Slice 8: the target can opt out of party invites (profile v5 Settings.Social; missing = allowed).
	local targetData = PlayerData:Get(target)
	local settings = if type(targetData.Settings) == "table" then targetData.Settings else nil
	local social = if settings and type(settings.Social) == "table" then settings.Social else nil
	if social and social.PartyInvites == false then
		message(player, target.DisplayName .. " is not accepting party invites.")
		return
	end
	local party = partyOf[player]
	if isReal(party) then
		local p = party :: Party
		if p.Leader ~= player then
			message(player, "Only the party leader can invite.")
			return
		end
		if p.State ~= "Idle" then
			message(player, "The party is entering a dungeon.")
			return
		end
	end
	if isStarting(player) then
		message(player, "You are entering a dungeon.")
		return
	end
	if isStarting(target) then
		message(player, target.DisplayName .. " is entering a dungeon.")
		return
	end
	if realParty(target) then
		message(player, target.DisplayName .. " is already in a party.")
		return
	end
	local now = os.clock()
	local sent = lastInviteAt[player]
	if not sent then
		sent = {}
		lastInviteAt[player] = sent
	end
	if sent[target] and now - sent[target] < CONFIG.InviteCooldown then
		message(player, "You invited " .. target.DisplayName .. " a moment ago.")
		return
	end
	local p: Party = party or newParty(player)
	local open = openInvites(p)
	if p.Invites[target] then
		message(player, target.DisplayName .. " already has your invite.")
		return
	end
	if open >= CONFIG.MaxOpenInvites then
		message(player, "Too many open invites. Wait for an answer.")
		collectProto(p)
		return
	end
	if #p.Members + open >= CONFIG.MaxSize then
		message(player, "The party is full.")
		collectProto(p)
		return
	end
	sent[target] = now
	p.Invites[target] = now + CONFIG.InviteTimeout
	Net.fire("PartyInvited", target, {
		PartyId = p.Id,
		FromUserId = player.UserId,
		FromName = player.DisplayName,
		ExpiresIn = CONFIG.InviteTimeout,
	})
	message(player, "Invite sent to " .. target.DisplayName .. ".")
	-- Expire: tell the inviter, and drop a proto party that has nothing left.
	task.delay(CONFIG.InviteTimeout + 0.1, function()
		if parties[p.Id] == p and p.Invites[target] and p.Invites[target] <= os.clock() then
			p.Invites[target] = nil
			message(p.Leader, "Your invite to " .. target.DisplayName .. " expired.")
		end
		if parties[p.Id] == p then
			collectProto(p)
		end
	end)
end

local function onRespond(player: Player, partyId: string, accept: boolean)
	local party = parties[partyId]
	if not party or not party.Invites[player] then
		message(player, "That invite is no longer valid.")
		return
	end
	local expires = party.Invites[player]
	party.Invites[player] = nil
	if expires < os.clock() then
		message(player, "That invite expired.")
		collectProto(party)
		return
	end
	if not accept then
		message(party.Leader, player.DisplayName .. " declined the invite.")
		collectProto(party)
		return
	end
	if realParty(player) then
		message(player, "Leave your party first.")
		collectProto(party)
		return
	end
	if party.State ~= "Idle" or isStarting(party.Leader) then
		message(player, "That party is entering a dungeon.")
		return
	end
	if isStarting(player) then
		message(player, "You are entering a dungeon.")
		return
	end
	if #party.Members >= CONFIG.MaxSize then
		message(player, "That party is full.")
		collectProto(party)
		return
	end
	if party.Leader.Parent == nil then
		message(player, "That party is gone.")
		return
	end
	join(party, player)
end

local function onLeave(player: Player)
	local party = realParty(player)
	if not party then
		return
	end
	if party.State == "Teleporting" then
		message(player, "The party is already teleporting.")
		return
	end
	remove(player, "Left")
end

local function memberByUserId(party: Party, userId: number): Player?
	for _, member in party.Members do
		if member.UserId == userId then
			return member
		end
	end
	return nil
end

local function onKick(player: Player, userId: number)
	local party = realParty(player)
	if not party or party.Leader ~= player then
		message(player, "Only the party leader can remove members.")
		return
	end
	if party.State ~= "Idle" then
		message(player, "Not while entering a dungeon.")
		return
	end
	local target = memberByUserId(party, userId)
	if not target or target == player then
		return
	end
	message(target, "You were removed from the party.")
	remove(target, "Kicked")
end

local function onPromote(player: Player, userId: number)
	local party = realParty(player)
	if not party or party.Leader ~= player then
		message(player, "Only the party leader can do that.")
		return
	end
	local target = memberByUserId(party, userId)
	if not target or target == player then
		return
	end
	party.Leader = target
	for _, member in party.Members do
		message(member, target.DisplayName .. " is now the party leader.")
	end
	broadcast(party, true)
	PartyService.Changed:Fire(party.Id, "Promoted")
end

-- Re-forming after a dungeon run ------------------------------------------------------------------------------------

-- TeleportData from TravelService:ReturnToHub: { V = 1, ReturnFrom = runId, Party = { userId } }. The client can tamper
-- with TeleportData, so a party forms only between players who each name the same run and the same member list.
local function readReturn(player: Player): (string?, { number }?)
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return nil, nil
	end
	local tp = joinData.TeleportData
	if type(tp) ~= "table" or type(tp.Party) ~= "table" then
		return nil, nil
	end
	-- v1 (Slice 6 dungeon return): ReturnFrom = run id. v2 (Slice 9, every group teleport): TravelId.
	local runId = if tp.V == 2 then tp.TravelId elseif tp.V == 1 then tp.ReturnFrom else nil
	if type(runId) ~= "string" or runId == "" or #runId > 64 or #tp.Party < 2 or #tp.Party > CONFIG.MaxSize then
		return nil, nil
	end
	local list = {}
	for _, id in tp.Party do
		if type(id) ~= "number" or id ~= math.floor(id) or id < 1 then
			return nil, nil
		end
		table.insert(list, id)
	end
	if not table.find(list, player.UserId) then
		return nil, nil
	end
	return runId, list
end

local function listKey(list: { number }): string
	local sorted = table.clone(list)
	table.sort(sorted)
	local parts = {}
	for _, id in sorted do
		table.insert(parts, tostring(id))
	end
	return table.concat(parts, ",")
end

local function tryReform(runId: string)
	local reform = reforms[runId]
	if not reform then
		return
	end
	-- Arrived, still here, and not in some other real party; in the order the dungeon listed them (leader first).
	local ready: { Player } = {}
	for _, userId in reform.Order do
		local p = reform.Arrived[userId]
		if p and p.Parent ~= nil then
			local own = realParty(p)
			if own == nil or own == reform.Party then
				table.insert(ready, p)
			end
		end
	end
	local party = reform.Party
	if party and parties[party.Id] ~= party then
		party = nil
		reform.Party = nil
	end
	if not party then
		if #ready < 2 then
			return
		end
		-- Reuse the leader's own one-member (proto) party so its invites are not orphaned.
		local own = partyOf[ready[1]]
		party = if own and #own.Members == 1 then own else newParty(ready[1])
		reform.Party = party
	end
	local p = party :: Party
	for _, member in ready do
		if partyOf[member] ~= p and #p.Members < CONFIG.MaxSize then
			join(p, member)
		end
	end
	broadcast(p, true)
end

local function onPlayerLoaded(player: Player)
	local runId, list = readReturn(player)
	if not runId or not list then
		return
	end
	local key = listKey(list)
	local reform = reforms[runId]
	if not reform then
		-- Members can come back at very different times (one leaves early, the rest after the boss), so the record
		-- lives for a whole run plus the exit delay plus the usual wait. Late arrivals join the party already formed.
		local lifetime = REFORM_LIFETIME
		reform = { Order = list, Key = key, Arrived = {}, Party = nil, Deadline = os.clock() + lifetime }
		reforms[runId] = reform
		task.delay(lifetime, function()
			if reforms[runId] == reform then
				reforms[runId] = nil
			end
		end)
	end
	if reform.Key ~= key or os.clock() > reform.Deadline then
		return -- a different list for the same run: not mutual, ignore
	end
	reform.Arrived[player.UserId] = player
	tryReform(runId)
end

-- Public API ---------------------------------------------------------------------------------------------------------

function PartyService:GetParty(player: Player): PartyInfo?
	local party = realParty(player)
	if not party then
		return nil
	end
	return { Id = party.Id, Leader = party.Leader, Members = table.clone(party.Members), State = party.State }
end

-- TravelService: countdown and teleport. startsAt = server time the countdown ends (Starting only).
function PartyService:SetState(partyId: string, state: string, startsAt: number?, kind: string?)
	local party = parties[partyId]
	if not party then
		return
	end
	party.State = state
	party.StartsAt = if state == "Starting" then startsAt else nil
	party.StartKind = if state == "Idle" then nil else (kind or party.StartKind or "Dungeon")
	if state ~= "Idle" then
		-- Open invites would let someone join mid-countdown.
		for invitee in party.Invites do
			party.Invites[invitee] = nil
		end
	end
	broadcast(party, true)
end

-- Takes `player` out of their real party (a member travelling alone through a portal). No-op without one.
function PartyService:Leave(player: Player)
	if realParty(player) then
		remove(player, "Left")
	end
end

-- Service lifecycle --------------------------------------------------------------------------------------------------

function PartyService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	CharacterSvc = registry.CharacterService
	Registry = registry
end

function PartyService:Start()
	Net.on("PartyInvite", onInvite)
	Net.on("PartyRespond", onRespond)
	Net.on("PartyLeave", onLeave)
	Net.on("PartyKick", onKick)
	Net.on("PartyPromote", onPromote)

	PlayerData.Loaded:Connect(function(player: Player)
		task.spawn(onPlayerLoaded, player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		dropInvitesTo(player)
		lastInviteAt[player] = nil
		for _, sent in lastInviteAt do
			sent[player] = nil
		end
		local party = partyOf[player]
		if party then
			if #party.Members == 1 then
				parties[party.Id] = nil
				partyOf[player] = nil
			else
				-- A teleporting member left for the dungeon: the run record holds the party now.
				remove(player, if party.State == "Teleporting" then "Teleported" else "Disconnected")
			end
		end
	end)

	-- PartyPositions (C's compass strip): every second, each member of a real party gets the other members'
	-- positions. Parties are same-server, so Place is always this server's key; Position is nil while dead or
	-- without a character. Off until the remote exists in Net/Definitions.
	local definitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions")) :: any
	if definitions.PartyPositions then
		local Places = require(Data:WaitForChild("Places")) :: any
		local here = if type(Places.CurrentKey) == "function" then Places.CurrentKey() else "Greenhaven"
		task.spawn(function()
			while true do
				task.wait(POSITIONS_EVERY)
				for _, party in parties do
					if isReal(party) then
						local rows = {}
						for _, member in party.Members do
							local character = member.Character
							local humanoid = character and character:FindFirstChildOfClass("Humanoid")
							local root = character and character:FindFirstChild("HumanoidRootPart")
							local alive = humanoid ~= nil and humanoid.Health > 0 and root ~= nil and root:IsA("BasePart")
							rows[member] = {
								UserId = member.UserId,
								Place = here,
								Position = if alive then (root :: BasePart).Position else nil,
							}
						end
						for _, receiver in party.Members do
							if receiver.Parent ~= nil then
								local list = {}
								for member, row in rows do
									if member ~= receiver then
										table.insert(list, row)
									end
								end
								Net.fire("PartyPositions", receiver, list)
							end
						end
					end
				end
			end
		end)
	end

	-- Level and school can change while in a party; refresh the view when they do.
	task.spawn(function()
		while true do
			task.wait(VIEW_REFRESH)
			for _, party in parties do
				if isReal(party) then
					local ok, err = pcall(broadcast, party, false)
					if not ok then
						warn("[PartyService] refresh failed: " .. tostring(err))
					end
				end
			end
		end
	end)
end

return PartyService
