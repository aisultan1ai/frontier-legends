-- Shows a Look (ids from Data/Looks) on a HeroStage's copy of the character, before anything is sent to the server.
-- It follows CharacterService's own rules (session A): body colours, LookTint parts, hair and outfit pieces, the face
-- decals. Shapes come, in this order, from
--   1. ReplicatedStorage.Assets.Hair / Outfits[entry.Model], if the models are ever shared with the client;
--   2. the piece the character already wears, for the look it already has;
--   3. the same block stand-ins the server builds (never on a hero body, whose own meshes carry the colours).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Looks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"):WaitForChild("Looks")) :: any

local LookPreview = {}

LookPreview.KINDS = { "Hair", "HairColor", "Face", "EyeColor", "Skin", "Outfit" }

local BODY: { [string]: { string } } = {
	Head = { "Head" },
	Torso = { "UpperTorso", "LowerTorso" },
	LeftArm = { "LeftUpperArm", "LeftLowerArm" },
	RightArm = { "RightUpperArm", "RightLowerArm" },
	LeftLeg = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" },
	RightLeg = { "RightUpperLeg", "RightLowerLeg", "RightFoot" },
}
local METAL = Color3.fromRGB(150, 154, 162)

local function bit(on: string, scale: Vector3, at: Vector3, role: string, turn: Vector3?)
	return { On = on, Scale = scale, At = at, Role = role, Turn = turn }
end

-- Copies of the server's stand-ins (CharacterService HAIR_STAND_INS / OUTFIT_STAND_INS): keep both in step until the
-- real models land.
local CAP = bit("Head", Vector3.new(1.08, 0.42, 1.1), Vector3.new(0, 0.33, 0.03), "Hair")
local HAIR = {
	Short = { CAP, bit("Head", Vector3.new(1.06, 0.5, 0.24), Vector3.new(0, 0.06, 0.45), "Hair") },
	Long = { CAP, bit("Head", Vector3.new(1.02, 1.3, 0.22), Vector3.new(0, -0.3, 0.5), "Hair") },
	Tied = { CAP, bit("Head", Vector3.new(0.36, 0.36, 0.36), Vector3.new(0, 0.32, 0.62), "Hair") },
}
local function boots(scale: Vector3)
	return bit("LeftFoot", scale, Vector3.zero, "Trim"), bit("RightFoot", scale, Vector3.zero, "Trim")
end
local BELT = bit("LowerTorso", Vector3.new(1.06, 0.9, 1.12), Vector3.zero, "Trim")
local LEFT_WRAP = bit("LeftLowerArm", Vector3.new(1.1, 0.5, 1.1), Vector3.new(0, -0.2, 0), "Trim")
local RIGHT_WRAP = bit("RightLowerArm", Vector3.new(1.1, 0.5, 1.1), Vector3.new(0, -0.2, 0), "Trim")
local COLLAR = bit("UpperTorso", Vector3.new(1.14, 0.3, 1.2), Vector3.new(0, 0.48, 0), "Accent")
local WORN = Vector3.new(1.08, 1.15, 1.06)
local SOFT = Vector3.new(1.06, 1.12, 1.04)
local OUTFIT = {
	Traveller = {
		BELT,
		bit("UpperTorso", Vector3.new(1.0, 1.15, 0.12), Vector3.new(0, -0.12, 0.56), "Accent"),
		bit("UpperTorso", Vector3.new(1.12, 0.18, 1.18), Vector3.new(0, 0.46, 0), "Accent"),
		boots(WORN),
	},
	Tabard = {
		bit("UpperTorso", Vector3.new(0.6, 1.0, 0.08), Vector3.new(0, 0, -0.56), "Accent"),
		bit("LowerTorso", Vector3.new(0.6, 2.4, 0.08), Vector3.new(0, -0.9, -0.56), "Accent"),
		BELT,
		bit("LeftUpperArm", Vector3.new(1.35, 0.35, 1.3), Vector3.new(0, 0.42, 0), "Metal"),
		boots(WORN),
	},
	Leathers = { COLLAR, BELT, LEFT_WRAP, RIGHT_WRAP, boots(SOFT) },
	Cloak = {
		bit("UpperTorso", Vector3.new(1.05, 1.1, 0.12), Vector3.new(0, -0.1, 0.56), "Accent"),
		COLLAR,
		bit("UpperTorso", Vector3.new(0.14, 1.25, 1.16), Vector3.zero, "Trim", Vector3.new(0, 0, -32)),
		LEFT_WRAP,
		RIGHT_WRAP,
		boots(WORN),
	},
	Robe = {
		bit("LowerTorso", Vector3.new(1.1, 2.6, 1.16), Vector3.new(0, -0.8, 0), "Accent"),
		bit("LowerTorso", Vector3.new(1.14, 0.9, 1.2), Vector3.zero, "Trim"),
		bit("LeftLowerArm", Vector3.new(1.16, 0.3, 1.16), Vector3.new(0, -0.32, 0), "Trim"),
		bit("RightLowerArm", Vector3.new(1.16, 0.3, 1.16), Vector3.new(0, -0.32, 0), "Trim"),
		boots(SOFT),
	},
}

