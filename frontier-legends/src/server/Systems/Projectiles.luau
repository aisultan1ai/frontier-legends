--!strict
-- Server-simulated projectiles (GDD 16.1; CONTRACTS.md "Systems/Projectiles").
-- Each active projectile moves on Heartbeat with Spherecast steps against the world and the monsters.
-- Player shots never hit player characters; monster shots (TargetPlayers) hit players only. Clients only draw: the owner draws its own shot at once, everyone else
-- gets Effect("Projectile"); Effect("ProjectileEnd") goes to everyone nearby so all copies stop at the real impact.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Net = require(Shared:WaitForChild("Net"))

local EFFECT_RADIUS = 160 -- studs; projectiles fly far, so a little more than melee effects
local MAX_CASTS_PER_STEP = 6 -- recasts per frame after pierced monsters or non-collidable world parts

export type Spec = {
	Owner: Player?,
	Origin: Vector3,
	Direction: Vector3, -- unit
	Speed: number, -- studs per second
	Range: number, -- studs
	Radius: number, -- hit sphere radius
	Pierce: number?, -- extra monsters after the first (math.huge = all on the line); default 0
	Kind: string, -- display key for the client
	Explode: number?, -- radius shown by the client in ProjectileEnd (the damage is the caller's job)
	OnHit: ((model: Model, position: Vector3) -> ())?,
	OnEnd: ((position: Vector3, reason: string) -> ())?, -- reason: "Hit" | "World" | "Range" | "Lifetime"
	-- Player-target mode (monster projectiles): hits player characters instead of monsters and ends on the first.
	-- Exclude = instances the cast ignores (e.g. workspace.Runtime with all monsters). Monsters are never hit.
	TargetPlayers: boolean?,
	OnHitPlayer: ((player: Player, position: Vector3) -> ())?,
	Exclude: { Instance }?,
}

type Active = {
	Id: number,
	Spec: Spec,
	Position: Vector3,
	Traveled: number,
	Started: number,
	Hits: number,
	Ignore: { Instance }, -- monsters already hit and non-collidable parts passed through
	HitModels: { [Model]: boolean },
}

local Projectiles = {}

local getMonster: ((Instance) -> Model?)? = nil
local active: { Active } = {}
local nextId = 0
local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
local connection: RBXScriptConnection? = nil

local function fireNear(kind: string, payload: { [string]: any }, position: Vector3, except: Player?)
	for _, player in Players:GetPlayers() do
		if player ~= except then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= EFFECT_RADIUS then
				Net.fire("Effect", player, kind, payload)
			end
		end
	end
end

local function finish(p: Active, position: Vector3, reason: string)
	local spec = p.Spec
	local ownerId = if spec.Owner then spec.Owner.UserId else 0
	fireNear("ProjectileEnd", {
		Id = p.Id,
		Owner = ownerId,
		Position = position,
		Kind = spec.Kind,
		Explode = spec.Explode,
	}, position, nil)
	if spec.OnEnd then
		local ok, err = pcall(spec.OnEnd, position, reason)
		if not ok then
			warn("[Projectiles] OnEnd error: " .. tostring(err))
		end
	end
end

local function playerFromPart(instance: Instance): Player?
	local current: Instance? = instance.Parent
	while current and current ~= workspace do
		if current:IsA("Model") then
			local player = Players:GetPlayerFromCharacter(current)
			if player then
				return player
			end
		end
		current = current.Parent
	end
	return nil
end

-- After a pierce hit the shot continues level (Y = 0), so it can still reach the next short monster in line.
local function flatten(p: Active)
	local d = p.Spec.Direction
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude > 1e-3 then
		p.Spec.Direction = flat.Unit
	end
end

-- Moves one projectile by `dt`. Returns true while it is still flying.
local function step(p: Active, dt: number, characters: { Instance }, now: number): boolean
	local spec = p.Spec
	if now - p.Started > Balance.Projectile.MaxLifetime then
		finish(p, p.Position, "Lifetime")
		return false
	end
	local remaining = math.min(spec.Speed * dt, spec.Range - p.Traveled)
	if remaining <= 0 then
		finish(p, p.Position, "Range")
		return false
	end

	local pierce = spec.Pierce or 0
	local targetPlayers = spec.TargetPlayers == true
	local baseIgnore: { Instance } = if targetPlayers then (spec.Exclude or {}) else characters

	-- Point-blank: Spherecast ignores parts that already overlap the start sphere, so check them once.
	if p.Traveled == 0 and getMonster and not targetPlayers then
		overlapParams.FilterDescendantsInstances = characters
		for _, part in workspace:GetPartBoundsInRadius(p.Position, spec.Radius, overlapParams) do
			local model = getMonster(part)
			if model and not p.HitModels[model] then
				p.HitModels[model] = true
				table.insert(p.Ignore, model)
				p.Hits += 1
				if spec.OnHit then
					local ok, err = pcall(spec.OnHit, model, p.Position)
					if not ok then
						warn("[Projectiles] OnHit error: " .. tostring(err))
					end
				end
				if p.Hits > pierce then
					finish(p, p.Position, "Hit")
					return false
				end
				flatten(p)
			end
		end
	end

	for _ = 1, MAX_CASTS_PER_STEP do
		local list = table.clone(baseIgnore)
		for _, instance in p.Ignore do
			table.insert(list, instance)
		end
		castParams.FilterDescendantsInstances = list
		local result = workspace:Spherecast(p.Position, spec.Radius, spec.Direction * remaining, castParams)
		if not result then
			break
		end
		local hitPosition = p.Position + spec.Direction * result.Distance
		local moved = result.Distance
		local hitPlayer = if targetPlayers then playerFromPart(result.Instance) else nil
		local model = if getMonster then getMonster(result.Instance) else nil
		if hitPlayer then
			if spec.OnHitPlayer then
				local ok, err = pcall(spec.OnHitPlayer, hitPlayer, result.Position)
				if not ok then
					warn("[Projectiles] OnHitPlayer error: " .. tostring(err))
				end
			end
			finish(p, hitPosition, "Hit")
			return false
		elseif model and targetPlayers then
			-- Monster shots fly through other monsters.
			table.insert(p.Ignore, model)
			p.Position = hitPosition
			p.Traveled += moved
			remaining -= moved
		elseif model then
			p.Position = hitPosition
			p.Traveled += moved
			remaining -= moved
			table.insert(p.Ignore, model)
			if not p.HitModels[model] then
				p.HitModels[model] = true
				p.Hits += 1
				if spec.OnHit then
					local ok, err = pcall(spec.OnHit, model, result.Position)
					if not ok then
						warn("[Projectiles] OnHit error: " .. tostring(err))
					end
				end
				if p.Hits > pierce then
					finish(p, hitPosition, "Hit")
					return false
				end
				flatten(p)
			end
		elseif not result.Instance.CanCollide and result.Instance ~= workspace.Terrain then
			-- Markers, zones and decorations without collision: pass through.
			table.insert(p.Ignore, result.Instance)
			p.Position = hitPosition
			p.Traveled += moved
			remaining -= moved
		else
			finish(p, hitPosition, "World")
			return false
		end
		if remaining <= 0 then
			break
		end
	end

	if remaining > 0 then
		p.Position += spec.Direction * remaining
		p.Traveled += remaining
	end
	if p.Traveled >= spec.Range - 1e-3 then
		finish(p, p.Position, "Range")
		return false
	end
	return true
end

local function onHeartbeat(dt: number)
	if #active == 0 then
		return
	end
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	local now = os.clock()
	local i = 1
	while i <= #active do
		local p = active[i]
		local ok, alive = pcall(step, p, dt, characters, now)
		if not ok then
			warn("[Projectiles] step error: " .. tostring(alive))
			alive = false
		end
		if alive then
			i += 1
		else
			-- swap-remove
			active[i] = active[#active]
			active[#active] = nil
		end
	end
end

-- `lookup(instance) -> Model?` finds the monster an instance belongs to (MonsterService:GetMonster).
function Projectiles.Configure(lookup: (Instance) -> Model?)
	getMonster = lookup
	if not connection then
		connection = RunService.Heartbeat:Connect(onHeartbeat)
	end
end

-- Launches a projectile and returns its id.
function Projectiles.Fire(spec: Spec): number
	nextId += 1
	local direction = spec.Direction
	if direction.Magnitude < 1e-3 then
		direction = Vector3.new(0, 0, -1)
	end
	spec.Direction = direction.Unit
	local p: Active = {
		Id = nextId,
		Spec = spec,
		Position = spec.Origin,
		Traveled = 0,
		Started = os.clock(),
		Hits = 0,
		Ignore = {},
		HitModels = {},
	}
	table.insert(active, p)
	fireNear("Projectile", {
		Id = p.Id,
		Owner = if spec.Owner then spec.Owner.UserId else 0,
		Kind = spec.Kind,
		Origin = spec.Origin,
		Direction = spec.Direction,
		Speed = spec.Speed,
		Range = spec.Range,
	}, spec.Origin, spec.Owner)
	return p.Id
end

return Projectiles
