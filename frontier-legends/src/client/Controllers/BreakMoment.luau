-- The open window over a monster (Plan 1.0, Posture): a big "BREAK" that pops in, then a draining bar with the seconds
-- left and the damage bonus, so everyone sees when to hit and for how long.
--   * Effect("PostureBreak") starts it (EffectsController also plays the flash, sound and shake). That remote is
--     unreliable, so the reliable model attribute ExposedUntil is the backup: if no Break effect comes with it, the
--     same countdown shows as "EXPOSED". A boss's own Exposed window (no Break) shows that way too.
--   * It ends with the window, or as soon as the monster dies, resets or streams out.
-- Placed just under the nameplate, over the monster itself: above the plate it ran into the zone pill on short screens
-- (phones). On tall bosses, whose head is off screen up close, at the middle of the body.
-- BreakMoment.Start(); BreakMoment.Break(payload).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PostureBar = require(UI:WaitForChild("PostureBar"))

local TAG = "Monster"
local WIDTH, HEIGHT = 190, 58
local BAR_W = 130
local MAX_DISTANCE = 140
local TALL = 9 -- studs: taller bodies carry it at the middle
local EFFECT_WAIT = 0.2 -- seconds the attribute waits for its Break effect
local TEXT_INTERVAL = 0.1

local BreakMoment = {}

type Window = { Gui: BillboardGui, Detail: TextLabel, Until: number, Suffix: string, IsBreak: boolean }
local windows: { [Model]: Window } = {}
local connections: { [Instance]: RBXScriptConnection } = {}
local started = false

local function close(model: Model)
	local window = windows[model]
	if window then
		windows[model] = nil
		window.Gui:Destroy()
	end
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	return if root and root:IsA("BasePart") then root else nil
end

local function show(model: Model, untilTime: number, total: number, bonus: number?, isBreak: boolean)
	local root = rootOf(model)
	local left = untilTime - workspace:GetServerTimeNow()
	if not root or left <= 0 then
		return
	end
	close(model)
	local tall = root.Size.Y > TALL
	local gui = Theme.create("BillboardGui", {
		Name = "BreakWindow",
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		-- The nameplate's own anchor, dropped by about one height so the two never overlap.
		ExtentsOffsetWorldSpace = Vector3.new(0, if tall then 0 else 1, 0),
		StudsOffsetWorldSpace = Vector3.new(0, if tall then 2 else 1.2, 0),
		SizeOffset = Vector2.new(0, if tall then 0 else -1.05),
		MaxDistance = MAX_DISTANCE,
		LightInfluence = 0,
		AlwaysOnTop = true,
		ResetOnSpawn = false,
		Adornee = root,
	})
	local title = Theme.title({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, 32),
		Text = if isBreak then "BREAK" else "EXPOSED",
		TextColor3 = Color3.fromRGB(255, 226, 140),
		TextSize = if isBreak then 46 else 28,
		Parent = gui,
	})
	Theme.textStroke(title, 0.05, 2)
	Theme.tween(title, 0.18, { TextSize = if isBreak then 34 else 26 }, Enum.EasingStyle.Back)
	local bar = Theme.bar({
		Parent = gui,
		Name = "Left",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 34),
		Size = UDim2.fromOffset(BAR_W, 7),
		Color = Color3.fromRGB(255, 226, 140),
		ShowText = false,
	})
	bar.Fill.Size = UDim2.fromScale(math.clamp(left / math.max(total, 0.1), 0, 1), 1)
	Theme.tween(bar.Fill, left, { Size = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Linear)
	local detail = Theme.label({
		Name = "Detail",
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 0, 16),
		Font = Theme.Font.Bold,
		TextSize = 14,
		TextColor3 = Theme.Color.Text,
		Text = "",
		Parent = gui,
	})
	Theme.textStroke(detail, 0.1, 2)
	gui.Parent = root -- goes with the monster (pooling, stream-out)
	windows[model] = {
		Gui = gui,
		Detail = detail,
		Until = untilTime,
		Suffix = if bonus and bonus > 0 then string.format("   +%d%% damage", math.floor(bonus * 100 + 0.5)) else "",
		IsBreak = isBreak,
	}
end

-- Effect("PostureBreak") payload.
function BreakMoment.Break(payload: { [string]: any })
	local model = payload.Target
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model.Parent then
		return
	end
	local duration = if typeof(payload.Duration) == "number" then math.clamp(payload.Duration, 0.5, 20) else 4
	local open = PostureBar.openFor(model) -- the server's own end time when the attribute is already here
	local untilTime = workspace:GetServerTimeNow() + (if open > 0 then open else duration)
	show(model, untilTime, duration, if typeof(payload.Bonus) == "number" then payload.Bonus else nil, true)
end

local function onExposed(model: Model)
	local untilTime = model:GetAttribute("ExposedUntil")
	if typeof(untilTime) ~= "number" or PostureBar.openFor(model) <= 0 then
		close(model) -- cleared: it died, reset or recovered
		return
	end
	task.delay(EFFECT_WAIT, function()
		local window = windows[model]
		if window and math.abs(window.Until - untilTime) < 0.5 then
			return -- the Break effect is already showing this window
		end
		if model.Parent and model:GetAttribute("ExposedUntil") == untilTime then
			local left = PostureBar.openFor(model)
			show(model, untilTime, left, nil, false)
		end
	end)
end

local function watch(inst: Instance)
	if not inst:IsA("Model") or connections[inst] then
		return
	end
	connections[inst] = inst:GetAttributeChangedSignal("ExposedUntil"):Connect(function()
		onExposed(inst)
	end)
	if inst:GetAttribute("ExposedUntil") ~= nil then
		onExposed(inst)
	end
end

local function unwatch(inst: Instance)
	local connection = connections[inst]
	if connection then
		connection:Disconnect()
		connections[inst] = nil
	end
	close(inst :: Model)
end

function BreakMoment.Start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(TAG):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unwatch)
	for _, inst in CollectionService:GetTagged(TAG) do
		watch(inst)
	end
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < TEXT_INTERVAL or next(windows) == nil then
			return
		end
		elapsed = 0
		local now = workspace:GetServerTimeNow()
		for model, window in windows do
			local left = window.Until - now
			if left <= 0 or not model.Parent or model:GetAttribute("Health") == 0 then
				close(model)
			else
				window.Detail.Text = string.format("%.1f s%s", left, window.Suffix)
			end
		end
	end)
end

return BreakMoment
