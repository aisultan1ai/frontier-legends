-- Every remote in the game. The client sends intents and IDs, never damage, prices or rewards (GDD 15.3).
-- ToServer remotes: Rate = requests per second (token bucket); Validate runs before the handler.
-- Payloads of ToClient remotes are described in docs/CONTRACTS.md.

local Validate = require(script.Parent.Parent.Util.Validate)
local Balance = require(script.Parent.Parent.Data.Balance)

local ACTIONS = { "Attack", "Heavy", "Dodge", "BlockStart", "BlockEnd", "Skill1", "Skill2", "Skill3", "Skill4" }
local WEAPON_SLOTS = { "Primary", "Secondary" }

-- Data ids: lowercase letters, digits and underscores (e.g. "ore_iron", "craft_sword_iron", "general").
local function isId(v: any): boolean
	return Validate.shortString(v, 40) and string.match(v, "^[%l%d_]+$") ~= nil
end

-- Unique item guids: "itm_" + 8 hex characters (InventoryService).
local function isGuid(v: any): boolean
	return type(v) == "string" and string.match(v, "^itm_%x%x%x%x%x%x%x%x$") ~= nil
end

return {
	-- Combat: Action(action: string, aimDir: Vector3 unit, seq: integer increasing)
	Action = {
		Direction = "ToServer",
		Rate = 15,
		Validate = function(action, aimDir, seq)
			return Validate.oneOf(action, ACTIONS)
				and Validate.unitVector(aimDir)
				and Validate.integer(seq, 1, 2 ^ 31)
		end,
	},
	-- Stats: AllocateStat(stat: string, amount: integer)
	AllocateStat = {
		Direction = "ToServer",
		Rate = 10,
		Validate = function(stat, amount)
			return Validate.oneOf(stat, Balance.PrimaryStats) and Validate.integer(amount, 1, 100)
		end,
	},
	-- Stats: RespecStats() — free, only inside a SafeZone
	RespecStats = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function()
			return true
		end,
	},
	-- Data: RequestSnapshot() — client asks for its full profile once it is ready
	RequestSnapshot = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function()
			return true
		end,
	},

	-- Gear: Equip(guid, slot) — any time out of combat; Secondary may be cleared with UnequipSecondary().
	Equip = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(guid, slot)
			return isGuid(guid) and Validate.oneOf(slot, WEAPON_SLOTS)
		end,
	},
	UnequipSecondary = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function()
			return true
		end,
	},
	-- Gear: SwapWeapon() — Primary <-> Secondary, out of combat, takes Balance.WeaponSwap.Duration (GDD 4.5)
	SwapWeapon = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function()
			return true
		end,
	},
	-- Items: UseItem(id) — a consumable stack id (Items[id].Use)
	UseItem = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(id)
			return isId(id)
		end,
	},
	-- Forge (near a part tagged Forge): Smelt(recipeId, count), Craft(recipeId), Enhance(guid), Dismantle(guid)
	Smelt = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(recipeId, count)
			return isId(recipeId) and Validate.integer(count, 1, 50)
		end,
	},
	Craft = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(recipeId)
			return isId(recipeId)
		end,
	},
	Enhance = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(guid)
			return isGuid(guid)
		end,
	},
	Dismantle = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(guid)
			return isGuid(guid)
		end,
	},
	-- Shop (near a part tagged Shop): Buy(shopId, itemId, count), SellStack(id, count), SellItem(guid)
	Buy = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(shopId, itemId, count)
			return isId(shopId) and isId(itemId) and Validate.integer(count, 1, 99)
		end,
	},
	SellStack = {
		Direction = "ToServer",
		Rate = 6,
		Validate = function(id, count)
			return isId(id) and Validate.integer(count, 1, 100000)
		end,
	},
	SellItem = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(guid)
			return isGuid(guid)
		end,
	},

	-- Quests (QuestService): AcceptQuest(questId), TurnInQuest(questId), AbandonQuest(questId),
	-- TalkTo(npcId) when the dialog opens (counts Talk objectives; server checks distance to that NPC)
	AcceptQuest = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(questId)
			return isId(questId)
		end,
	},
	TurnInQuest = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(questId)
			return isId(questId)
		end,
	},
	AbandonQuest = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(questId)
			return isId(questId)
		end,
	},
	TalkTo = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(npcId)
			return isId(npcId)
		end,
	},
	-- Waystones (WaystoneService): Travel(waystoneId) — to an active Waystone, out of combat, near any Waystone
	Travel = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function(waystoneId)
			return isId(waystoneId)
		end,
	},

	Snapshot = { Direction = "ToClient" }, -- (data: table)
	Delta = { Direction = "ToClient" }, -- (key: string, value: any) top-level profile key
	Notify = { Direction = "ToClient" }, -- (kind: string, payload: table)
	Correction = { Direction = "ToClient" }, -- (action: string, reason: string)
	Effect = { Direction = "ToClient", Unreliable = true }, -- (kind: string, payload: table)
	NodeState = { Direction = "ToClient" }, -- (nodeId: string, readyIn: number) per-player ResourceNode state
}
