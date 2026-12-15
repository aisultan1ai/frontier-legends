--!strict
-- NPC shops (GDD 11.1). Map parts tagged `Shop` with attribute `ShopId` (a Data/Shops key) get a "Trade" prompt;
-- the client InteractionController opens the shop UI. The server re-checks proximity, stock, prices and items.
-- Every remote is one synchronous transaction: check -> take -> give, no yields in between (GDD 17.3).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Data"):WaitForChild("Balance"))
local Items = require(Shared:WaitForChild("Data"):WaitForChild("Items"))
local Shops = require(Shared:WaitForChild("Data"):WaitForChild("Shops"))
local Weapons = require(Shared:WaitForChild("Data"):WaitForChild("Weapons"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))

local SHOP_TAG = "Shop"
local PROMPT_NAME = "ShopPrompt"
-- Extra studs accepted beyond Balance.Interact.Distance, measured from the part's surface. Matches the client, which
-- keeps the panel open up to Interact.Distance + 4, so the server never rejects while the panel is still shown.
-- TODO(coordinator): move to Balance.Interact (e.g. CloseMargin) so client and server share it.
local INTERACT_GRACE = 4

local MSG_TOO_FAR = "Move closer to the merchant."
local MSG_DEAD = "You can't trade while dead."
local MSG_NOT_SOLD = "This shop doesn't sell that."
local MSG_NO_GOLD = "Not enough gold."
local MSG_BAG_FULL = "Your inventory is full."
local MSG_BOUGHT = "Bought %d × %s"
local MSG_NOT_ENOUGH = "You don't have that many."
local MSG_NO_ITEM = "You don't have that item."
local MSG_WORTHLESS = "Merchants won't buy %s."
local MSG_EQUIPPED = "Unequip it before selling."
local MSG_BOUND = "Bound items can't be sold."

local StackDefs: { [string]: any } = Items :: any
local WeaponItems: { [string]: any } = Weapons.Items :: any
local ShopDefs: { [string]: any } = Shops :: any

local ShopService = {}

local PlayerDataService: any
local EconomyService: any
local InventoryService: any

local function notify(player: Player, text: string)
	Net.fire("Notify", player, "Message", { Text = text })
end

