-- Projectile visuals (placeholder neon), simulated locally on RenderStepped. Not a controller:
-- EffectsController requires it.
-- Your own shots are spawned at once by CombatController (no Id); other players' shots come from
-- Effect("Projectile") with the server Id. Effect("ProjectileEnd") stops the matching copy at the real impact:
-- by Id for other players, and for your own shots the live (or just ended) one of the same Kind nearest the impact.
-- World geometry stops a copy early (no impact flash then; the server's end draws it).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Balance"))

local MATCH_DISTANCE = 30 -- studs between a local copy and the server impact for them to match
local RECENT_TIME = 1 -- seconds an ended copy can still be matched
local PARAMS_REFRESH = 0.5

local ProjectileVisuals = {}

export type Style = {
	Ball: boolean?,
	Size: Vector3,
	Color: Color3,
	Wedge: boolean?, -- a wedge with its sharp edge forward
	Solid: boolean?, -- plain material instead of Neon (dark bodies)
	Trail: number?, -- trail width (studs)
	TrailTime: number?, -- seconds the trail lasts (default 0.18)
	Glow: Color3?, -- colour of the trail, the light and the impact flash (default Color)
	Fire: boolean?, -- ember particles
	Light: number?, -- PointLight range
	Flicker: boolean?,
}

local STYLES: { [string]: Style } = {
	Arrow = { Size = Vector3.new(0.12, 0.12, 2.2), Color = Color3.fromRGB(226, 220, 200), Trail = 0.12 },
	ChargedArrow = { Size = Vector3.new(0.18, 0.18, 2.8), Color = Color3.fromRGB(236, 204, 120), Trail = 0.3, Light = 8 },
	MarkArrow = { Size = Vector3.new(0.14, 0.14, 2.4), Color = Color3.fromRGB(205, 72, 84), Trail = 0.2, Light = 6 },
	FireArrow = { Size = Vector3.new(0.16, 0.16, 2.4), Color = Color3.fromRGB(255, 140, 60), Trail = 0.25, Fire = true, Light = 8 },
	Bolt = { Ball = true, Size = Vector3.one * 0.8, Color = Color3.fromRGB(140, 160, 255), Trail = 0.5, Light = 6 },
	Sphere = { Ball = true, Size = Vector3.one * 1.8, Color = Color3.fromRGB(160, 130, 255), Trail = 1.1, Light = 12 },
	Fireball = { Ball = true, Size = Vector3.one * 1.4, Color = Color3.fromRGB(255, 120, 40), Trail = 0.9, Fire = true, Light = 12 },
	IceSpear = { Size = Vector3.new(0.3, 0.3, 2.8), Color = Color3.fromRGB(165, 225, 255), Trail = 0.3, Light = 6 },
	Lightning = { Ball = true, Size = Vector3.one * 0.9, Color = Color3.fromRGB(196, 222, 255), Trail = 0.4, Light = 10, Flicker = true },
	-- Monster projectiles
	Web = { Ball = true, Size = Vector3.one * 1.1, Color = Color3.fromRGB(214, 214, 205), Trail = 0.5 },
	-- Thorn Spit (blight thornling): a dark, sharp thorn; the short sickly-green trail and faint light keep it readable
	-- in the dark forest.
	Thorn = {
		Wedge = true,
		Solid = true,
		Size = Vector3.new(0.34, 0.5, 2.4),
		Color = Color3.fromRGB(44, 34, 32),
		Glow = Color3.fromRGB(158, 200, 62),
		Trail = 0.34,
		TrailTime = 0.09,
		Light = 6,
	},
	-- Bramble Snare (Rootborn): a thick green thorn with a leafy trail; the roots at the target are OriginFx.
	Bramble = {
		Wedge = true,
		Solid = true,
		Size = Vector3.new(0.42, 0.6, 2.6),
		Color = Color3.fromRGB(58, 74, 44),
		Glow = Color3.fromRGB(104, 190, 116),
		Trail = 0.45,
		TrailTime = 0.2,
		Light = 7,
	},
}
local DEFAULT_STYLE: Style = STYLES.Arrow

type Record = {
	Id: number?,
	Local: boolean,
	Kind: string,
	Part: BasePart,
	Position: Vector3,
	Direction: Vector3,
	Speed: number,
	Range: number,
	Traveled: number,
	Started: number,
	EndedAt: number?,
}

local live: { Record } = {}
local recent: { Record } = {}
local byId: { [number]: Record } = {}
local folder: Folder? = nil
local cachedParams: RaycastParams? = nil
local paramsAt = 0

local function getFolder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local existing = workspace:FindFirstChild("ClientEffects")
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "ClientEffects"
	created.Parent = workspace
	folder = created
	return created
end

function ProjectileVisuals.style(kind: string?): Style
	return if kind and STYLES[kind] then STYLES[kind] else DEFAULT_STYLE
end

-- World geometry only: characters, monsters and local effects are left out.
local function worldParams(): RaycastParams
	local now = os.clock()
	local params = cachedParams
	if params and now - paramsAt < PARAMS_REFRESH then
		return params
	end
	local exclude: { Instance } = { getFolder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	for _, monster in CollectionService:GetTagged("Monster") do
		table.insert(exclude, monster)
	end
	local created = RaycastParams.new()
	created.FilterType = Enum.RaycastFilterType.Exclude
	created.FilterDescendantsInstances = exclude
	created.IgnoreWater = true
	cachedParams = created
	paramsAt = now
	return created
end

local function makeBody(kind: string): BasePart
	local style = ProjectileVisuals.style(kind)
	local glow = style.Glow or style.Color
	local part: BasePart = if style.Wedge then Instance.new("WedgePart") else Instance.new("Part")
	part.Name = "Projectile_" .. kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = if style.Solid then Enum.Material.SmoothPlastic else Enum.Material.Neon
	part.Color = style.Color
	part.Size = style.Size
	if style.Ball and part:IsA("Part") then
		part.Shape = Enum.PartType.Ball
	end
	if style.Trail then
		local half = style.Trail / 2
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, half, 0)
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -half, 0)
		a1.Parent = part
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = style.TrailTime or 0.18
		trail.LightEmission = 0.6
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(glow)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
		trail.Parent = part
	end
	if style.Fire then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Rate = 45
		emitter.Lifetime = NumberRange.new(0.2, 0.4)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.8
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90), Color3.fromRGB(200, 60, 20))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		emitter.Parent = part
	end
	if style.Light then
		local light = Instance.new("PointLight")
		light.Color = glow
		light.Range = style.Light
		light.Brightness = 1.2
		light.Parent = part
	end
	return part
