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
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local NetDefinitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions"))
local Skills = require(Shared:WaitForChild("Data"):WaitForChild("Skills"))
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
-- Blades: +Y of the blade frame points forward out of the fist (the hand's -Z), raised by Raise and turned outward
-- by BLADE_POSE (see bladeBase).
local SWORD = {
	GripSize = Vector3.new(0.25, 0.9, 0.25),
	GuardSize = Vector3.new(0.25, 0.2, 1.1),
	GuardOffset = 0.55, -- studs from the grip centre along the blade axis
	BladeStart = 0.65, -- where the blade begins along the blade axis
	BladeThickness = 0.1,
	BladeWidth = 0.35,
	Raise = math.rad(40), -- blade tilted up from forward, so it rises beside the body instead of pointing at the ground
}
local DAGGER = {
	GripSize = Vector3.new(0.2, 0.6, 0.2),
	GuardSize = Vector3.new(0.2, 0.12, 0.6),
	GuardOffset = 0.35,
	BladeStart = 0.42,
	BladeThickness = 0.08,
	BladeWidth = 0.25,
	Raise = math.rad(30),
}
-- Without a hold animation the arms hang, so a blade straight out of the fist points forward at hip height and, on
-- avatars whose idle turns the hands inward, crosses in front of the body: from the usual camera behind the player only
-- the grip shows. Turning it outward and laying the wide axis across the fist keeps the blade beside the body and its
-- flat facing the camera; the flat lay also keeps the guard out of the wrist once the blade is raised.
local BLADE_POSE = {
	Outward = math.rad(30), -- away from the body (the right hand's +X, the left hand's -X)
	Flat = true, -- wide axis (+Z) across the fist (the hand's X) instead of along the forearm
}
local SHIELD = {
	PlateSize = Vector3.new(0.25, 2.4, 1.9),
	BossSize = Vector3.new(0.6, 0.6, 0.6),
	Gap = 0.05, -- studs between the arm surface and the plate
	ForwardCant = math.rad(20), -- the 3D shield's front turned from straight out (left) toward forward
	-- The Shield_0..2 models face the wrong way for the CONTRACTS convention (measured on their meshes, 2026-12-15): the
	-- boss / emblem side is pivot +Z and the pivot sits on that FRONT face, the strap side at pivot -Z. placeAsset turns
	-- them 180 degrees about their up axis and pushes them out by their depth (shieldAssetFix). Set false for models
	-- that follow the convention (front = pivot -Z, pivot on the back face).
	AssetFrontIsPlusZ = true,
}
local BOW = {
	GripSize = Vector3.new(0.25, 0.8, 0.25),
	LimbWidth = 0.15,
	LimbDepth = 0.22,
	LimbAngle = math.rad(20), -- limbs bend back toward the archer (the hand's +Z)
	StringThickness = 0.04,
	SideGap = 0.15, -- studs outside the hand so the bow doesn't run through the arm
	-- Top limb tilted forward (string side up and back): an upright 4.4-4.8 stud bow in a hanging hand put the lower
	-- limb through the ground on standard-height avatars (hand ~1.6 studs up).
	CarryTilt = math.rad(50),
}
local STAFF = {
	ShaftThickness = 0.25,
	AboveHand = 0.7, -- share of the shaft above the hand
	TipEmbed = 0.6, -- share of the tip radius sunk into the shaft
	TipLightRange = 6,
	TipLightBrightness = 1,
	-- Turn the head's wide axis (+Z) from front-back to side-to-side, so the camera behind the player sees its face.
	Turn = math.pi / 2,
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
-- A weapon definition may name its own models (Weapons.Items[id].Asset, and ShieldAsset for Sword): a missing one
-- falls back to the clamped "<School>_<n>" / "Shield_<n>", and a missing asset to the placeholder parts above.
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
-- (current boost minutes, potion name, minutes the boost must drop under)
local MSG_BOOST_TOO_LONG = "Your XP boost already lasts %d min; drink another %s once it is under %d min."
local MSG_BOOST_SOURCE_LONG = "Your XP boost already lasts %d min; come back once it is under %d min."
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
local OriginService: any -- the hero origin (Data/Origins); its passives MaxHealth, OutOfCombatSpeed, PotionHealing
local WaystoneService: any
local DungeonService: any -- dungeon place only (slice 6); nil on Greenhaven

local WeaponItems: { [string]: any } = Weapons.Items :: any
local SchoolDefs: { [string]: any } = Weapons.Schools :: any
local StarterIds: { [string]: string } = Weapons.Starter :: any
local StackDefs: { [string]: any } = Items :: any
local setUp: { [Player]: boolean } = {}
local swapping: { [Player]: boolean } = {} -- a SwapWeapon is in progress
-- Active roots (ApplyRoot): the rooted Humanoid, the server time the root ends, the movement values to restore, and a
-- token so an expiry timer of an older, shorter root never clears a newer one.
type RootState = {
	Humanoid: Humanoid,
	Until: number,
	WalkSpeed: number,
	JumpPower: number,
	JumpHeight: number,
	Token: number,
}
local roots: { [Player]: RootState } = {}
local ROOT_ATTRIBUTE = "RootUntil"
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

-- Value of the player's origin passive of `kind` (Data/Origins Passive = { Kind, Value }), or 0 (no origin yet,
-- another kind, or OriginService not running in this Place).
local function originPassive(player: Player, kind: string): number
	if not OriginService or type(OriginService.GetOrigin) ~= "function" then
		return 0
	end
	local ok, _, def = pcall(OriginService.GetOrigin, OriginService, player)
	local passive = if ok and type(def) == "table" then def.Passive else nil
	if type(passive) == "table" and passive.Kind == kind and type(passive.Value) == "number" then
		return passive.Value
	end
	return 0
end

-- Sprint ----------------------------------------------------------------------------
-- The client sends its intent (Sprint(on)); the server owns the effective state. Effective = intent on, alive, not
-- rooted, not suppressed (SuppressSprint, e.g. during attacks, casts, dodges, block, Bow charge). One resolver
-- (applySpeed) writes the server WalkSpeed: Balance.Sprint.Speed when sprinting, else the base; a root owns it (0)
-- while it lasts. The client's CombatController takes a server WalkSpeed as its base and applies slows, Bow charge
-- and Smoke on top. Player attribute Sprinting = the effective state (FOV, dust).
-- Speed check (log / flag only, no snap-back): every CheckWindow s the horizontal distance moved is compared with
-- the peak allowed speed x CheckFactor + CheckSlack; misses count into the attribute SpeedFlags.

local SprintTuning: any = (Balance :: any).Sprint or {}
local SPRINT_SPEED = tonumber(SprintTuning.Speed) or 26
local SPEED_CHECK_FACTOR = tonumber(SprintTuning.CheckFactor) or 1.3
local SPEED_CHECK_SLACK = tonumber(SprintTuning.CheckSlack) or 6
local SPEED_CHECK_WINDOW = math.max(tonumber(SprintTuning.CheckWindow) or 1, 0.25)
local SPEED_WARN_INTERVAL = 60 -- seconds between speed warnings for one player
local SPRINT_ATTRIBUTE = "Sprinting"
local SPEED_FLAGS_ATTRIBUTE = "SpeedFlags"

-- The largest Smoke speed bonus in the skill data (the client multiplies its speed by 1 + bonus while SmokeUntil).
local SMOKE_BONUS = 0
for _, list in Skills :: any do
	if type(list) == "table" then
		for _, def in list do
			if type(def) == "table" and type(def.SpeedBonus) == "number" then
				SMOKE_BONUS = math.max(SMOKE_BONUS, def.SpeedBonus)
			end
		end
	end
end

type SprintState = {
	Intent: boolean,
	SuppressUntil: number, -- os.clock(); math.huge = held until SuppressSprint(player, 0)
	Token: number, -- so an older suppression timer never re-applies after a newer call
}
local sprints: { [Player]: SprintState } = {}
-- Riding speed while mounted (SetMountSpeed; I's MountService): replaces walk and sprint, a root still wins.
local mountSpeeds: { [Player]: number } = {}
local MAX_MOUNT_SPEED = 100

type SpeedSample = {
	Root: BasePart,
	From: Vector3,
	Started: number, -- os.clock()
	Peak: number, -- highest WalkSpeed the server allowed during this window
	PrevPeak: number, -- the previous window's peak (a speed drop reaches the client one ping later)
}
local speedSamples: { [Player]: SpeedSample } = {}
local speedWarnedAt: { [Player]: number } = {}

local function baseWalkSpeed(): number
	return StarterPlayer.CharacterWalkSpeed
end

local function sprintState(player: Player): SprintState
	local state = sprints[player]
	if not state then
		local newState: SprintState = { Intent = false, SuppressUntil = 0, Token = 0 }
		state = newState
		sprints[player] = newState
	end
	return state :: SprintState
end

local function sprintActive(player: Player): boolean
	local state = sprints[player]
	if not state or not state.Intent or roots[player] ~= nil or mountSpeeds[player] ~= nil then
		return false
	end
	return isAlive(player) and os.clock() >= state.SuppressUntil
end

-- The server WalkSpeed for a player who is not rooted: the mount's speed, else sprint or walk; on foot and out of
-- combat, the origin passive OutOfCombatSpeed adds its share (Reedfolk). Mounts never get it.
local function targetWalkSpeed(player: Player): number
	local mounted = mountSpeeds[player]
	if mounted then
		return mounted
	end
	local speed = if sprintActive(player) then SPRINT_SPEED else baseWalkSpeed()
	local bonus = originPassive(player, "OutOfCombatSpeed")
	if bonus > 0 and not inCombat(player) then
		speed *= 1 + bonus
	end
	return speed
end

-- Re-resolves the effective sprint state: the Sprinting attribute and, unless a root owns it, the server WalkSpeed
-- (written only when it changes).
local function applySpeed(player: Player)
	if not player.Parent then
		return
	end
	local active = sprintActive(player)
	if player:GetAttribute(SPRINT_ATTRIBUTE) ~= active then
		player:SetAttribute(SPRINT_ATTRIBUTE, active)
	end
	local humanoid = getHumanoid(player)
	if not humanoid or roots[player] ~= nil then
		return
	end
	local target = targetWalkSpeed(player)
	if humanoid.WalkSpeed ~= target then
		humanoid.WalkSpeed = target
	end
	local sample = speedSamples[player]
	if sample then
		sample.Peak = math.max(sample.Peak, target)
	end
end

-- Forgets the intent, any suppression and the mount speed (death, a new character).
local function resetSprint(player: Player)
	mountSpeeds[player] = nil
	local state = sprints[player]
	if state then
		state.Intent = false
		state.SuppressUntil = 0
		state.Token += 1
	end
	applySpeed(player)
end

-- One speed-check pass over every player (log / flag only).
local function checkSpeeds()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = getHumanoid(player)
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			speedSamples[player] = nil
			continue
		end
		local sample = speedSamples[player]
		local position = root.Position
		if sample and sample.Root == root then
			local elapsed = now - sample.Started
			local moved = Vector3.new(position.X - sample.From.X, 0, position.Z - sample.From.Z).Magnitude
			local peak = math.max(sample.Peak, sample.PrevPeak)
			local smokeUntil = player:GetAttribute("SmokeUntil")
			if typeof(smokeUntil) == "number" and smokeUntil > workspace:GetServerTimeNow() - SPEED_CHECK_WINDOW then
				peak *= 1 + SMOKE_BONUS
			end
			local allowed = peak * SPEED_CHECK_FACTOR * elapsed + SPEED_CHECK_SLACK
			if moved > allowed then
				local flags = player:GetAttribute(SPEED_FLAGS_ATTRIBUTE)
				player:SetAttribute(SPEED_FLAGS_ATTRIBUTE, (if type(flags) == "number" then flags else 0) + 1)
				if now - (speedWarnedAt[player] or -math.huge) >= SPEED_WARN_INTERVAL then
					speedWarnedAt[player] = now
					warn(("[Character] %s moved %.1f studs in %.2f s (allowed %.1f)"):format(
						player.Name,
						moved,
						elapsed,
						allowed
					))
				end
			end
			sample.From = position
			sample.Started = now
			sample.PrevPeak = sample.Peak
			sample.Peak = humanoid.WalkSpeed
		else
			local newSample: SpeedSample = {
				Root = root,
				From = position,
				Started = now,
				Peak = humanoid.WalkSpeed,
				PrevPeak = humanoid.WalkSpeed,
			}
			speedSamples[player] = newSample
		end
	end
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
	local def = if item then WeaponItems[item.Id] else nil
	return def ~= nil and def.School ~= nil -- Weapons.Items also holds armour (Slot, no School)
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
			local def = if type(item) == "table" then WeaponItems[item.Id] else nil
			if def and def.School ~= nil and guid ~= loadout.Secondary then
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

-- School, look row, Enhance and asset index (clamped Tier) of the Primary weapon (Sword tier 0 if none), plus the
-- definition's own model names (Asset, ShieldAsset), nil when not set.
local function primaryLook(player: Player): (string, any, number, number, string?, string?)
	local def, item = CharacterService:GetWeapon(player)
	local school = if def and LOOKS[def.School] then def.School else DEFAULT_SCHOOL
	local tier = math.max(math.floor(if def then tonumber(def.Tier) or 0 else 0), 0)
	local enhance = if item then tonumber(item.Enhance) or 0 else 0
	local asset = if def and type(def.Asset) == "string" and def.Asset ~= "" then def.Asset else nil
	local shieldAsset = if def and type(def.ShieldAsset) == "string" and def.ShieldAsset ~= ""
		then def.ShieldAsset
		else nil
	local look = LOOKS[school][math.min(tier, MAX_LOOK_TIER)]
	return school, look, enhance, math.min(tier, MAX_ASSET_TIER), asset, shieldAsset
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

-- Sword and daggers: out of the fist, pointing forward (the hand's -Z), then raised by shape.Raise and turned outward
-- by BLADE_POSE.Outward; with BLADE_POSE.Flat the blade is rolled about its own axis, its wide axis across the fist.
local function bladeBase(hand: BasePart, attachmentName: string, shape: any): CFrame
	local side = if string.sub(attachmentName, 1, 4) == "Left" then -1 else 1
	local base = CFrame.new(gripPosition(hand, attachmentName))
		* CFrame.Angles(0, -side * BLADE_POSE.Outward, 0)
		* CFrame.Angles(-math.pi / 2 + shape.Raise, 0, 0)
	return if BLADE_POSE.Flat then base * CFrame.Angles(0, math.pi / 2, 0) else base
end

-- Bow: in the left hand, just outside it, top limb tilted forward by BOW.CarryTilt, string and limb tips toward the
-- archer (the hand's +Z, tilted up with the bow).
local function bowBase(hand: BasePart): CFrame
	return CFrame.new(gripPosition(hand, "LeftGripAttachment") + Vector3.new(-(hand.Size.X / 2 + BOW.SideGap), 0, 0))
		* CFrame.Angles(-BOW.CarryTilt, 0, 0)
end

-- Staff: upright in the right hand, in front of the arm, its wide axis turned side-to-side by STAFF.Turn.
local function staffBase(hand: BasePart): CFrame
	return CFrame.new(gripPosition(hand, "RightGripAttachment") + Vector3.new(0, 0, -(hand.Size.Z / 2)))
		* CFrame.Angles(0, STAFF.Turn, 0)
end

-- Shield (CONTRACTS convention frame): back face on the outside (-X) of the left forearm plus SHIELD.Gap, front (-Z)
-- facing away from the arm and turned SHIELD.ForwardCant toward the arm's front (-Z), the shield's up along the arm.
local function shieldBase(arm: BasePart): CFrame
	return CFrame.new(-(arm.Size.X / 2 + SHIELD.Gap), 0, 0) * CFrame.Angles(0, math.pi / 2 - SHIELD.ForwardCant, 0)
end

-- 3D weapon models ----------------------------------------------------------------

-- ServerStorage.Assets.Weapons[name] if it is a Model holding a BasePart "Mesh", without warning.
local function findWeaponTemplate(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Weapons") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	if template and template:IsA("Model") then
		local mesh = template:FindFirstChild("Mesh")
		if mesh and mesh:IsA("BasePart") then
			return template
		end
	end
	return nil
end

-- As findWeaponTemplate, but warns once per missing name.
local function weaponTemplate(name: string): Model?
	local template = findWeaponTemplate(name)
	if not template and not warnedAssets[name] then
		warnedAssets[name] = true
		warn(("[Character] Weapon asset ServerStorage.Assets.Weapons.%s is missing; using placeholder parts"):format(name))
	end
	return template
end

-- The definition's own model name `override` if that asset exists, else `fallback` (the clamped "<School>_<n>" or
-- "Shield_<n>"); a missing override warns once.
local function resolveAsset(override: string?, fallback: string): string
	if not override or override == fallback then
		return fallback
	end
	if findWeaponTemplate(override) then
		return override
	end
	if not warnedAssets[override] then
		warnedAssets[override] = true
		warn(("[Character] Weapon asset ServerStorage.Assets.Weapons.%s is missing; using %s"):format(override, fallback))
	end
	return fallback
end

-- Correction from the CONTRACTS shield frame to the asset's own pivot (see SHIELD.AssetFrontIsPlusZ): turned 180
-- degrees about the pivot's up, then moved out by the mesh's depth behind its pivot, so the strap side (pivot -Z)
-- lands on the convention's back face and the boss faces -Z. Identity when the asset follows the convention.
local function shieldAssetFix(name: string): CFrame
	local template = if SHIELD.AssetFrontIsPlusZ then findWeaponTemplate(name) else nil
	if not template then
		return CFrame.identity
	end
	local mesh = template:FindFirstChild("Mesh") :: BasePart
	local pivot = template:GetPivot()
	local half = mesh.Size / 2
	local zMin = 0
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local corner = mesh.CFrame:PointToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
				zMin = math.min(zMin, pivot:PointToObjectSpace(corner).Z)
			end
		end
	end
	return CFrame.new(0, 0, zMin) * CFrame.Angles(0, math.pi, 0)
end

-- Clones asset `name` as `modelName`, pivots it to anchor.CFrame * offset * fix, unanchors it and welds every part to
-- `anchor` with a WeldConstraint, then parents it to `character`. Returns its Mesh, or nil if the asset is missing.
-- The clone carries, for the client's first-person view (FirstPersonController): WeaponKind (`kind`: Sword, Shield,
-- Daggers, Bow or Staff, whatever the asset is called), WeaponHand ("Left"/"Right"), WeaponAnchor (the anchor part's
-- name) and WeaponPivot (`offset`: the CONTRACTS convention frame in the anchor's space, before `fix`). The model's own
-- WorldPivot goes stale once the welded parts move, so use these instead of GetPivot. `fix` corrects an asset whose
-- pivot breaks the convention (shieldAssetFix); default identity.
local function placeAsset(
	name: string,
	kind: string,
	modelName: string,
	anchor: BasePart,
	offset: CFrame,
	character: Model,
	fix: CFrame?
): BasePart?
	local template = weaponTemplate(name)
	if not template then
		return nil
	end
	local clone = template:Clone()
	clone.Name = modelName
	clone:SetAttribute(PLACEHOLDER_ATTRIBUTE, true) -- the rebuild cleanup removes every model with this attribute
	clone:SetAttribute("WeaponKind", kind)
	clone:SetAttribute("WeaponHand", if string.find(anchor.Name, "Left", 1, true) then "Left" else "Right")
	clone:SetAttribute("WeaponAnchor", anchor.Name)
	clone:SetAttribute("WeaponPivot", offset)
	clone:PivotTo(anchor.CFrame * offset * (fix or CFrame.identity))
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
	local base = bladeBase(hand, attachmentName, shape)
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
	local school, look, enhance, assetTier, assetOverride, shieldOverride = primaryLook(player)
	local assetName = resolveAsset(assetOverride, school .. "_" .. assetTier)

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
					school,
					"WeaponDaggerRight",
					rightHand,
					bladeBase(rightHand, "RightGripAttachment", DAGGER),
					character
				)
				if mesh then
					addEnhanceLight(mesh, enhance)
				end
			end
			if leftHand then
				local mesh = placeAsset(
					assetName,
					school,
					"WeaponDaggerLeft",
					leftHand,
					bladeBase(leftHand, "LeftGripAttachment", DAGGER),
					character
				)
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
			local mesh = placeAsset(assetName, school, "WeaponBow", leftHand, bowBase(leftHand), character)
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
			local mesh = placeAsset(assetName, school, "WeaponStaff", rightHand, staffBase(rightHand), character)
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
				school,
				"WeaponSword",
				rightHand,
				bladeBase(rightHand, "RightGripAttachment", SWORD),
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
			local shieldName = resolveAsset(shieldOverride, SHIELD_ASSET .. "_" .. assetTier)
			local mesh = placeAsset(
				shieldName,
				SHIELD_ASSET,
				"WeaponShield",
				leftArm,
				shieldBase(leftArm),
				character,
				shieldAssetFix(shieldName)
			)
			if not mesh then
				local model = newWeaponModel("PlaceholderShield")
				addShield(leftArm, look, model)
				model.Parent = character
			end
		end
	end
end

-- Loadout changed: rebuild welds and stats, then replicate.
-- Armour (PLAN-1.0 stage 3; GDD 3.1, 7.1; CONTRACTS "Armour") -------------------------------------------------------
-- Profile Armor = { Helmet?, Chest?, Boots?, Accessory? } (item guids). Stats join GetStats through
-- Formulas.ArmorStats (quality and enhance scale them). Pieces are rigid parts welded to the R15 body part they
-- cover (Massless, no collision or queries), so the character animates as usual; ServerStorage.Assets.Armor[def.Asset]
-- if it exists, else a code-built stand-in in the set's colours. Settings.Appearance.HideArmor: no armour parts, the
-- stats stay. Armour goes on top of the Look (outfit and hair, see "Look" below); a shown helmet whose def.Hides lists
-- "Hair" hides the hair.

local ARMOR_SLOTS = { "Helmet", "Chest", "Boots", "Accessory" }
local ARMOR_SLOT_SET: { [string]: boolean } = { Helmet = true, Chest = true, Boots = true, Accessory = true }
local ARMOR_ATTRIBUTE = "ArmorPiece" -- on each armour Model: its slot
local ARMOR_PART_ATTRIBUTE = "ArmorBodyPart" -- on each armour part: the body part it is welded to
local MSG_ARMOR_COMBAT = "You can't change armour in combat."
local MSG_ARMOR_NOT_OWNED = "You don't have that armour."

local armorModule = Shared:WaitForChild("Data"):FindFirstChild("Armor")
local ArmorData: any = if armorModule and armorModule:IsA("ModuleScript")
	then require(armorModule) :: any
	else { Items = {}, Sets = {} }
local ArmorItems: { [string]: any } = ArmorData.Items or {}
local ArmorSets: { [string]: any } = ArmorData.Sets or {}

-- Stand-in shapes per set and slot: each bit is a part on body part `On`, sized `Scale` x the body part's size,
-- centred at `At` x the size (body-part space: +X right, +Y up, -Z front), turned `Turn` degrees (X, Y, Z), coloured
-- by its `Role` (Base, Trim, Accent; the set's Look per tier). `Tier2` bits appear only on tier 2 pieces. No crosses,
-- no hoods, no wood: crests, plates, studs and rune diamonds.
type Bit = { On: string, Scale: Vector3, At: Vector3, Role: string, Turn: Vector3?, Tier2: boolean?, Neon: boolean? }

local function bit(on: string, scale: Vector3, at: Vector3, role: string, extra: { [string]: any }?): Bit
	local b: Bit = { On = on, Scale = scale, At = at, Role = role }
	if extra then
		b.Turn = extra.Turn
		b.Tier2 = extra.Tier2
		b.Neon = extra.Neon
	end
	return b
end

local V = Vector3.new
local DIAMOND = V(0, 0, 45)
local SIDES = { "Left", "Right" }

-- Adds the same bit on the left and right body part (`part` without its side prefix, e.g. "UpperArm").
local function pair(list: { Bit }, part: string, scale: Vector3, at: Vector3, role: string, extra: { [string]: any }?)
	for _, side in SIDES do
		table.insert(list, bit(side .. part, scale, at, role, extra))
	end
end

local function standInShapes(): { [string]: { [string]: { Bit } } }
	local shapes: { [string]: { [string]: { Bit } } } = { Heavy = {}, Light = {}, Arcane = {} }

	-- Heavy: closed helm with a crest fin, breastplate, layered pauldrons, plated boots. Broad and angular.
	shapes.Heavy.Helmet = {
		bit("Head", V(1.18, 1.12, 1.18), V(0, 0.04, 0), "Base"),
		bit("Head", V(0.92, 0.1, 0.06), V(0, 0.06, -0.6), "Trim"), -- visor slit
		bit("Head", V(0.12, 0.36, 1.05), V(0, 0.68, 0.02), "Accent"), -- crest fin
		bit("Head", V(1.22, 0.1, 1.22), V(0, -0.42, 0), "Trim", { Tier2 = true }), -- gorget rim
	}
	local heavyChest = {
		bit("UpperTorso", V(1.1, 1.04, 1.28), V(0, 0, 0), "Base"),
		bit("UpperTorso", V(0.22, 0.22, 0.08), V(0, 0.12, -0.66), "Accent", { Turn = DIAMOND }), -- rune diamond
		bit("LowerTorso", V(1.14, 1.3, 1.32), V(0, 0, 0), "Trim"), -- belt
		bit("LowerTorso", V(1.0, 1.8, 0.1), V(0, -1.0, -0.66), "Base"), -- fauld plate
	}
	pair(heavyChest, "UpperArm", V(1.55, 0.42, 1.5), V(0, 0.4, 0), "Base") -- pauldron
	pair(heavyChest, "UpperArm", V(1.6, 0.1, 1.55), V(0, 0.2, 0), "Accent") -- pauldron rim
	pair(heavyChest, "UpperArm", V(1.4, 0.3, 1.35), V(0, 0.62, 0), "Trim", { Tier2 = true }) -- second plate
	shapes.Heavy.Chest = heavyChest
	local heavyBoots = {}
	pair(heavyBoots, "Foot", V(1.18, 1.3, 1.14), V(0, 0.05, -0.03), "Base") -- sabaton
	pair(heavyBoots, "LowerLeg", V(1.16, 0.92, 1.2), V(0, 0, 0), "Base") -- greave
	pair(heavyBoots, "LowerLeg", V(0.62, 0.24, 0.3), V(0, 0.46, -0.5), "Trim") -- knee cop
	pair(heavyBoots, "LowerLeg", V(0.2, 0.2, 0.06), V(0, 0.1, -0.62), "Accent", { Tier2 = true, Turn = DIAMOND })
	shapes.Heavy.Boots = heavyBoots

	-- Light: open cap with a brow band, fitted jerkin with one diagonal baldric, wrapped boots. Slim and asymmetric.
	shapes.Light.Helmet = {
		bit("Head", V(1.08, 0.48, 1.08), V(0, 0.3, 0.02), "Base"),
		bit("Head", V(1.11, 0.1, 1.11), V(0, 0.08, 0), "Trim"), -- brow band
		bit("Head", V(0.14, 0.14, 0.06), V(0, 0.1, -0.57), "Accent", { Turn = DIAMOND }),
		bit("Head", V(0.7, 0.08, 0.06), V(0, -0.02, -0.56), "Trim", { Tier2 = true }), -- half mask edge
	}
	local lightChest = {
		bit("UpperTorso", V(1.05, 1.02, 1.14), V(0, 0, 0), "Base"),
		bit("UpperTorso", V(0.16, 1.25, 1.18), V(0, 0, 0), "Trim", { Turn = V(0, 0, 32) }), -- diagonal baldric
		bit("LowerTorso", V(1.08, 1.1, 1.2), V(0, 0, 0), "Trim"), -- belt
		bit("LowerTorso", V(0.18, 0.5, 0.08), V(0.3, -0.2, -0.62), "Accent"), -- buckle tag
		bit("LeftUpperArm", V(1.25, 0.32, 1.22), V(0, 0.42, 0), "Base"), -- one shoulder guard (asymmetric)
		bit("RightUpperArm", V(1.22, 0.3, 1.2), V(0, 0.42, 0), "Trim", { Tier2 = true }),
	}
	pair(lightChest, "LowerArm", V(1.12, 0.5, 1.12), V(0, -0.1, 0), "Base", { Tier2 = true }) -- bracers
	shapes.Light.Chest = lightChest
	local lightBoots = {}
	pair(lightBoots, "Foot", V(1.1, 1.22, 1.08), V(0, 0.04, -0.02), "Base")
	pair(lightBoots, "LowerLeg", V(1.1, 0.62, 1.1), V(0, -0.16, 0), "Base") -- wrap
	pair(lightBoots, "LowerLeg", V(1.15, 0.1, 1.15), V(0, 0.18, 0), "Trim") -- cuff
	pair(lightBoots, "LowerLeg", V(0.12, 0.12, 0.06), V(0.2, 0.0, -0.58), "Accent", { Tier2 = true, Turn = DIAMOND })
	shapes.Light.Boots = lightBoots

	-- Arcane: circlet with a gem (no hood), vestment with a high collar and long front and back panels, soft boots.
	-- Tall and flowing; T2 gems glow.
	shapes.Arcane.Helmet = {
		bit("Head", V(1.06, 0.1, 1.06), V(0, 0.24, 0), "Trim"),
		bit("Head", V(0.2, 0.2, 0.07), V(0, 0.26, -0.56), "Accent", { Turn = DIAMOND }),
		bit("Head", V(0.2, 0.2, 0.07), V(0, 0.26, -0.56), "Accent", { Turn = DIAMOND, Tier2 = true, Neon = true }),
		bit("Head", V(0.1, 0.34, 0.06), V(0, 0.48, -0.53), "Trim", { Tier2 = true }), -- upright crown point
	}
	local arcaneChest = {
		bit("UpperTorso", V(1.04, 1.02, 1.12), V(0, 0, 0), "Base"),
		bit("UpperTorso", V(1.16, 0.22, 1.22), V(0, 0.46, 0), "Trim"), -- high collar
		bit("UpperTorso", V(0.2, 0.2, 0.07), V(0, 0.18, -0.6), "Accent", { Turn = DIAMOND }),
		bit("LowerTorso", V(1.06, 1.1, 1.16), V(0, 0, 0), "Trim"), -- sash
		bit("LowerTorso", V(0.55, 3.2, 0.08), V(0, -1.4, -0.6), "Base"), -- front panel
		bit("LowerTorso", V(0.62, 3.0, 0.08), V(0, -1.3, 0.6), "Base"), -- back panel
		bit("LowerTorso", V(0.14, 3.0, 0.09), V(0, -1.4, -0.62), "Accent", { Tier2 = true, Neon = true }), -- rune line
	}
	pair(arcaneChest, "UpperArm", V(1.18, 0.16, 1.18), V(0, 0.45, 0), "Trim") -- shoulder discs
	pair(arcaneChest, "LowerArm", V(1.22, 0.4, 1.22), V(0, -0.2, 0), "Base", { Tier2 = true }) -- flared cuffs
	shapes.Arcane.Chest = arcaneChest
	local arcaneBoots = {}
	pair(arcaneBoots, "Foot", V(1.08, 1.18, 1.06), V(0, 0.03, -0.02), "Base")
	pair(arcaneBoots, "LowerLeg", V(1.1, 0.14, 1.1), V(0, -0.38, 0), "Trim") -- cuff
	local gem = { Tier2 = true, Neon = true, Turn = DIAMOND }
	pair(arcaneBoots, "Foot", V(0.14, 0.14, 0.06), V(0, 0.1, -0.55), "Accent", gem)
	shapes.Arcane.Boots = arcaneBoots
	return shapes
end

local STAND_INS = standInShapes()

type ArmorPiece = { Slot: string, Def: any, Item: any }

-- The definition of an armour item id, or nil (weapons and unknown ids).
local function armorDef(id: any): any
	local def = if type(id) == "string" then ArmorItems[id] else nil
	return if type(def) == "table" and ARMOR_SLOT_SET[def.Slot] then def else nil
end

-- The equipped pieces whose items still exist and fit their slot, in ARMOR_SLOTS order.
local function equippedArmor(data: any): { ArmorPiece }
	local pieces: { ArmorPiece } = {}
	local armor = data.Armor
	local items = data.Inventory and data.Inventory.Items
	if type(armor) ~= "table" or type(items) ~= "table" then
		return pieces
	end
	for _, slot in ARMOR_SLOTS do
		local guid = armor[slot]
		local item = if type(guid) == "string" then items[guid] else nil
		local def = if type(item) == "table" then armorDef(item.Id) else nil
		if def and def.Slot == slot then
			table.insert(pieces, { Slot = slot, Def = def, Item = item })
		end
	end
	return pieces
end

-- Flat stat bonuses of the equipped armour (Formulas.ArmorStats once the coordinator has added it).
local function armorGear(data: any): { [string]: number }?
	local formulas: any = Formulas
	if type(formulas.ArmorStats) ~= "function" then
		return nil
	end
	local list = {}
	for _, piece in equippedArmor(data) do
		table.insert(list, { Def = piece.Def, Quality = piece.Item.Quality, Enhance = piece.Item.Enhance })
	end
	return formulas.ArmorStats(list)
end

-- On load: drops armour guids that are missing, not armour, in the wrong slot or equipped twice.
local function repairArmor(player: Player, data: any)
	if type(data.Armor) ~= "table" then
		data.Armor = {}
	end
	local armor = data.Armor
	local items = data.Inventory.Items
	local changed = false
	local seen: { [string]: boolean } = {}
	for key, guid in armor do
		local item = if type(guid) == "string" then items[guid] else nil
		local def = if type(item) == "table" then armorDef(item.Id) else nil
		if not ARMOR_SLOT_SET[key] or not def or def.Slot ~= key or seen[guid] then
			armor[key] = nil
			changed = true
		else
			seen[guid] = true
		end
	end
	if changed then
		PlayerDataService:Replicate(player, "Armor")
	end
end

-- Settings.Appearance.HideArmor: true = no armour models on this player (for everyone); stats stay.
local function hidesArmor(data: any): boolean
	local settings = if data then data.Settings else nil
	local appearance = if type(settings) == "table" then settings.Appearance else nil
	return type(appearance) == "table" and appearance.HideArmor == true
end

-- Armour visuals ------------------------------------------------------------------------

local function bodyPart(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

-- Makes `part` a weightless, non-colliding shell welded to `body`.
local function shellPart(part: BasePart, body: BasePart, parent: Instance)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	part:SetAttribute(ARMOR_PART_ATTRIBUTE, body.Name)
	part.Parent = parent
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = part
	weld.Parent = part
end

local function materialOf(name: any): Enum.Material
	local ok, material = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and typeof(material) == "EnumItem" then material else Enum.Material.SmoothPlastic
end

-- Code-built stand-in for `def` on `character` (STAND_INS[def.Set][def.Slot]).
local function buildStandIn(model: Model, character: Model, def: any)
	local shapes = STAND_INS[def.Set] and STAND_INS[def.Set][def.Slot]
	local set = ArmorSets[def.Set]
	local look = if set and set.Look then (set.Look[def.Tier] or set.Look[1]) else nil
	if not shapes or not look then
		return
	end
	local material = materialOf(look.Material)
	for index, b in shapes do
		if b.Tier2 and (tonumber(def.Tier) or 1) < 2 then
			continue
		end
		local body = bodyPart(character, b.On)
		if body then
			local part = Instance.new("Part")
			part.Name = ("%s_%d"):format(b.On, index)
			part.Size = body.Size * b.Scale
			local turn = b.Turn or Vector3.zero
			part.CFrame = body.CFrame
				* CFrame.new(body.Size * b.At)
				* CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
			part.Color = look[b.Role] or look.Base
			part.Material = if b.Neon
				then Enum.Material.Neon
				elseif b.Role == "Base" then material
				else Enum.Material.Metal
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			shellPart(part, body, model)
		end
	end
end

-- ServerStorage.Assets.Armor[name]: a Model holding one child Model per body part, named after it (e.g. UpperTorso),
-- whose WorldPivot is that body part's CFrame on the reference rig and whose Vector3 attribute RefSize is that body
-- part's size there. nil if missing (the stand-in is used, no warning: the models come later).
local function armorTemplate(name: any): Model?
	if type(name) ~= "string" then
		return nil
	end
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Armor") else nil
	local template = if folder then folder:FindFirstChild(name) else nil
	return if template and template:IsA("Model") then template else nil
end

-- Fits a 3D armour asset: every part of a body-part group is placed relative to the real body part and scaled per
-- axis by real size / RefSize, so the same model fits slim and blocky bodies.
local function buildFromAsset(model: Model, character: Model, template: Model)
	for _, group in template:GetChildren() do
		local body = if group:IsA("Model") then bodyPart(character, group.Name) else nil
		local refSize = group:GetAttribute("RefSize")
		if body and typeof(refSize) == "Vector3" and refSize.X > 0 and refSize.Y > 0 and refSize.Z > 0 then
			local ratio = body.Size / refSize
			local pivot = (group :: Model):GetPivot()
			for _, source in group:GetDescendants() do
				if source:IsA("BasePart") then
					local offset = pivot:ToObjectSpace(source.CFrame)
					local part = source:Clone()
					for _, child in part:GetChildren() do
						if child:IsA("JointInstance") or child:IsA("WeldConstraint") then
							child:Destroy()
						end
					end
					part.Size = source.Size * ratio
					part.CFrame = body.CFrame * CFrame.new(offset.Position * ratio) * offset.Rotation
					shellPart(part, body, model)
				end
			end
		end
	end
end

-- Look: the game's own avatar (owner decision 2026-12-23) ------------------------------------------------------------
-- Everyone spawns with one standard R15 body (Looks.Body: fixed scales and body parts, no Roblox avatar, clothing,
-- accessories or animation packs): spawnCharacter loads it through Player:LoadCharacterWithHumanoidDescriptionAsync.
-- On top, per player (profile Look, ids into Data/Looks): skin colour, an outfit (the look underneath armour; body
-- colours plus outfit parts, or Shirt / Pants assets), hair (a model from ServerStorage.Assets.Hair, a catalog hair
-- accessory id, or a code-built stand-in, tinted by HairColor), a face (Roblox face id, or our own face and eye decals
-- with the eyes tinted by EyeColor). Armour goes over the outfit: an outfit part with Cover = slot is left out while
-- that armour slot is shown, and a helmet whose def.Hides has "Hair" hides the hair.

local LOOK_ATTRIBUTE = "LookPiece" -- on each Look Model: "Hair" or "Outfit"
local LOOK_DECAL_FACE = "LookFace"
local LOOK_DECAL_EYES = "LookEyes"
local MSG_LOOK_COMBAT = "You can't change your look in combat."
local MSG_OUTFIT_NEW = "New outfit: %s. Change outfits at the Inn mirror."

local looksModule = Shared:WaitForChild("Data"):FindFirstChild("Looks")
local LooksData: any = if looksModule and looksModule:IsA("ModuleScript") then require(looksModule) :: any else {}

-- Used when Data/Looks is missing or lacks an entry: a plain traveller with short brown hair and the default face.
local BUILTIN_LOOK = {
	Body = {
		-- Heroic, stylized: a little taller and broader than classic R15, between the block figure and Rthro realism.
		-- TODO(A, after the render pass): tune with screenshots; the owner approves.
		Scales = { HeightScale = 1.05, WidthScale = 1.05, DepthScale = 1.0, HeadScale = 1.0, BodyTypeScale = 0.3,
			ProportionScale = 0 },
		Parts = { Head = 0, Torso = 0, LeftArm = 0, RightArm = 0, LeftLeg = 0, RightLeg = 0 }, -- 0 = Roblox default
	},
	Default = { Hair = "hair_01", HairColor = "hc_brown", Face = "face_01", EyeColor = "eye_brown", Skin = "skin_06",
		Outfit = "outfit_traveller" },
	Hair = { hair_01 = { Name = "Short", StandIn = "Short" } },
	HairColor = { hc_brown = { Name = "Brown", Color = Color3.fromRGB(96, 64, 40) } },
	Face = { face_01 = { Name = "Default" } },
	EyeColor = { eye_brown = { Name = "Brown", Color = Color3.fromRGB(92, 62, 38) } },
	Skin = { skin_06 = { Name = "Warm", Color = Color3.fromRGB(204, 150, 112) } },
	Outfit = {
		outfit_traveller = {
			Name = "Traveller's clothes",
			Torso = Color3.fromRGB(214, 200, 172), -- undyed linen
			Legs = Color3.fromRGB(112, 84, 60), -- brown trousers
			Trim = Color3.fromRGB(86, 62, 44),
			Accent = Color3.fromRGB(150, 120, 80),
			StandIn = "Traveller",
		},
	},
	SchoolOutfit = {},
}

local LOOK_KINDS = { "Hair", "HairColor", "Face", "EyeColor", "Skin", "Outfit" }

-- instance[name] if that member exists (newer Async APIs), else nil. Indexing a missing member throws, hence pcall.
local function member(instance: Instance, name: string): any
	local ok, value = pcall(function()
		return (instance :: any)[name]
	end)
	return if ok then value else nil
end

local function looksTable(kind: string): { [string]: any }
	local fromData = LooksData[kind]
	return if type(fromData) == "table" then fromData else (BUILTIN_LOOK :: any)[kind]
end

local function defaultLookId(kind: string): string
	local defaults = if type(LooksData.Default) == "table" then LooksData.Default else BUILTIN_LOOK.Default
	return defaults[kind] or (BUILTIN_LOOK.Default :: any)[kind]
end

-- The entry for `id` of `kind`, else the default entry, else the built-in one.
local function lookEntry(kind: string, id: any): any
	local list = looksTable(kind)
	local entry = if type(id) == "string" and list then list[id] else nil
	if type(entry) ~= "table" and list then
		entry = list[defaultLookId(kind)]
	end
	if type(entry) ~= "table" then
		local builtin = (BUILTIN_LOOK :: any)[kind]
		entry = builtin[(BUILTIN_LOOK.Default :: any)[kind]]
	end
	return entry
end

local function isLookId(kind: string, id: any): boolean
	local list = looksTable(kind)
	return type(id) == "string" and list ~= nil and type(list[id]) == "table"
end

-- On load: unknown Look ids fall back to the default, the default outfit is always owned, an outfit not owned is
-- replaced (E's repair rules).
local function repairLook(player: Player, data: any)
	local changed = false
	if type(data.Look) ~= "table" then
		data.Look = { Chosen = false }
		changed = true
	end
	if type(data.Outfits) ~= "table" then
		data.Outfits = {}
	end
	local look = data.Look
	for _, kind in LOOK_KINDS do
		if not isLookId(kind, look[kind]) then
			look[kind] = defaultLookId(kind)
			changed = true
		end
	end
	local defaultOutfit = defaultLookId("Outfit")
	if data.Outfits[defaultOutfit] ~= true then
		data.Outfits[defaultOutfit] = true
		PlayerDataService:Replicate(player, "Outfits")
	end
	if data.Outfits[look.Outfit] ~= true then
		look.Outfit = defaultOutfit
		changed = true
	end
	if type(look.Chosen) ~= "boolean" then
		look.Chosen = false
		changed = true
	end
	if changed then
		PlayerDataService:Replicate(player, "Look")
	end
end

local BODY_COLOR_FIELDS = {
	Head = "HeadColor",
	Torso = "TorsoColor",
	LeftArm = "LeftArmColor",
	RightArm = "RightArmColor",
	LeftLeg = "LeftLegColor",
	RightLeg = "RightLegColor",
}

-- Body colours for a Look: skin on the head and arms (hands), outfit colours on the torso and legs.
local function lookColors(look: any): { [string]: Color3 }
	local skin = lookEntry("Skin", look.Skin).Color or Color3.fromRGB(204, 150, 112)
	local outfit = lookEntry("Outfit", look.Outfit)
	return {
		Head = skin,
		Torso = outfit.Torso or skin,
		LeftArm = outfit.Arms or skin,
		RightArm = outfit.Arms or skin,
		LeftLeg = outfit.Legs or skin,
		RightLeg = outfit.Legs or skin,
	}
end

-- The HumanoidDescription of the standard body wearing `look`. Built from scratch, so nothing of the player's Roblox
-- avatar is in it: no clothing, accessories, body parts, scales or animation packs (animations 0 = defaults).
local function buildDescription(look: any): HumanoidDescription
	local body = if type(LooksData.Body) == "table" then LooksData.Body else BUILTIN_LOOK.Body
	local desc = Instance.new("HumanoidDescription")
	local scales = body.Scales or BUILTIN_LOOK.Body.Scales
	for field, value in BUILTIN_LOOK.Body.Scales :: any do
		(desc :: any)[field] = tonumber(scales[field]) or value
	end
	local parts = body.Parts or BUILTIN_LOOK.Body.Parts
	for field in BUILTIN_LOOK.Body.Parts :: any do
		(desc :: any)[field] = tonumber(parts[field]) or 0
	end
	for field, color in lookColors(look) do
		(desc :: any)[BODY_COLOR_FIELDS[field]] = color
	end
	local face = lookEntry("Face", look.Face)
	desc.Face = tonumber(face.FaceId) or 0
	local outfit = lookEntry("Outfit", look.Outfit)
	desc.Shirt = tonumber(outfit.Shirt) or 0
	desc.Pants = tonumber(outfit.Pants) or 0
	desc.GraphicTShirt = 0
	local hair = lookEntry("Hair", look.Hair)
	desc.HairAccessory = if tonumber(hair.AccessoryId) then tostring(hair.AccessoryId) else ""
	return desc
end

-- Hair and outfit stand-ins (no models yet). Same bit format as the armour stand-ins; Cover = the armour slot that
-- hides this outfit part while shown.
type LookBit = { On: string, Scale: Vector3, At: Vector3, Role: string, Turn: Vector3?, Cover: string? }

local function lookBit(on: string, scale: Vector3, at: Vector3, role: string, cover: string?, turn: Vector3?): LookBit
	return { On = on, Scale = scale, At = at, Role = role, Cover = cover, Turn = turn }
end

local HAIR_STAND_INS: { [string]: { LookBit } } = {
	Short = {
		lookBit("Head", Vector3.new(1.08, 0.42, 1.1), Vector3.new(0, 0.33, 0.03), "Hair"),
		lookBit("Head", Vector3.new(1.06, 0.5, 0.24), Vector3.new(0, 0.06, 0.45), "Hair"),
	},
	Long = {
		lookBit("Head", Vector3.new(1.08, 0.42, 1.1), Vector3.new(0, 0.33, 0.03), "Hair"),
		lookBit("Head", Vector3.new(1.02, 1.3, 0.22), Vector3.new(0, -0.3, 0.5), "Hair"),
	},
	Tied = {
		lookBit("Head", Vector3.new(1.08, 0.42, 1.1), Vector3.new(0, 0.33, 0.03), "Hair"),
		lookBit("Head", Vector3.new(0.36, 0.36, 0.36), Vector3.new(0, 0.32, 0.62), "Hair"),
	},
}

local OUTFIT_STAND_INS: { [string]: { LookBit } } = {
	Traveller = { -- linen shirt, belt, travel cloak, worn boots
		lookBit("LowerTorso", Vector3.new(1.06, 0.9, 1.12), Vector3.zero, "Trim", "Chest"),
		lookBit("UpperTorso", Vector3.new(1.0, 1.15, 0.12), Vector3.new(0, -0.12, 0.56), "Accent"), -- cloak
		lookBit("UpperTorso", Vector3.new(1.12, 0.18, 1.18), Vector3.new(0, 0.46, 0), "Accent", "Chest"), -- collar
		lookBit("LeftFoot", Vector3.new(1.08, 1.15, 1.06), Vector3.zero, "Trim", "Boots"),
		lookBit("RightFoot", Vector3.new(1.08, 1.15, 1.06), Vector3.zero, "Trim", "Boots"),
	},
	Tabard = { -- Sword: red tabard over mail, one steel shoulder plate, belt, steel-toed boots
		lookBit("UpperTorso", Vector3.new(0.6, 1.0, 0.08), Vector3.new(0, 0, -0.56), "Accent", "Chest"),
		lookBit("LowerTorso", Vector3.new(0.6, 2.4, 0.08), Vector3.new(0, -0.9, -0.56), "Accent", "Chest"),
		lookBit("LowerTorso", Vector3.new(1.06, 0.9, 1.12), Vector3.zero, "Trim", "Chest"),
		lookBit("LeftUpperArm", Vector3.new(1.35, 0.35, 1.3), Vector3.new(0, 0.42, 0), "Metal", "Chest"),
		lookBit("LeftFoot", Vector3.new(1.08, 1.15, 1.06), Vector3.zero, "Trim", "Boots"),
		lookBit("RightFoot", Vector3.new(1.08, 1.15, 1.06), Vector3.zero, "Trim", "Boots"),
	},
	Leathers = { -- Daggers: violet jerkin, high collar, wrist wraps, soft boots (no hood)
		lookBit("UpperTorso", Vector3.new(1.14, 0.3, 1.2), Vector3.new(0, 0.48, 0), "Accent", "Chest"),
		lookBit("LowerTorso", Vector3.new(1.06, 0.9, 1.12), Vector3.zero, "Trim", "Chest"),
		lookBit("LeftLowerArm", Vector3.new(1.1, 0.5, 1.1), Vector3.new(0, -0.2, 0), "Trim", "Chest"),
		lookBit("RightLowerArm", Vector3.new(1.1, 0.5, 1.1), Vector3.new(0, -0.2, 0), "Trim", "Chest"),
		lookBit("LeftFoot", Vector3.new(1.06, 1.12, 1.04), Vector3.zero, "Trim", "Boots"),
		lookBit("RightFoot", Vector3.new(1.06, 1.12, 1.04), Vector3.zero, "Trim", "Boots"),
	},
	Cloak = { -- Bow: green half-cloak with a raised collar, quiver strap, bracers, laced boots (no hood)
		lookBit("UpperTorso", Vector3.new(1.05, 1.1, 0.12), Vector3.new(0, -0.1, 0.56), "Accent"),
		lookBit("UpperTorso", Vector3.new(1.14, 0.3, 1.2), Vector3.new(0, 0.48, 0), "Accent", "Chest"),
		lookBit("UpperTorso", Vector3.new(0.14, 1.25, 1.16), Vector3.zero, "Trim", "Chest", Vector3.new(0, 0, -32)),
		lookBit("LeftLowerArm", Vector3.new(1.1, 0.5, 1.1), Vector3.new(0, -0.2, 0), "Trim", "Chest"),
		lookBit("RightLowerArm", Vector3.new(1.1, 0.5, 1.1), Vector3.new(0, -0.2, 0), "Trim", "Chest"),
		lookBit("LeftFoot", Vector3.new(1.08, 1.15, 1.06), Vector3.zero, "Trim", "Boots"),
		lookBit("RightFoot", Vector3.new(1.08, 1.15, 1.06), Vector3.zero, "Trim", "Boots"),
	},
	Robe = { -- Staff: short belted coat-robe over trousers, rune trim on the cuffs (open-faced, no hood)
		lookBit("LowerTorso", Vector3.new(1.1, 2.6, 1.16), Vector3.new(0, -0.8, 0), "Accent", "Chest"),
		lookBit("LowerTorso", Vector3.new(1.14, 0.9, 1.2), Vector3.zero, "Trim", "Chest"), -- sash
		lookBit("LeftLowerArm", Vector3.new(1.16, 0.3, 1.16), Vector3.new(0, -0.32, 0), "Trim", "Chest"),
		lookBit("RightLowerArm", Vector3.new(1.16, 0.3, 1.16), Vector3.new(0, -0.32, 0), "Trim", "Chest"),
		lookBit("LeftFoot", Vector3.new(1.06, 1.12, 1.04), Vector3.zero, "Trim", "Boots"),
		lookBit("RightFoot", Vector3.new(1.06, 1.12, 1.04), Vector3.zero, "Trim", "Boots"),
	},
}

local function lookPartFrom(b: LookBit, body: BasePart, color: Color3, material: Enum.Material, parent: Instance)
	local part = Instance.new("Part")
	part.Name = b.On .. "_" .. b.Role
	part.Size = body.Size * b.Scale
	local turn = b.Turn or Vector3.zero
	part.CFrame = body.CFrame
		* CFrame.new(body.Size * b.At)
		* CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	shellPart(part, body, parent)
end

-- Hair: a model from ServerStorage.Assets.Hair[entry.Model] (same body-part group format as armour models), or a
-- stand-in. A catalog AccessoryId comes in through the description instead. Parts are tinted with the hair colour
-- unless they carry the attribute KeepColor.
local function buildHair(character: Model, look: any)
	local entry = lookEntry("Hair", look.Hair)
	if tonumber(entry.AccessoryId) then
		return
	end
	local color = lookEntry("HairColor", look.HairColor).Color or Color3.fromRGB(96, 64, 40)
	local model = Instance.new("Model")
	model.Name = "Look_Hair"
	model:SetAttribute(LOOK_ATTRIBUTE, "Hair")
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Hair") else nil
	local template = if folder and type(entry.Model) == "string" then folder:FindFirstChild(entry.Model) else nil
	if template and template:IsA("Model") then
		buildFromAsset(model, character, template)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part:GetAttribute("KeepColor") ~= true then
				part.Color = color
				if part:IsA("MeshPart") and part:GetAttribute("KeepTexture") ~= true then
					part.TextureID = ""
				end
			end
		end
	elseif character:GetAttribute("FrontierHero") and character:FindFirstChild("Hair", true) then
		return -- the hero body's own hair mesh (a part named Hair, LookTint "Hair") stands in until G's styles
	else
		for _, b in HAIR_STAND_INS[entry.StandIn or "Short"] or HAIR_STAND_INS.Short do
			local body = bodyPart(character, b.On)
			if body then
				lookPartFrom(b, body, color, Enum.Material.SmoothPlastic, model)
			end
		end
	end
	model.Parent = character
end

-- Outfit parts (stand-ins; Shirt / Pants assets come through the description). Parts covered by a shown armour slot
-- are left out.
-- Outfit: a model from ServerStorage.Assets.Outfits[entry.Model] (the armour model format; a part with attribute
-- Cover = an armour slot is left out while that slot is shown, LookTint colours it), else the code-built stand-in.
-- The stand-in is never put on a hero body (its own meshes carry the outfit colours through LookTint).
local function buildOutfit(character: Model, look: any, covered: { [string]: boolean })
	local entry = lookEntry("Outfit", look.Outfit)
	local model = Instance.new("Model")
	model.Name = "Look_Outfit"
	model:SetAttribute(LOOK_ATTRIBUTE, "Outfit")
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Outfits") else nil
	local template = if folder and type(entry.Model) == "string" then folder:FindFirstChild(entry.Model) else nil
	if template and template:IsA("Model") then
		buildFromAsset(model, character, template)
		for _, part in model:GetDescendants() do
			local cover = part:GetAttribute("Cover")
			if part:IsA("BasePart") and type(cover) == "string" and covered[cover] then
				part:Destroy()
			end
		end
		model.Parent = character
		return
	end
	local bits = OUTFIT_STAND_INS[entry.StandIn or ""]
	if not bits or character:GetAttribute("FrontierHero") then
		return
	end
	for _, b in bits do
		local body = bodyPart(character, b.On)
		if body and not (b.Cover and covered[b.Cover]) then
			local color: Color3 = if b.Role == "Metal"
				then Color3.fromRGB(150, 154, 162)
				else (entry[b.Role] or entry.Trim or Color3.fromRGB(86, 62, 44))
			local material = if b.Role == "Metal" then Enum.Material.Metal else Enum.Material.Fabric
			lookPartFrom(b, body, color, material, model)
		end
	end
	model.Parent = character
end

-- Face: our own face and eye decals (entry.Texture, entry.Eyes; the eyes tinted with EyeColor) replace the default
-- face decal; a Roblox FaceId (or nothing) comes in through the description.
local function buildFace(character: Model, look: any)
	local head = bodyPart(character, "Head")
	if not head then
		return
	end
	for _, name in { LOOK_DECAL_FACE, LOOK_DECAL_EYES } do
		local old = head:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local entry = lookEntry("Face", look.Face)
	if type(entry.Texture) ~= "string" then
		return
	end
	local default = head:FindFirstChild("face")
	if default and default:IsA("Decal") then
		default:Destroy()
	end
	local face = Instance.new("Decal")
	face.Name = LOOK_DECAL_FACE
	face.Face = Enum.NormalId.Front
	face.Texture = entry.Texture
	face.Parent = head
	if type(entry.Eyes) == "string" then
		local eyes = Instance.new("Decal")
		eyes.Name = LOOK_DECAL_EYES
		eyes.Face = Enum.NormalId.Front
		eyes.Texture = entry.Eyes
		eyes.Color3 = lookEntry("EyeColor", look.EyeColor).Color or Color3.fromRGB(92, 62, 38)
		eyes.ZIndex = 2
		eyes.Parent = head
	end
end

-- Body colours on a live character (BodyColors instance, and the parts directly).
local BODY_PARTS_BY_COLOR: { [string]: { string } } = {
	Head = { "Head" },
	Torso = { "UpperTorso", "LowerTorso" },
	LeftArm = { "LeftUpperArm", "LeftLowerArm", "LeftHand" },
	RightArm = { "RightUpperArm", "RightLowerArm", "RightHand" },
	LeftLeg = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" },
	RightLeg = { "RightUpperLeg", "RightLowerLeg", "RightFoot" },
}

-- Colours a part and its SurfaceAppearance tint (SurfaceAppearance.Color, where the engine has it). A MeshPart
-- whose TextureID is set shows the texture over the colour, so tinted hero parts use a SurfaceAppearance or none.
local function tint(part: BasePart, color: Color3)
	part.Color = color
	local surface = part:FindFirstChildOfClass("SurfaceAppearance")
	if surface then
		pcall(function()
			(surface :: any).Color = color
		end)
	end
end

-- The Look palette for LookTint attributes on hero parts (any part in the character, body part or not):
-- Skin, Hair, Eyes, Torso, Arms, Legs (the outfit's body colours), Trim, Accent (the outfit's detail colours).
local function lookPalette(look: any): { [string]: Color3 }
	local colors = lookColors(look)
	local outfit = lookEntry("Outfit", look.Outfit)
	return {
		Skin = colors.Head,
		Hair = lookEntry("HairColor", look.HairColor).Color or Color3.fromRGB(96, 64, 40),
		Eyes = lookEntry("EyeColor", look.EyeColor).Color or Color3.fromRGB(92, 62, 38),
		Torso = colors.Torso,
		Arms = colors.LeftArm,
		Legs = colors.LeftLeg,
		Trim = outfit.Trim or colors.Torso,
		Accent = outfit.Accent or colors.Torso,
	}
end

local function applyBodyColors(character: Model, look: any)
	local colors = lookColors(look)
	local bodyColors = character:FindFirstChildOfClass("BodyColors")
	for field, color in colors do
		if bodyColors then
			(bodyColors :: any)[BODY_COLOR_FIELDS[field] .. "3"] = color
		end
		for _, name in BODY_PARTS_BY_COLOR[field] do
			local part = bodyPart(character, name)
			-- A hero part with its own LookTint is coloured below instead.
			if part and part:GetAttribute("LookTint") == nil then
				-- Hands stay skin even when the outfit colours the sleeves.
				tint(part, if name == "LeftHand" or name == "RightHand" then colors.Head else color)
			end
		end
	end
	local palette = lookPalette(look)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			local role = part:GetAttribute("LookTint")
			if type(role) == "string" and palette[role] then
				tint(part, palette[role])
			end
		end
	end
end

-- Rebuilds the Look pieces (outfit, hair, face, body colours) and the armour on top (no armour while HideArmor).
-- Never yields.
local function buildArmor(player: Player, character: Model)
	for _, child in character:GetChildren() do
		local ours = child:GetAttribute(ARMOR_ATTRIBUTE) ~= nil or child:GetAttribute(LOOK_ATTRIBUTE) ~= nil
		if child:IsA("Model") and ours then
			child:Destroy()
		end
	end
	local data = PlayerDataService:Get(player)
	if not data then
		return
	end
	local look = if type(data.Look) == "table" then data.Look else {}
	local pieces = if hidesArmor(data) then {} else equippedArmor(data)
	local covered: { [string]: boolean } = {}
	local hairHidden = false
	for _, piece in pieces do
		covered[piece.Slot] = true
		if type(piece.Def.Hides) == "table" and table.find(piece.Def.Hides, "Hair") then
			hairHidden = true
		end
	end

	buildFace(character, look)
	buildOutfit(character, look, covered)
	if not hairHidden then
		buildHair(character, look)
	end
	for _, piece in pieces do
		local model = Instance.new("Model")
		model.Name = "Armor_" .. piece.Slot
		model:SetAttribute(ARMOR_ATTRIBUTE, piece.Slot)
		model:SetAttribute("ArmorId", piece.Item.Id)
		local template = armorTemplate(piece.Def.Asset)
		if template then
			buildFromAsset(model, character, template)
		else
			buildStandIn(model, character, piece.Def)
		end
		model.Parent = character
	end
	applyBodyColors(character, look) -- last: also tints LookTint parts of the outfit and hair models
end

local function refreshArmorLook(player: Player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character and humanoid and humanoid.Health > 0 then
		buildArmor(player, character)
	end
end

-- After the Armor table changed: replicate, rebuild the look, re-apply stats (keeping the health ratio).
local function onArmorChanged(player: Player)
	PlayerDataService:Replicate(player, "Armor")
	refreshArmorLook(player)
	refreshStats(player, false)
end

-- EquipArmor(guid): out of combat and not during a weapon swap; the slot is the item's own; replaces that slot.
local function onEquipArmor(player: Player, guid: string)
	local data = PlayerDataService:Get(player)
	if not data then
		return
	end
	if swapping[player] then
		notify(player, MSG_SWAPPING)
		return
	end
	if inCombat(player) then
		notify(player, MSG_ARMOR_COMBAT)
		return
	end
	local item = InventoryService:GetItem(player, guid)
	local def = if item then armorDef(item.Id) else nil
	if not def then
		notify(player, MSG_ARMOR_NOT_OWNED)
		return
	end
	if type(data.Armor) ~= "table" then
		data.Armor = {}
	end
	if data.Armor[def.Slot] == guid then
		return
	end
	data.Armor[def.Slot] = guid
	onArmorChanged(player)
end

-- UnequipArmor(slot): out of combat.
local function onUnequipArmor(player: Player, slot: string)
	local data = PlayerDataService:Get(player)
	if not data or type(data.Armor) ~= "table" or not ARMOR_SLOT_SET[slot] or data.Armor[slot] == nil then
		return
	end
	if inCombat(player) then
		notify(player, MSG_ARMOR_COMBAT)
		return
	end
	data.Armor[slot] = nil
	onArmorChanged(player)
end

-- SetAppearance(hideArmor): Settings.Appearance.HideArmor, applied at once for everyone.
local function onSetAppearance(player: Player, hideArmor: any)
	local data = PlayerDataService:Get(player)
	if not data or type(hideArmor) ~= "boolean" then
		return
	end
	if type(data.Settings) ~= "table" then
		data.Settings = {}
	end
	if type(data.Settings.Appearance) ~= "table" then
		data.Settings.Appearance = {}
	end
	local appearance = data.Settings.Appearance
	if appearance.HideArmor == hideArmor then
		return
	end
	appearance.HideArmor = hideArmor
	PlayerDataService:Replicate(player, "Settings")
	refreshArmorLook(player)
end

-- SetLook(look): the Look screen (first Awakening, Inn mirror). Every field must be a known id of its kind, the outfit
-- must be owned; out of combat. Marks the Look as chosen. The live character is re-dressed (body colours, face,
-- hair, outfit); Roblox face, Shirt / Pants or hair-accessory ids need ApplyDescription, which yields.
local function onSetLook(player: Player, wanted: any)
	local data = PlayerDataService:Get(player)
	if not data or type(wanted) ~= "table" or type(data.Look) ~= "table" then
		return
	end
	if inCombat(player) then
		notify(player, MSG_LOOK_COMBAT)
		return
	end
	for _, kind in LOOK_KINDS do
		if not isLookId(kind, wanted[kind]) then
			return
		end
	end
	if type(data.Outfits) ~= "table" or data.Outfits[wanted.Outfit] ~= true then
		return
	end
	local look = data.Look
	for _, kind in LOOK_KINDS do
		look[kind] = wanted[kind]
	end
	look.Chosen = true
	PlayerDataService:Replicate(player, "Look")
	PlayerDataService:SaveNow(player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character and humanoid and humanoid.Health > 0 then
		-- The block body takes the new description (face, Shirt / Pants ids); a hero body is only re-tinted.
		local ok, err = true, nil
		if not character:GetAttribute("FrontierHero") then
			ok, err = pcall(function()
				local apply = member(humanoid, "ApplyDescriptionAsync") or member(humanoid, "ApplyDescription")
				apply(humanoid, buildDescription(look))
			end)
		end
		if not ok then
			warn(("[Character] ApplyDescription failed for %s: %s"):format(player.Name, tostring(err)))
		end
		if player.Character == character then
			buildArmor(player, character)
		end
	end
end

local function onLoadoutChanged(player: Player)
	CharacterService:RefreshGear(player)
	PlayerDataService:Replicate(player, "Loadout")
end

-- Spawning ------------------------------------------------------------------------

-- The respawn provider: DungeonService in the dungeon place, WaystoneService on Greenhaven (whichever is loaded and
-- has GetRespawnCFrame), or nil.
local function respawnProvider(): any
	for _, service in { DungeonService, WaystoneService } do
		if service and type(service.GetRespawnCFrame) == "function" then
			return service
		end
	end
	return nil
end

-- Our own hero body (L-hero-body.md): ServerStorage.Assets.Characters.Hero, an R15 Model with a Humanoid (RigType
-- R15), a HumanoidRootPart and the 15 R15 body parts (MeshParts) joined by Motor6D or AnimationConstraint joints.
-- When it exists and passes heroProblem, Start puts a clone in StarterPlayer as StarterCharacter (at runtime only;
-- the place file is never changed) and every character is spawned from it with LoadCharacterAsync, with
-- CanLoadCharacterAppearance off so nothing of the player's Roblox avatar is added. Without it, or after any
-- failure, the block body (Looks.Body through a HumanoidDescription) is the fallback, and the StarterCharacter is
-- taken out again so the description loads onto the default rig.

local HERO_ATTRIBUTE = "FrontierHero" -- on the StarterCharacter clone, so also on every hero character
local R15_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
local AVATAR_CLASSES = { "Accessory", "Shirt", "Pants", "ShirtGraphic", "CharacterMesh" }

local heroReady = false
local heroKeep: { [string]: boolean } = {} -- names of the template's own accessories and clothing

local function heroTemplate(): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild("Characters") else nil
	local hero = if folder then folder:FindFirstChild("Hero") else nil
	return if hero and hero:IsA("Model") then hero else nil
end

-- True if some Motor6D or AnimationConstraint (or other JointInstance) in `model` moves `part`.
local function jointed(model: Model, part: BasePart): boolean
	for _, joint in model:GetDescendants() do
		if joint:IsA("JointInstance") and (joint.Part0 == part or joint.Part1 == part) then
			return true
		elseif joint:IsA("AnimationConstraint") then
			local a0, a1 = joint.Attachment0, joint.Attachment1
			if (a0 and a0.Parent == part) or (a1 and a1.Parent == part) then
				return true
			end
		end
	end
	return false
end

-- Why `hero` can't be used as the character, or nil when it can.
local function heroProblem(hero: Model): string?
	local humanoid = hero:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return "it has no Humanoid"
	elseif humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return "its Humanoid.RigType is not R15"
	end
	local root = hero:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return "it has no HumanoidRootPart"
	end
	for _, name in R15_PARTS do
		local part = hero:FindFirstChild(name)
		if not (part and part:IsA("BasePart")) then
			return "it has no body part " .. name
		elseif not jointed(hero, part) then
			return name .. " has no joint (Motor6D or AnimationConstraint)"
		end
	end
	return nil
end

local function dropHero(reason: string)
	if heroReady then
		warn("[Character] Hero body off, using the block body: " .. reason)
	end
	heroReady = false
	local starter = StarterPlayer:FindFirstChild("StarterCharacter")
	if starter and starter:GetAttribute(HERO_ATTRIBUTE) then
		starter:Destroy()
	end
end

local function installHero()
	local hero = heroTemplate()
	if not hero then
		return
	end
	local problem = heroProblem(hero)
	if problem then
		warn("[Character] Assets.Characters.Hero is not used (" .. problem .. "); using the block body")
		return
	end
	local existing = StarterPlayer:FindFirstChild("StarterCharacter")
	if existing and not existing:GetAttribute(HERO_ATTRIBUTE) then
		warn("[Character] StarterPlayer already has a StarterCharacter that isn't ours; the hero body stays off")
		return
	end
	if existing then
		existing:Destroy()
	end
	local starter = hero:Clone()
	starter.Name = "StarterCharacter"
	starter.PrimaryPart = starter:FindFirstChild("HumanoidRootPart") :: BasePart
	starter:SetAttribute(HERO_ATTRIBUTE, true)
	table.clear(heroKeep)
	for _, child in starter:GetChildren() do
		for _, class in AVATAR_CLASSES do
			if child:IsA(class) then
				heroKeep[child.Name] = true
			end
		end
	end
	starter.Parent = StarterPlayer
	heroReady = true
end

-- Hero characters keep only the template's own accessories and clothing (a guard; appearance loading is off).
local function stripAvatar(character: Model)
	for _, child in character:GetChildren() do
		for _, class in AVATAR_CLASSES do
			if child:IsA(class) and not heroKeep[child.Name] then
				child:Destroy()
				break
			end
		end
	end
end

local function isHero(character: Model?): boolean
	return character ~= nil and character:GetAttribute(HERO_ATTRIBUTE) == true
end

-- Loads the hero body; false (and the hero turned off) if it fails or the character comes out broken.
local function loadHero(player: Player): boolean
	pcall(function()
		player.CanLoadCharacterAppearance = false
	end)
	local ok, err = pcall(function()
		local load = member(player, "LoadCharacterAsync") or member(player, "LoadCharacter")
		load(player)
	end)
	local character = player.Character
	if not ok then
		dropHero(("LoadCharacter failed for %s: %s"):format(player.Name, tostring(err)))
		return false
	end
	if not character or not isHero(character) or heroProblem(character) then
		dropHero(("the spawned hero of %s is incomplete"):format(player.Name))
		if character and player.Character == character then
			player.Character = nil
			character:Destroy()
		end
		return false
	end
	stripAvatar(character)
	return true
end

-- The block body in the player's Look through a HumanoidDescription (the fallback).
local function loadBlockBody(player: Player, look: any): boolean
	local desc = buildDescription(look)
	local ok, err = pcall(function()
		local load = member(player, "LoadCharacterWithHumanoidDescriptionAsync")
			or member(player, "LoadCharacterWithHumanoidDescription")
		load(player, desc)
	end)
	if not ok then
		warn(("[Character] Loading the block body failed for %s: %s"):format(player.Name, tostring(err)))
	end
	return ok
end

-- Spawns at the respawn provider's GetRespawnCFrame (the dungeon checkpoint, or the last attuned Waystone). Without
-- one, or when it returns nil, LoadCharacter's own SpawnLocation is kept. Used for the first spawn of a session and
-- for every respawn.
local function spawnCharacter(player: Player)
	if not player.Parent or not PlayerDataService:Get(player) then
		return
	end
	-- Our hero body, else the block body; never the Roblox avatar. The Look goes on in onCharacterAdded (buildArmor).
	local data = PlayerDataService:Get(player)
	local loaded = heroReady and loadHero(player)
	if not loaded and not loadBlockBody(player, if type(data.Look) == "table" then data.Look else {}) then
		return
	end
	local character = player.Character
	local provider = respawnProvider()
	if not character or not provider then
		return
	end
	local okSpot, spot = pcall(provider.GetRespawnCFrame, provider, player)
	if not okSpot then
		warn(("[Character] GetRespawnCFrame failed for %s: %s"):format(player.Name, tostring(spot)))
	elseif typeof(spot) == "CFrame" and player.Character == character then
		character:PivotTo(spot)
		speedSamples[player] = nil
	end
end

local function onCharacterAdded(player: Player, character: Model)
	-- A slow or a root does not carry over to a new character.
	player:SetAttribute("SlowAmount", 0)
	player:SetAttribute("SlowUntil", 0)
	roots[player] = nil -- the rooted Humanoid belonged to the old character
	player:SetAttribute(ROOT_ATTRIBUTE, 0)
	speedSamples[player] = nil
	resetSprint(player) -- respawn clears the intent; the client re-sends Sprint(true) if the key is still held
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
	humanoid.Died:Connect(function()
		CharacterService:ClearRoot(player)
		resetSprint(player)
		scheduleRespawn()
	end)

	refreshStats(player, true)
	buildWeapons(player, character, humanoid, true)
	if player.Character ~= character or not player.Parent then
		return
	end
	buildArmor(player, character)
	CharacterService.CharacterReady:Fire(player, character)
end

local function onProfileLoaded(player: Player, data: any)
	if setUp[player] or not player.Parent or not data then
		return
	end
	setUp[player] = true
	repairProgress(player, data)
	repairLoadout(player, data)
	repairArmor(player, data)
	repairLook(player, data)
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
	local heal = use.Heal * (1 + originPassive(player, "PotionHealing")) -- Hearthfolk heals more
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + heal * humanoid.MaxHealth)
	return true
end

-- Use.XPBoost = seconds: adds to ActiveEffects.XPBoost, capped at Balance.XPBoost.MaxSeconds. Usable while dead.
-- Refused (potion kept) when the cap would cut more than BOOST_FULL_MARGIN off the potion, so a potion is never wasted.
local function useXPBoost(player: Player, id: string, def: any, use: any): boolean
	local data = PlayerDataService:Get(player)
	if not data or not Validate.finite(use.XPBoost) or use.XPBoost <= 0 then
		return false
	end
	local effects = activeEffects(data)
	local maxSeconds = Balance.XPBoost.MaxSeconds
	-- Up to BOOST_FULL_MARGIN of the potion may be cut by the cap: the boost ticks down every second, so a potion
	-- drunk the moment the boost drops to (max - potion) would otherwise be refused for a second or two.
	if effects.XPBoost > 0 and effects.XPBoost + use.XPBoost > maxSeconds + BOOST_FULL_MARGIN then
		local underMinutes = math.floor((maxSeconds - use.XPBoost) / 60)
		if underMinutes <= 0 then
			notify(player, MSG_BOOST_FULL)
		else
			notify(
				player,
				MSG_BOOST_TOO_LONG:format(math.ceil(effects.XPBoost / 60), tostring(def.Name or id), underMinutes)
			)
		end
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
	-- The school's starter outfit comes with the first visit to its weapon rack (E: "first Equip in the hall").
	local schoolOutfits = if type(LooksData.SchoolOutfit) == "table" then LooksData.SchoolOutfit else {}
	if type(schoolOutfits[school]) == "string" then
		CharacterService:GrantOutfit(player, schoolOutfits[school])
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
	local stats = Formulas.DerivedStats(data.Level, data.Allocated, armorGear(data))
	local healthBonus = originPassive(player, "MaxHealth") -- Stonekin
	if stats and healthBonus > 0 then
		stats.MaxHealth = math.floor(stats.MaxHealth * (1 + healthBonus) + 0.5)
	end
	return stats
end

-- Re-applies everything the origin changes here (max health, keeping the health ratio; walk speed). OriginService
-- calls it when an origin is confirmed; safe at any time.
function CharacterService:RefreshOrigin(player: Player)
	refreshStats(player, false)
	applySpeed(player)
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
	if not def or def.School == nil then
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
		buildArmor(player, character)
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

-- Roots the player for `seconds` (Forest Guardian Root Prison): server WalkSpeed, JumpPower and JumpHeight 0 (they
-- replicate; the client's CombatController takes a server WalkSpeed as its new base, so its multipliers keep it at 0),
-- and the player attribute RootUntil = server time the root ends (0 = none). Attacks and skills are not touched; Dodge
-- is refused by CombatService while RootUntil is in the future. A second root keeps the later end time. The root
-- ends on its own, on ClearRoot (e.g. the roots are broken), on death and on respawn. Ignored for a dead player.
function CharacterService:ApplyRoot(player: Player, seconds: number)
	if not Validate.finite(seconds) or seconds <= 0 then
		return
	end
	local humanoid = getHumanoid(player)
	if not player.Parent or not humanoid or humanoid.Health <= 0 then
		return
	end
	local now = workspace:GetServerTimeNow()
	local state = roots[player]
	if state and state.Humanoid ~= humanoid then
		state = nil -- left over from an older character
	end
	if not state then
		local newState: RootState = {
			Humanoid = humanoid,
			Until = 0,
			WalkSpeed = humanoid.WalkSpeed,
			JumpPower = humanoid.JumpPower,
			JumpHeight = humanoid.JumpHeight,
			Token = 0,
		}
		state = newState
		roots[player] = newState
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		applySpeed(player) -- Sprinting off while rooted
	end
	local rooted = state :: RootState
	rooted.Until = math.max(rooted.Until, now + seconds)
	rooted.Token += 1
	local token = rooted.Token
	player:SetAttribute(ROOT_ATTRIBUTE, rooted.Until)
	task.delay(rooted.Until - now, function()
		if roots[player] == rooted and rooted.Token == token then
			CharacterService:ClearRoot(player)
		end
	end)
end

-- Ends the player's root now and restores the jump values it replaced (on the same Humanoid only); WalkSpeed is
-- re-resolved (sprint or base) instead of restored, so a sprint held through the root resumes. Safe to call when the
-- player is not rooted.
function CharacterService:ClearRoot(player: Player)
	local state = roots[player]
	roots[player] = nil
	if state and state.Humanoid.Parent then
		local humanoid = state.Humanoid
		humanoid.WalkSpeed = if humanoid == getHumanoid(player) then targetWalkSpeed(player) else baseWalkSpeed()
		humanoid.JumpPower = state.JumpPower
		humanoid.JumpHeight = state.JumpHeight
	end
	if player.Parent then
		player:SetAttribute(ROOT_ATTRIBUTE, 0)
		applySpeed(player)
	end
end

-- Suppresses sprint for `seconds` (B: an accepted attack, cast or dodge for its length; block and Bow charge:
-- math.huge on start, then 0 on release). Timed suppressions keep the later end; seconds <= 0 clears the hold and
-- any timer. Sprint resumes on its own if the intent is still on.
function CharacterService:SuppressSprint(player: Player, seconds: number)
	if type(seconds) ~= "number" or seconds ~= seconds or not player.Parent then
		return
	end
	local state = sprintState(player)
	local now = os.clock()
	if seconds <= 0 then
		state.SuppressUntil = 0
	else
		state.SuppressUntil = math.max(state.SuppressUntil, now + seconds)
	end
	state.Token += 1
	local token = state.Token
	applySpeed(player)
	local remaining = state.SuppressUntil - now
	if remaining > 0 and remaining < math.huge then
		task.delay(remaining, function()
			if sprints[player] == state and state.Token == token then
				applySpeed(player)
			end
		end)
	end
end

-- Riding: `speed` replaces walk and sprint as the server WalkSpeed (sprint intent is ignored, the speed check counts
-- it as allowed); a root still holds the player at 0. nil ends it. Cleared on death and on a new character, so the
-- mount must set it again after a respawn. Ignored for a non-number, a NaN, <= 0 or > MAX_MOUNT_SPEED.
function CharacterService:SetMountSpeed(player: Player, speed: number?)
	if speed ~= nil and (type(speed) ~= "number" or speed ~= speed or speed <= 0 or speed > MAX_MOUNT_SPEED) then
		return
	end
	if not player.Parent or mountSpeeds[player] == speed then
		return
	end
	mountSpeeds[player] = speed
	applySpeed(player)
end

-- True while the player is effectively sprinting (the Sprinting attribute).
function CharacterService:IsSprinting(player: Player): boolean
	return sprintActive(player)
end

-- Call after moving a player's character on the server (PivotTo, a dash correction): the speed check skips the
-- window that contains the jump.
function CharacterService:MarkTeleport(player: Player)
	speedSamples[player] = nil
end

-- Adds `seconds` to the same XP boost as the Potion of Insight (ActiveEffects.XPBoost; never a second +50 %), for
-- boosts without an item (ActivityService's Wishing Well; `source` names it in logs). False, with a message, when
-- the cap (Balance.XPBoost.MaxSeconds) would cut more than BOOST_FULL_MARGIN off it, like the potion, so the caller
-- can refund; false without a message when the profile isn't loaded or `seconds` is not a positive number.
function CharacterService:AddXPBoost(player: Player, seconds: number, source: string?): boolean
	local data = PlayerDataService:Get(player)
	if not data or not Validate.finite(seconds) or seconds <= 0 then
		return false
	end
	local effects = activeEffects(data)
	local maxSeconds = Balance.XPBoost.MaxSeconds
	if effects.XPBoost > 0 and effects.XPBoost + seconds > maxSeconds + BOOST_FULL_MARGIN then
		local underMinutes = math.floor((maxSeconds - seconds) / 60)
		if underMinutes <= 0 then
			notify(player, MSG_BOOST_FULL)
		else
			notify(player, MSG_BOOST_SOURCE_LONG:format(math.ceil(effects.XPBoost / 60), underMinutes))
		end
		return false
	end
	effects.XPBoost = math.min(maxSeconds, effects.XPBoost + seconds)
	setBoostAttribute(player, effects.XPBoost)
	PlayerDataService:Replicate(player, "ActiveEffects")
	PlayerDataService:SaveNow(player)
	notify(player, MSG_BOOST_ON:format(math.ceil(effects.XPBoost / 60)))
	if source == nil then
		warn(("[Character] AddXPBoost for %s without a source"):format(player.Name))
	end
	return true
end

-- Gives outfit `outfitId` (a Data/Looks.Outfit id) for good: Outfits[outfitId] = true, a message the first time.
-- False if the id is unknown. Used by the weapon racks (school outfits) and quest or event rewards.
function CharacterService:GrantOutfit(player: Player, outfitId: string): boolean
	local data = PlayerDataService:Get(player)
	if not data or not isLookId("Outfit", outfitId) then
		return false
	end
	if type(data.Outfits) ~= "table" then
		data.Outfits = {}
	end
	if data.Outfits[outfitId] == true then
		return true
	end
	data.Outfits[outfitId] = true
	PlayerDataService:Replicate(player, "Outfits")
	PlayerDataService:SaveNow(player)
	notify(player, MSG_OUTFIT_NEW:format(tostring(lookEntry("Outfit", outfitId).Name)))
	return true
end

-- Studio dev hook (execute_luau, Server): the live standard body's measurements, to hand to animation, grips, first
-- person and armour models. Returns { Body = "Hero" | "Block", HipHeight, Height (with hair and armour), Parts =
-- { [name] = Size }, Joints = { [name] = { Class, Part0, Part1, C0, C1 } } }, or nil without a character. Motor6D
-- joints give C0 / C1; AnimationConstraint joints (Avatar Joint Upgrade) give their attachments' CFrames as C0 / C1.
function CharacterService:DescribeBody(player: Player): any
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not humanoid then
		return nil
	end
	local out = {
		Body = if character:GetAttribute("FrontierHero") then "Hero" else "Block",
		HipHeight = humanoid.HipHeight,
		Height = character:GetExtentsSize().Y,
		Parts = {},
		Joints = {},
	}
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			out.Parts[part.Name] = part.Size
			for _, joint in part:GetChildren() do
				if joint:IsA("Motor6D") then
					out.Joints[joint.Name] = {
						Class = "Motor6D",
						Part0 = if joint.Part0 then joint.Part0.Name else nil,
						Part1 = if joint.Part1 then joint.Part1.Name else nil,
						C0 = joint.C0,
						C1 = joint.C1,
					}
				elseif joint:IsA("AnimationConstraint") then
					local a0, a1 = joint.Attachment0, joint.Attachment1
					out.Joints[joint.Name] = {
						Class = "AnimationConstraint",
						Part0 = if a0 and a0.Parent then a0.Parent.Name else nil,
						Part1 = if a1 and a1.Parent then a1.Parent.Name else nil,
						C0 = if a0 then a0.CFrame else nil,
						C1 = if a1 then a1.CFrame else nil,
					}
				end
			end
		end
	end
	return out
end

-- True while the player is rooted.
function CharacterService:IsRooted(player: Player): boolean
	local state = roots[player]
	return state ~= nil and state.Until > workspace:GetServerTimeNow()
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
	DungeonService = registry.DungeonService -- dungeon place only; preferred over WaystoneService for the respawn point
	OriginService = registry.OriginService -- runtime only (GetOrigin)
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
	installHero() -- before any spawn: our own body when Assets.Characters.Hero exists
	Players.PlayerRemoving:Connect(function(player)
		setUp[player] = nil
		swapping[player] = nil
		healReadyAt[player] = nil
		roots[player] = nil
		sprints[player] = nil
		mountSpeeds[player] = nil
		speedSamples[player] = nil
		speedWarnedAt[player] = nil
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
		if type(data.Armor) == "table" then
			for _, equipped in data.Armor do
				if equipped == guid then
					CharacterService:RefreshGear(player) -- e.g. armour enhanced at the forge: new stats
					return
				end
			end
		end
	end)

	-- Armour: EquipArmor(guid), UnequipArmor(slot), SetAppearance(hideArmor). Registered only once the
	-- coordinator has added the remotes (CONTRACTS "Armour").
	if NetDefinitions.EquipArmor and NetDefinitions.UnequipArmor and NetDefinitions.SetAppearance then
		Net.on("EquipArmor", function(player: Player, guid: any)
			onEquipArmor(player, guid)
		end)
		Net.on("UnequipArmor", function(player: Player, slot: any)
			onUnequipArmor(player, slot)
		end)
		Net.on("SetAppearance", function(player: Player, hideArmor: any)
			onSetAppearance(player, hideArmor)
		end)
	else
		warn("[Character] Net remotes EquipArmor / UnequipArmor / SetAppearance are not defined yet; armour is fixed")
	end

	-- SetLook(look): the Look screen. Registered only once the coordinator has added the remote.
	if NetDefinitions.SetLook then
		Net.on("SetLook", function(player: Player, look: any)
			onSetLook(player, look)
		end)
	else
		warn("[Character] Net remote SetLook is not defined yet; the Look can't be changed")
	end

	-- Sprint(on): the client's sprint intent. Registered only once the coordinator has added the remote.
	if NetDefinitions.Sprint then
		Net.on("Sprint", function(player: Player, on: any)
			if type(on) ~= "boolean" then
				return
			end
			local state = sprintState(player)
			if state.Intent ~= on then
				state.Intent = on
				applySpeed(player)
			end
		end)
	else
		warn("[Character] Net remote Sprint is not defined yet; sprint stays off")
	end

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
	task.spawn(function()
		while true do
			task.wait(SPEED_CHECK_WINDOW)
			checkSpeeds()
		end
	end)
	-- Combat state has no event (CombatService keeps a timestamp), so the out-of-combat speed of an origin
	-- (Reedfolk) is re-resolved twice a second; applySpeed writes only on a change.
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				if originPassive(player, "OutOfCombatSpeed") > 0 then
					applySpeed(player)
				end
			end
		end
	end)
end

return CharacterService
