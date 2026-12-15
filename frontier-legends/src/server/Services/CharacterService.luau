--!strict
-- Character progression and the physical character (GDD 3, 4.5, 12, TDD 16):
-- derived stats, XP and levels, hand-spent stat points with free respec in town, spawning and respawning,
-- weapon loadout (equip, unequip, swap), consumables, Training Ground weapon racks, and placeholder weapon models
-- per school and tier. The damage stat per school is Weapons.Schools[school].Stat; GetStats returns all four.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Validate = require(Shared:WaitForChild("Util"):WaitForChild("Validate"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local SAFE_ZONE_TAG = "SafeZone"
local RACK_TAG = "WeaponRack"
local RACK_PROMPT_NAME = "WeaponRackPrompt"
local DEFAULT_SCHOOL = "Sword" -- school of the starter weapon granted on first load
local WEAPON_SLOTS = { "Primary", "Secondary" }
-- TODO(coordinator): move to Balance (e.g. Balance.EffectRadius) so every service uses the same radius.
local EFFECT_RADIUS = 150 -- studs; players this close receive the LevelUp effect
local PART_WAIT_TIMEOUT = 5 -- seconds to wait for character parts after spawning
-- Extra studs accepted beyond Balance.Interact.Distance for weapon racks, measured from the rack's surface
-- (same rule as ShopService). TODO(coordinator): Balance.Interact.CloseMargin.
local INTERACT_GRACE = 4
-- Every placeholder weapon model carries this attribute, so a rebuild removes all of them whatever the school.
local PLACEHOLDER_ATTRIBUTE = "PlaceholderWeapon"
local LEGACY_MODEL_NAMES = { "PlaceholderSword", "PlaceholderShield" } -- slice 2 models had no attribute

-- Placeholder weapon shapes (visual only, no gameplay effect).
-- Blades: +Y of the blade frame points forward out of the fist (the hand's -Z).
local SWORD = {
	GripSize = Vector3.new(0.25, 0.9, 0.25),
	GuardSize = Vector3.new(0.25, 0.2, 1.1),
	GuardOffset = 0.55, -- studs from the grip centre along the blade axis
	BladeStart = 0.65, -- where the blade begins along the blade axis
	BladeThickness = 0.1,
	BladeWidth = 0.35,
}
local DAGGER = {
	GripSize = Vector3.new(0.2, 0.6, 0.2),
	GuardSize = Vector3.new(0.2, 0.12, 0.6),
	GuardOffset = 0.35,
	BladeStart = 0.42,
	BladeThickness = 0.08,
	BladeWidth = 0.25,
}
local SHIELD = {
	PlateSize = Vector3.new(0.25, 2.4, 1.9),
	BossSize = Vector3.new(0.6, 0.6, 0.6),
	Gap = 0.05, -- studs between the arm surface and the plate
}
local BOW = {
	GripSize = Vector3.new(0.25, 0.8, 0.25),
	LimbWidth = 0.15,
	LimbDepth = 0.22,
	LimbAngle = math.rad(20), -- limbs bend back toward the archer (the hand's +Z)
	StringThickness = 0.04,
	SideGap = 0.15, -- studs outside the hand so the bow doesn't run through the arm
}
local STAFF = {
	ShaftThickness = 0.25,
	AboveHand = 0.7, -- share of the shaft above the hand
	TipEmbed = 0.6, -- share of the tip radius sunk into the shaft
	TipLightRange = 6,
	TipLightBrightness = 1,
}
-- One look per school and weapon Tier (Weapons.Items[id].Tier), so a swap or upgrade is visible.
-- Higher tiers use the last row. Unknown schools fall back to the Sword look.
local LOOKS: { [string]: { [number]: any } } = {
	Sword = {
		[0] = { -- Training Sword: dull grey blade, plain wooden shield
			BladeLength = 3.0,
			BladeColor = Color3.fromRGB(140, 140, 145),
			BladeMaterial = Enum.Material.SmoothPlastic,
			GuardColor = Color3.fromRGB(95, 90, 85),
			GripColor = Color3.fromRGB(90, 65, 45),
			PlateColor = Color3.fromRGB(110, 80, 50),
			PlateMaterial = Enum.Material.Wood,
			BossColor = Color3.fromRGB(120, 120, 125),
		},
		[1] = { -- Iron: dark metal blade, iron shield
			BladeLength = 3.4,
			BladeColor = Color3.fromRGB(85, 90, 100),
			BladeMaterial = Enum.Material.Metal,
			GuardColor = Color3.fromRGB(60, 60, 65),
			GripColor = Color3.fromRGB(55, 40, 30),
			PlateColor = Color3.fromRGB(70, 75, 82),
			PlateMaterial = Enum.Material.Metal,
			BossColor = Color3.fromRGB(45, 45, 50),
		},
		[2] = { -- Silver: bright blade, silver shield with gold trim
			BladeLength = 3.8,
			BladeColor = Color3.fromRGB(225, 230, 240),
			BladeMaterial = Enum.Material.Metal,
			GuardColor = Color3.fromRGB(205, 170, 90),
			GripColor = Color3.fromRGB(40, 30, 25),
			PlateColor = Color3.fromRGB(190, 195, 205),
			PlateMaterial = Enum.Material.Metal,
			BossColor = Color3.fromRGB(205, 170, 90),
		},
	},
	Daggers = {
		[0] = {
			BladeLength = 1.4,
			BladeColor = Color3.fromRGB(140, 140, 145),
			BladeMaterial = Enum.Material.SmoothPlastic,
			GuardColor = Color3.fromRGB(95, 90, 85),
			GripColor = Color3.fromRGB(90, 65, 45),
		},
		[1] = {
			BladeLength = 1.6,
			BladeColor = Color3.fromRGB(85, 90, 100),
			BladeMaterial = Enum.Material.Metal,
			GuardColor = Color3.fromRGB(60, 60, 65),
			GripColor = Color3.fromRGB(55, 40, 30),
		},
		[2] = {
			BladeLength = 1.8,
			BladeColor = Color3.fromRGB(225, 230, 240),
			BladeMaterial = Enum.Material.Metal,
			GuardColor = Color3.fromRGB(205, 170, 90),
			GripColor = Color3.fromRGB(40, 30, 25),
		},
	},
	Bow = {
		[0] = {
			LimbLength = 1.6,
			WoodColor = Color3.fromRGB(165, 125, 80),
			WoodMaterial = Enum.Material.Wood,
			GripColor = Color3.fromRGB(90, 65, 45),
			StringColor = Color3.fromRGB(220, 215, 200),
		},
		[1] = { -- Oak Bow
			LimbLength = 1.8,
			WoodColor = Color3.fromRGB(110, 75, 45),
			WoodMaterial = Enum.Material.Wood,
			GripColor = Color3.fromRGB(55, 40, 30),
			StringColor = Color3.fromRGB(230, 225, 210),
		},
		[2] = { -- Silkwood Bow: pale wood, gold grip, silver string
			LimbLength = 2.0,
			WoodColor = Color3.fromRGB(215, 205, 180),
			WoodMaterial = Enum.Material.Wood,
			GripColor = Color3.fromRGB(205, 170, 90),
			StringColor = Color3.fromRGB(235, 240, 250),
		},
	},
	Staff = {
		[0] = {
			Length = 5,
			ShaftColor = Color3.fromRGB(120, 90, 60),
			ShaftMaterial = Enum.Material.Wood,
			TipColor = Color3.fromRGB(150, 200, 255),
			TipSize = 0.6,
		},
		[1] = { -- Apprentice Staff
			Length = 5.5,
			ShaftColor = Color3.fromRGB(70, 50, 35),
			ShaftMaterial = Enum.Material.Wood,
			TipColor = Color3.fromRGB(80, 150, 255),
			TipSize = 0.75,
		},
		[2] = { -- Crystal Staff
			Length = 6,
			ShaftColor = Color3.fromRGB(200, 205, 215),
			ShaftMaterial = Enum.Material.Metal,
			TipColor = Color3.fromRGB(90, 230, 255),
			TipSize = 0.9,
		},
	},
}
local MAX_LOOK_TIER = 2
-- 3D weapon models (CONTRACTS "Models phase"): ServerStorage.Assets.Weapons["<School>_<n>"] and ["Shield_<n>"],
-- n = clamp(Tier, 0, MAX_ASSET_TIER). Each is a Model with one MeshPart "Mesh"; its WorldPivot is the attach point.
-- A missing asset falls back to the placeholder parts above.
local MAX_ASSET_TIER = 2
local SHIELD_ASSET = "Shield"
-- Enhanced weapons get a faint emerald light that grows with the Enhance level.
local ENHANCE_LIGHT_COLOR = Color3.fromRGB(80, 220, 150)
local ENHANCE_LIGHT_RANGE = 4
local ENHANCE_LIGHT_PER_LEVEL = 0.15

local MSG_NO_POINTS = "Not enough stat points."
local MSG_RESPEC_TOWN = "Stats can only be reset in town."
local MSG_IN_COMBAT = "You can't change weapons in combat."
local MSG_SWAPPING = "You are already switching weapons."
local MSG_NOT_OWNED = "You don't have that weapon."
local MSG_PRIMARY_REQUIRED = "Your main hand must always hold a weapon."
local MSG_NO_SECONDARY = "Equip a second weapon first."
local MSG_CANNOT_USE = "That item can't be used."
local MSG_FULL_HEALTH = "You are already at full health."
local MSG_POTION_COOLDOWN = "Healing potion ready in %d s."
local MSG_NONE_LEFT = "You have no %s left."
local MSG_RACK_ADDED = "%s added to your inventory."
local MSG_RACK_OWNED = "You already have %s."
local MSG_RACK_FAR = "Move closer to the weapon rack."
local MSG_RACK_COMBAT = "You can't take weapons in combat."
local MSG_BAG_FULL = "Your inventory is full."
local MSG_BOOST_FULL = "Your XP boost is already at its maximum."
local MSG_BOOST_ON = "XP boost active: %d min left."
local MSG_BOOST_OFF = "Your XP boost has worn off."
local BOOST_FULL_MARGIN = 60 -- seconds: an XP boost this close to Balance.XPBoost.MaxSeconds counts as full

local XP_BOOST_TICK = 1 -- seconds between XP boost drain steps

local CharacterService = {
	CharacterReady = Signal.new(), -- (player, character)
}

local PlayerDataService: any
local InventoryService: any
local CombatService: any
local WaystoneService: any

local WeaponItems: { [string]: any } = Weapons.Items :: any
local SchoolDefs: { [string]: any } = Weapons.Schools :: any
local StarterIds: { [string]: string } = Weapons.Starter :: any
local StackDefs: { [string]: any } = Items :: any
local setUp: { [Player]: boolean } = {}
local swapping: { [Player]: boolean } = {} -- a SwapWeapon is in progress
local healReadyAt: { [Player]: number } = {} -- os.clock() when the shared healing cooldown ends
local warnedAssets: { [string]: boolean } = {} -- missing weapon assets already reported

local function notify(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function isAlive(player: Player): boolean
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0
end

local function inCombat(player: Player): boolean
	return CombatService ~= nil
		and type(CombatService.IsInCombat) == "function"
		and CombatService:IsInCombat(player) == true
end

-- The profile's ActiveEffects table, created if a damaged profile lacks it.
local function activeEffects(data: any): any
	local effects = data.ActiveEffects
	if type(effects) ~= "table" then
		effects = { XPBoost = 0 }
		data.ActiveEffects = effects
	end
	if type(effects.XPBoost) ~= "number" or effects.XPBoost ~= effects.XPBoost then
		effects.XPBoost = 0
	end
	return effects
end

-- For the HUD timer: server time (workspace:GetServerTimeNow) when the XP boost ends, 0 when there is none.
local function setBoostAttribute(player: Player, seconds: number)
	player:SetAttribute("XPBoostUntil", if seconds > 0 then workspace:GetServerTimeNow() + seconds else 0)
end

local function isOwnedWeapon(player: Player, guid: any): boolean
	if type(guid) ~= "string" then
		return false
	end
	local item = InventoryService:GetItem(player, guid)
	return item ~= nil and WeaponItems[item.Id] ~= nil
end

-- Profile repair ------------------------------------------------------------------

-- Keeps Level, XP and stat points consistent with Balance (e.g. after PointsPerLevel or MaxLevel changes).
local function repairProgress(player: Player, data: any)
	local level = math.clamp(math.floor(tonumber(data.Level) or 1), 1, Balance.MaxLevel)
	if level ~= data.Level then
		data.Level = level
		PlayerDataService:Replicate(player, "Level")
	end
	local xp = math.max(math.floor(tonumber(data.XP) or 0), 0)
	if level >= Balance.MaxLevel then
		xp = 0
	end
	if xp ~= data.XP then
		data.XP = xp
		PlayerDataService:Replicate(player, "XP")
	end

	-- Every point comes from levels (Balance.Stats.PointsPerLevel), so spent + unspent must equal the level total.
	local allocated = data.Allocated
	local allocatedChanged = false
	local total = Formulas.TotalPointsForLevel(level)
	local spent = 0
	for _, stat in Balance.PrimaryStats do
		local value = allocated[stat]
		if type(value) ~= "number" or value < 0 or value % 1 ~= 0 then
			value = 0
			allocated[stat] = 0
			allocatedChanged = true
		end
		spent += value
	end
	if spent > total then
		-- More points spent than earned: refund everything (a free respec).
		for _, stat in Balance.PrimaryStats do
			allocated[stat] = 0
		end
		spent = 0
		allocatedChanged = true
	end
	if allocatedChanged then
		PlayerDataService:Replicate(player, "Allocated")
	end
	local unspent = total - spent
	if data.UnspentPoints ~= unspent then
		data.UnspentPoints = unspent
		PlayerDataService:Replicate(player, "UnspentPoints")
	end
end

-- First load: grant the Bound starter sword. Also repairs a Primary or Secondary that points at a missing item.
local function repairLoadout(player: Player, data: any)
	local loadout = data.Loadout
	local changed = false
	local secondary = loadout.Secondary
	if secondary ~= nil and (not isOwnedWeapon(player, secondary) or secondary == loadout.Primary) then
		loadout.Secondary = nil
		changed = true
	end
	if not isOwnedWeapon(player, loadout.Primary) then
		loadout.Primary = nil
		for guid, item in data.Inventory.Items do
			if type(item) == "table" and WeaponItems[item.Id] and guid ~= loadout.Secondary then
				loadout.Primary = guid
				break
			end
		end
		if loadout.Primary == nil then
			local guid = InventoryService:CreateItem(player, StarterIds[DEFAULT_SCHOOL], { Bound = true })
			if guid then
				loadout.Primary = guid
			else
				warn(("[Character] could not create the starter weapon for %s (inventory full?)"):format(player.Name))
			end
		end
		changed = true
	end
	if changed then
		PlayerDataService:Replicate(player, "Loadout")
	end
end

-- Stats on the character ----------------------------------------------------------

-- Sets Max<name> and <name> attributes. fill = true sets the value to max; otherwise the current ratio is kept.
local function setResource(player: Player, name: string, max: number, fill: boolean)
	local maxName = "Max" .. name
	local oldMax = player:GetAttribute(maxName)
	local current = player:GetAttribute(name)
	local value = max
	if not fill and type(oldMax) == "number" and oldMax > 0 and type(current) == "number" then
		value = math.clamp(current / oldMax, 0, 1) * max
	end
	player:SetAttribute(maxName, max)
	player:SetAttribute(name, value)
end

-- Applies derived stats to the Humanoid and attributes. fill = true heals to full (spawn, level-up).
local function refreshStats(player: Player, fill: boolean)
	local stats = CharacterService:GetStats(player)
	if not stats then
		return
	end
	local humanoid = getHumanoid(player)
	if humanoid and humanoid.Health > 0 then
		local ratio = 1
		if not fill and humanoid.MaxHealth > 0 then
			ratio = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
		end
		humanoid.MaxHealth = stats.MaxHealth
		humanoid.Health = stats.MaxHealth * ratio
	end
	setResource(player, "Stamina", stats.MaxStamina, fill)
	setResource(player, "Mana", stats.MaxMana, fill)
end

-- Placeholder weapons -----------------------------------------------------------

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	return part
end

local function weldTo(anchor: BasePart, part: BasePart, offset: CFrame, parent: Instance)
	part.CFrame = anchor.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = parent
end

-- Finds a body part; on spawn (`wait` = true) waits up to PART_WAIT_TIMEOUT for it.
local function findPart(character: Model, name: string, wait: boolean): BasePart?
	local found = if wait then character:WaitForChild(name, PART_WAIT_TIMEOUT) else character:FindFirstChild(name)
	if found and found:IsA("BasePart") then
		return found
	end
	return nil
end

-- School, look row, Enhance and asset index (clamped Tier) of the Primary weapon (Sword tier 0 if none).
local function primaryLook(player: Player): (string, any, number, number)
	local def, item = CharacterService:GetWeapon(player)
	local school = if def and LOOKS[def.School] then def.School else DEFAULT_SCHOOL
	local tier = math.max(math.floor(if def then tonumber(def.Tier) or 0 else 0), 0)
	local enhance = if item then tonumber(item.Enhance) or 0 else 0
	return school, LOOKS[school][math.min(tier, MAX_LOOK_TIER)], enhance, math.min(tier, MAX_ASSET_TIER)
end

-- Position of a hand's grip attachment (RightGripAttachment / LeftGripAttachment exist on R15 hands and R6 arms).
local function gripPosition(hand: BasePart, attachmentName: string): Vector3
	local grip = hand:FindFirstChild(attachmentName)
	return if grip and grip:IsA("Attachment") then grip.Position else Vector3.new(0, -hand.Size.Y / 2, 0)
end

-- `parent` is a BasePart or an Attachment.
local function addLight(parent: Instance, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
end

local function addEnhanceLight(part: BasePart, enhance: number)
	if enhance > 0 then
		addLight(part, ENHANCE_LIGHT_COLOR, ENHANCE_LIGHT_RANGE, ENHANCE_LIGHT_PER_LEVEL * enhance)
	end
end

local function newWeaponModel(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute(PLACEHOLDER_ATTRIBUTE, true)
	return model
end

-- Weapon bases in the anchor's space, shared by the 3D models and the placeholders. Every base follows the asset
-- convention: origin = grip (shield: centre of the back face), +Y = toward the tip, +Z = wide axis / bow string side.

-- Sword and daggers: out of the fist, pointing forward (the hand's -Z).
local function bladeBase(hand: BasePart, attachmentName: string): CFrame
	return CFrame.new(gripPosition(hand, attachmentName)) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- Bow: upright in the left hand, just outside it, string and limb tips toward the archer (the hand's +Z).
local function bowBase(hand: BasePart): CFrame
	return CFrame.new(gripPosition(hand, "LeftGripAttachment") + Vector3.new(-(hand.Size.X / 2 + BOW.SideGap), 0, 0))
end

-- Staff: upright in the right hand, in front of the arm.
local function staffBase(hand: BasePart): CFrame
	return CFrame.new(gripPosition(hand, "RightGripAttachment") + Vector3.new(0, 0, -(hand.Size.Z / 2)))
end

-- Shield: back face on the outside (-X) of the left forearm plus SHIELD.Gap, front (-Z) facing away from the arm,
-- the shield's up along the arm.
local function shieldBase(arm: BasePart): CFrame
	return CFrame.new(-(arm.Size.X / 2 + SHIELD.Gap), 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
end

-- 3D weapon models ----------------------------------------------------------------

-- ServerStorage.Assets.Weapons[name] if it is a Model holding a BasePart "Mesh"; warns once per missing name.
local function weaponTemplate(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Weapons") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	if template and template:IsA("Model") then
		local mesh = template:FindFirstChild("Mesh")
		if mesh and mesh:IsA("BasePart") then
			return template
		end
	end
	if not warnedAssets[name] then
		warnedAssets[name] = true
		warn(("[Character] Weapon asset ServerStorage.Assets.Weapons.%s is missing; using placeholder parts"):format(name))
	end
	return nil
end

-- Clones asset `name` as `modelName`, pivots it to anchor.CFrame * offset, unanchors it and welds every part to
-- `anchor` with a WeldConstraint, then parents it to `character`. Returns its Mesh, or nil if the asset is missing.
local function placeAsset(name: string, modelName: string, anchor: BasePart, offset: CFrame, character: Model): BasePart?
	local template = weaponTemplate(name)
	if not template then
		return nil
	end
	local clone = template:Clone()
	clone.Name = modelName
	clone:SetAttribute(PLACEHOLDER_ATTRIBUTE, true) -- the rebuild cleanup removes every model with this attribute
	clone:PivotTo(anchor.CFrame * offset)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = descendant
			weld.Parent = descendant
			descendant.Anchored = false
		end
	end
	clone.Parent = character
	return clone:FindFirstChild("Mesh") :: BasePart
end

-- An Attachment on `mesh` at the top end of the model along its pivot's +Y (the staff tip).
local function addTopAttachment(model: Model, mesh: BasePart): Attachment
	local pivot = model:GetPivot()
	local half = mesh.Size / 2
	local top = -math.huge
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local corner = mesh.CFrame:PointToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
				top = math.max(top, pivot:PointToObjectSpace(corner).Y)
			end
		end
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "Tip"
	attachment.Position = mesh.CFrame:PointToObjectSpace(pivot:PointToWorldSpace(Vector3.new(0, top, 0)))
	attachment.Parent = mesh
	return attachment
end

-- Placeholder weapon parts (fallback when an asset is missing) ---------------------------

-- Grip, guard and blade pointing forward out of `hand` (sword and daggers).
local function addBlade(hand: BasePart, attachmentName: string, shape: any, look: any, enhance: number, model: Model)
	local base = bladeBase(hand, attachmentName)
	weldTo(hand, makePart("Grip", shape.GripSize, look.GripColor, Enum.Material.Wood), base, model)
	weldTo(
		hand,
		makePart("Guard", shape.GuardSize, look.GuardColor, Enum.Material.Metal),
		base * CFrame.new(0, shape.GuardOffset, 0),
		model
	)
	local blade = makePart(
		"Blade",
		Vector3.new(shape.BladeThickness, look.BladeLength, shape.BladeWidth),
		look.BladeColor,
		look.BladeMaterial
	)
	weldTo(hand, blade, base * CFrame.new(0, shape.BladeStart + look.BladeLength / 2, 0), model)
	addEnhanceLight(blade, enhance)
end

-- Shield plate and boss on the outside (-X) of the left arm (Sword only).
local function addShield(arm: BasePart, look: any, model: Model)
	local plateX = -(arm.Size.X / 2 + SHIELD.Gap + SHIELD.PlateSize.X / 2)
	local plate = makePart("Plate", SHIELD.PlateSize, look.PlateColor, look.PlateMaterial)
	weldTo(arm, plate, CFrame.new(plateX, 0, 0), model)
	local boss = makePart("Boss", SHIELD.BossSize, look.BossColor, Enum.Material.Metal)
	boss.Shape = Enum.PartType.Ball
	weldTo(arm, boss, CFrame.new(plateX - SHIELD.PlateSize.X / 2, 0, 0), model)
end

-- Upright bow in the left hand: grip, two limbs bent back toward the archer, and the string between their tips.
local function addBow(hand: BasePart, look: any, enhance: number, model: Model)
	local base = bowBase(hand)
	local gripHalf = BOW.GripSize.Y / 2
	local limbLength = look.LimbLength
	local angle = BOW.LimbAngle
	weldTo(hand, makePart("Grip", BOW.GripSize, look.GripColor, Enum.Material.Wood), base, model)
	local limbSize = Vector3.new(BOW.LimbWidth, limbLength, BOW.LimbDepth)
	local upper = makePart("UpperLimb", limbSize, look.WoodColor, look.WoodMaterial)
	weldTo(
		hand,
		upper,
		base * CFrame.new(0, gripHalf, 0) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, limbLength / 2, 0),
		model
	)
	local lower = makePart("LowerLimb", limbSize, look.WoodColor, look.WoodMaterial)
	weldTo(
		hand,
		lower,
		base * CFrame.new(0, -gripHalf, 0) * CFrame.Angles(-angle, 0, 0) * CFrame.new(0, -limbLength / 2, 0),
		model
	)
	local tipY = gripHalf + limbLength * math.cos(angle)
	local tipZ = limbLength * math.sin(angle)
	local stringPart = makePart(
		"String",
		Vector3.new(BOW.StringThickness, tipY * 2, BOW.StringThickness),
		look.StringColor,
		Enum.Material.SmoothPlastic
	)
	weldTo(hand, stringPart, base * CFrame.new(0, 0, tipZ), model)
	addEnhanceLight(upper, enhance)
end

-- Upright staff in the right hand, in front of the arm, with a glowing neon tip.
local function addStaff(hand: BasePart, look: any, enhance: number, model: Model)
	local base = staffBase(hand)
	local length = look.Length
	local centerY = length * (STAFF.AboveHand - 0.5)
	local shaft = makePart(
		"Shaft",
		Vector3.new(STAFF.ShaftThickness, length, STAFF.ShaftThickness),
		look.ShaftColor,
		look.ShaftMaterial
	)
	weldTo(hand, shaft, base * CFrame.new(0, centerY, 0), model)
	local tipRadius = look.TipSize / 2
	local tip = makePart("Tip", Vector3.one * look.TipSize, look.TipColor, Enum.Material.Neon)
	tip.Shape = Enum.PartType.Ball
	weldTo(hand, tip, base * CFrame.new(0, centerY + length / 2 + tipRadius * (1 - STAFF.TipEmbed), 0), model)
	addLight(tip, look.TipColor, STAFF.TipLightRange, STAFF.TipLightBrightness + ENHANCE_LIGHT_PER_LEVEL * enhance)
end

-- (Re)builds the weapon of the Primary's school, replacing any older weapon models:
-- Sword = blade in the right hand + shield on the left forearm; Daggers = a blade in each hand;
-- Bow = upright bow in the left hand; Staff = upright staff in the right hand. R15 and R6 rigs.
-- Each piece uses its 3D asset (ServerStorage.Assets.Weapons) and falls back to placeholder parts if it is missing.
local function buildWeapons(player: Player, character: Model, humanoid: Humanoid, wait: boolean)
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local rightHand = findPart(character, if isR15 then "RightHand" else "Right Arm", wait)
	local leftHand = findPart(character, if isR15 then "LeftHand" else "Left Arm", wait)
	local leftArm = if isR15 then findPart(character, "LeftLowerArm", wait) else leftHand
	local school, look, enhance, assetTier = primaryLook(player)
	local assetName = school .. "_" .. assetTier

	for _, child in character:GetChildren() do
		if
			child:IsA("Model")
			and (child:GetAttribute(PLACEHOLDER_ATTRIBUTE) == true or table.find(LEGACY_MODEL_NAMES, child.Name))
		then
			child:Destroy()
		end
	end

	if school == "Daggers" then
		if weaponTemplate(assetName) then
			-- The same model in each hand.
			if rightHand then
				local mesh = placeAsset(
					assetName,
					"WeaponDaggerRight",
					rightHand,
					bladeBase(rightHand, "RightGripAttachment"),
					character
				)
				if mesh then
					addEnhanceLight(mesh, enhance)
				end
			end
			if leftHand then
				local mesh =
					placeAsset(assetName, "WeaponDaggerLeft", leftHand, bladeBase(leftHand, "LeftGripAttachment"), character)
				if mesh then
					addEnhanceLight(mesh, enhance)
				end
			end
		else
			local model = newWeaponModel("PlaceholderDaggers")
			if rightHand then
				addBlade(rightHand, "RightGripAttachment", DAGGER, look, enhance, model)
			end
			if leftHand then
				addBlade(leftHand, "LeftGripAttachment", DAGGER, look, enhance, model)
			end
			model.Parent = character
		end
	elseif school == "Bow" then
		if leftHand then
			local mesh = placeAsset(assetName, "WeaponBow", leftHand, bowBase(leftHand), character)
			if mesh then
				addEnhanceLight(mesh, enhance)
			else
				local model = newWeaponModel("PlaceholderBow")
				addBow(leftHand, look, enhance, model)
				model.Parent = character
			end
		end
	elseif school == "Staff" then
		if rightHand then
			local mesh = placeAsset(assetName, "WeaponStaff", rightHand, staffBase(rightHand), character)
			local model = if mesh then mesh.Parent else nil
			if mesh and model and model:IsA("Model") then
				-- As the placeholder: one tip light in the school colour, brighter with Enhance.
				addLight(
					addTopAttachment(model, mesh),
					look.TipColor,
					STAFF.TipLightRange,
					STAFF.TipLightBrightness + ENHANCE_LIGHT_PER_LEVEL * enhance
				)
			else
				local placeholder = newWeaponModel("PlaceholderStaff")
				addStaff(rightHand, look, enhance, placeholder)
				placeholder.Parent = character
			end
		end
	else
		if rightHand then
			local mesh = placeAsset(
				assetName,
				"WeaponSword",
				rightHand,
				bladeBase(rightHand, "RightGripAttachment"),
				character
			)
			if mesh then
				addEnhanceLight(mesh, enhance)
			else
				local model = newWeaponModel("PlaceholderSword")
				addBlade(rightHand, "RightGripAttachment", SWORD, look, enhance, model)
				model.Parent = character
			end
		end
		if leftArm then
			-- The shield follows the sword's tier.
			local mesh = placeAsset(SHIELD_ASSET .. "_" .. assetTier, "WeaponShield", leftArm, shieldBase(leftArm), character)
			if not mesh then
				local model = newWeaponModel("PlaceholderShield")
				addShield(leftArm, look, model)
				model.Parent = character
			end
		end
	end
end

-- Loadout changed: rebuild welds and stats, then replicate.
local function onLoadoutChanged(player: Player)
	CharacterService:RefreshGear(player)
	PlayerDataService:Replicate(player, "Loadout")
end

-- Spawning ------------------------------------------------------------------------

-- Spawns at the last attuned Waystone (WaystoneService:GetRespawnCFrame). Without one, LoadCharacter's own
-- SpawnLocation (the town) is kept. Used for the first spawn of a session and for every respawn.
local function spawnCharacter(player: Player)
	if not player.Parent or not PlayerDataService:Get(player) then
		return
	end
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		warn(("[Character] LoadCharacter failed for %s: %s"):format(player.Name, tostring(err)))
		return
	end
	local character = player.Character
	if not character or not WaystoneService or type(WaystoneService.GetRespawnCFrame) ~= "function" then
		return
	end
	local okSpot, spot = pcall(WaystoneService.GetRespawnCFrame, WaystoneService, player)
	if not okSpot then
		warn(("[Character] GetRespawnCFrame failed for %s: %s"):format(player.Name, tostring(spot)))
	elseif typeof(spot) == "CFrame" and player.Character == character then
		character:PivotTo(spot)
	end
end

local function onCharacterAdded(player: Player, character: Model)
	-- A slow does not carry over to a new character.
	player:SetAttribute("SlowAmount", 0)
	player:SetAttribute("SlowUntil", 0)
	-- Respawn once, Balance.RespawnDelay after death (or after the character is removed without dying).
	local respawnScheduled = false
	local function scheduleRespawn()
		if respawnScheduled then
			return
		end
		respawnScheduled = true
		task.delay(Balance.RespawnDelay, function()
			if player.Parent and player.Character == character then
				spawnCharacter(player)
			end
		end)
	end
	-- CharacterAdded fires before the character is parented to Workspace; wait for that first.
	local deadline = os.clock() + PART_WAIT_TIMEOUT
	while not character:IsDescendantOf(workspace) and os.clock() < deadline do
		task.wait()
	end
	if player.Character ~= character or not player.Parent then
		return
	end
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			scheduleRespawn()
		end
	end)

	character:WaitForChild("Humanoid", PART_WAIT_TIMEOUT)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or player.Character ~= character or not player.Parent then
		return
	end
	humanoid.Died:Connect(scheduleRespawn)

	refreshStats(player, true)
	buildWeapons(player, character, humanoid, true)
	if player.Character ~= character or not player.Parent then
		return
	end
	CharacterService.CharacterReady:Fire(player, character)
end

local function onProfileLoaded(player: Player, data: any)
	if setUp[player] or not player.Parent or not data then
		return
	end
	setUp[player] = true
	repairProgress(player, data)
	repairLoadout(player, data)
	setBoostAttribute(player, activeEffects(data).XPBoost)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	spawnCharacter(player)
end

-- Remote handlers -------------------------------------------------------------------

-- Equip(guid, slot): out of combat; equipping the item that sits in the other slot swaps the two.
local function onEquip(player: Player, guid: string, slot: string)
	local data = PlayerDataService:Get(player)
	if not data then
		return
	end
	if swapping[player] then
		notify(player, MSG_SWAPPING)
		return
	end
	if inCombat(player) then
		notify(player, MSG_IN_COMBAT)
		return
	end
	if not isOwnedWeapon(player, guid) then
		notify(player, MSG_NOT_OWNED)
		return
	end
	local loadout = data.Loadout
	if loadout[slot] == guid then
		return
	end
	local other = if slot == WEAPON_SLOTS[1] then WEAPON_SLOTS[2] else WEAPON_SLOTS[1]
	if loadout[other] == guid then
		-- Moving the Primary into an empty Secondary would leave the main hand empty.
		if loadout[slot] == nil and other == "Primary" then
			notify(player, MSG_PRIMARY_REQUIRED)
			return
		end
		loadout[other] = loadout[slot]
	end
	loadout[slot] = guid
	onLoadoutChanged(player)
end

local function onUnequipSecondary(player: Player)
	local data = PlayerDataService:Get(player)
	if not data or data.Loadout.Secondary == nil then
		return
	end
	if swapping[player] then
		notify(player, MSG_SWAPPING)
		return
	end
	if inCombat(player) then
		notify(player, MSG_IN_COMBAT)
		return
	end
	data.Loadout.Secondary = nil
	onLoadoutChanged(player)
end

-- SwapWeapon(): out of combat, takes Balance.WeaponSwap.Duration (busy for CombatService), then swaps the slots.
local function onSwapWeapon(player: Player)
	local data = PlayerDataService:Get(player)
	if not data or swapping[player] or not isAlive(player) then
		return
	end
	if inCombat(player) then
		notify(player, MSG_IN_COMBAT)
		return
	end
	if not isOwnedWeapon(player, data.Loadout.Secondary) then
		notify(player, MSG_NO_SECONDARY)
		return
	end
	swapping[player] = true
	local duration = Balance.WeaponSwap.Duration
	if CombatService ~= nil and type(CombatService.SetBusy) == "function" then
		CombatService:SetBusy(player, duration)
	end
	task.delay(duration, function()
		swapping[player] = nil
		local current = PlayerDataService:Get(player)
		if not current or not player.Parent then
			return
		end
		local loadout = current.Loadout
		local secondary = loadout.Secondary
		if not isOwnedWeapon(player, secondary) then
			return
		end
		loadout.Secondary = loadout.Primary
		loadout.Primary = secondary
		onLoadoutChanged(player)
	end)
end

-- Use.Heal: healing potions share one cooldown. Returns true when the item was used.
local function useHeal(player: Player, id: string, def: any, use: any): boolean
	local humanoid = getHumanoid(player)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local now = os.clock()
	local readyAt = healReadyAt[player] or 0
	if now < readyAt then
		notify(player, MSG_POTION_COOLDOWN:format(math.ceil(readyAt - now)))
		return false
	end
	if humanoid.Health >= humanoid.MaxHealth then
		notify(player, MSG_FULL_HEALTH)
		return false
	end
	if not InventoryService:RemoveStack(player, id, 1) then
		notify(player, MSG_NONE_LEFT:format(tostring(def.Name)))
		return false
	end
	local cooldown = tonumber(use.Cooldown) or 0
	healReadyAt[player] = now + cooldown
	-- For the HUD potion slot: server time (workspace:GetServerTimeNow) when the shared cooldown ends.
	player:SetAttribute("HealReadyAt", workspace:GetServerTimeNow() + cooldown)
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + use.Heal * humanoid.MaxHealth)
	return true
end

-- Use.XPBoost = seconds: adds to ActiveEffects.XPBoost, capped at Balance.XPBoost.MaxSeconds. Usable while dead.
-- Refused when the boost is already at the cap, so a potion is never wasted.
local function useXPBoost(player: Player, id: string, def: any, use: any): boolean
	local data = PlayerDataService:Get(player)
	if not data or not Validate.finite(use.XPBoost) or use.XPBoost <= 0 then
		return false
	end
	local effects = activeEffects(data)
	local maxSeconds = Balance.XPBoost.MaxSeconds
	-- The boost ticks down every second, so "at the cap" means within a minute of it: otherwise a second potion used
	-- moments after the one that filled the cap is spent for a second or two of boost.
	if effects.XPBoost >= maxSeconds - BOOST_FULL_MARGIN then
		notify(player, MSG_BOOST_FULL)
		return false
	end
	if not InventoryService:RemoveStack(player, id, 1) then
		notify(player, MSG_NONE_LEFT:format(tostring(def.Name)))
		return false
	end
	effects.XPBoost = math.min(maxSeconds, effects.XPBoost + use.XPBoost)
	setBoostAttribute(player, effects.XPBoost)
	PlayerDataService:Replicate(player, "ActiveEffects")
	PlayerDataService:SaveNow(player) -- a Bound potion was spent
	notify(player, MSG_BOOST_ON:format(math.ceil(effects.XPBoost / 60)))
	return true
end

-- UseItem(id): consumables with Use.Heal or Use.XPBoost. A successful use fires GameEvents "UseItem".
local function onUseItem(player: Player, id: string)
	local def = StackDefs[id]
	local use = if def then def.Use else nil
	local used = false
	if type(use) == "table" and type(use.Heal) == "number" then
		used = useHeal(player, id, def, use)
	elseif type(use) == "table" and type(use.XPBoost) == "number" then
		used = useXPBoost(player, id, def, use)
	else
		notify(player, MSG_CANNOT_USE)
		return
	end
	if used then
		GameEvents.Fire(player, "UseItem", id)
	end
end

-- Weapon racks (Training Ground) -----------------------------------------------------

-- The BasePart that represents a tagged instance (a BasePart, or a Model's PrimaryPart / first BasePart).
local function rackPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true) :: BasePart?
	end
	return nil
end

-- Distance from `position` to the surface of `part`'s box (0 inside it).
local function distanceToPart(part: BasePart, position: Vector3): number
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return Vector3.new(
		math.max(math.abs(localPos.X) - half.X, 0),
		math.max(math.abs(localPos.Y) - half.Y, 0),
		math.max(math.abs(localPos.Z) - half.Z, 0)
	).Magnitude
end

local function ownsItemId(data: any, itemId: string): boolean
	for _, item in data.Inventory.Items do
		if type(item) == "table" and item.Id == itemId then
			return true
		end
	end
	return false
end

-- Gives the school's Bound starter once (never a duplicate) and equips it as Secondary if that slot is empty.
-- Synchronous from the ownership check to CreateItem, so repeated triggers cannot duplicate it.
local function onRackTriggered(player: Player, part: BasePart, school: string)
	local data = PlayerDataService:Get(player)
	local starter = StarterIds[school]
	local def = if starter then WeaponItems[starter] else nil
	if not data or not def or not isAlive(player) then
		return
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if
		not (root and root:IsA("BasePart"))
		or distanceToPart(part, root.Position) > Balance.Interact.Distance + INTERACT_GRACE
	then
		notify(player, MSG_RACK_FAR)
		return
	end
	if inCombat(player) then
		notify(player, MSG_RACK_COMBAT)
		return
	end
	if ownsItemId(data, starter) then
		notify(player, MSG_RACK_OWNED:format(def.Name))
		return
	end
	local guid = InventoryService:CreateItem(player, starter, { Bound = true })
	if not guid then
		notify(player, MSG_BAG_FULL)
		return
	end
	if data.Loadout.Secondary == nil and not swapping[player] then
		data.Loadout.Secondary = guid
		onLoadoutChanged(player)
	end
	PlayerDataService:SaveNow(player)
	notify(player, MSG_RACK_ADDED:format(def.Name))
end

local racksSetUp: { [Instance]: boolean } = {}

-- Adds the "Take <starter>" prompt to a part tagged WeaponRack with attribute School.
local function setupRack(instance: Instance)
	if racksSetUp[instance] then
		return
	end
	local school = instance:GetAttribute("School")
	local starter = if type(school) == "string" then StarterIds[school] else nil
	local def = if starter then WeaponItems[starter] else nil
	if type(school) ~= "string" or not def then
		warn(("[Character] %s is tagged WeaponRack but its School %s has no starter weapon"):format(
			instance:GetFullName(),
			tostring(school)
		))
		return
	end
	local part = rackPart(instance)
	if not part then
		warn(("[Character] %s is tagged WeaponRack but has no BasePart"):format(instance:GetFullName()))
		return
	end
	racksSetUp[instance] = true
	local old = part:FindFirstChild(RACK_PROMPT_NAME)
	if old then
		old:Destroy() -- e.g. saved into the place by an earlier test; it would have no Triggered handler
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = RACK_PROMPT_NAME
	prompt.ActionText = "Take " .. def.Name
	prompt.ObjectText = if SchoolDefs[school] then SchoolDefs[school].Name else school
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Balance.Interact.Distance
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Interaction", "WeaponRack")
	prompt:SetAttribute("School", school)
	prompt.Triggered:Connect(function(player: Player)
		onRackTriggered(player, part, school)
	end)
	prompt.Parent = part
	instance.Destroying:Connect(function()
		racksSetUp[instance] = nil
	end)
end

-- Public API ----------------------------------------------------------------------

function CharacterService:GetStats(player: Player): Formulas.Derived?
	local data = PlayerDataService:Get(player)
	if not data then
		return nil
	end
	-- TODO: pass equipped armor bonuses as `gear` once armor exists.
	return Formulas.DerivedStats(data.Level, data.Allocated, nil)
end

-- Returns the Primary weapon definition (Weapons.Items) and its item instance, or nil.
function CharacterService:GetWeapon(player: Player): (any, any)
	local data = PlayerDataService:Get(player)
	if not data then
		return nil, nil
	end
	local guid = data.Loadout.Primary
	if type(guid) ~= "string" then
		return nil, nil
	end
	local item = InventoryService:GetItem(player, guid)
	if not item then
		return nil, nil
	end
	local def = WeaponItems[item.Id]
	if not def then
		return nil, nil
	end
	return def, item
end

-- Rebuilds the weapon welds and re-applies stats (keeping the health ratio). Call after the Loadout or an equipped
-- item changes (ForgeService after Enhance; InventoryService.ItemChanged also triggers it). Never yields.
function CharacterService:RefreshGear(player: Player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character and humanoid and humanoid.Health > 0 then
		buildWeapons(player, character, humanoid, false)
	end
	refreshStats(player, false)
end

-- Character XP. Multiplied by Balance.XPBoost.Multiplier while an XP boost is active.
function CharacterService:AddXP(player: Player, amount: number)
	if not Validate.finite(amount) or amount <= 0 then
		return
	end
	local data = PlayerDataService:Get(player)
	if not data or data.Level >= Balance.MaxLevel then
		return
	end
	if activeEffects(data).XPBoost > 0 then
		amount *= Balance.XPBoost.Multiplier
	end
	data.XP += math.floor(amount)
	local levelsGained = 0
	while data.Level < Balance.MaxLevel and data.XP >= Balance.XPToNext(data.Level) do
		data.XP -= Balance.XPToNext(data.Level)
		data.Level += 1
		data.UnspentPoints += Balance.Stats.PointsPerLevel
		levelsGained += 1
	end
	if data.Level >= Balance.MaxLevel then
		data.XP = 0
	end
	PlayerDataService:Replicate(player, "XP")
	if levelsGained == 0 then
		return
	end

	PlayerDataService:Replicate(player, "Level")
	PlayerDataService:Replicate(player, "UnspentPoints")
	refreshStats(player, true)
	Net.fire("Notify", player, "LevelUp", { Level = data.Level })
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if character and root and root:IsA("BasePart") then
		Net.fireNear("Effect", root.Position, EFFECT_RADIUS, "LevelUp", { Character = character })
	end
end

-- Slows the player by `amount` (0..1 of WalkSpeed) for `duration` seconds. The client applies it from the player
-- attributes SlowAmount and SlowUntil (server time). A weaker slow never shortens or weakens a stronger active one;
-- an equal one extends it.
function CharacterService:ApplySlow(player: Player, amount: number, duration: number)
	if not Validate.finite(amount) or not Validate.finite(duration) or amount <= 0 or duration <= 0 then
		return
	end
	if not player.Parent or not isAlive(player) then
		return
	end
	amount = math.min(amount, 1)
	local now = workspace:GetServerTimeNow()
	local currentUntil = player:GetAttribute("SlowUntil")
	local currentAmount = player:GetAttribute("SlowAmount")
	local active = type(currentUntil) == "number" and currentUntil > now and type(currentAmount) == "number"
	local untilTime = now + duration
	if active then
		if amount < currentAmount then
			return
		end
		if amount == currentAmount then
			untilTime = math.max(untilTime, currentUntil)
		end
	end
	player:SetAttribute("SlowAmount", amount)
	player:SetAttribute("SlowUntil", untilTime)
end

-- Inside any BasePart tagged SafeZone. A map without SafeZone parts counts as safe only in Studio.
function CharacterService:IsInSafeZone(player: Player): boolean
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local position = if root and root:IsA("BasePart") then root.Position else nil
	local anyZone = false
	for _, zone in CollectionService:GetTagged(SAFE_ZONE_TAG) do
		if zone:IsA("BasePart") then
			anyZone = true
			if position then
				local localPos = zone.CFrame:PointToObjectSpace(position)
				local half = zone.Size / 2
				if
					math.abs(localPos.X) <= half.X
					and math.abs(localPos.Y) <= half.Y
					and math.abs(localPos.Z) <= half.Z
				then
					return true
				end
			end
		end
	end
	if not anyZone then
		return RunService:IsStudio()
	end
	return false
end

-- Service lifecycle -------------------------------------------------------------

function CharacterService:Init(registry)
	PlayerDataService = registry.PlayerDataService
	InventoryService = registry.InventoryService
	CombatService = registry.CombatService -- Init runs before CombatService's; only its methods are used, at runtime
	WaystoneService = registry.WaystoneService -- same: Init'd later, used only at runtime (respawn point)
end

-- Drains every online player's XP boost by the real time that passed. Replicates only when a boost runs out.
local function runBoostDrain()
	local last = os.clock()
	while true do
		task.wait(XP_BOOST_TICK)
		local now = os.clock()
		local elapsed = now - last
		last = now
		for _, player in PlayerDataService:GetLoadedPlayers() do
			local data = PlayerDataService:Get(player)
			if data then
				local effects = activeEffects(data)
				if effects.XPBoost > 0 then
					effects.XPBoost = math.max(0, effects.XPBoost - elapsed)
					if effects.XPBoost == 0 then
						setBoostAttribute(player, 0)
						PlayerDataService:Replicate(player, "ActiveEffects")
						notify(player, MSG_BOOST_OFF)
					end
				end
			end
		end
	end
end

function CharacterService:Start()
	Players.PlayerRemoving:Connect(function(player)
		setUp[player] = nil
		swapping[player] = nil
		healReadyAt[player] = nil
	end)

	PlayerDataService.Loaded:Connect(onProfileLoaded)
	-- Profiles that finished loading before this Start ran.
	for _, player in PlayerDataService:GetLoadedPlayers() do
		task.spawn(onProfileLoaded, player, PlayerDataService:Get(player))
	end

	-- An equipped item changed (e.g. Enhance at the forge): refresh its look and stats.
	InventoryService.ItemChanged:Connect(function(player: Player, guid: string)
		local data = PlayerDataService:Get(player)
		if not data then
			return
		end
		for _, slot in WEAPON_SLOTS do
			if data.Loadout[slot] == guid then
				CharacterService:RefreshGear(player)
				return
			end
		end
	end)

	-- AllocateStat(stat, amount): stat and amount are already checked by Net (Definitions.Validate).
	Net.on("AllocateStat", function(player: Player, stat: any, amount: any)
		local data = PlayerDataService:Get(player)
		if not data then
			return
		end
		if amount > data.UnspentPoints then
			notify(player, MSG_NO_POINTS)
			return
		end
		data.Allocated[stat] = (data.Allocated[stat] or 0) + amount
		data.UnspentPoints -= amount
		PlayerDataService:Replicate(player, "Allocated")
		PlayerDataService:Replicate(player, "UnspentPoints")
		refreshStats(player, false)
	end)

	-- RespecStats(): free, only inside a SafeZone. Refunds every allocated point.
	Net.on("RespecStats", function(player: Player)
		local data = PlayerDataService:Get(player)
		if not data then
			return
		end
		if not CharacterService:IsInSafeZone(player) then
			notify(player, MSG_RESPEC_TOWN)
			return
		end
		local refunded = 0
		for _, stat in Balance.PrimaryStats do
			refunded += data.Allocated[stat] or 0
			data.Allocated[stat] = 0
		end
		if refunded == 0 then
			return
		end
		data.UnspentPoints += refunded
		PlayerDataService:Replicate(player, "Allocated")
		PlayerDataService:Replicate(player, "UnspentPoints")
		refreshStats(player, false)
	end)

	-- Gear and consumables. Arguments are already checked by Net (Definitions.Validate).
	Net.on("Equip", function(player: Player, guid: any, slot: any)
		onEquip(player, guid, slot)
	end)
	Net.on("UnequipSecondary", function(player: Player)
		onUnequipSecondary(player)
	end)
	Net.on("SwapWeapon", function(player: Player)
		onSwapWeapon(player)
	end)
	Net.on("UseItem", function(player: Player, id: any)
		onUseItem(player, id)
	end)

	-- Training Ground weapon racks, including racks added later.
	for _, instance in CollectionService:GetTagged(RACK_TAG) do
		setupRack(instance)
	end
	CollectionService:GetInstanceAddedSignal(RACK_TAG):Connect(setupRack)

	task.spawn(runBoostDrain)
end

return CharacterService
