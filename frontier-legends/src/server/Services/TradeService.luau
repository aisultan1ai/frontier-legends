--!strict
-- Player-to-player trade on a Greenhaven server (GDD 11.3, 17.3; CONTRACTS "Slice 8"; design: J-social.md §1).
-- Same server, both players inside a SafeZone. A request (20 s) opens a session. Each side offers up to 8 slots
-- (unique items or stacks) plus Gold. Ready locks your own offer, and Confirm needs both Ready, the current Version
-- and ConfirmDelay since the last change. Then the swap runs in one synchronous block (no yields), so nothing else can
-- touch either profile in between. After a trade both players are "settling" until their saves return.
--
-- Remotes in: TradeRequest(userId), TradeRespond(id, accept), TradeAddItem(id, guid), TradeAddStack(id, stackId, n),
--   TradeRemove(id, slot), TradeSetGold(id, amount), TradeReady(id, ready), TradeConfirm(id, version), TradeCancel(id).
-- Remotes out: TradeState(TradeView?) to both sides after every change (nil = closed),
--   TradeRequested({ TradeId, FromUserId, FromName, ExpiresIn }) to the asked player,
--   Notify("Trade", { Event = "Requested"|"Declined"|"Cancelled"|"Completed", Text }), Notify("Message", { Text }).
-- API: :IsTrading(player), :IsSettling(player), :Busy(player) (TravelService refuses a dungeon start while Busy).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance"))
local Items = require(Data:WaitForChild("Items"))
local Weapons = require(Data:WaitForChild("Weapons"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local CONFIG = Balance.Trade
local IS_STUDIO = RunService:IsStudio()
local AUDIT_STORE = if IS_STUDIO then "TradeAudit_v1_studio" else "TradeAudit_v1"
local EQUIP_SLOTS = { "Primary", "Secondary" }

local StackDefs: { [string]: any } = Items :: any
local ItemDefs: { [string]: any } = Weapons.Items :: any

type Slot = {
	Kind: string, -- "Item" | "Stack"
	Guid: string?, -- Item: the owner's guid
	Id: string,
	Quality: string?, -- Item: as offered (the commit checks it is unchanged)
	Enhance: number?,
	Count: number?, -- Stack
}

type Side = {
	Player: Player,
	Slots: { Slot },
	Gold: number,
	Ready: boolean,
	Confirmed: boolean,
	Changed: { [number]: boolean }, -- slots changed since the last view (the other side's panel flashes them)
	GoldChanged: boolean,
}

type Session = {
	Id: string,
	A: Side,
	B: Side,
	Version: number,
	ConfirmAt: number, -- server time
	State: string, -- "Open" | "Committing" | "Done" | "Cancelled"
	LastAction: number, -- os.clock()
}

type Request = {
	Id: string,
	From: Player,
	To: Player,
	ExpiresAt: number, -- os.clock()
}

local TradeService = {
	Completed = Signal.new(), -- (tradeId, playerA, playerB)
}

local PlayerData: any = nil
local Inventory: any = nil
local Economy: any = nil
local Registry: { [string]: any } = {}

local rng = Random.new()
local sessions: { [string]: Session } = {}
local sessionOf: { [Player]: Session } = {}
local requests: { [string]: Request } = {}
local outgoing: { [Player]: Request } = {}
local lastRequestAt: { [Player]: { [number]: number } } = {} -- requester -> target userId -> os.clock()
local settling: { [Player]: { Until: number, Token: number } } = {}
local cooldownUntil: { [Player]: number } = {} -- CompletedCooldown after a finished trade
local settleToken = 0
local auditStore: DataStore? = nil
local auditFailed = false

-- Helpers -----------------------------------------------------------------------------------------------------

local function now(): number
	return workspace:GetServerTimeNow()
end

local function message(player: Player, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Message", { Text = text })
	end
end

local function notify(player: Player, event: string, text: string)
	if player.Parent ~= nil then
		Net.fire("Notify", player, "Trade", { Event = event, Text = text })
	end
end

local function newId(): string
	local id
	repeat
		id = ("trd_%04x%04x"):format(rng:NextInteger(0, 0xFFFF), rng:NextInteger(0, 0xFFFF))
	until sessions[id] == nil and requests[id] == nil
	return id
end

local function nameOf(player: Player): string
	return player.DisplayName
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function distance(a: Player, b: Player): number
	local ra, rb = rootOf(a), rootOf(b)
	if not ra or not rb then
		return math.huge
	end
	return (ra.Position - rb.Position).Magnitude
end

local function call(serviceName: string, method: string, player: Player): boolean
	local service = Registry[serviceName]
	local fn = service and service[method]
	if type(fn) ~= "function" then
		return false
	end
	local ok, result = pcall(fn, service, player)
	return ok and result == true
end

local function isEquipped(data: { [string]: any }, guid: string): boolean
	local loadout = data.Loadout
	if type(loadout) == "table" then
		for _, slot in EQUIP_SLOTS do
			if loadout[slot] == guid then
				return true
			end
		end
	end
	local armor = data.Armor
	if type(armor) == "table" then
		for _, equipped in armor do
			if equipped == guid then
				return true
			end
		end
	end
	return false
end

local function socialSetting(data: { [string]: any }, key: string): boolean
	local settings = data.Settings
	local social = type(settings) == "table" and settings.Social or nil
	if type(social) ~= "table" or type(social[key]) ~= "boolean" then
		return true -- profile v5 not migrated yet: requests allowed
	end
	return social[key]
end

-- Why `player` can't trade right now, or nil. `own` words the text for the player themself.
local function problem(player: Player, own: boolean): string?
	local name = nameOf(player)
	local data = PlayerData:Get(player)
	if player.Parent == nil or not data then
		return if own then "Your profile is still loading." else name .. " isn't available."
	end
	if not isAlive(player) then
		return if own then "You can't trade while defeated." else name .. " can't trade right now."
	end
	if (tonumber(data.Level) or 1) < CONFIG.MinLevel then
		return if own
			then ("Trading unlocks at level %d."):format(CONFIG.MinLevel)
			else ("%s needs level %d to trade."):format(name, CONFIG.MinLevel)
	end
	if call("CombatService", "IsInCombat", player) then
		return if own then "You are in combat." else name .. " is in combat."
	end
	if not call("CharacterService", "IsInSafeZone", player) then
		return if own then "Trading is only possible in town." else name .. " isn't in town."
	end
	if call("TravelService", "IsStarting", player) or call("TravelService", "IsTeleporting", player) then
		return if own then "You are about to travel." else name .. " is about to travel."
	end
	return nil
end

local function isSettling(player: Player): boolean
	local entry = settling[player]
	return entry ~= nil and os.clock() < entry.Until
end

local function busyProblem(player: Player, own: boolean): string?
	local name = nameOf(player)
	if sessionOf[player] then
		return if own then "You are already trading." else name .. " is already trading."
	end
	if isSettling(player) or (cooldownUntil[player] or 0) > os.clock() then
		return if own then "Your last trade is still being saved." else name .. " just finished a trade."
	end
	return nil
end

local function sideOf(session: Session, player: Player): (Side?, Side?)
	if session.A.Player == player then
		return session.A, session.B
	elseif session.B.Player == player then
		return session.B, session.A
	end
	return nil, nil
end

-- What can be offered ---------------------------------------------------------------------------------------

-- Nil if the owner can offer this unique item, else the reason.
local function itemProblem(player: Player, guid: string): (string?, { [string]: any }?)
	local data = PlayerData:Get(player)
	local item = Inventory:GetItem(player, guid)
	if not data or type(item) ~= "table" then
		return "That item is gone.", nil
	end
	local def = ItemDefs[item.Id]
	if not def then
		return "That item can't be traded.", nil
	end
	if item.Bound == true then
		return "Bound items can't be traded.", nil
	end
	if def.Tradeable == false then
		return "That item can't be traded.", nil
	end
	if isEquipped(data, guid) then
		return "Unequip the item to trade it.", nil
	end
	return nil, item
end

local function stackProblem(stackId: string): string?
	local def = StackDefs[stackId]
	if not def then
		return "That item can't be traded."
	end
	if def.Category == "Quest" then
		return "Quest items can't be traded."
	end
	if def.Bound == true then
		return "Bound items can't be traded."
	end
	if def.Tradeable == false then
		return "That item can't be traded."
	end
	return nil
end

-- Views -----------------------------------------------------------------------------------------------------

local function rarityOf(slot: Slot): string
	local def = if slot.Kind == "Item" then ItemDefs[slot.Id] else StackDefs[slot.Id]
	return if def and type(def.Rarity) == "string" then def.Rarity else "Common"
end

local function sideView(side: Side, own: boolean): { [string]: any }
	local slots = {}
	for _, slot in side.Slots do
		if slot.Kind == "Item" then
			table.insert(slots, {
				Kind = "Item",
				Guid = if own then slot.Guid else nil, -- never send the other player's guids
				Id = slot.Id,
				Quality = slot.Quality,
				Enhance = slot.Enhance,
				Rarity = rarityOf(slot),
			})
		else
			table.insert(slots, { Kind = "Stack", Id = slot.Id, Count = slot.Count, Rarity = rarityOf(slot) })
		end
	end
	-- A plain list of slot numbers (a sparse { [slot] = true } doesn't survive a remote reliably).
	local changed = nil
	if next(side.Changed) then
		changed = {}
		for index in side.Changed do
			table.insert(changed, index)
		end
		table.sort(changed)
	end
	return {
		Gold = side.Gold,
		Ready = side.Ready,
		Confirmed = side.Confirmed,
		Slots = slots,
		Changed = changed,
		GoldChanged = side.GoldChanged or nil,
	}
end

local function viewFor(session: Session, player: Player): { [string]: any }?
	local me, them = sideOf(session, player)
	if not me or not them then
		return nil
	end
	local themView = sideView(them, false)
	themView.UserId = them.Player.UserId
	themView.Name = nameOf(them.Player)
	return {
		Id = session.Id,
		Version = session.Version,
		ConfirmAt = session.ConfirmAt,
		State = session.State,
		Me = sideView(me, true),
		Them = themView,
	}
end

local function broadcast(session: Session)
	for _, side in { session.A, session.B } do
		if side.Player.Parent ~= nil then
			Net.fire("TradeState", side.Player, viewFor(session, side.Player))
		end
	end
	for _, side in { session.A, session.B } do
		table.clear(side.Changed)
		side.GoldChanged = false
	end
end

-- Any change to an offer or an un-ready: both lose Ready and Confirmed, and Confirm waits ConfirmDelay again.
local function touch(session: Session)
	session.Version += 1
	session.ConfirmAt = now() + CONFIG.ConfirmDelay
	session.LastAction = os.clock()
	for _, side in { session.A, session.B } do
		side.Ready = false
		side.Confirmed = false
	end
end

-- Requests and sessions ---------------------------------------------------------------------------------------

local function dropRequest(request: Request)
	requests[request.Id] = nil
	if outgoing[request.From] == request then
		outgoing[request.From] = nil
	end
end

-- Clears every request to or from `player`; the other end hears `text` (if given).
local function dropRequestsOf(player: Player, text: string?)
	for _, request in requests do
		if request.From == player or request.To == player then
			dropRequest(request)
			if text and request.From ~= player then
				notify(request.From, "Declined", text)
			end
		end
	end
end

local function closeSession(session: Session, state: string)
	session.State = state
	sessions[session.Id] = nil
	for _, side in { session.A, session.B } do
		if sessionOf[side.Player] == session then
			sessionOf[side.Player] = nil
		end
		if side.Player.Parent ~= nil then
			Net.fire("TradeState", side.Player, nil)
		end
	end
end

local function cancel(session: Session, reason: string)
	if session.State ~= "Open" then
		return
	end
	print(("[Trade] %s cancelled: %s"):format(session.Id, reason))
	closeSession(session, "Cancelled")
	for _, side in { session.A, session.B } do
		notify(side.Player, "Cancelled", "Trade cancelled: " .. reason)
	end
end

local function sessionProblem(session: Session): string?
	for _, side in { session.A, session.B } do
		local text = problem(side.Player, false)
		if text then
			return text
		end
	end
	if distance(session.A.Player, session.B.Player) > CONFIG.CancelRange then
		return "you moved too far apart."
	end
	if os.clock() - session.LastAction > CONFIG.IdleTimeout then
		return "no one acted for a while."
	end
	return nil
end

local function openSession(request: Request)
	local a, b = request.From, request.To
	local session: Session = {
		Id = request.Id,
		A = { Player = a, Slots = {}, Gold = 0, Ready = false, Confirmed = false, Changed = {}, GoldChanged = false },
		B = { Player = b, Slots = {}, Gold = 0, Ready = false, Confirmed = false, Changed = {}, GoldChanged = false },
		Version = 1,
		ConfirmAt = now() + CONFIG.ConfirmDelay,
		State = "Open",
		LastAction = os.clock(),
	}
	sessions[session.Id] = session
	sessionOf[a] = session
	sessionOf[b] = session
	local busyText = ("%s started trading with someone else."):format(nameOf(b))
	dropRequestsOf(a, ("%s started trading with someone else."):format(nameOf(a)))
	dropRequestsOf(b, busyText)
	print(("[Trade] %s opened: %s (%d) <-> %s (%d)"):format(session.Id, a.Name, a.UserId, b.Name, b.UserId))
	broadcast(session)
end

-- Keeps offers honest between actions: a slot whose item changed or left, a stack that shrank, or Gold the owner no
-- longer has is dropped or lowered, and both sides are un-readied. True if anything changed.
local function revalidateOffers(session: Session): boolean
	local changed = false
	for _, side in { session.A, session.B } do
		local player = side.Player
		local index = 1
		while index <= #side.Slots do
			local slot = side.Slots[index]
			local ok = false
			if slot.Kind == "Item" and slot.Guid then
				local reason, item = itemProblem(player, slot.Guid)
				ok = reason == nil
					and item ~= nil
					and item.Id == slot.Id
					and item.Quality == slot.Quality
					and (tonumber(item.Enhance) or 0) == slot.Enhance
			elseif slot.Kind == "Stack" then
				ok = stackProblem(slot.Id) == nil and Inventory:CountStack(player, slot.Id) >= (slot.Count or 0)
			end
			if ok then
				index += 1
			else
				table.remove(side.Slots, index)
				for shifted = index, #side.Slots + 1 do
					side.Changed[shifted] = true
				end
				changed = true
				message(player, "An item in your offer changed, so it was taken out.")
			end
		end
		local data = PlayerData:Get(player)
		local gold = if data then math.max(math.floor(tonumber(data.Gold) or 0), 0) else 0
		if side.Gold > gold then
			side.Gold = gold
			side.GoldChanged = true
			changed = true
		end
	end
	if changed then
		touch(session)
	end
	return changed
end

-- Commit ------------------------------------------------------------------------------------------------------

local function countKind(side: Side, kind: string): number
	local n = 0
	for _, slot in side.Slots do
		if slot.Kind == kind then
			n += 1
		end
	end
	return n
end

local function offeredStack(side: Side, stackId: string): number
	for _, slot in side.Slots do
		if slot.Kind == "Stack" and slot.Id == stackId then
			return slot.Count or 0
		end
	end
	return 0
end

-- Slots the receiver uses after the swap (J-social.md §1.3).
local function slotsAfter(receiver: Side, giver: Side): number
	local data = PlayerData:Get(receiver.Player)
	local inventory = data and data.Inventory
	if type(inventory) ~= "table" then
		return math.huge
	end
	local used = 0
	for _ in inventory.Stacks do
		used += 1
	end
	for _ in inventory.Items do
		used += 1
	end
	used -= countKind(receiver, "Item")
	for _, slot in receiver.Slots do
		if slot.Kind == "Stack" and Inventory:CountStack(receiver.Player, slot.Id) <= (slot.Count or 0) then
			used -= 1 -- given in full
		end
	end
	used += countKind(giver, "Item")
	for _, slot in giver.Slots do
		if slot.Kind == "Stack" then
			local left = Inventory:CountStack(receiver.Player, slot.Id) - offeredStack(receiver, slot.Id)
			if left <= 0 then
				used += 1 -- a stack id the receiver won't hold otherwise
			end
		end
	end
	return used
end

local function capacityOf(player: Player): number
	local data = PlayerData:Get(player)
	local inventory = data and data.Inventory
	return if type(inventory) == "table" then tonumber(inventory.Capacity) or 0 else 0
end

-- Everything the swap needs, against live state. Nil = fine; else a text for both players.
local function commitProblem(session: Session): string?
	if type(Inventory.TakeItem) ~= "function" or type(Inventory.PutItem) ~= "function" then
		return "trading isn't available on this server yet."
	end
	local text = sessionProblem(session)
	if text then
		return text
	end
	for _, side in { session.A, session.B } do
		local player = side.Player
		local seenStacks: { [string]: boolean } = {}
		for _, slot in side.Slots do
			if slot.Kind == "Item" then
				local reason, item = itemProblem(player, slot.Guid or "")
				if
					reason
					or not item
					or item.Id ~= slot.Id
					or item.Quality ~= slot.Quality
					or (tonumber(item.Enhance) or 0) ~= slot.Enhance
				then
					return ("%s's offer changed, check it again."):format(nameOf(player))
				end
			else
				if seenStacks[slot.Id] or stackProblem(slot.Id) then
					return ("%s's offer changed, check it again."):format(nameOf(player))
				end
				seenStacks[slot.Id] = true
				if Inventory:CountStack(player, slot.Id) < (slot.Count or 0) then
					return ("%s no longer has enough %s."):format(nameOf(player), StackDefs[slot.Id].Name or slot.Id)
				end
			end
		end
		local data = PlayerData:Get(player)
		if side.Gold > math.max(math.floor(tonumber(data and data.Gold) or 0), 0) then
			return ("%s no longer has that much Gold."):format(nameOf(player))
		end
	end
	if slotsAfter(session.A, session.B) > capacityOf(session.A.Player) then
		return ("%s's inventory is full."):format(nameOf(session.A.Player))
	end
	if slotsAfter(session.B, session.A) > capacityOf(session.B.Player) then
		return ("%s's inventory is full."):format(nameOf(session.B.Player))
	end
	return nil
end

local function valueOf(side: Side): number
	local total = side.Gold
	for _, slot in side.Slots do
		local def = if slot.Kind == "Item" then ItemDefs[slot.Id] else StackDefs[slot.Id]
		local value = def and tonumber(def.Value) or 0
		total += value * (if slot.Kind == "Stack" then slot.Count or 0 else 1)
	end
	return total
end

local function writeReceipt(player: Player, receipt: { [string]: any })
	local data = PlayerData:Get(player)
	if not data then
		return
	end
	if type(data.TradeLog) ~= "table" then
		data.TradeLog = {}
	end
	local log = data.TradeLog
	table.insert(log, 1, receipt)
	while #log > CONFIG.LogKeep do
		table.remove(log)
	end
end

local function writeAudit(entry: { [string]: any })
	if auditFailed then
		return
	end
	task.spawn(function()
		if not auditStore then
			local ok, store = pcall(DataStoreService.GetDataStore, DataStoreService, AUDIT_STORE)
			if not ok then
				auditFailed = true
				warn("[Trade] audit store unavailable: " .. tostring(store))
				return
			end
			auditStore = store
		end
		local store = auditStore :: DataStore
		local ok, err = pcall(store.SetAsync, store, entry.Id, entry)
		if not ok then
			warn(("[Trade] audit write for %s failed: %s"):format(entry.Id, tostring(err)))
			if IS_STUDIO then
				auditFailed = true -- Studio without API access: stop retrying every trade
			end
		end
	end)
end

-- After a trade: neither player can trade or start a dungeon until both saves return (or SettleTimeout).
local function settle(a: Player, b: Player)
	settleToken += 1
	local token = settleToken
	local untilAt = os.clock() + CONFIG.SettleTimeout
	settling[a] = { Until = untilAt, Token = token }
	settling[b] = { Until = untilAt, Token = token }
	local function clear()
		for _, player in { a, b } do
			local entry = settling[player]
			if entry and entry.Token == token then
				settling[player] = nil
			end
		end
	end
	local pending = 2
	for _, player in { a, b } do
		task.spawn(function()
			local ok, saved = pcall(PlayerData.SaveAsync, PlayerData, player)
			if not ok or saved ~= true then
				warn(("[Trade] post-trade save for %s (%d) returned %s"):format(player.Name, player.UserId, tostring(saved)))
			end
			pending -= 1
			if pending == 0 then
				clear()
			end
		end)
	end
	task.delay(CONFIG.SettleTimeout, clear)
end

local function describe(side: Side, gotGuids: { [string]: string }?): { [string]: any }
	local items, stacks = {}, {}
	for _, slot in side.Slots do
		if slot.Kind == "Item" then
			table.insert(items, {
				Id = slot.Id,
				Quality = slot.Quality,
				Enhance = slot.Enhance,
				Guid = slot.Guid,
				NewGuid = if gotGuids and slot.Guid then gotGuids[slot.Guid] else nil,
			})
		else
			table.insert(stacks, { Id = slot.Id, Count = slot.Count })
		end
	end
	return { Items = items, Stacks = stacks, Gold = side.Gold }
end

-- The swap. Runs with no yields from the first check to the receipts (J-social.md §1.4).
local function commit(session: Session)
	local text = commitProblem(session)
	if text then
		for _, side in { session.A, session.B } do
			side.Ready = false
			side.Confirmed = false
		end
		touch(session)
		for _, side in { session.A, session.B } do
			message(side.Player, "Trade not completed: " .. text)
		end
		broadcast(session)
		return
	end

	session.State = "Committing"
	local undo: { () -> () } = {}
	local taken: { [Side]: { { Slot: Slot, Fields: { [string]: any } } } } = { [session.A] = {}, [session.B] = {} }
	local newGuids: { [string]: string } = {} -- old guid -> receiver's new guid
	local failed: string? = nil
	local reason = "Trade:" .. session.Id

	-- Take from both sides.
	for _, side in { session.A, session.B } do
		if failed then
			break
		end
		local player = side.Player
		for _, slot in side.Slots do
			if slot.Kind == "Item" then
				local fields = Inventory:TakeItem(player, slot.Guid)
				if not fields then
					failed = "TakeItem " .. tostring(slot.Guid)
					break
				end
				table.insert(taken[side], { Slot = slot, Fields = fields })
				table.insert(undo, function()
					Inventory:PutItem(player, fields)
				end)
			end
		end
		if failed then
			break
		end
		local inputs: { [string]: number } = {}
		local anyStack = false
		for _, slot in side.Slots do
			if slot.Kind == "Stack" then
				inputs[slot.Id] = slot.Count :: number
				anyStack = true
			end
		end
		if anyStack then
			if not Inventory:Consume(player, inputs) then
				failed = "Consume"
				break
			end
			table.insert(undo, function()
				for id, count in inputs do
					Inventory:AddStack(player, id, count)
				end
			end)
		end
		if side.Gold > 0 then
			if not Economy:SpendGold(player, side.Gold, reason) then
				failed = "SpendGold"
				break
			end
			local gold = side.Gold
			table.insert(undo, function()
				Economy:AddGold(player, gold, reason .. ":rollback")
			end)
		end
	end

	-- Give to both sides.
	for _, pair in { { session.A, session.B }, { session.B, session.A } } do
		if failed then
			break
		end
		local giver, receiver = pair[1], pair[2]
		local player = receiver.Player
		for _, entry in taken[giver] do
			local guid = Inventory:PutItem(player, entry.Fields)
			if not guid then
				failed = "PutItem " .. tostring(entry.Slot.Id)
				break
			end
			newGuids[entry.Slot.Guid :: string] = guid
			table.insert(undo, function()
				Inventory:RemoveItem(player, guid)
			end)
		end
		if failed then
			break
		end
		for _, slot in giver.Slots do
			if slot.Kind == "Stack" then
				local count = slot.Count :: number
				if not Inventory:AddStack(player, slot.Id, count) then
					failed = "AddStack " .. slot.Id
					break
				end
				table.insert(undo, function()
					Inventory:RemoveStack(player, slot.Id, count)
				end)
			end
		end
		if failed then
			break
		end
		if giver.Gold > 0 then
			if not Economy:AddGold(player, giver.Gold, reason) then
				failed = "AddGold"
				break
			end
			local gold = giver.Gold
			table.insert(undo, function()
				Economy:SpendGold(player, gold, reason .. ":rollback")
			end)
		end
	end

	if failed then
		for index = #undo, 1, -1 do
			local ok, err = pcall(undo[index])
			if not ok then
				warn(("[Trade] ROLLBACK step failed in %s: %s"):format(session.Id, tostring(err)))
			end
		end
		warn(("[Trade] ROLLBACK %s at %s"):format(session.Id, failed))
		session.State = "Open"
		cancel(session, "something went wrong, nothing was exchanged.")
		return
	end

	-- Receipts (still no yields), then the saves and the notices.
	local a, b = session.A.Player, session.B.Player
	local at = os.time()
	local gaveA, gaveB = describe(session.A, newGuids), describe(session.B, newGuids)
	writeReceipt(a, { Id = session.Id, With = b.UserId, At = at, Gave = gaveA, Got = gaveB })
	writeReceipt(b, { Id = session.Id, With = a.UserId, At = at, Gave = gaveB, Got = gaveA })
	closeSession(session, "Done")
	cooldownUntil[a] = os.clock() + CONFIG.CompletedCooldown
	cooldownUntil[b] = os.clock() + CONFIG.CompletedCooldown
	settle(a, b)

	local large = valueOf(session.A) >= CONFIG.LogLargeValue or valueOf(session.B) >= CONFIG.LogLargeValue
	print(("[Trade]%s %s done: %s (%d) gave %s | %s (%d) gave %s"):format(
		if large then " LARGE" else "",
		session.Id,
		a.Name,
		a.UserId,
		HttpService:JSONEncode(gaveA),
		b.Name,
		b.UserId,
		HttpService:JSONEncode(gaveB)
	))
	notify(a, "Completed", ("Trade with %s completed."):format(nameOf(b)))
	notify(b, "Completed", ("Trade with %s completed."):format(nameOf(a)))
	TradeService.Completed:Fire(session.Id, a, b)
	writeAudit({
		Id = session.Id,
		At = at,
		A = a.UserId,
		B = b.UserId,
		AGave = gaveA,
		BGave = gaveB,
		Large = large or nil,
		JobId = game.JobId,
	})
end

-- Remote handlers ---------------------------------------------------------------------------------------------

local function onRequest(player: Player, userId: number)
	local target = Players:GetPlayerByUserId(userId)
	if not target or target == player then
		return
	end
	local text = busyProblem(player, true) or problem(player, true)
	if text then
		message(player, text)
		return
	end
	if outgoing[player] then
		message(player, "You already have a trade request waiting.")
		return
	end
	local perTarget = lastRequestAt[player]
	if perTarget and (perTarget[userId] or 0) + CONFIG.RequestCooldown > os.clock() then
		message(player, "Wait a moment before asking again.")
		return
	end
	text = busyProblem(target, false) or problem(target, false)
	if text then
		message(player, text)
		return
	end
	local targetData = PlayerData:Get(target)
	if not targetData or not socialSetting(targetData, "Trades") then
		message(player, ("%s isn't accepting trade requests."):format(nameOf(target)))
		return
	end
	if distance(player, target) > CONFIG.StartRange then
		message(player, ("Move closer to %s to trade."):format(nameOf(target)))
		return
	end
	for _, request in requests do
		if request.From == player and request.To == target then
			return -- already asked
		end
	end

	local request: Request = {
		Id = newId(),
		From = player,
		To = target,
		ExpiresAt = os.clock() + CONFIG.RequestTimeout,
	}
	requests[request.Id] = request
	outgoing[player] = request
	if not perTarget then
		perTarget = {}
		lastRequestAt[player] = perTarget
	end
	perTarget[userId] = os.clock()
	Net.fire("TradeRequested", target, {
		TradeId = request.Id,
		FromUserId = player.UserId,
		FromName = nameOf(player),
		ExpiresIn = CONFIG.RequestTimeout,
	})
	notify(player, "Requested", ("Trade request sent to %s."):format(nameOf(target)))
end

local function onRespond(player: Player, tradeId: string, accept: boolean)
	local request = requests[tradeId]
	if not request or request.To ~= player then
		return
	end
	dropRequest(request)
	local from = request.From
	if not accept then
		notify(from, "Declined", ("%s declined the trade."):format(nameOf(player)))
		return
	end
	if from.Parent == nil then
		message(player, "That player has left.")
		return
	end
	local text = busyProblem(player, true) or problem(player, true)
	if text then
		message(player, text)
		notify(from, "Declined", ("%s can't trade right now."):format(nameOf(player)))
		return
	end
	text = busyProblem(from, false) or problem(from, false)
	if text then
		message(player, text)
		notify(from, "Declined", "Trade not opened: " .. (problem(from, true) or busyProblem(from, true) or text))
		return
	end
	if distance(player, from) > CONFIG.StartRange then
		local tooFar = ("Move closer to %s to trade."):format(nameOf(from))
		message(player, tooFar)
		notify(from, "Declined", ("Move closer to %s to trade."):format(nameOf(player)))
		return
	end
	openSession(request)
end

-- The session `player` is in, if `tradeId` names it and it is still Open.
local function openSessionFor(player: Player, tradeId: string): (Session?, Side?)
	local session = sessionOf[player]
	if not session or session.Id ~= tradeId or session.State ~= "Open" then
		return nil, nil
	end
	local side = sideOf(session, player)
	return session, side
end

-- Common gate for offer edits: the session is fine and the side is not Ready.
local function editable(player: Player, tradeId: string): (Session?, Side?)
	local session, side = openSessionFor(player, tradeId)
	if not session or not side then
		return nil, nil
	end
	local text = sessionProblem(session)
	if text then
		cancel(session, text)
		return nil, nil
	end
	if side.Ready then
		message(player, "Press Ready again to unlock your offer first.")
		return nil, nil
	end
	return session, side
end

local function onAddItem(player: Player, tradeId: string, guid: string)
	local session, side = editable(player, tradeId)
	if not session or not side then
		return
	end
	for _, slot in side.Slots do
		if slot.Guid == guid then
			return -- already offered
		end
	end
	if #side.Slots >= CONFIG.MaxSlots then
		message(player, "Your offer is full.")
		return
	end
	local reason, item = itemProblem(player, guid)
	if reason or not item then
		message(player, reason or "That item can't be traded.")
		return
	end
	table.insert(side.Slots, {
		Kind = "Item",
		Guid = guid,
		Id = item.Id,
		Quality = item.Quality,
		Enhance = tonumber(item.Enhance) or 0,
	})
	side.Changed[#side.Slots] = true
	touch(session)
	broadcast(session)
end

local function onAddStack(player: Player, tradeId: string, stackId: string, count: number)
	local session, side = editable(player, tradeId)
	if not session or not side then
		return
	end
	local reason = stackProblem(stackId)
	if reason then
		message(player, reason)
		return
	end
	if Inventory:CountStack(player, stackId) < count then
		message(player, "You don't have that many.")
		return
	end
	for index, slot in side.Slots do
		if slot.Kind == "Stack" and slot.Id == stackId then
			if slot.Count == count then
				return
			end
			slot.Count = count
			side.Changed[index] = true
			touch(session)
			broadcast(session)
			return
		end
	end
	if #side.Slots >= CONFIG.MaxSlots then
		message(player, "Your offer is full.")
		return
	end
	table.insert(side.Slots, { Kind = "Stack", Id = stackId, Count = count })
	side.Changed[#side.Slots] = true
	touch(session)
	broadcast(session)
end

local function onRemove(player: Player, tradeId: string, slotIndex: number)
	local session, side = editable(player, tradeId)
	if not session or not side or side.Slots[slotIndex] == nil then
		return
	end
	table.remove(side.Slots, slotIndex)
	for shifted = slotIndex, #side.Slots + 1 do
		side.Changed[shifted] = true
	end
	touch(session)
	broadcast(session)
end

local function onSetGold(player: Player, tradeId: string, amount: number)
	local session, side = editable(player, tradeId)
	if not session or not side or side.Gold == amount then
		return
	end
	local data = PlayerData:Get(player)
	local gold = if data then math.max(math.floor(tonumber(data.Gold) or 0), 0) else 0
	if amount > gold then
		message(player, "You don't have that much Gold.")
		amount = gold
		if side.Gold == amount then
			broadcast(session) -- puts the client's field back
			return
		end
	end
	side.Gold = amount
	side.GoldChanged = true
	touch(session)
	broadcast(session)
end

local function onReady(player: Player, tradeId: string, ready: boolean)
	local session, side = openSessionFor(player, tradeId)
	if not session or not side or side.Ready == ready then
		return
	end
	local text = sessionProblem(session)
	if text then
		cancel(session, text)
		return
	end
	if ready then
		if revalidateOffers(session) then
			broadcast(session)
			return
		end
		side.Ready = true
		session.Version += 1
		session.LastAction = os.clock()
	else
		touch(session) -- un-readying counts as a change: both lose Ready, Confirm waits again
	end
	broadcast(session)
end

local function onConfirm(player: Player, tradeId: string, version: number)
	local session, side = openSessionFor(player, tradeId)
	if not session or not side then
		return
	end
	local text = sessionProblem(session)
	if text then
		cancel(session, text)
		return
	end
	if version ~= session.Version then
		message(player, "The offer changed, check it again.")
		broadcast(session)
		return
	end
	if not session.A.Ready or not session.B.Ready then
		message(player, "Both players must be Ready first.")
		return
	end
	if now() < session.ConfirmAt then
		message(player, "Check the offer: Confirm unlocks in a moment.")
		return
	end
	if side.Confirmed then
		return
	end
	side.Confirmed = true
	session.LastAction = os.clock()
	if session.A.Confirmed and session.B.Confirmed then
		commit(session)
	else
		broadcast(session)
	end
end

local function onCancel(player: Player, tradeId: string)
	local session = sessionOf[player]
	if session and session.Id == tradeId then
		cancel(session, ("%s cancelled."):format(nameOf(player)))
		return
	end
	-- Also withdraws your own pending request.
	local request = requests[tradeId]
	if request and request.From == player then
		dropRequest(request)
	end
end

-- Periodic checks: request timeouts, session conditions, offers that changed under the session.
local function tick()
	local clock = os.clock()
	for _, request in requests do
		if clock >= request.ExpiresAt then
			dropRequest(request)
			notify(request.From, "Declined", ("%s didn't answer the trade request."):format(nameOf(request.To)))
		end
	end
	for _, session in sessions do
		if session.State == "Open" then
			local text = sessionProblem(session)
			if text then
				cancel(session, text)
			elseif revalidateOffers(session) then
				broadcast(session)
			end
		end
	end
	for player, entry in settling do
		if clock >= entry.Until then
			settling[player] = nil
		end
	end
	for player, untilAt in cooldownUntil do
		if clock >= untilAt then
			cooldownUntil[player] = nil
		end
	end
end

local function onPlayerRemoving(player: Player)
	local session = sessionOf[player]
	if session then
		cancel(session, ("%s left."):format(nameOf(player)))
	end
	dropRequestsOf(player, ("%s left."):format(nameOf(player)))
	lastRequestAt[player] = nil
	cooldownUntil[player] = nil
	-- `settling` is kept until it times out: the leaver's release is the save it waits for.
	task.delay(CONFIG.SettleTimeout, function()
		if player.Parent == nil then
			settling[player] = nil
		end
	end)
end

-- Public API ------------------------------------------------------------------------------------------------

function TradeService:IsTrading(player: Player): boolean
	local session = sessionOf[player]
	return session ~= nil and (session.State == "Open" or session.State == "Committing")
end

function TradeService:IsSettling(player: Player): boolean
	return isSettling(player)
end

-- In a trade or settling after one (TravelService refuses a dungeon start while true).
function TradeService:Busy(player: Player): boolean
	return self:IsTrading(player) or isSettling(player)
end

function TradeService:Init(registry: { [string]: any })
	Registry = registry
	PlayerData = registry.PlayerDataService
	Inventory = registry.InventoryService
	Economy = registry.EconomyService
end

function TradeService:Start()
	if type(Inventory.TakeItem) ~= "function" or type(Inventory.PutItem) ~= "function" then
		warn("[Trade] InventoryService:TakeItem / PutItem missing: trades will be refused")
	end
	Net.on("TradeRequest", onRequest)
	Net.on("TradeRespond", onRespond)
	Net.on("TradeAddItem", onAddItem)
	Net.on("TradeAddStack", onAddStack)
	Net.on("TradeRemove", onRemove)
	Net.on("TradeSetGold", onSetGold)
	Net.on("TradeReady", onReady)
	Net.on("TradeConfirm", onConfirm)
	Net.on("TradeCancel", onCancel)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	task.spawn(function()
		while true do
			task.wait(CONFIG.CheckInterval)
			local ok, err = pcall(tick)
			if not ok then
				warn("[Trade] check failed: " .. tostring(err))
			end
		end
	end)
end

return TradeService
