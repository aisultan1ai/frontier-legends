-- Looks of the hero origins' actives (Data/Origins Active; B's note "the Origin button"). Not a controller:
-- EffectsController sets it up and calls it. Every effect takes its colour from the bloodline (OriginInfo.accent).
--   Cast(payload)            Effect "OriginCast" { Character, Id, Kind }: a ring at the feet and a few rising motes.
--   Glow(character, color, seconds)   a soft light and slow motes (Second Wind, Kindle).
--   Fade(character, seconds)          Moonveil: the character turns nearly see-through.
--   KindleHit(position)               Effect "Hit" with Kindle = true: a small fire burst.
-- Bramble Snare: a monster whose RootUntil lies ahead gets thorny roots around its feet for that long.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local OriginInfo = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("OriginInfo"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

local SOFT = "rbxasset://textures/particles/smoke_main.dds"
local FADE = 0.68
local ROOT_COLOR = Color3.fromRGB(58, 74, 44)
local MONSTER_TAG = "Monster"

local OriginFx = {}

local tools: any = nil

-- helpers: Folder() -> Instance, Feet(character) -> Vector3?, Ring(position, from, to, color, seconds, pieces)
function OriginFx.Setup(helpers: any)
	tools = helpers
end

local function rootOf(character: any): BasePart?
	if typeof(character) ~= "Instance" then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function accentOfActive(activeId: any): (Color3, string?)
	for _, id in { "hearthfolk", "stonekin", "reedfolk", "rootborn", "moonmarked", "emberblood", "starwoven" } do
		local def = OriginInfo.get(id)
		if def and def.Active and def.Active.Id == activeId then
			return OriginInfo.accent(id), id
		end
	end
	return OriginInfo.accent(nil), nil
end
OriginFx.AccentOf = accentOfActive

local function motes(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SOFT
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(0.7, 1.2)
	emitter.Speed = NumberRange.new(1.5, 3)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 0.8
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0.05) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = parent
	return emitter
end

function OriginFx.Cast(payload: { [string]: any })
	local root = rootOf(payload.Character)
	if not root or not tools then
		return
	end
	local color = accentOfActive(payload.Id)
	local feet = tools.Feet(payload.Character)
	if feet then
		tools.Ring(feet, 0.8, 4, color, 0.45, 22)
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "OriginCast"
	attachment.Position = Vector3.new(0, -1.5, 0)
	attachment.Parent = root
	motes(attachment, color, 0):Emit(VfxQuality.pick(14, 10, 6))
	Debris:AddItem(attachment, 1.4)
end

function OriginFx.Glow(character: any, color: Color3, seconds: number)
	local root = rootOf(character)
	if not root then
		return
	end
	local old = root:FindFirstChild("OriginGlow")
	if old then
		old:Destroy()
	end
	local holder = Instance.new("Attachment")
	holder.Name = "OriginGlow"
	holder.Position = Vector3.new(0, -1, 0)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 10
	light.Brightness = 0
	light.Parent = holder
	local emitter = motes(holder, color, VfxQuality.pick(14, 9, 5))
	emitter.SpreadAngle = Vector2.new(180, 60)
	holder.Parent = root
	local ease = TweenInfo.new(0.3)
	TweenService:Create(light, ease, { Brightness = 1.2 }):Play()
	task.delay(math.max(0, seconds - 0.3), function()
		emitter.Enabled = false
		if light.Parent then
			TweenService:Create(light, ease, { Brightness = 0 }):Play()
		end
	end)
	Debris:AddItem(holder, seconds + 1.3)
end

-- Kindle ends early once its hits are spent.
function OriginFx.StopGlow(character: any)
	local root = rootOf(character)
	local glow = if root then root:FindFirstChild("OriginGlow") else nil
	if glow then
		for _, child in glow:GetChildren() do
			if child:IsA("ParticleEmitter") then
				child.Enabled = false
			elseif child:IsA("PointLight") then
				TweenService:Create(child, TweenInfo.new(0.3), { Brightness = 0 }):Play()
			end
		end
	end
end

local fading: { [Instance]: number } = {} -- character -> token

function OriginFx.Fade(character: any, seconds: number)
	if not rootOf(character) then
		return
	end
	local token = (fading[character] or 0) + 1
	fading[character] = token
	local before: { [BasePart]: number } = {}
	for _, inst in character:GetDescendants() do
		if inst:IsA("BasePart") and inst.Transparency < 1 then
			before[inst] = inst.LocalTransparencyModifier
		end
	end
	local started = os.clock()
	local connection: RBXScriptConnection
	-- Every frame, after the camera script, which writes the same property on our own character.
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		local amount = FADE * math.clamp(math.min(t / 0.25, (seconds - t) / 0.35), 0, 1)
		local over = t >= seconds or fading[character] ~= token or character.Parent == nil
		for part, original in before do
			part.LocalTransparencyModifier = if over then original else math.max(original, amount)
		end
		if over then
			connection:Disconnect()
			if fading[character] == token then
				fading[character] = nil
			end
		end
	end)
