-- Dungeon HUD (CONTRACTS "Slice 6", I-dungeon.md §4, §6). Built only in the dungeon Place.
-- UIController gives a slot: DungeonHud.new(slot: Frame, registry, opts { Touch }). The slot is a full-canvas
-- transparent Frame inside the UIScale (design units). Free zones agreed with C:
--   PC:    top strip x 410 .. canvasW - 252, y 8..48 (toasts start at y 50).
--   Phone: top strip x 384 .. canvasW - 8, y 8..56.
-- Pieces:
--   * Status strip: "Hall 2/3" / "Open the chest" / "Run over", and the time left or the return countdown. While the
--     Warden fights, the left half shows its name, health bar and thin Posture bar instead (attributes Health /
--     MaxHealth / Posture); the name gives way to "Exposed 3.2" (seconds left) while ExposedUntil is in the future.
--   * Leave button right of the strip (tap twice to confirm).
--   * Banner for the Dungeon notifications (hall cleared, phase 2, wipe, cleared, time warnings), centre-upper.
-- Reads PartyController.Dungeon (DungeonState) and DungeonEvent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Dungeons = require(Data:WaitForChild("Dungeons"))
local Monsters = require(Data:WaitForChild("Monsters"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local PostureBar = require(script.Parent:WaitForChild("PostureBar"))

local LAYOUT = {
	Pc = { Left = 410, Right = 252, Top = 8, Height = 40, LeaveW = 90, StageSize = Theme.TextSize.Large },
	Touch = { Left = 384, Right = 8, Top = 8, Height = 48, LeaveW = 80, StageSize = Theme.TextSize.Number },
}
local GAP = 6
local BANNER_TIME = 3.5
local CONFIRM_TIME = 3
local LEAVING_RESET = 35 -- a bit past the server's 30 s return watchdog (TravelService), which then allows a new try
local BOSS_SCAN_INTERVAL = 1
local UPDATE_INTERVAL = 0.2

local DungeonHud = {}
DungeonHud.__index = DungeonHud

local function formatSeconds(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

function DungeonHud.new(slot: Frame, registry, opts: { [string]: any }?)
	local self = setmetatable({}, DungeonHud)
	self.Controller = registry.PartyController
	if not self.Controller or self.Controller.Mode ~= "Dungeon" then
		return self -- Greenhaven: nothing to show
	end
	self.Layout = if opts and opts.Touch then LAYOUT.Touch else LAYOUT.Pc
	self.Card = opts and opts.Card -- BossCard: banners wait for the intro card
	self.Boss = nil :: Model?
	self.NextBossScan = 0
	self.ConfirmUntil = 0
	self.BannerToken = 0
	self:_build(slot)

	self.Controller.DungeonChanged:Connect(function()
		self:_update()
	end)
	self.Controller.DungeonEvent:Connect(function(_event, text)
		self:_banner(text)
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= UPDATE_INTERVAL then
			acc = 0
			self:_update()
		end
	end)
	self:_update()
	return self
end

function DungeonHud:_build(slot: Frame)
	local layout = self.Layout
	local strip = Theme.panel({
		Name = "DungeonStrip",
		Position = UDim2.fromOffset(layout.Left, layout.Top),
		Size = UDim2.new(1, -(layout.Left + layout.Right + layout.LeaveW + GAP), 0, layout.Height),
		Parent = slot,
	})
	self.Stage = Theme.label({
		Name = "Stage",
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(0.62, -10, 1, 0),
		Font = Theme.Font.Title,
		TextSize = layout.StageSize,
		TextColor3 = Theme.Color.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = strip,
	})
	self.Timer = Theme.label({
		Name = "Timer",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 0),
		Size = UDim2.new(0.38, -6, 1, 0),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Number,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = strip,
	})

	-- Boss: name on top, bar under it, in the strip's left part (replaces Stage while the Warden fights).
	local boss = Theme.create("Frame", {
		Name = "Boss",
		Position = UDim2.fromOffset(10, 3),
		Size = UDim2.new(0.62, -10, 1, -6),
		BackgroundTransparency = 1,
		Visible = false,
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
	self.BossFrame = boss

	local leave = Theme.button({
		Name = "LeaveDungeon",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -layout.Right, 0, layout.Top),
		Size = UDim2.fromOffset(layout.LeaveW, layout.Height),
		Text = "Leave",
		TextColor3 = Theme.Color.Danger,
		Parent = slot,
	})
	leave.Activated:Connect(function()
		self:_leave()
	end)
	self.Leave = leave

	local banner = Theme.label({
		Name = "DungeonBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.new(0.8, 0, 0, 44),
		Font = Theme.Font.Title,
		TextSize = Theme.TextSize.Huge,
		TextColor3 = Theme.Color.Gold,
		TextScaled = false,
		TextWrapped = true,
		TextTransparency = 1,
		Parent = slot,
	})
	self.BannerStroke = Theme.textStroke(banner, 1, 2)
	self.Banner = banner
end

function DungeonHud:_bossId(): string?
	local run = self.Controller.Dungeon
	local def = run and (Dungeons :: any)[run.DungeonId]
	return if def then def.Boss.MonsterId else nil
end

function DungeonHud:_findBoss(): Model?
	local boss = self.Boss
	if boss and boss.Parent ~= nil then
		return boss
	end
	self.Boss = nil
	if os.clock() < self.NextBossScan then
		return nil
	end
	self.NextBossScan = os.clock() + BOSS_SCAN_INTERVAL
	local id = self:_bossId()
	local runtime = workspace:FindFirstChild("Runtime")
	local folder = runtime and runtime:FindFirstChild("Monsters")
	if not id or not folder then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("MonsterId") == id then
			self.Boss = model
			return model
		end
	end
	return nil
end

function DungeonHud:_update()
	local run = self.Controller.Dungeon
	local serverNow = workspace:GetServerTimeNow()
	local phase = if run then run.Phase else "Waiting"
	if phase == "Hall" and run then
		self.Stage.Text = ("Hall %d/%d"):format(tonumber(run.Hall) or 1, tonumber(run.Halls) or 3)
	elseif phase == "Boss" then
		self.Stage.Text = "The Warden"
	elseif phase == "Cleared" and run then
		self.Stage.Text = if run.ChestOpen then "Cleared" else "Open the chest"
	elseif phase == "Failed" then
		self.Stage.Text = "Run over"
	else
		self.Stage.Text = "Gathering..."
	end
	if run and typeof(run.ReturnAt) == "number" then
		self.Timer.Text = "Back in " .. formatSeconds(run.ReturnAt - serverNow)
		self.Timer.TextColor3 = Theme.Color.TextDim
	elseif run and typeof(run.EndsAt) == "number" then
		local left = run.EndsAt - serverNow
		self.Timer.Text = formatSeconds(left)
		self.Timer.TextColor3 = if left <= 60 then Theme.Color.Danger else Theme.Color.Text
	else
		self.Timer.Text = ""
	end

	local boss = if phase == "Boss" then self:_findBoss() else nil
	local showBoss = false
	if boss then
		local health = boss:GetAttribute("Health")
		local maxHealth = boss:GetAttribute("MaxHealth")
		if typeof(health) == "number" and typeof(maxHealth) == "number" and maxHealth > 0 then
			local def = (Monsters :: any)[boss:GetAttribute("MonsterId")]
			local name = if def then def.Name else "Boss"
			self.Posture.Frame.Visible = PostureBar.has(boss)
			local open = self.Posture:Update(boss)
			self.BossName.Text = if open > 0 then ("Exposed %.1f"):format(open) else name
			self.BossName.TextColor3 = if open > 0
				then Color3.fromRGB(255, 226, 140)
				elseif boss:GetAttribute("Enraged") == true then Theme.Color.Danger
				else Theme.Color.Gold
			self.BossBar:Set(health, maxHealth)
			showBoss = true
		end
	end
	self.BossFrame.Visible = showBoss
	self.Stage.Visible = not showBoss

	if self.ConfirmUntil > 0 and os.clock() > self.ConfirmUntil then
		self.ConfirmUntil = 0
		self.Leave.Text = "Leave"
	end
	-- Still here long after pressing Leave: the teleport did not go through, so the button works again.
	if self.LeavingUntil and os.clock() > self.LeavingUntil then
		self.LeavingUntil = nil
		self.Leave.Text = "Leave"
	end
end

function DungeonHud:_leave()
	if self.LeavingUntil then
		return -- already leaving
	end
	if self.ConfirmUntil > 0 and os.clock() <= self.ConfirmUntil then
		self.ConfirmUntil = 0
		self.Leave.Text = "Leaving..."
		self.LeavingUntil = os.clock() + LEAVING_RESET
		self.Controller:LeaveDungeon()
		return
	end
	self.ConfirmUntil = os.clock() + CONFIRM_TIME
	self.Leave.Text = "Sure?"
end

function DungeonHud:_banner(text: string)
	if text == "" then
		return
	end
	local wait = if self.Card then self.Card:BusyFor() else 0
	if wait > 0 then
		task.delay(wait + 0.05, function()
			self:_banner(text)
		end)
		return
	end
	self.BannerToken += 1
	local token = self.BannerToken
	local banner = self.Banner
	banner.Text = text
	banner.TextTransparency = 1
	self.BannerStroke.Transparency = 1
	Theme.tween(banner, 0.25, { TextTransparency = 0 })
	Theme.tween(self.BannerStroke, 0.25, { Transparency = 0.3 })
	task.delay(BANNER_TIME, function()
		if self.BannerToken == token then
			Theme.tween(banner, 0.6, { TextTransparency = 1 })
			Theme.tween(self.BannerStroke, 0.6, { Transparency = 1 })
		end
	end)
end

return DungeonHud
