-- World boss HUD (CONTRACTS "Slice 7"). Built only on the hub. UIController gives a full-canvas transparent slot
-- inside the UIScale (design units): WorldBossHud.new(slot, registry, opts { Touch, Toasts }).
-- Pieces:
--   * Boss strip, the same look and zone as I's dungeon strip (DungeonHud): PC x 410 .. canvasW - 252, y 8..48;
--     phone x 384 .. canvasW - 8, y 8..56. Left: the boss name and its health bar (attributes Health / MaxHealth);
--     a thin Posture bar under it (PostureBar);
--     right: "Phase N" (attribute Phase, else worked out from Data/WorldBosses Phases), "Exposed 3.2" (seconds left)
--     while ExposedUntil is in the future. Shown while the boss is up (not dormant: UntargetableUntil far ahead) and the
--     player is within SHOW_RANGE of a WorldBossSpawn part or of the boss (hidden again past HIDE_RANGE), within
--     ENGAGED_RANGE while the boss is Engaged (B's attribute), or while the player has it locked. On phones the toasts move below the strip while it shows (Toasts:SetTopReserved).
--   * Banner for Notify("WorldBoss", { Event, Text, BossId, Position, At? }), centre-upper like the dungeon banner.
--     Events: Soon (with a live countdown to At, server time), Awake, Defeated, Fled, Reset, Wall, Wall2, Enrage. Text comes from
--     the server; the defaults below cover a missing Text.
--     A banner waits for the intro card (opts.Card, BossCard) to finish.
--   * "Reward secured" under the phase once Notify "BossParticipation" says we count for the reward, until this
--     appearance of the boss ends. The boss's name turns red while it is Enraged.
--   * Rooted line: "Rooted: break the roots!" under the banner while the player's RootUntil (server time) is ahead.
-- Slice 9 (zones behind portals): the boss lives in the Whispering Forest Place. In the hub B sends the same Notify with
-- Remote = true: { Event = "Soon" | "Awake" | "Ended", Text?, BossId, At?, Engaged?, PlaceKey, Toast }. Those drive the
-- call strip (same place and look as the boss strip): the boss name, "Awakens in 2:31 - Whispering Forest" /
-- "Awake in ..." / "Battle underway in ...", and a Go button that sends WorldBossGo(bossId) (the server picks the
-- server and teleports; failures come back as Notify "Message"). Soon/Awake show it, Ended hides it; the banner
-- only plays when Toast == true. Go is disabled for GO_COOLDOWN after a press (the server has its own 5 s).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Monsters = require(Data:WaitForChild("Monsters"))
local WorldBosses = require(Data:WaitForChild("WorldBosses"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local PostureBar = require(script.Parent:WaitForChild("PostureBar"))
local Targeting = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("Targeting"))
local ZoneInfo = require(script.Parent:WaitForChild("ZoneInfo"))

local player = Players.LocalPlayer

local LAYOUT = {
	Pc = { Left = 410, Right = 252, Top = 8, Height = 40, PhaseSize = Theme.TextSize.Small },
	Touch = { Left = 384, Right = 8, Top = 8, Height = 48, PhaseSize = Theme.TextSize.Small },
}
local SHOW_RANGE = 120
local HIDE_RANGE = 140 -- a little past SHOW_RANGE so the strip does not flicker at the edge
local ENGAGED_RANGE = 300 -- while the boss is Engaged: the whole glade approach, but not the town
local DORMANT_AFTER = 1000 -- UntargetableUntil further ahead than this (s) means dormant, not a short dive
local BANNER_TIME = 3.5
local SOON_BANNER_TIME = 6
local BOSS_SCAN_INTERVAL = 1
local UPDATE_INTERVAL = 0.2
local GO_COOLDOWN = 6

local DEFAULT_TEXT = {
	Soon = "The Forest Guardian stirs in the glade",
	Awake = "The Forest Guardian has awakened!",
	Defeated = "The Forest Guardian is defeated!",
	Fled = "The Forest Guardian sinks back into the earth",
	Reset = "The Forest Guardian rests again",
	Wall = "The thorn wall rises: get inside!",
	Wall2 = "The thorns close in...",
	Enrage = "The forest's patience ends!",
}
local EVENT_COLOR = {
	Soon = Theme.Color.Gold,
	Awake = Theme.Color.Gold,
	Defeated = Theme.Color.Emerald,
	Fled = Theme.Color.TextDim,
	Reset = Theme.Color.TextDim,
	Wall = Theme.Color.Danger,
	Wall2 = Theme.Color.Danger,
	Enrage = Theme.Color.Danger,
}

-- Events after which an earlier "Reward secured" no longer counts (a reset starts the fight over).
local CLEARS_REWARD = { Soon = true, Awake = true, Defeated = true, Fled = true, Reset = true, Ended = true }

local WorldBossHud = {}
WorldBossHud.__index = WorldBossHud

local function formatSeconds(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function modelPosition(model: Model): Vector3?
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	local primary = model.PrimaryPart
	return if primary then primary.Position else nil
end

function WorldBossHud.new(slot: Frame, _registry, opts: { [string]: any }?)
	local self = setmetatable({}, WorldBossHud)
	self.Layout = if opts and opts.Touch then LAYOUT.Touch else LAYOUT.Pc
	self.Toasts = opts and opts.Toasts
	self.Card = opts and opts.Card -- BossCard
	self.Qualified = false
	self.Boss = nil :: Model?
	self.NextBossScan = 0
	self.Showing = false
	self.Locked = nil :: Model?
	self.BannerToken = 0
	self.CountdownAt = nil :: number?
	self.Remote = nil :: { [string]: any }? -- Slice 9: the latest Remote notify while the boss is up elsewhere
	self.RemoteShowing = false
	self.Reserved = false
	self.GoReadyAt = 0
	self.Touch = opts ~= nil and opts.Touch == true
	self:_build(slot)

	Targeting.Changed:Connect(function(model)
		self.Locked = model
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= UPDATE_INTERVAL then
			acc = 0
			self:_update()
		end
	end)
	player:GetAttributeChangedSignal("RootUntil"):Connect(function()
		self:_updateRooted()
	end)
	self:_update()
	return self
end

function WorldBossHud:_build(slot: Frame)
	local layout = self.Layout
	local strip = Theme.panel({
		Name = "WorldBossStrip",
		Position = UDim2.fromOffset(layout.Left, layout.Top),
		Size = UDim2.new(1, -(layout.Left + layout.Right), 0, layout.Height),
		Visible = false,
		Parent = slot,
	})
	self.Strip = strip

	local boss = Theme.create("Frame", {
		Name = "Boss",
		Position = UDim2.fromOffset(10, 3),
		Size = UDim2.new(0.72, -10, 1, -6),
		BackgroundTransparency = 1,
		Parent = strip,
	})
	self.BossName = Theme.label({
		Name = "Name",
		Size = UDim2.new(1, 0, 0.5, 0),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = boss,
	})
	self.BossBar = Theme.bar({
		Parent = boss,
		Name = "Health",
		Position = UDim2.fromScale(0, 0.51),
		Size = UDim2.fromScale(1, 0.3),
		Color = Theme.Color.Health,
		Trail = true,
		ShowText = false,
	})
	self.Posture = PostureBar.new({
		Parent = boss,
		Position = UDim2.fromScale(0, 0.87),
		Size = UDim2.fromScale(1, 0.13),
	})
	self.Phase = Theme.label({
		Name = "Phase",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.new(0.28, -6, 1, 0),
		Font = Theme.Font.Bold,
		TextSize = layout.PhaseSize,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = strip,
	})

	self.Reward = Theme.label({
		Name = "Reward",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -3),
		Size = UDim2.new(0.28, -6, 0.42, 0),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = Theme.Color.Emerald,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "Reward secured",
		Visible = false,
		Parent = strip,
	})

	local banner = Theme.label({
		Name = "WorldBossBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.new(0.8, 0, 0, 44),
		Font = Theme.Font.Title,
		TextSize = Theme.TextSize.Huge,
		TextColor3 = Theme.Color.Gold,
		TextWrapped = true,
		TextTransparency = 1,
		Parent = slot,
	})
	self.BannerStroke = Theme.textStroke(banner, 1, 2)
	self.Banner = banner
	local countdown = Theme.label({
		Name = "Countdown",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 2),
		Size = UDim2.new(1, 0, 0, 26),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Large,
		TextColor3 = Theme.Color.Text,
		TextTransparency = 1,
		Parent = banner,
	})
	self.CountdownStroke = Theme.textStroke(countdown, 1, 2)
	self.Countdown = countdown

	-- Rooted line: a dark pill under the banner, so it reads even with a banner on screen.
	local rooted = Theme.label({
		Name = "Rooted",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Small + 2,
		TextColor3 = Color3.fromRGB(150, 220, 110),
		Text = "Rooted: break the roots!",
		Visible = false,
		Parent = slot,
	})
	Theme.corner(rooted)
	Theme.padding(rooted, 14, 14, 0, 0)
	Theme.stroke(rooted, Color3.fromRGB(90, 160, 70), 0.2, 1)
	self.Rooted = rooted

	-- Slice 9: the call strip for a boss in another Place, with the Go button on the right.
	local goWidth = if self.Touch then 76 else 64
	local call = Theme.panel({
		Name = "WorldBossCall",
		Position = UDim2.fromOffset(layout.Left, layout.Top),
		Size = UDim2.new(1, -(layout.Left + layout.Right), 0, layout.Height),
		Visible = false,
		Parent = slot,
	})
	self.Call = call
	self.CallName = Theme.label({
		Name = "Name",
		Position = UDim2.fromOffset(10, 2),
		Size = UDim2.new(1, -(goWidth + 26), 0.5, -2),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = call,
	})
	self.CallDetail = Theme.label({
		Name = "Detail",
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.new(1, -(goWidth + 26), 0.5, -2),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = call,
	})
	local go = Theme.button({
		Name = "Go",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.new(0, goWidth, 1, -8),
		TextColor3 = Theme.Color.Emerald,
		Text = "Go",
		Parent = call,
	})
	go.Activated:Connect(function()
		self:_go()
	end)
	self.GoButton = go
end

-- Boss ------------------------------------------------------------------------

function WorldBossHud:_findBoss(): Model?
	local boss = self.Boss
	if boss and boss.Parent ~= nil then
		return boss
	end
	self.Boss = nil
	if os.clock() < self.NextBossScan then
		return nil
	end
	self.NextBossScan = os.clock() + BOSS_SCAN_INTERVAL
	for _, inst in CollectionService:GetTagged("Monster") do
		if inst:IsA("Model") then
			local id = inst:GetAttribute("WorldBoss") or inst:GetAttribute("MonsterId")
			if typeof(id) == "string" and (WorldBosses :: any)[id] ~= nil then
				self.Boss = inst
				return inst
			end
		end
	end
	return nil
end

-- Distance from the player to the nearest WorldBossSpawn part or to the boss itself.
function WorldBossHud:_distance(boss: Model): number
	local here = rootPosition()
	if not here then
		return math.huge
	end
	local best = math.huge
	for _, inst in CollectionService:GetTagged("WorldBossSpawn") do
		if inst:IsA("BasePart") then
			best = math.min(best, (inst.Position - here).Magnitude)
		end
	end
	local at = modelPosition(boss)
	if at then
		best = math.min(best, (at - here).Magnitude)
	end
	return best
end

local function phaseOf(boss: Model, fraction: number): number
	local phase = boss:GetAttribute("Phase")
	if typeof(phase) == "number" then
		return phase
	end
	local def = (WorldBosses :: any)[boss:GetAttribute("MonsterId")]
	local count = 1
	if def and typeof(def.Phases) == "table" then
		for _, threshold in def.Phases do
			if typeof(threshold) == "number" and fraction <= threshold then
				count += 1
			end
		end
	end
	return count
end

function WorldBossHud:_update()
	local serverNow = workspace:GetServerTimeNow()
	local boss = self:_findBoss()
	local show = false
	if boss then
		local health = boss:GetAttribute("Health")
		local maxHealth = boss:GetAttribute("MaxHealth")
		local hiddenUntil = boss:GetAttribute("UntargetableUntil")
		local dormant = typeof(hiddenUntil) == "number" and hiddenUntil - serverNow > DORMANT_AFTER
		if typeof(health) == "number" and typeof(maxHealth) == "number" and maxHealth > 0 and health > 0 and not dormant then
			local distance = self:_distance(boss)
			local limit = if self.Showing then HIDE_RANGE else SHOW_RANGE
			if boss:GetAttribute("Engaged") == true then
				limit = math.max(limit, ENGAGED_RANGE)
			end
			show = distance <= limit or self.Locked == boss
			if show then
				local def = (Monsters :: any)[boss:GetAttribute("MonsterId")]
				self.BossName.Text = if def and def.Name then def.Name else "World Boss"
				self.BossName.TextColor3 = if boss:GetAttribute("Enraged") == true
					then Theme.Color.Danger
					else Theme.Color.Gold
				self.BossBar:Set(health, maxHealth)
				self.Posture.Frame.Visible = PostureBar.has(boss)
				local open = self.Posture:Update(boss)
				if open > 0 then
					self.Phase.Text = ("Exposed %.1f"):format(open)
					self.Phase.TextColor3 = Theme.Color.Gold
				else
					self.Phase.Text = ("Phase %d"):format(phaseOf(boss, health / maxHealth))
					self.Phase.TextColor3 = Theme.Color.Text
				end
			end
		end
	end
	if show ~= self.Showing then
		self.Showing = show
		self.Strip.Visible = show
	end
	self:_updateRemote(serverNow)
	local reserved = self.Showing or self.RemoteShowing
	if reserved ~= self.Reserved then
		self.Reserved = reserved
		if self.Toasts and self.Toasts.SetTopReserved then
			self.Toasts:SetTopReserved(reserved)
		end
	end
	if self.CountdownAt then
		local left = self.CountdownAt - serverNow
		self.Countdown.Text = if left > 0 then "Awakens in " .. formatSeconds(left) else "Awakening..."
	end
	self:_updateRooted()
end

-- Remote boss (Slice 9) ----------------------------------------------------------------

function WorldBossHud:_updateRemote(serverNow: number)
	local remote = self.Remote
	local show = remote ~= nil and not self.Showing
	if show ~= self.RemoteShowing then
		self.RemoteShowing = show
		self.Call.Visible = show
	end
	if not show or not remote then
		return
	end
	local def = (Monsters :: any)[remote.BossId]
	self.CallName.Text = if def and def.Name then def.Name else "World Boss"
	local where = ZoneInfo.name(remote.PlaceKey or "WhisperingForest")
	local detail
	if remote.Event == "Soon" and typeof(remote.At) == "number" then
		local left = remote.At - serverNow
		detail = if left > 0 then ("Awakens in %s - %s"):format(formatSeconds(left), where) else "Awakening in " .. where
	elseif remote.Engaged == true then
		detail = "Battle underway in " .. where
	else
		detail = "Awake in " .. where
	end
	self.CallDetail.Text = detail
	local ready = os.clock() >= self.GoReadyAt
	self.GoButton.Active = ready
	self.GoButton.Text = if ready then "Go" else "..."
	self.GoButton.TextTransparency = if ready then 0 else 0.4
end

function WorldBossHud:_go()
	local remote = self.Remote
	if not remote or os.clock() < self.GoReadyAt then
		return
	end
	self.GoReadyAt = os.clock() + GO_COOLDOWN
	-- pcall: Net asserts on a remote it does not know (before WorldBossGo is in Net/Definitions).
	local ok = pcall(Net.send, "WorldBossGo", remote.BossId)
	if not ok and self.Toasts and self.Toasts.Hint then
		self.Toasts:Hint("Not available yet")
	end
	self:_update()
end

-- Rooted ------------------------------------------------------------------------

function WorldBossHud:_updateRooted()
	local untilTime = player:GetAttribute("RootUntil")
	self.Rooted.Visible = typeof(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
end

-- Banners -----------------------------------------------------------------------

-- Notify("WorldBoss", payload) from UIController.
function WorldBossHud:HandleNotify(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local event = payload.Event
	if typeof(event) ~= "string" then
		return
	end
	if CLEARS_REWARD[event] then
		self:SetQualified(false)
	end
	if payload.Remote == true then
		-- Slice 9: the boss is up in another Place. The call strip follows every one; banners only when Toast.
		if event == "Soon" or event == "Awake" then
			self.Remote = {
				Event = event,
				BossId = payload.BossId,
				At = payload.At,
				Engaged = payload.Engaged,
				PlaceKey = if typeof(payload.PlaceKey) == "string" then payload.PlaceKey else nil,
			}
		elseif event == "Ended" then
			self.Remote = nil
		end
		self:_update()
		if payload.Toast ~= true or event == "Ended" then
			return
		end
	end
	local text = if typeof(payload.Text) == "string" and payload.Text ~= "" then payload.Text else DEFAULT_TEXT[event]
	if not text then
		return
	end
	local at = if event == "Soon" and typeof(payload.At) == "number" then payload.At else nil
	self:_banner(text, EVENT_COLOR[event] or Theme.Color.Gold, at)
end

-- Notify("BossParticipation"): we count for this boss's reward.
function WorldBossHud:SetQualified(qualified: boolean)
	if qualified == self.Qualified then
		return
	end
	self.Qualified = qualified
	self.Reward.Visible = qualified
	self.Phase.Size = UDim2.new(0.28, -6, if qualified then 0.6 else 1, 0) -- shares the right side with the tick
	if qualified then
		self.Reward.TextTransparency = 1
		Theme.tween(self.Reward, 0.4, { TextTransparency = 0 })
	end
end

function WorldBossHud:_banner(text: string, color: Color3, countdownAt: number?)
	local wait = if self.Card then self.Card:BusyFor() else 0
	if wait > 0 then
		task.delay(wait + 0.05, function()
			self:_banner(text, color, countdownAt)
		end)
		return
	end
	self.BannerToken += 1
	local token = self.BannerToken
	local banner = self.Banner
	banner.Text = text
	banner.TextColor3 = color
	banner.TextTransparency = 1
	self.BannerStroke.Transparency = 1
	Theme.tween(banner, 0.25, { TextTransparency = 0 })
	Theme.tween(self.BannerStroke, 0.25, { Transparency = 0.3 })

	self.CountdownAt = countdownAt
	self.Countdown.TextTransparency = 1
	self.CountdownStroke.Transparency = 1
	if countdownAt then
		self:_update()
		Theme.tween(self.Countdown, 0.25, { TextTransparency = 0 })
		Theme.tween(self.CountdownStroke, 0.25, { Transparency = 0.3 })
	end

	task.delay(if countdownAt then SOON_BANNER_TIME else BANNER_TIME, function()
		if self.BannerToken == token then
			Theme.tween(banner, 0.6, { TextTransparency = 1 })
			Theme.tween(self.BannerStroke, 0.6, { Transparency = 1 })
			Theme.tween(self.Countdown, 0.6, { TextTransparency = 1 })
			Theme.tween(self.CountdownStroke, 0.6, { Transparency = 1 })
			task.delay(0.6, function()
				if self.BannerToken == token then
					self.CountdownAt = nil
				end
			end)
		end
	end)
end

return WorldBossHud
