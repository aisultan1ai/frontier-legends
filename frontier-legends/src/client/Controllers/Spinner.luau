-- Spinner (C): slow, local-only rotation for scenery such as windmill sails. Client-side, so it costs the server
-- nothing and never replicates.
--
-- Contract (G / H tag the parts):
--   * Tag `Spin` on an anchored BasePart or a Model (the Model turns about its pivot, so put the pivot on the hub).
--   * Attribute `Axis` (optional): "X" | "Y" | "Z" (an axis of the part's / pivot's own frame) or a Vector3 in that
--     frame. Default "Z", the usual hub axis of a sail mesh facing forward.
--   * Attribute `RPM` (optional): turns per minute, negative to turn the other way. Default 4 (slow).
--   * Attribute `SpinRange` (optional): studs from the camera it keeps turning within. Default SPIN_RANGE (600); a
--     landmark seen from far off (a windmill across the Meadow) can take about 1000.
-- It runs within its range of the camera, every frame on High and Med; on Low it stops where it is (no snap). A part
-- streamed out and back in starts again from where the server has it.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

local TAG = "Spin"
local SPIN_RANGE = 600 -- studs from the camera, unless the instance sets SpinRange
local RANGE_CHECK = 0.5 -- seconds between distance checks
local DEFAULT_RPM = 4
local AXES = { X = Vector3.xAxis, Y = Vector3.yAxis, Z = Vector3.zAxis }

local Spinner = {}

local spinners: { [Instance]: any } = {}
local started = false

local function axisOf(inst: Instance): Vector3
	local value = inst:GetAttribute("Axis")
	if typeof(value) == "string" and AXES[string.upper(value)] then
		return AXES[string.upper(value)]
	elseif typeof(value) == "Vector3" and value.Magnitude > 0.001 then
		return value.Unit
	end
	return Vector3.zAxis
end

local function rpmOf(inst: Instance): number
	local value = inst:GetAttribute("RPM")
	return if typeof(value) == "number" then value else DEFAULT_RPM
end

local function rangeOf(inst: Instance): number
	local value = inst:GetAttribute("SpinRange")
	return if typeof(value) == "number" and value > 0 then value else SPIN_RANGE
end

local function frameOf(inst: Instance): CFrame?
	if inst:IsA("BasePart") then
		return inst.CFrame
	elseif inst:IsA("Model") then
		return inst:GetPivot()
	end
	return nil
end

local function add(inst: Instance)
	if spinners[inst] or not inst:IsDescendantOf(workspace) then
		return
	end
	local base = frameOf(inst)
	if not base then
		return
	end
	local item = {
		Inst = inst,
		Base = base,
		Axis = axisOf(inst),
		Speed = rpmOf(inst) * 2 * math.pi / 60, -- radians per second
		Angle = 0,
		Range = rangeOf(inst),
		Active = false,
		Connections = {},
	}
	-- Re-read the attributes if G / H change them while the game runs (handy for tuning in Play).
	table.insert(
		item.Connections,
		inst:GetAttributeChangedSignal("RPM"):Connect(function()
			item.Speed = rpmOf(inst) * 2 * math.pi / 60
		end)
	)
	table.insert(
		item.Connections,
		inst:GetAttributeChangedSignal("Axis"):Connect(function()
			item.Axis = axisOf(inst)
		end)
	)
	table.insert(
		item.Connections,
		inst:GetAttributeChangedSignal("SpinRange"):Connect(function()
			item.Range = rangeOf(inst)
		end)
	)
	spinners[inst] = item
end

local function remove(inst: Instance)
	local item = spinners[inst]
	if item then
		for _, connection in item.Connections do
			connection:Disconnect()
		end
		spinners[inst] = nil
	end
end

local function checkRange()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for inst, item in spinners do
		if not inst.Parent then
			remove(inst)
		else
			item.Active = (item.Base.Position - eye).Magnitude <= item.Range
		end
	end
end

function Spinner.Start()
	if started then
		return
	end
	started = true
	for _, inst in CollectionService:GetTagged(TAG) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)

	local sinceCheck = RANGE_CHECK
	RunService.Heartbeat:Connect(function(dt: number)
		sinceCheck += dt
		if sinceCheck >= RANGE_CHECK then
			sinceCheck = 0
			checkRange()
		end
		if VfxQuality.tier() == "Low" then
			return
		end
		local parts, frames = {}, {}
		for inst, item in spinners do
			if item.Active and item.Speed ~= 0 then
				item.Angle = (item.Angle + item.Speed * dt) % (2 * math.pi)
				local frame = item.Base * CFrame.fromAxisAngle(item.Axis, item.Angle)
				if inst:IsA("BasePart") then
					table.insert(parts, inst)
					table.insert(frames, frame)
				else
					(inst :: Model):PivotTo(frame)
				end
			end
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return Spinner
