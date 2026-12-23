-- Active-synergy badge next to the skills (Plan 1.0, GDD 4.6): a small square with two letters and one edge in each
-- school's colour. Hidden while no synergy is active. Not a button: the choice is made in the Mastery panel.
-- Duelist cue: while the guaranteed crit is ready (player attribute DuelistUntil, server time) the badge lights up,
-- says CRIT and drains a bar until the crit is used or runs out; "Crit ready" also pops over our own head, since that
-- is where the player is looking. A second parry while it is ready only refills the bar.
-- SynergyBadge.new(registry, opts { Parent, Size, Position, AnchorPoint? }).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data")
local Skills = require(Data:WaitForChild("Skills")) :: any
local Theme = require(script.Parent:WaitForChild("Theme"))
local CombatVfx = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("CombatVfx"))

local player = Players.LocalPlayer

local READY = Color3.fromRGB(255, 226, 140)
local LETTERS = { ArcaneArcher = "AA" } -- else the first two letters of the name

local SynergyBadge = {}
SynergyBadge.__index = SynergyBadge

-- True when both schools of the synergy are at its Mastery (the server checks again).
function SynergyBadge.isUnlocked(state: any, def: any): boolean
	for _, school in def.Schools do
		if state:GetMasteryLevel(school) < (def.Mastery or 10) then
			return false
		end
	end
	return true
end

-- The active synergy's id and data; nil when none is chosen or it is not unlocked (the server ignores it then too).
function SynergyBadge.active(state: any): (string?, any)
	local id = state:Get("Synergy")
	local def = if typeof(id) == "string" and Skills.Synergies then Skills.Synergies[id] else nil
	if def and SynergyBadge.isUnlocked(state, def) then
		return id, def
	end
	return nil, nil
end

function SynergyBadge.new(registry: any, opts: { [string]: any })
	local self = setmetatable({}, SynergyBadge)
	self.State = registry.StateController
	self.Effects = registry.EffectsController
	self._ready = false
	self._token = 0

	local size = opts.Size
	local frame = Theme.create("Frame", {
		Name = "Synergy",
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		Position = opts.Position,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Visible = false,
		Parent = opts.Parent,
	})
	self.Frame = frame
	self.Stroke = Theme.stroke(frame, Theme.Color.GoldDim, 0.2, 1)
	self.Scale = Theme.create("UIScale", { Parent = frame })
	self.Edges = {}
	for side = 0, 1 do
		table.insert(
			self.Edges,
			Theme.create("Frame", {
				Name = "School" .. (side + 1),
				AnchorPoint = Vector2.new(side, 0),
				Position = UDim2.fromScale(side, 0),
				Size = UDim2.new(0, 4, 1, 0),
				BorderSizePixel = 0,
				Parent = frame,
			})
		)
	end
	self.Label = Theme.label({
		Name = "Letters",
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -8, 1, -4),
		Font = Theme.Font.Bold,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.Gold,
		Parent = frame,
	})
	self.Drain = Theme.create("Frame", {
		Name = "Ready",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = READY,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 2,
		Parent = frame,
	})

	self.State.Changed:Connect(function(key)
		if key == "*" or key == "Synergy" or key == "Mastery" then
			self:_refresh()
		end
	end)
	player:GetAttributeChangedSignal("DuelistUntil"):Connect(function()
		self:_updateReady()
	end)
	self:_refresh()
	self:_updateReady()
	return self
end

function SynergyBadge:_refresh()
	local id, def = SynergyBadge.active(self.State)
	self.Frame.Visible = id ~= nil
	if not id then
		return
	end
	self._letters = LETTERS[id] or string.sub(def.Name, 1, 2)
	for index, edge in self.Edges do
		edge.BackgroundColor3 = CombatVfx.SchoolColor[def.Schools[index]] or Theme.Color.GoldDim
	end
	if not self._ready then
		self.Label.Text = self._letters
	end
end

function SynergyBadge:_updateReady()
	local untilTime = player:GetAttribute("DuelistUntil")
	local left = if typeof(untilTime) == "number" then untilTime - workspace:GetServerTimeNow() else 0
	local ready = left > 0
	self._token += 1
	if self._drainTween then
		self._drainTween:Cancel()
		self._drainTween = nil
	end
	self.Drain.Visible = ready
	if ready then
		self.Drain.Size = UDim2.new(1, 0, 0, 4)
		self._drainTween = Theme.tween(self.Drain, left, { Size = UDim2.new(0, 0, 0, 4) }, Enum.EasingStyle.Linear)
		local token = self._token
		task.delay(left + 0.05, function()
			if self._token == token then
				self:_updateReady() -- ran out unused
			end
		end)
	end
	if ready == self._ready then
		return
	end
	self._ready = ready
	self.Label.Text = if ready then "CRIT" else (self._letters or "")
	self.Label.TextSize = if ready then Theme.TextSize.Tiny else Theme.TextSize.Caption
	self.Label.TextColor3 = if ready then READY else Theme.Color.Gold
	self.Stroke.Color = if ready then READY else Theme.Color.GoldDim
	self.Stroke.Transparency = if ready then 0 else 0.2
	self.Stroke.Thickness = if ready then 2.5 else 1
	if not ready then
		return
	end
	self.Scale.Scale = 1.35
	Theme.tween(self.Scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if self.Effects and head and head:IsA("BasePart") then
		self.Effects:Popup(head.Position + Vector3.new(0, 1.5, 0), "Crit ready", {
			Color = READY,
			Size = 22,
			Pop = true,
			Rise = 1.5,
			Duration = 1.1,
		})
	end
end

return SynergyBadge
