-- Thin Posture bar for elites and bosses (Plan 1.0): under the HP bar on the nameplate and in the boss strips.
-- Reads the monster's attributes: Posture (fill 0..1, nil when empty) and ExposedUntil (server time).
--   * Normally it fills in pale gold and turns bright from HOT up ("about to break").
--   * While the monster is exposed (a Posture Break, or a boss's own Exposed window) it becomes the countdown: full
--     and bright, draining to empty exactly as the window closes. Posture can't fill during that time anyway.
-- PostureBar.new(opts { Parent, Name?, Position, Size, AnchorPoint? }); bar:Update(model) -> seconds the window has
-- left (0 when closed). Call it a few times a second; the drain itself is one tween, so it stays smooth.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Balance = require(Data:WaitForChild("Balance")) :: any
local Monsters = require(Data:WaitForChild("Monsters")) :: any
local Theme = require(script.Parent:WaitForChild("Theme"))

local FILL = Color3.fromRGB(204, 186, 140)
local HOT_FILL = Color3.fromRGB(255, 206, 96)
local OPEN_FILL = Color3.fromRGB(255, 232, 160)
local HOT = 0.75

local PostureBar = {}
PostureBar.__index = PostureBar

-- True for monsters that have the bar (the server's rule: elites and bosses, unless the data opts out).
function PostureBar.has(model: Instance): boolean
	if Balance.Posture == nil then
		return false
	end
	local id = model:GetAttribute("MonsterId")
	local def = if typeof(id) == "string" then Monsters[id] else nil
	if def and def.Posture == false then
		return false
	end
	return model:GetAttribute("Boss") == true
		or model:GetAttribute("Elite") == true
		or (def ~= nil and (def.Boss == true or def.Elite == true))
end

-- Seconds left in the monster's Exposed window, 0 when it is closed.
function PostureBar.openFor(model: Instance): number
	local untilTime = model:GetAttribute("ExposedUntil")
	return if typeof(untilTime) == "number" then math.max(0, untilTime - workspace:GetServerTimeNow()) else 0
end

function PostureBar.new(opts: { [string]: any })
	local self = setmetatable({}, PostureBar)
	local bar = Theme.bar({
		Parent = opts.Parent,
		Name = opts.Name or "Posture",
		AnchorPoint = opts.AnchorPoint,
		Position = opts.Position,
		Size = opts.Size,
		Color = FILL,
		ShowText = false,
	})
	self.Frame = bar.Frame
	self.Fill = bar.Fill
	self.Fill.Size = UDim2.fromScale(0, 1)
	self._model = nil :: Instance?
	self._ratio = 0
	self._until = 0 -- the ExposedUntil being counted down, 0 = none
	self._tween = nil :: Tween?
	return self
end

function PostureBar:_slide(time: number, ratio: number, style: Enum.EasingStyle?)
	if self._tween then
		self._tween:Cancel()
	end
	self._tween = Theme.tween(self.Fill, time, { Size = UDim2.fromScale(ratio, 1) }, style)
end

function PostureBar:Update(model: Instance): number
	local left = PostureBar.openFor(model)
	if model ~= self._model then
		-- Another monster (the strips follow whichever boss is up): start clean.
		self._model = model
		self._until = 0
		self._ratio = -1
	end
	if left > 0 then
		local untilTime = model:GetAttribute("ExposedUntil") :: number
		if math.abs(untilTime - self._until) > 0.05 then
			self._until = untilTime
			self.Fill.BackgroundColor3 = OPEN_FILL
			-- Joined late (streamed in mid-window): start from the share that is left of a normal Break.
			local total = math.max(left, tonumber(Balance.Posture and Balance.Posture.BreakTime) or left)
			if self._tween then
				self._tween:Cancel()
			end
			self.Fill.Size = UDim2.fromScale(left / total, 1)
			self:_slide(left, 0, Enum.EasingStyle.Linear)
		end
		return left
	end
	if self._until ~= 0 then
		self._until = 0
		self._ratio = -1
	end
	local value = model:GetAttribute("Posture")
	local ratio = if typeof(value) == "number" then math.clamp(value, 0, 1) else 0
	if ratio ~= self._ratio then
		self._ratio = ratio
		self.Fill.BackgroundColor3 = if ratio >= HOT then HOT_FILL else FILL
		self:_slide(0.18, ratio)
	end
	return 0
end

return PostureBar