-- The BasePart that represents a tagged instance (a BasePart, or a Model's PrimaryPart / first BasePart).
local function shopPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- Distance from `position` to the surface of `part`'s box (0 inside it).
local function distanceToPart(part: BasePart, position: Vector3): number
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	local outside = Vector3.new(
		math.max(math.abs(localPos.X) - half.X, 0),
		math.max(math.abs(localPos.Y) - half.Y, 0),
		math.max(math.abs(localPos.Z) - half.Z, 0)
	)
	return outside.Magnitude
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

-- True if the player stands near a Shop part. shopId = nil accepts any shop (selling works at every shop).
local function isNearShop(player: Player, shopId: string?): boolean
	local position = rootPosition(player)
	if not position then
		return false
	end
	local reach = Balance.Interact.Distance + INTERACT_GRACE
	for _, instance in CollectionService:GetTagged(SHOP_TAG) do
		if shopId == nil or instance:GetAttribute("ShopId") == shopId then
			local part = shopPart(instance)
			if part and part:IsDescendantOf(workspace) and distanceToPart(part, position) <= reach then
				return true
			end
		end
	end
	return false
end

-- Common checks for every shop remote. Returns false (after telling the player why) if the trade is not allowed.
local function canTrade(player: Player, shopId: string?): boolean
	if not PlayerDataService:Get(player) then
		return false
	end
	if not isAlive(player) then
		notify(player, MSG_DEAD)
		return false
	end
	if not isNearShop(player, shopId) then
		notify(player, MSG_TOO_FAR)
		return false
	end
	return true
end

local function isEquipped(player: Player, guid: string): boolean
	local data = PlayerDataService:Get(player)
	local loadout = if data then data.Loadout else nil
	return type(loadout) == "table" and (loadout.Primary == guid or loadout.Secondary == guid)
end

-- Prompts ---------------------------------------------------------------------------

local function setupShop(instance: Instance)
	local shopId = instance:GetAttribute("ShopId")
	local def = if type(shopId) == "string" then ShopDefs[shopId] else nil
	if not def then
		warn(("[Shop] %s is tagged Shop but its ShopId %s is not in Data/Shops"):format(
			instance:GetFullName(),
			tostring(shopId)
		))
		return
	end
	local part = shopPart(instance)
	if not part then
		warn(("[Shop] %s is tagged Shop but has no BasePart"):format(instance:GetFullName()))
		return
	end
	local prompt = part:FindFirstChild(PROMPT_NAME)
	if not (prompt and prompt:IsA("ProximityPrompt")) then
		prompt = Instance.new("ProximityPrompt")
	end
	local shopPrompt = prompt :: ProximityPrompt
	shopPrompt.Name = PROMPT_NAME
	shopPrompt.ActionText = "Trade"
	shopPrompt.ObjectText = def.Name
	shopPrompt.HoldDuration = 0
	shopPrompt.MaxActivationDistance = Balance.Interact.Distance
	shopPrompt.RequiresLineOfSight = false
	shopPrompt.Style = Enum.ProximityPromptStyle.Default
	shopPrompt:SetAttribute("Interaction", "Shop")
	shopPrompt:SetAttribute("ShopId", shopId)
	shopPrompt.Parent = part
end

-- Remote handlers (arguments already checked by Net / Definitions.Validate) -----------

-- Buy(shopId, itemId, count): pays Price * count; refunds if the stack can't be added.
local function onBuy(player: Player, shopId: string, itemId: string, count: number)
	local shop = ShopDefs[shopId]
	if not shop then
		return
	end
	local price: number? = nil
	for _, entry in shop.Stock do
		if entry.Id == itemId then
			price = entry.Price
			break
		end
	end
	local itemDef = StackDefs[itemId]
	if price == nil or not itemDef then
		notify(player, MSG_NOT_SOLD)
		return
	end
	if not canTrade(player, shopId) then
		return
	end
	if InventoryService:CountStack(player, itemId) == 0 and InventoryService:FreeSlots(player) == 0 then
		notify(player, MSG_BAG_FULL)
		return
	end
	local total = price * count
	if not EconomyService:SpendGold(player, total, "Buy:" .. itemId) then
		notify(player, MSG_NO_GOLD)
		return
	end
	if not InventoryService:AddStack(player, itemId, count) then
		EconomyService:AddGold(player, total, "Refund:" .. itemId)
		notify(player, MSG_BAG_FULL)
		return
	end
	PlayerDataService:SaveNow(player)
	notify(player, MSG_BOUGHT:format(count, tostring(itemDef.Name)))
end

-- SellStack(id, count): Formulas.SellPrice(Value) per unit, at any shop.
local function onSellStack(player: Player, id: string, count: number)
	local itemDef = StackDefs[id]
	if not itemDef then
		notify(player, MSG_NO_ITEM)
		return
	end
	local unitPrice = Formulas.SellPrice(tonumber(itemDef.Value) or 0)
	if unitPrice <= 0 then
		notify(player, MSG_WORTHLESS:format(tostring(itemDef.Name)))
		return
	end
	if not canTrade(player, nil) then
		return
	end
	if not InventoryService:RemoveStack(player, id, count) then
		notify(player, MSG_NOT_ENOUGH)
		return
	end
	local earned = unitPrice * count
	EconomyService:AddGold(player, earned, "Sell:" .. id)
	PlayerDataService:SaveNow(player)
	Net.fire("Notify", player, "Loot", { Gold = earned, Items = {} })
end

-- SellItem(guid): not equipped, not Bound; Formulas.SellPrice(Weapons.Items[id].Value), at any shop.
local function onSellItem(player: Player, guid: string)
	local item = InventoryService:GetItem(player, guid)
	local def = if item then WeaponItems[item.Id] else nil
	if not item or not def then
		notify(player, MSG_NO_ITEM)
		return
	end
	if isEquipped(player, guid) then
		notify(player, MSG_EQUIPPED)
		return
	end
	if item.Bound then
		notify(player, MSG_BOUND)
		return
	end
	local price = Formulas.SellPrice(tonumber(def.Value) or 0)
	if price <= 0 then
		notify(player, MSG_WORTHLESS:format(tostring(def.Name)))
		return
	end
	if not canTrade(player, nil) then
		return
	end
	if not InventoryService:RemoveItem(player, guid) then
		notify(player, MSG_EQUIPPED)
		return
	end
	EconomyService:AddGold(player, price, "SellItem:" .. tostring(item.Id))
	PlayerDataService:SaveNow(player)
	Net.fire("Notify", player, "Loot", { Gold = price, Items = {} })
end

-- Service lifecycle -------------------------------------------------------------

function ShopService:Init(registry)
	PlayerDataService = registry.PlayerDataService
	EconomyService = registry.EconomyService
	InventoryService = registry.InventoryService
end

function ShopService:Start()
	for _, instance in CollectionService:GetTagged(SHOP_TAG) do
		setupShop(instance)
	end
	CollectionService:GetInstanceAddedSignal(SHOP_TAG):Connect(setupShop)

	Net.on("Buy", function(player: Player, shopId: any, itemId: any, count: any)
		onBuy(player, shopId, itemId, count)
	end)
	Net.on("SellStack", function(player: Player, id: any, count: any)
		onSellStack(player, id, count)
	end)
	Net.on("SellItem", function(player: Player, guid: any)
		onSellItem(player, guid)
	end)
end

return ShopService