end

local function orient(position: Vector3, direction: Vector3): CFrame
	return CFrame.lookAt(position, position + direction)
end

-- Starts a copy. `id` is nil for your own shots; `remote` marks other players' and monsters' shots (whose Id may
-- also be missing, e.g. a monster web).
function ProjectileVisuals.spawn(
	kind: string,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	id: number?,
	remote: boolean?
)
	if direction.Magnitude < 1e-3 or speed <= 0 then
		return
	end
	local unit = direction.Unit
	local part = makeBody(kind)
	part.CFrame = orient(origin, unit)
	part.Parent = getFolder()
	local record: Record = {
		Id = id,
		Local = id == nil and remote ~= true,
		Kind = kind,
		Part = part,
		Position = origin,
		Direction = unit,
		Speed = speed,
		Range = range,
		Traveled = 0,
		Started = os.clock(),
	}
	table.insert(live, record)
	if id then
		byId[id] = record
	end
end

-- Removes a copy; its trail fades out on its own.
local function stop(record: Record, position: Vector3?)
	if record.EndedAt then
		return
	end
	record.EndedAt = os.clock()
	local index = table.find(live, record)
	if index then
		table.remove(live, index)
	end
	table.insert(recent, record)
	local part = record.Part
	if position then
		part.CFrame = orient(position, record.Direction)
	end
	part.Transparency = 1
	for _, child in part:GetDescendants() do
		if child:IsA("ParticleEmitter") or child:IsA("PointLight") then
			child.Enabled = false
		end
	end
	Debris:AddItem(part, 0.4)