end

function OriginFx.KindleHit(position: Vector3)
	local color = OriginInfo.accent("emberblood")
	local attachment = Instance.new("Attachment")
	attachment.Name = "KindleHit"
	attachment.Position = position
	attachment.Parent = workspace.Terrain
	local emitter = motes(attachment, color, 0)
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 214, 140), color)
	emitter.Speed = NumberRange.new(7, 13)
	emitter.Drag = 5
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.25, 0.5)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 0.1) })
	emitter:Emit(VfxQuality.pick(18, 12, 7))
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 9
	light.Brightness = 2
	light.Parent = attachment
	TweenService:Create(light, TweenInfo.new(0.3), { Brightness = 0 }):Play()
	Debris:AddItem(attachment, 0.8)
end

-- Bramble Snare ------------------------------------------------------------------------------------------------

local rooted: { [Instance]: Instance } = {} -- monster -> its roots

local function growRoots(model: Model, seconds: number)
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if not root or not root:IsA("BasePart") or not tools then
		return
	end
	local old = rooted[model]
	if old then
		old:Destroy()
	end
	local ok, boxFrame, boxSize = pcall(function()
		return model:GetBoundingBox()
	end)
	local radius = if ok then math.clamp(math.max(boxSize.X, boxSize.Z) * 0.45, 1.4, 6) else 2
	local groundY = if ok then boxFrame.Position.Y - boxSize.Y / 2 else root.Position.Y - 2.5
	local centre = Vector3.new(root.Position.X, groundY, root.Position.Z)
	local holder = Instance.new("Model")
	holder.Name = "BrambleRoots"
	local count = VfxQuality.pick(9, 7, 5)
	for index = 1, count do
		local angle = (index / count) * 2 * math.pi + index * 0.35
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local length = radius * (0.8 + 0.35 * ((index * 0.618) % 1))
		local base = centre + out * radius * 1.05
		-- Leaning inwards over the feet, thick end in the ground.
		local tip = centre + out * radius * 0.35 + Vector3.new(0, length, 0)
		local thorn = Instance.new("WedgePart")
		thorn.Anchored = true
		thorn.CanCollide = false
		thorn.CanQuery = false
		thorn.CanTouch = false
		thorn.CastShadow = false
		thorn.Material = Enum.Material.Wood
		thorn.Color = ROOT_COLOR
		local reach = (tip - base).Magnitude
		thorn.Size = Vector3.new(0.3, 0.42, reach)
		local goal = CFrame.lookAt((base + tip) / 2, tip)
		thorn.CFrame = goal - Vector3.new(0, length + 0.6, 0)
		thorn.Parent = holder
		TweenService
			:Create(thorn, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = goal })
			:Play()
		task.delay(math.max(0.25, seconds - 0.3), function()
			if thorn.Parent then
				TweenService:Create(thorn, TweenInfo.new(0.3), { CFrame = goal - Vector3.new(0, length + 0.6, 0) })
					:Play()
			end
		end)
	end
	holder.Parent = tools.Folder()
	rooted[model] = holder
	tools.Ring(centre + Vector3.new(0, 0.1, 0), 0.5, radius * 1.3, OriginInfo.accent("rootborn"), 0.4, 20)
	task.delay(seconds + 0.1, function()
		if rooted[model] == holder then
			rooted[model] = nil
		end
		holder:Destroy()
	end)
end

function OriginFx.Start()
	local function watch(model: Instance)
		if not model:IsA("Model") then
			return
		end
		model:GetAttributeChangedSignal("RootUntil"):Connect(function()
			local untilTime = model:GetAttribute("RootUntil")
			local left = if typeof(untilTime) == "number" then untilTime - workspace:GetServerTimeNow() else 0
			if left > 0.2 then
				growRoots(model, math.min(left, 10))
			elseif rooted[model] then
				rooted[model]:Destroy()
				rooted[model] = nil
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(MONSTER_TAG):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(MONSTER_TAG):Connect(function(model)
		if rooted[model] then
			rooted[model]:Destroy()
			rooted[model] = nil
		end
	end)
	for _, model in CollectionService:GetTagged(MONSTER_TAG) do
		watch(model)
	end
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("KindleHits"):Connect(function()
		if player:GetAttribute("KindleHits") == nil then
			OriginFx.StopGlow(player.Character)
		end
	end)
end

return OriginFx
