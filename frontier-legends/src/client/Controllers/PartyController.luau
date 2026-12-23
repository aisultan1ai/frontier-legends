-- Party and dungeon state on the client (CONTRACTS "Slice 6"; design: I-dungeon.md §1.2, §6).
-- Listens to PartyState, PartyInvited, DungeonState and Notify("Dungeon"); sends the party and dungeon intents.
-- The UI (PartyPanel, PartyFrames, DungeonHud) reads from here and never talks to Net itself.
--
--   PartyController.Mode            "Hub" | "Dungeon" (Data/Places)
--   PartyController.Party           PartyView? { Id, Leader = userId, State, StartsAt?, Members = { { UserId, Name, Level, School } } }
--   PartyController.Invites         { { PartyId, FromUserId, FromName, ExpiresAt = os.clock() } }
--   PartyController.Dungeon         DungeonView? (dungeon Place only)
--   PartyController.StartsAt        number? server time an entry countdown ends (solo or party); nil when none
--   Signals: PartyChanged(), InvitesChanged(), DungeonChanged(), DungeonEvent(event, text)
--   ZoneEvent(event, payload): Notify "Zone" from TravelService (Slice 9: Confirm, Countdown, CountdownEnded,
--   Teleporting, Failed, PartyLeft, Continue); PortalPanel shows them. Intents: ZoneTravel, ZoneCancel, ZoneFollow,
--   ZoneContinue (each a no-op until the remote exists in Net/Definitions).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Places = require(Shared:WaitForChild("Data"):WaitForChild("Places"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local player = Players.LocalPlayer
local PRUNE_INTERVAL = 1

local PartyController = {
	Mode = Places.Current(),
	Party = nil :: { [string]: any }?,
	Invites = {} :: { { [string]: any } },
	Dungeon = nil :: { [string]: any }?,
	StartsAt = nil :: number?,
	PartyChanged = Signal.new(),
	InvitesChanged = Signal.new(),
	DungeonChanged = Signal.new(),
	DungeonEvent = Signal.new(), -- (event: string, text: string)
	ZoneEvent = Signal.new(), -- (event: string, payload: table)
}

local Definitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions"))

local function sendIfDefined(name: string, ...: any)
	if (Definitions :: any)[name] then
		Net.send(name, ...)
	end
end

local function validParty(state: any): boolean
	return typeof(state) == "table" and typeof(state.Id) == "string" and typeof(state.Members) == "table"
end

function PartyController:Init(_registry)
	Net.listen("PartyState", function(state)
		self.Party = if validParty(state) then state else nil
		self.PartyChanged:Fire()
	end)
	Net.listen("PartyInvited", function(invite)
		if typeof(invite) ~= "table" or typeof(invite.PartyId) ~= "string" then
			return
		end
		-- One invite per party: a new one replaces the old.
		for index, existing in self.Invites do
			if existing.PartyId == invite.PartyId then
				table.remove(self.Invites, index)
				break
			end
		end
		table.insert(self.Invites, {
			PartyId = invite.PartyId,
			FromUserId = invite.FromUserId,
			FromName = tostring(invite.FromName or "Someone"),
			ExpiresAt = os.clock() + (tonumber(invite.ExpiresIn) or 30),
		})
		self.InvitesChanged:Fire()
	end)
	Net.listen("DungeonState", function(state)
		self.Dungeon = if typeof(state) == "table" then state else nil
		self.DungeonChanged:Fire()
	end)
	Net.listen("Notify", function(kind, payload)
		if kind == "Zone" and typeof(payload) == "table" then
			self.ZoneEvent:Fire(tostring(payload.Event or ""), payload)
			return
		end
		if kind ~= "Dungeon" or typeof(payload) ~= "table" then
			return
		end
		-- Entry countdown (TravelService): state only, no banner. A solo start has no PartyState to carry it.
		if payload.Event == "Countdown" then
			self.StartsAt = tonumber(payload.StartsAt)
			self.PartyChanged:Fire()
			return
		elseif payload.Event == "CountdownEnded" then
			self.StartsAt = nil
			self.PartyChanged:Fire()
			return
		end
		self.DungeonEvent:Fire(tostring(payload.Event or ""), tostring(payload.Text or ""))
	end)
end

function PartyController:Start()
	task.spawn(function()
		while true do
			task.wait(PRUNE_INTERVAL)
			local now = os.clock()
			local changed = false
			for index = #self.Invites, 1, -1 do
				if self.Invites[index].ExpiresAt <= now then
					table.remove(self.Invites, index)
					changed = true
				end
			end
			if changed then
				self.InvitesChanged:Fire()
			end
		end
	end)
end

-- Queries -----------------------------------------------------------------------------------------------------------

function PartyController:InParty(): boolean
	return self.Party ~= nil
end

function PartyController:IsLeader(): boolean
	local party = self.Party
	return party ~= nil and party.Leader == player.UserId
end

-- Members as a list; a solo player gets a one-member list built from their own profile.
function PartyController:Members(state): { { [string]: any } }
	local party = self.Party
	if party then
		return party.Members
	end
	local level = 1
	local data = state and state.Data
	if typeof(data) == "table" then
		level = tonumber(data.Level) or 1
	end
	return { { UserId = player.UserId, Name = player.DisplayName, Level = level } }
end

function PartyController:HasMember(userId: number): boolean
	local party = self.Party
	if not party then
		return false
	end
	for _, member in party.Members do
		if member.UserId == userId then
			return true
		end
	end
	return false
end

-- Intents ----------------------------------------------------------------------------------------------------------

function PartyController:Invite(userId: number)
	Net.send("PartyInvite", userId)
end

function PartyController:Respond(partyId: string, accept: boolean)
	for index, invite in self.Invites do
		if invite.PartyId == partyId then
			table.remove(self.Invites, index)
			break
		end
	end
	if accept then
		-- Accepting one invite drops the others on the server; drop them here too.
		table.clear(self.Invites)
	end
	self.InvitesChanged:Fire()
	Net.send("PartyRespond", partyId, accept)
end

function PartyController:Leave()
	Net.send("PartyLeave")
end

function PartyController:Kick(userId: number)
	Net.send("PartyKick", userId)
end

function PartyController:Promote(userId: number)
	Net.send("PartyPromote", userId)
end

function PartyController:StartDungeon(dungeonId: string)
	Net.send("DungeonStart", dungeonId)
end

function PartyController:CancelDungeon()
	Net.send("DungeonCancel")
end

function PartyController:LeaveDungeon()
	Net.send("DungeonLeave")
end

-- Zone travel (Slice 9) ---------------------------------------------------------------------------------------------

function PartyController:ZoneTravel(placeKey: string)
	sendIfDefined("ZoneTravel", placeKey, true)
end

function PartyController:ZoneCancel()
	sendIfDefined("ZoneCancel")
end

function PartyController:ZoneFollow(travelId: string)
	sendIfDefined("ZoneFollow", travelId)
end

function PartyController:ZoneContinue(accept: boolean)
	sendIfDefined("ZoneContinue", accept)
end

return PartyController
