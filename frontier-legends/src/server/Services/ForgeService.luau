--!strict
-- The Forge: Smelt, Craft, Enhance, Dismantle (GDD 7; CONTRACTS.md "ForgeService").
-- Every request is one transaction: check everything -> take -> give -> PlayerDataService:SaveNow.
-- None of the calls between the checks and the save yield (GDD 17.3); a failed give rolls back what was taken.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DataFolder = Shared:WaitForChild("Data")
local Balance = require(DataFolder:WaitForChild("Balance"))
local Items = require(DataFolder:WaitForChild("Items")) :: any
local Weapons = require(DataFolder:WaitForChild("Weapons")) :: any
local Recipes = require(DataFolder:WaitForChild("Recipes")) :: any
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local GameEvents = require(script.Parent.Parent:WaitForChild("Systems"):WaitForChild("GameEvents"))

local FORGE_TAG = "Forge"
local PROMPT_NAME = "ForgePrompt"
local BLACKSMITH = "Blacksmith"

local ForgeService = {}

local PlayerData: any = nil
local Economy: any = nil
local Inventory: any = nil
local Profession: any = nil
local CharacterSvc: any = nil

local rng = Random.new()

-- Helpers ---------------------------------------------------------------------

local function message(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

local function result(player: Player, payload: { [string]: any })
	Net.fire("Notify", player, "ForgeResult", payload)
end

local function itemName(id: string): string
	local def = Items[id] or Weapons.Items[id]
	return if def then def.Name else id
end

local function aliveRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Distance from `point` to the instance's bounding box (0 inside it).
local function distanceTo(instance: Instance, point: Vector3): number
	local cf: CFrame, size: Vector3
	if instance:IsA("BasePart") then
		cf, size = instance.CFrame, instance.Size
	elseif instance:IsA("Model") then
		cf, size = instance:GetBoundingBox()
	else
		return math.huge
	end
	local p = cf:PointToObjectSpace(point)
	local half = size / 2
	local dx = math.max(math.abs(p.X) - half.X, 0)
	local dy = math.max(math.abs(p.Y) - half.Y, 0)
	local dz = math.max(math.abs(p.Z) - half.Z, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function nearForge(root: BasePart): boolean
	for _, forge in CollectionService:GetTagged(FORGE_TAG) do
		if forge:IsDescendantOf(workspace) and distanceTo(forge, root.Position) <= Balance.Interact.Distance then
			return true
		end
	end
	return false
end

-- Common gate for every remote: alive, at a Forge, profile loaded. Returns the profile.
local function begin(player: Player): any
	local root = aliveRoot(player)
	if not root then
		return nil
	end
	if not nearForge(root) then
		message(player, "Move closer to the Forge")
		return nil
	end
	return PlayerData:Get(player)
end

local function isEquipped(data: any, guid: string): boolean
	local loadout = data.Loadout
	if loadout ~= nil and (loadout.Primary == guid or loadout.Secondary == guid) then
		return true
	end
	local armor = data.Armor
	if type(armor) == "table" then
		for _, equipped in armor do
			if equipped == guid then
				return true
			end
		end
	end
	return false
end

-- First input the player lacks, as "Need 6 × Iron Ingot (have 2)", or nil if all are there.
local function missingInputs(player: Player, inputs: { [string]: number }): string?
	for id, need in inputs do
		local have = Inventory:CountStack(player, id)
		if have < need then
			return ("Need %d × %s (have %d)"):format(need, itemName(id), have)
		end
	end
	return nil
end

-- Whether the inventory has room after `consumed` stacks are taken and `removedItems` unique items leave,
-- for the new stack ids in `gives` plus `newItems` unique items.
local function hasRoom(
	player: Player,
	consumed: { [string]: number },
	removedItems: number,
	gives: { [string]: number },
	newItems: number
): boolean
	local freed = removedItems
	for id, count in consumed do
		if Inventory:CountStack(player, id) <= count then
			freed += 1
		end
	end
	local needed = newItems
	for id in gives do
		local left = Inventory:CountStack(player, id) - (consumed[id] or 0)
		if left <= 0 then
			needed += 1
		end
	end
	return Inventory:FreeSlots(player) + freed >= needed
end

local function giveBack(player: Player, stacks: { [string]: number })
	for id, count in stacks do
		if count > 0 then
			Inventory:AddStack(player, id, count)
		end
	end
end

local function blacksmithLevel(player: Player): number
	return Profession:GetLevel(player, BLACKSMITH)
end

local function craftRecipeFor(itemId: string): any
	for _, recipeId in Recipes.CraftOrder do
		local recipe = Recipes.Craft[recipeId]
		if recipe and recipe.Output == itemId then
			return recipe
		end
	end
	for _, recipe in Recipes.Craft do
		if recipe.Output == itemId then
			return recipe
		end
	end
	return nil
end

-- Stones paid for the successful steps up to `level` (failed tries are not tracked per item).
local function stonesSpentUpTo(level: number): number
	local total = 0
	for target = 1, math.min(level, Balance.Forge.EnhanceMax) do
		local row = Balance.Forge.Enhance[target]
		total += if row then row.Stones else 0
	end
	return total
end

-- Operations ---------------------------------------------------------------------

local function smelt(player: Player, recipeId: string, count: number)
	local recipe = Recipes.Smelt[recipeId]
	if not recipe then
		return
	end
	local data = begin(player)
	if not data then
		return
	end
	if blacksmithLevel(player) < (recipe.Blacksmith or 1) then
		message(player, ("Requires %s level %d"):format(BLACKSMITH, recipe.Blacksmith))
		return
	end
	local inputs: { [string]: number } = {}
	for id, need in recipe.Inputs do
		inputs[id] = need * count
	end
	local missing = missingInputs(player, inputs)
	if missing then
		message(player, missing)
		return
	end
	local outCount = (recipe.OutputCount or 1) * count
	if not hasRoom(player, inputs, 0, { [recipe.Output] = outCount }, 0) then
		message(player, "Inventory is full")
		return
	end

	if not Inventory:Consume(player, inputs) then
		message(player, "Could not take the materials")
		return
	end
	if not Inventory:AddStack(player, recipe.Output, outCount) then
		giveBack(player, inputs)
		message(player, "Inventory is full")
		return
	end

	Profession:AddXP(player, BLACKSMITH, (recipe.XP or 0) * count)
	GameEvents.Fire(player, "Craft", recipe.Output, outCount) -- smelted ingots count as crafted items for quests
	result(player, {
		Op = "Smelt",
		Success = true,
		Text = ("Smelted %d × %s"):format(outCount, itemName(recipe.Output)),
		ItemId = recipe.Output,
	})
	PlayerData:SaveNow(player)
end

local function craft(player: Player, recipeId: string)
	local recipe = Recipes.Craft[recipeId]
	local def = recipe and Weapons.Items[recipe.Output]
	if not recipe or not def then
		return
	end
	local data = begin(player)
	if not data then
		return
	end
	local level = blacksmithLevel(player)
	if level < (recipe.Blacksmith or 1) then
		message(player, ("Requires %s level %d"):format(BLACKSMITH, recipe.Blacksmith))
		return
	end
	local inputs: { [string]: number } = recipe.Inputs
	local missing = missingInputs(player, inputs)
	if missing then
		message(player, missing)
		return
	end
	local fee = math.floor((def.Value or 0) * Balance.Forge.CraftFeeRatio)
	if (tonumber(data.Gold) or 0) < fee then
		message(player, ("Need %d Gold"):format(fee))
		return
	end
	if not hasRoom(player, inputs, 0, {}, 1) then
		message(player, "Inventory is full")
		return
	end

	local anyUncommon = false
	for id in inputs do
		local rarity = Items[id] and Items[id].Rarity
		if rarity and rarity ~= "Common" then
			anyUncommon = true
		end
	end
	local quality, upgradeChance = Formulas.CraftQuality(level, recipe.Blacksmith or 1, anyUncommon)
	if rng:NextNumber() < upgradeChance then
		quality = Formulas.NextQuality(quality)
	end

	if not Economy:SpendGold(player, fee, "Craft:" .. recipeId) then
		message(player, ("Need %d Gold"):format(fee))
		return
	end
	if not Inventory:Consume(player, inputs) then
		Economy:AddGold(player, fee, "CraftRefund:" .. recipeId)
		message(player, "Could not take the materials")
		return
	end
	local guid = Inventory:CreateItem(player, recipe.Output, { Quality = quality })
	if not guid then
		giveBack(player, inputs)
		Economy:AddGold(player, fee, "CraftRefund:" .. recipeId)
		message(player, "Inventory is full")
		return
	end

	Profession:AddXP(player, BLACKSMITH, recipe.XP or 0)
	GameEvents.Fire(player, "Craft", recipe.Output, 1)
	result(player, {
		Op = "Craft",
		Success = true,
		Text = ("Crafted %s (%s)"):format(def.Name, quality),
		Guid = guid,
		ItemId = recipe.Output,
		Quality = quality,
	})
	PlayerData:SaveNow(player)
end

local function enhance(player: Player, guid: string)
	local data = begin(player)
	if not data then
		return
	end
	local item = Inventory:GetItem(player, guid)
	local def = item and Weapons.Items[item.Id]
	if not item or not def then
		message(player, "Item not found")
		return
	end
	local current = tonumber(item.Enhance) or 0
	local target = current + 1
	if target > Balance.Forge.EnhanceMax then
		message(player, ("%s is already +%d"):format(def.Name, current))
		return
	end
	local fails = tonumber(item.EnhanceFails) or 0
	local gold, stones, chance = Formulas.EnhanceCost(target, fails)
	local stoneId = Balance.Forge.EnhanceStone
	if (tonumber(data.Gold) or 0) < gold then
		message(player, ("Need %d Gold"):format(gold))
		return
	end
	local missing = missingInputs(player, { [stoneId] = stones })
	if missing then
		message(player, missing)
		return
	end

	if not Economy:SpendGold(player, gold, "Enhance:" .. item.Id) then
		message(player, ("Need %d Gold"):format(gold))
		return
	end
	if stones > 0 and not Inventory:RemoveStack(player, stoneId, stones) then
		Economy:AddGold(player, gold, "EnhanceRefund:" .. item.Id)
		message(player, "Could not take the stones")
		return
	end

	local success = rng:NextNumber() < chance
	local newLevel = current
	if success then
		newLevel = target
		Inventory:SetItemField(player, guid, "Enhance", target)
		Inventory:SetItemField(player, guid, "EnhanceFails", 0)
		if isEquipped(data, guid) and CharacterSvc and type(CharacterSvc.RefreshGear) == "function" then
			CharacterSvc:RefreshGear(player)
		end
		GameEvents.Fire(player, "Enhance", item.Id, target)
	else
		Inventory:SetItemField(player, guid, "EnhanceFails", fails + 1)
	end

	local text = if success
		then ("%s is now +%d"):format(def.Name, target)
		else ("Enhancement to +%d failed. %s stays +%d; the next try is %d%% more likely"):format(
			target,
			def.Name,
			current,
			math.floor(Balance.Forge.FailBonus * 100 + 0.5)
		)
	result(player, {
		Op = "Enhance",
		Success = success,
		Text = text,
		Guid = guid,
		ItemId = item.Id,
		Quality = item.Quality,
		Level = newLevel,
	})
	PlayerData:SaveNow(player)
end

local function dismantle(player: Player, guid: string)
	local data = begin(player)
	if not data then
		return
	end
	local item = Inventory:GetItem(player, guid)
	local def = item and Weapons.Items[item.Id]
	if not item or not def then
		message(player, "Item not found")
		return
	end
	if isEquipped(data, guid) then
		message(player, "Unequip it first")
		return
	end
	if item.Bound then
		message(player, ("%s is bound and cannot be dismantled"):format(def.Name))
		return
	end
	local recipe = craftRecipeFor(item.Id)
	if not recipe then
		message(player, ("%s cannot be dismantled"):format(def.Name))
		return
	end

	local settings = Balance.Forge.Dismantle
	local stoneId = Balance.Forge.EnhanceStone
	local gives: { [string]: number } = {}
	for id, need in recipe.Inputs do
		local back = math.floor(need * settings.ReturnRatio)
		if back > 0 then
			gives[id] = (gives[id] or 0) + back
		end
	end
	local stonesBack = 0
	if rng:NextNumber() < settings.StoneChance then
		stonesBack += 1
	end
	local enhanceLevel = tonumber(item.Enhance) or 0
	if enhanceLevel >= settings.StonesBackFromLevel then
		stonesBack += math.floor(stonesSpentUpTo(enhanceLevel) * settings.StoneReturnRatio)
	end
	if stonesBack > 0 then
		gives[stoneId] = (gives[stoneId] or 0) + stonesBack
	end
	if not hasRoom(player, {}, 1, gives, 0) then
		message(player, "Inventory is full")
		return
	end

	local itemId = item.Id
	if not Inventory:RemoveItem(player, guid) then
		message(player, ("%s cannot be dismantled right now"):format(def.Name))
		return
	end
	local parts: { string } = {}
	for id, count in gives do
		if Inventory:AddStack(player, id, count) then
			table.insert(parts, ("%d × %s"):format(count, itemName(id)))
		end
	end

	result(player, {
		Op = "Dismantle",
		Success = true,
		Text = if #parts > 0
			then ("Dismantled %s: %s"):format(def.Name, table.concat(parts, ", "))
			else ("Dismantled %s"):format(def.Name),
		Guid = guid,
		ItemId = itemId,
	})
	PlayerData:SaveNow(player)
end

-- Prompts ----------------------------------------------------------------------

local function setupForge(instance: Instance)
	local parent: BasePart? = nil
	if instance:IsA("BasePart") then
		parent = instance
	elseif instance:IsA("Model") then
		parent = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	if not parent or parent:FindFirstChild(PROMPT_NAME) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Use Forge"
	prompt.ObjectText = "Forge"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Balance.Interact.Distance
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt:SetAttribute("Interaction", "Forge")
	prompt.Parent = parent
end

-- Lifecycle ----------------------------------------------------------------------

function ForgeService:Init(registry: { [string]: any })
	PlayerData = registry.PlayerDataService
	Economy = registry.EconomyService
	Inventory = registry.InventoryService
	Profession = registry.ProfessionService
	CharacterSvc = registry.CharacterService
end

function ForgeService:Start()
	for _, instance in CollectionService:GetTagged(FORGE_TAG) do
		setupForge(instance)
	end
	CollectionService:GetInstanceAddedSignal(FORGE_TAG):Connect(setupForge)

	Net.on("Smelt", function(player: Player, recipeId: any, count: any)
		smelt(player, recipeId, count)
	end)
	Net.on("Craft", function(player: Player, recipeId: any)
		craft(player, recipeId)
	end)
	Net.on("Enhance", function(player: Player, guid: any)
		enhance(player, guid)
	end)
	Net.on("Dismantle", function(player: Player, guid: any)
		dismantle(player, guid)
	end)
end

return ForgeService