function LookPreview.entry(kind: string, id: any): any
	local list = Looks[kind]
	return list[id] or list[Looks.Default[kind]]
end

-- Ids of a kind in display order.
function LookPreview.ids(kind: string): { string }
	local ids = {}
	for id in Looks[kind] do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		return (Looks[kind][a].Order or 99) < (Looks[kind][b].Order or 99)
	end)
	return ids
end

-- A full Look from whatever the profile holds: missing or unknown ids become the defaults.
function LookPreview.complete(look: any): { [string]: string }
	local result = {}
	for _, kind in LookPreview.KINDS do
		local id = if typeof(look) == "table" then look[kind] else nil
		result[kind] = if typeof(id) == "string" and Looks[kind][id] then id else Looks.Default[kind]
	end
	return result
end

local function lookModel(hero: Model, piece: string): Instance?
	for _, child in hero:GetChildren() do
		if child:GetAttribute("LookPiece") == piece then
			return child
		end
	end
	return nil
end

-- True when picking another entry of `kind` would show on this character. Faces and eyes wait for their artwork.
function LookPreview.shows(kind: string, hero: Model?): boolean
	if kind == "Face" or kind == "EyeColor" then
		for _, entry in Looks.Face do
			if (kind == "Face" and (entry.Texture or entry.FaceId)) or (kind == "EyeColor" and entry.Eyes) then
				return true
			end
		end
		if kind == "EyeColor" and hero then
			for _, part in hero:GetDescendants() do
				if part:GetAttribute("LookTint") == "Eyes" then
					return true
				end
			end
		end
		return false
	end
	return true
end

local function sharedTemplate(folderName: string, modelName: any): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild(folderName) else nil
	local model = if folder and typeof(modelName) == "string" then folder:FindFirstChild(modelName) else nil
	return if model and model:IsA("Model") then model else nil
end

local function tint(part: BasePart, color: Color3)
	part.Color = color
	local surface = part:FindFirstChildOfClass("SurfaceAppearance")
	if surface then
		pcall(function()
			(surface :: any).Color = color
		end)
	end
end

-- Builds a piece model from bits or a shared template and hangs it on the stage's hero.
local function build(stage: any, hero: Model, piece: string, bits: any, template: Model?, colorOf: (string) -> Color3)
	local model = Instance.new("Model")
	model.Name = "Look_" .. piece
	model:SetAttribute("LookPiece", piece)
	if template then
		-- The server's asset format (buildFromAsset): one Model per body part, named after it, with the size of the body
		-- it was made for in RefSize; its pivot is that part's centre.
		for _, group in template:GetChildren() do
			local body = hero:FindFirstChild(group.Name)
			local refSize = group:GetAttribute("RefSize")
			if group:IsA("Model") and body and body:IsA("BasePart") and typeof(refSize) == "Vector3" then
				local ratio = body.Size / refSize
				local pivot = group:GetPivot()
				for _, source in group:GetDescendants() do
					if source:IsA("BasePart") then
						local offset = pivot:ToObjectSpace(source.CFrame)
						local part = source:Clone()
						part.Size = source.Size * ratio
						if piece == "Hair" and part:IsA("MeshPart") and part:GetAttribute("KeepTexture") ~= true then
							part.TextureID = ""
						end
						part.Parent = model
						stage:Attach(part, body, CFrame.new(offset.Position * ratio) * offset.Rotation)
					end
				end
			end
		end
	else
		for _, b in bits do
			local body = hero:FindFirstChild(b.On)
			if body and body:IsA("BasePart") then
				local part = Instance.new("Part")
				part.Name = b.On .. "_" .. b.Role
				part.Size = body.Size * b.Scale
				part.Color = colorOf(b.Role)
				part.Material = if b.Role == "Metal"
					then Enum.Material.Metal
					elseif piece == "Hair" then Enum.Material.SmoothPlastic
					else Enum.Material.Fabric
				part.CanCollide = false
				part.Parent = model
				local turn = b.Turn or Vector3.zero
				local angles = CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
				stage:Attach(part, body, CFrame.new(body.Size * b.At) * angles)
			end
		end
	end
	model.Parent = hero