end

-- Server impact. Returns true if a copy was found that had not ended yet (so the caller draws the impact),
-- false if the matching copy had already stopped at a wall or none matched (caller still draws it).
function ProjectileVisuals.finish(id: any, isOwn: boolean, kind: string?, position: Vector3): boolean
	local record: Record? = nil
	if isOwn then
		local bestDistance = MATCH_DISTANCE
		for _, list in { live, recent } do
			for _, candidate in list do
				if candidate.Local and candidate.Kind == kind then
					local distance = (candidate.Part.Position - position).Magnitude
					if distance < bestDistance then
						record = candidate
						bestDistance = distance
					end
				end
			end
			if record then
				break
			end
		end
	elseif typeof(id) == "number" then
		record = byId[id]
	end
	if not record and not isOwn then
		-- No Id (or an unknown one): the nearest remote copy of the same Kind.
		local bestDistance = MATCH_DISTANCE
		for _, candidate in live do
			if not candidate.Local and candidate.Kind == kind then
				local distance = (candidate.Part.Position - position).Magnitude
				if distance < bestDistance then
					record = candidate
					bestDistance = distance
				end
			end
		end
	end
	if not record then
		return false
	end
	if record.Id then
		byId[record.Id] = nil
	end
	local wasLive = record.EndedAt == nil
	stop(record, position)
	-- Matched once: drop it from the recent list so it is not matched again.
	local index = table.find(recent, record)
	if index then
		table.remove(recent, index)
	end
	return wasLive
end

-- Impact flash in the projectile's colour.
function ProjectileVisuals.impact(kind: string?, position: Vector3)
	local style = ProjectileVisuals.style(kind)
	local flash = Instance.new("Part")
	flash.Name = "Impact"
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Material = Enum.Material.Neon
	flash.Shape = Enum.PartType.Ball
	flash.Color = style.Glow or style.Color
	flash.Size = Vector3.one * 0.6
	flash.Transparency = 0.2
	flash.CFrame = CFrame.new(position)
	flash.Parent = getFolder()
	local goal = { Size = Vector3.one * (if style.Ball then style.Size.X * 2.6 else 2.2), Transparency = 1 }
	TweenService:Create(flash, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(flash, 0.25)
end

local function step(dt: number)
	local now = os.clock()
	local maxLifetime = Balance.Projectile.MaxLifetime or 3
	local params = if #live > 0 then worldParams() else nil
	for i = #live, 1, -1 do
		local record = live[i]
		local part = record.Part
		if not part.Parent then
			table.remove(live, i)
			continue
		end
		local distance = math.min(record.Speed * dt, record.Range - record.Traveled)
		local result = if params and distance > 0
			then workspace:Raycast(record.Position, record.Direction * distance, params)
			else nil
		if result then
			stop(record, result.Position)
			continue
		end
		record.Position += record.Direction * distance
		record.Traveled += distance
		local cf = orient(record.Position, record.Direction)
		if ProjectileVisuals.style(record.Kind).Flicker then
			cf *= CFrame.Angles(0, 0, math.random() * math.pi * 2)
			part.Transparency = if math.random() < 0.25 then 0.5 else 0
		end
		part.CFrame = cf
		if record.Traveled >= record.Range - 1e-3 or now - record.Started > maxLifetime then
			stop(record)
		end
	end
	for i = #recent, 1, -1 do
		local record = recent[i]
		if now - (record.EndedAt or 0) > RECENT_TIME then
			table.remove(recent, i)
			if record.Id and byId[record.Id] == record then
				byId[record.Id] = nil
			end
		end
	end
end

RunService.RenderStepped:Connect(step)

return ProjectileVisuals
