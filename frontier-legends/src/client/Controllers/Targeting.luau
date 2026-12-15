-- Target lock and monster queries for the client (GDD 5.1). Not a controller: CombatController requires it.
-- Lock: the nearest living monster on screen within Balance.Targeting.LockRange. Locking again cycles to the next
-- nearest one; after the last, the lock clears. The lock drops when the monster dies, leaves the world or gets
-- more than LockRange * DROP_FACTOR away. Target lock is client-only in this slice (the server only sees aimDir).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

local TAG = "Monster"
local DROP_FACTOR = 1.25
local SCREEN_MARGIN = 0.05 -- share of the viewport kept as a margin for "in view"

local Targeting = {}

Targeting.Changed = Signal.new() -- (model: Model?)

local locked: Model? = nil

local function lockRange(): number
	local targeting = (Balance :: any).Targeting
	return if targeting and targeting.LockRange then targeting.LockRange else 60
end

-- Monster root part (HumanoidRootPart, else PrimaryPart).
function Targeting.rootOf(model: Instance?): BasePart?
	if not model or not model:IsA("Model") then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return model.PrimaryPart
end

function Targeting.isAlive(model: Instance?): boolean
	if not model or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return false
	end
	if not CollectionService:HasTag(model, TAG) then
		return false
	end
	local health = model:GetAttribute("Health")
	if typeof(health) == "number" and health <= 0 then
		return false
	end
	return Targeting.rootOf(model) ~= nil
end

-- Point to aim at on a monster.
function Targeting.aimPoint(model: Model): Vector3?
	local root = Targeting.rootOf(model)
	return if root then root.Position else nil
end

-- Living monsters as an array.
function Targeting.monsters(): { Model }
	local list = {}
	for _, inst in CollectionService:GetTagged(TAG) do
		if Targeting.isAlive(inst) then
			table.insert(list, inst :: Model)
		end
	end
	return list
end

local function onScreen(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return true
	end
	local point, visible = camera:WorldToViewportPoint(position)
	if not visible or point.Z <= 0 then
		return false
	end
	local size = camera.ViewportSize
	local mx, my = size.X * SCREEN_MARGIN, size.Y * SCREEN_MARGIN
	return point.X >= mx and point.X <= size.X - mx and point.Y >= my and point.Y <= size.Y - my
end

-- Monsters on screen within LockRange of `origin`, nearest first.
function Targeting.candidates(origin: Vector3): { Model }
	local range = lockRange()
	local entries = {}
	for _, model in Targeting.monsters() do
		local point = Targeting.aimPoint(model)
		if point then
			local distance = (point - origin).Magnitude
			if distance <= range and onScreen(point) then
				table.insert(entries, { Model = model, Distance = distance })
			end
		end
	end
	table.sort(entries, function(a, b)
		return a.Distance < b.Distance
	end)
	local list = {}
	for _, entry in entries do
		table.insert(list, entry.Model)
	end
	return list
end

-- Nearest living monster within `range` whose horizontal direction is within `cosLimit` of `direction`
-- (horizontal unit vector). Returns the model and its horizontal direction.
function Targeting.nearestInCone(origin: Vector3, direction: Vector3, range: number, cosLimit: number): (Model?, Vector3?)
	local best: Model? = nil
	local bestDirection: Vector3? = nil
	local bestDistance = range
	for _, model in Targeting.monsters() do
		local point = Targeting.aimPoint(model)
		if point then
			local offset = point - origin
			local horizontal = Vector3.new(offset.X, 0, offset.Z)
			local distance = horizontal.Magnitude
			if distance > 0.05 and distance <= bestDistance then
				local unit = horizontal.Unit
				if unit:Dot(direction) >= cosLimit then
					best = model
					bestDirection = unit
					bestDistance = distance
				end
			end
		end
	end
	return best, bestDirection
end

local function set(model: Model?)
	if locked == model then
		return
	end
	locked = model
	Targeting.Changed:Fire(model)
end

-- The locked monster, or nil. Drops a lock that is no longer valid (needs the player's position).
function Targeting.get(origin: Vector3?): Model?
	local model = locked
	if not model then
		return nil
	end
	if not Targeting.isAlive(model) then
		set(nil)
		return nil
	end
	if origin then
		local point = Targeting.aimPoint(model)
		if not point or (point - origin).Magnitude > lockRange() * DROP_FACTOR then
			set(nil)
			return nil
		end
	end
	return model
end

function Targeting.clear()
	set(nil)
end

-- Locks the nearest candidate if nothing is locked. Returns the locked monster.
function Targeting.acquire(origin: Vector3): Model?
	local current = Targeting.get(origin)
	if current then
		return current
	end
	local list = Targeting.candidates(origin)
	set(list[1])
	return list[1]
end

-- Tab / R3 / Target button: lock the nearest, then cycle by distance, then clear.
function Targeting.cycle(origin: Vector3): Model?
	local current = Targeting.get(origin)
	local list = Targeting.candidates(origin)
	if not current then
		set(list[1])
		return list[1]
	end
	local index = table.find(list, current)
	local nextModel = if index then list[index + 1] else list[1]
	if nextModel == current then
		nextModel = nil
	end
	set(nextModel)
	return nextModel
end

return Targeting
