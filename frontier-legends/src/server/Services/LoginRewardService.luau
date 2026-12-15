--!strict
-- Daily login rewards (GDD 3.5, 11.2): one reward per UTC day, on profile load. Consecutive days build a streak of
-- 1..7 (Balance.LoginRewards[day]); day 7 wraps to 1, a missed day restarts at 1. Profile key
-- `Login = { LastDay = UTC day number (os.time() // 86400), Streak }`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Net = require(Shared:WaitForChild("Net"))

local SECONDS_PER_DAY = 86400
-- Seconds between granting and the LoginReward notification, so the client's UI is up after joining.
local NOTIFY_DELAY = 2

local MSG_BAG_FULL = "Your inventory is full: some login rewards could not be added."

local LoginRewardService = {}

local PlayerDataService: any
local EconomyService: any
local InventoryService: any

local handled: { [Player]: boolean } = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- The streak day today's login gives, or nil when today was already rewarded.
local function nextStreak(login: any, today: number): number?
	local lastDay = tonumber(login.LastDay) or 0
	if lastDay == today then
		return nil
	end
	local streak = math.floor(tonumber(login.Streak) or 0)
	local days = #Balance.LoginRewards
	if today == lastDay + 1 and streak >= 1 then
		return streak % days + 1
	end
	return 1
end

-- Grants today's reward once per UTC day. Synchronous until the notification, so it can never grant twice.
local function onProfileLoaded(player: Player, data: any)
	if handled[player] or not player.Parent or not data then
		return
	end
	handled[player] = true
	if type(data.Login) ~= "table" then
		data.Login = { LastDay = 0, Streak = 0 }
	end
	local login = data.Login
	local today = os.time() // SECONDS_PER_DAY
	local streak = nextStreak(login, today)
	if not streak then
		return
	end
	local reward: any = (Balance.LoginRewards :: any)[streak]
	login.LastDay = today
	login.Streak = streak
	if type(reward) ~= "table" then
		warn(("[LoginReward] Balance.LoginRewards[%d] is missing"):format(streak))
		PlayerDataService:Replicate(player, "Login")
		return
	end

	if type(reward.Gold) == "number" and reward.Gold > 0 then
		EconomyService:AddGold(player, reward.Gold, "LoginReward")
	end
	-- Items: grant what fits; there is no mail for the rest yet.
	local missed = false
	if type(reward.Items) == "table" then
		for id, count in reward.Items do
			if not InventoryService:AddStack(player, id, count) then
				missed = true
			end
		end
	end
	if type(reward.Gems) == "number" and reward.Gems > 0 then
		data.Gems = (tonumber(data.Gems) or 0) + math.floor(reward.Gems)
		PlayerDataService:Replicate(player, "Gems")
	end

	PlayerDataService:Replicate(player, "Login")
	PlayerDataService:SaveNow(player)
	print(("[LoginReward] %s: day %d"):format(player.Name, streak))

	local payload = { Day = streak, Reward = deepCopy(reward) }
	task.delay(NOTIFY_DELAY, function()
		if not player.Parent then
			return
		end
		Net.fire("Notify", player, "LoginReward", payload)
		if missed then
			Net.fire("Notify", player, "Message", { Text = MSG_BAG_FULL })
		end
	end)
end

-- Service lifecycle -------------------------------------------------------------

function LoginRewardService:Init(registry)
	PlayerDataService = registry.PlayerDataService
	EconomyService = registry.EconomyService
	InventoryService = registry.InventoryService
end

function LoginRewardService:Start()
	Players.PlayerRemoving:Connect(function(player)
		handled[player] = nil
	end)
	PlayerDataService.Loaded:Connect(onProfileLoaded)
	-- Profiles that finished loading before this Start ran.
	for _, player in PlayerDataService:GetLoadedPlayers() do
		task.spawn(onProfileLoaded, player, PlayerDataService:Get(player))
	end
end

return LoginRewardService
