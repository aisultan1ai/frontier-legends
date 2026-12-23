--!strict
-- First person (local and cosmetic only).
-- Roblox's camera TransparencyController sets LocalTransparencyModifier on every BasePart of the character when the
-- camera zooms in, so the welded weapon models (CharacterService, attribute PlaceholderWeapon) vanished with the body.
-- Every frame, right after the camera module, this keeps the weapons and the arms and hands holding them visible.
-- Head, torso, legs and accessories stay hidden as Roblox does.
-- Without a hold animation the hands hang below the view, so in first person the 3D weapon models (the ones with the
-- WeaponKind / WeaponHand / WeaponAnchor / WeaponPivot attributes) are moved locally to the bottom of the screen: their
-- welds are disabled and the parts anchored on this client only, then put back on the hand when the camera zooms out.
-- The server and other players keep seeing the weapons welded to the hands. Placeholder-part weapons (missing assets)
-- only get the visibility fix. While blocking (CombatController:IsBlocking) the shield eases up to the centre of the
-- view. Poses use the CONTRACTS convention frame (WeaponPivot); CharacterService already corrects assets that break it.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local RENDER_STEP_NAME = "FrontierFirstPerson"
-- The PlayerModule's "cameraRenderUpdate" (camera + TransparencyController) runs at Camera; this runs right after it.
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 1
-- Camera-to-focus distance under which the TransparencyController starts fading the character.
local FADE_DISTANCE = 2
-- Under this the camera is in first person (Roblox's minimum zoom is 0.5).
local FIRST_PERSON_DISTANCE = 1
local VIEWMODEL_ENABLED = true
local SHOW_ARMS = true
local BLOCK_BLEND_SPEED = 12 -- per second: how fast the shield eases into and out of the block pose

local PLACEHOLDER_ATTRIBUTE = "PlaceholderWeapon"
local LEGACY_MODEL_NAMES: { [string]: boolean } = { PlaceholderSword = true, PlaceholderShield = true }
-- R15 upper arms stay hidden like their armour (below): they sit beside the camera and fill the screen's lower
-- corners (Play test 2026-12-23).
local ARM_PARTS: { [string]: boolean } = {
	RightLowerArm = true,
	RightHand = true,
	LeftLowerArm = true,
	LeftHand = true,
	["Right Arm"] = true, -- R6
	["Left Arm"] = true,
}
-- Armour and Look pieces stay visible only on these (bracers, gauntlets, wrist wraps): pauldrons and sleeves on the
-- upper arms sit right beside the camera and would cover the screen (Play test 2026-12-23, Heavy pauldrons).
local FOREARM_PARTS: { [string]: boolean } = {
	RightLowerArm = true,
	RightHand = true,
	LeftLowerArm = true,
	LeftHand = true,
}

-- Camera-space frame for a weapon pivot: origin `position`, +Y along `tip`, +Z toward `wide` (asset convention:
-- +Y = toward the tip, +Z = wide axis / bow string side / shield back).
local function pivotFrame(position: Vector3, tip: Vector3, wide: Vector3): CFrame
	local y = tip.Unit
	local z = (wide - y * wide:Dot(y)).Unit
	return CFrame.fromMatrix(position, y:Cross(z), y, z)
end

-- First-person poses in camera space (+X right, +Y up, -Z forward), by WeaponKind and WeaponHand.
-- Blades and the staff show their flat side to the camera; the bow its string side, turned a little to show the curve;
-- the shield its back, front facing forward and slightly out.
local POSES: { [string]: { [string]: CFrame } } = {
	Sword = {
		Right = pivotFrame(Vector3.new(1.0, -1.3, -2.3), Vector3.new(-0.12, 1, -0.6), Vector3.new(1, 0, 0)),
	},
	Daggers = {
		Right = pivotFrame(Vector3.new(0.9, -1.1, -2.0), Vector3.new(-0.15, 1, -0.9), Vector3.new(1, 0, 0)),
		Left = pivotFrame(Vector3.new(-0.9, -1.1, -2.0), Vector3.new(0.15, 1, -0.9), Vector3.new(1, 0, 0)),
	},
	Staff = {
		Right = pivotFrame(Vector3.new(1.15, -1.7, -2.5), Vector3.new(-0.08, 1, -0.2), Vector3.new(1, 0, 0)),
	},
	Bow = {
		Left = pivotFrame(Vector3.new(-1.1, -0.6, -2.7), Vector3.new(0.3, 1, 0), Vector3.new(0.6, 0, 1)),
	},
	Shield = {
		Left = pivotFrame(Vector3.new(-1.5, -1.45, -2.4), Vector3.new(0.15, 1, 0), Vector3.new(0.35, 0, 1)),
	},
}
-- Shield raised while blocking: in front, a little left of centre, front facing straight ahead.
local BLOCK_POSES: { [string]: { [string]: CFrame } } = {
	Shield = {
		Left = pivotFrame(Vector3.new(-0.35, -1.05, -2.2), Vector3.new(0.05, 1, 0), Vector3.new(0, 0, 1)),
	},
}

-- A weapon model moved to the first-person view: its parts, their frames in the weapon pivot's space, and the welds
-- disabled locally while it is shown there.
type Held = {
	Anchor: BasePart,
	Pivot: CFrame, -- asset pivot in the anchor's space (attribute WeaponPivot)
	Pose: CFrame, -- asset pivot in camera space
	BlockPose: CFrame?, -- asset pivot in camera space while blocking (shield only)
	Parts: { BasePart },
	Offsets: { CFrame },
	Welds: { WeldConstraint },
}

local FirstPersonController = {}

local character: Model? = nil
local connections: { RBXScriptConnection } = {}
local dirty = true
local visibleParts: { BasePart } = {} -- weapon parts and arms kept visible when zoomed in
local viewModels: { Model } = {} -- 3D weapon models that can be moved to the first-person view
local held: { [Model]: Held } = {}
local combat: any = nil -- CombatController (IsBlocking)
local blockBlend = 0 -- 0 = rest pose, 1 = block pose

local function isWeaponModel(child: Instance): boolean
	return child:IsA("Model")
		and (child:GetAttribute(PLACEHOLDER_ATTRIBUTE) == true or LEGACY_MODEL_NAMES[child.Name] == true)
end

local function rebuildCache(model: Model)
	table.clear(visibleParts)
	table.clear(viewModels)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			if SHOW_ARMS and ARM_PARTS[child.Name] then
				table.insert(visibleParts, child)
			end
		elseif isWeaponModel(child) then
			for _, descendant in child:GetDescendants() do
				if descendant:IsA("BasePart") then
					table.insert(visibleParts, descendant)
				end
			end
			if typeof(child:GetAttribute("WeaponPivot")) == "CFrame" then
				table.insert(viewModels, child :: Model)
			end
		elseif
			SHOW_ARMS
			and child:IsA("Model")
			and (child:GetAttribute("ArmorPiece") ~= nil or child:GetAttribute("LookPiece") ~= nil)
		then
			-- Armour and outfit pieces on the forearms and hands stay visible with the arms; the rest stays hidden.
			for _, descendant in child:GetDescendants() do
				if descendant:IsA("BasePart") and FOREARM_PARTS[descendant:GetAttribute("ArmorBodyPart") or ""] then
					table.insert(visibleParts, descendant)
				end
			end
		end
	end
	dirty = false
end

-- Detaches `model` from the hand (locally) for the first-person view. Returns nil if it has no pose or is not fully
-- replicated yet (a part without its weld), so the next frame tries again.
local function detach(model: Model, owner: Model): Held?
	local kind = model:GetAttribute("WeaponKind")
	local hand = model:GetAttribute("WeaponHand")
	local anchorName = model:GetAttribute("WeaponAnchor")
	local pivot = model:GetAttribute("WeaponPivot")
	if type(kind) ~= "string" or type(hand) ~= "string" or type(anchorName) ~= "string" then
		return nil
	end
	if typeof(pivot) ~= "CFrame" then
		return nil
	end
	local poses = POSES[kind]
	local pose = if poses then poses[hand] else nil
	local blockPoses = BLOCK_POSES[kind]
	local blockPose = if blockPoses then blockPoses[hand] else nil
	local anchor = owner:FindFirstChild(anchorName)
	if not pose or not anchor or not anchor:IsA("BasePart") then
		return nil
	end

	local pivotWorld = anchor.CFrame * pivot
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local welds: { WeldConstraint } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local weld: WeldConstraint? = nil
			for _, child in descendant:GetChildren() do
				if child:IsA("WeldConstraint") and child.Enabled and (child.Part0 == anchor or child.Part1 == anchor) then
					weld = child
					break
				end
			end
			if not weld then
				return nil
			end
			table.insert(parts, descendant)
			table.insert(offsets, pivotWorld:ToObjectSpace(descendant.CFrame))
			table.insert(welds, weld)
		end
	end
	if #parts == 0 then
		return nil
	end
	-- Welds off first: anchoring a part still welded to the hand would anchor the whole character.
	for i, part in parts do
		welds[i].Enabled = false
		part.Anchored = true
	end
	return {
		Anchor = anchor,
		Pivot = pivot :: CFrame,
		Pose = pose,
		BlockPose = blockPose,
		Parts = parts,
		Offsets = offsets,
		Welds = welds,
	}
end

-- Puts a detached model back on its hand and re-enables the welds (WeldConstraint welds at the current offset, so
-- the part is placed first).
local function reattach(entry: Held)
	local anchor = entry.Anchor
	local canWeld = anchor.Parent ~= nil
	local pivotWorld = anchor.CFrame * entry.Pivot
	for i, part in entry.Parts do
		if part.Parent then
			part.Anchored = false
			if canWeld then
				part.CFrame = pivotWorld * entry.Offsets[i]
				entry.Welds[i].Enabled = true
			end
		end
	end
end

local function releaseAll()
	for model, entry in held do
		if model.Parent then
			reattach(entry)
		end
	end
	table.clear(held)
end

local function update(dt: number)
	local model = character
	local camera = workspace.CurrentCamera
	if not model or not model.Parent or not camera then
		releaseAll()
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local ours = humanoid ~= nil and humanoid.Health > 0 and camera.CameraSubject == humanoid
	local distance = (camera.CFrame.Position - camera.Focus.Position).Magnitude
	if dirty then
		rebuildCache(model)
	end

	if ours and distance < FADE_DISTANCE then
		for _, part in visibleParts do
			part.LocalTransparencyModifier = 0
		end
	end

	if not (VIEWMODEL_ENABLED and ours and distance < FIRST_PERSON_DISTANCE) then
		if next(held) then
			releaseAll()
		end
		return
	end

	-- Drop entries whose model was removed (weapon rebuild on swap, equip, upgrade).
	for heldModel in held do
		if heldModel.Parent ~= model then
			held[heldModel] = nil
		end
	end
	for _, weapon in viewModels do
		if not held[weapon] and weapon.Parent == model then
			local entry = detach(weapon, model)
			if entry then
				held[weapon] = entry
			end
		end
	end
	local blocking = combat ~= nil and combat.IsBlocking ~= nil and combat:IsBlocking() == true
	local step = math.min(dt * BLOCK_BLEND_SPEED, 1)
	blockBlend += ((if blocking then 1 else 0) - blockBlend) * step
	local cameraCFrame = camera.CFrame
	for _, entry in held do
		local blockPose = entry.BlockPose
		local pose = if blockPose and blockBlend > 0.001 then entry.Pose:Lerp(blockPose, blockBlend) else entry.Pose
		local pivotWorld = cameraCFrame * pose
		for i, part in entry.Parts do
			part.CFrame = pivotWorld * entry.Offsets[i]
		end
	end
end

local function unbindCharacter()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	releaseAll()
	table.clear(visibleParts)
	table.clear(viewModels)
	character = nil
end

local function bindCharacter(model: Model)
	unbindCharacter()
	character = model
	dirty = true
	local function markDirty()
		dirty = true
	end
	table.insert(connections, model.DescendantAdded:Connect(markDirty))
	table.insert(connections, model.DescendantRemoving:Connect(markDirty))
	local humanoid = model:FindFirstChildOfClass("Humanoid") or model:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") and character == model then
		table.insert(connections, humanoid.Died:Connect(releaseAll))
	end
end

function FirstPersonController:Init(registry)
	combat = registry.CombatController
end

function FirstPersonController:Start()
	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(model)
		if character == model then
			unbindCharacter()
		end
	end)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	RunService:BindToRenderStep(RENDER_STEP_NAME, RENDER_PRIORITY, update)
end

return FirstPersonController