end

local function applyFace(hero: Model, look: { [string]: string })
	local head = hero:FindFirstChild("Head")
	local entry = LookPreview.entry("Face", look.Face)
	if not head or typeof(entry.Texture) ~= "string" then
		return
	end
	for _, name in { "face", "LookFace", "LookEyes" } do
		local old = head:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local function decal(name: string, texture: string, zIndex: number, color: Color3?)
		local d = Instance.new("Decal")
		d.Name = name
		d.Face = Enum.NormalId.Front
		d.Texture = texture
		d.ZIndex = zIndex
		d.Color3 = color or Color3.new(1, 1, 1)
		d.Parent = head
	end
	decal("LookFace", entry.Texture, 1)
	if typeof(entry.Eyes) == "string" then
		decal("LookEyes", entry.Eyes, 2, LookPreview.entry("EyeColor", look.EyeColor).Color)
	end
end

-- Puts `look` on the stage's hero. worn = the look the character really has (its pieces are kept as they are).
function LookPreview.apply(stage: any, look: { [string]: string }, worn: { [string]: string })
	local hero: Model? = stage.Hero
	if not hero then
		return
	end
	local outfit = LookPreview.entry("Outfit", look.Outfit)
	local skin = LookPreview.entry("Skin", look.Skin).Color
	local hairColor = LookPreview.entry("HairColor", look.HairColor).Color
	local isHero = hero:GetAttribute("FrontierHero") ~= nil

	for _, piece in { "Hair", "Outfit" } do
		local entry = LookPreview.entry(piece, look[piece])
		local template = sharedTemplate(if piece == "Hair" then "Hair" else "Outfits", entry.Model)
		local bits = if piece == "Hair" then HAIR[entry.StandIn] or HAIR.Short else OUTFIT[entry.StandIn]
		local shown = hero:GetAttribute("Preview" .. piece)
		local old = lookModel(hero, piece)
		-- The worn piece is a model only the server has: keep it. Everything else is rebuilt once, because the worn copy
		-- leaves out what the armour covered.
		local keep = shown == nil and old ~= nil and entry.Model ~= nil and not template and look[piece] == worn[piece]
		if shown ~= look[piece] and not keep and (template or (bits and not isHero)) then
			if old then
				stage:Detach(old)
				old:Destroy()
			end
			build(stage, hero, piece, bits, template, function(role: string): Color3
				if role == "Hair" then
					return hairColor
				elseif role == "Metal" then
					return METAL
				end
				return outfit[role] or outfit.Trim
			end)
			hero:SetAttribute("Preview" .. piece, look[piece])
		end
	end

	local colors = {
		Head = skin,
		Torso = outfit.Torso or skin,
		LeftArm = outfit.Arms or skin,
		RightArm = outfit.Arms or skin,
		LeftLeg = outfit.Legs or skin,
		RightLeg = outfit.Legs or skin,
	}
	local bodyColors = hero:FindFirstChildOfClass("BodyColors")
	for field, color in colors do
		if bodyColors then
			(bodyColors :: any)[field .. "Color3"] = color
		end
		for _, name in BODY[field] do
			local part = hero:FindFirstChild(name)
			if part and part:IsA("BasePart") and part:GetAttribute("LookTint") == nil then
				tint(part, color)
			end
		end
	end
	for _, name in { "LeftHand", "RightHand" } do
		local hand = hero:FindFirstChild(name)
		if hand and hand:IsA("BasePart") and hand:GetAttribute("LookTint") == nil then
			tint(hand, skin)
		end
	end
	local palette = {
		Skin = skin,
		Hair = hairColor,
		Eyes = LookPreview.entry("EyeColor", look.EyeColor).Color,
		Torso = colors.Torso,
		Arms = colors.LeftArm,
		Legs = colors.LeftLeg,
		Trim = outfit.Trim or colors.Torso,
		Accent = outfit.Accent or colors.Torso,
	}
	for _, part in hero:GetDescendants() do
		if part:IsA("BasePart") then
			local role = part:GetAttribute("LookTint")
			if typeof(role) == "string" and palette[role] then
				tint(part, palette[role])
			elseif part:FindFirstAncestor("Look_Hair") and part:GetAttribute("KeepColor") ~= true then
				tint(part, hairColor)
			end
		end
	end
	applyFace(hero, look)
end

return LookPreview
