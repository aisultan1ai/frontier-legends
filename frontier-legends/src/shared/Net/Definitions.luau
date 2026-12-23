-- Every remote in the game. The client sends intents and IDs, never damage, prices or rewards (GDD 15.3).
-- ToServer remotes: Rate = requests per second (token bucket); Validate runs before the handler.
-- Payloads of ToClient remotes are described in docs/CONTRACTS.md.

local Validate = require(script.Parent.Parent.Util.Validate)
local Balance = require(script.Parent.Parent.Data.Balance)

-- "Origin": the hero origin's active (Data/Origins, the 5th button), the same for every school and weapon swap.
local ACTIONS = {
	"Attack",
	"Heavy",
	"Dodge",
	"BlockStart",
	"BlockEnd",
	"AimStart",
	"AimEnd",
	"Skill1",
	"Skill2",
	"Skill3",
	"Skill4",
	"Origin",
}
local WEAPON_SLOTS = { "Primary", "Secondary" }
local ARMOR_SLOTS = { "Helmet", "Chest", "Boots", "Accessory" }

-- Data ids: lowercase letters, digits and underscores (e.g. "ore_iron", "craft_sword_iron", "general").
local function isId(v: any): boolean
	return Validate.shortString(v, 40) and string.match(v, "^[%l%d_]+$") ~= nil
end

-- Unique item guids: "itm_" + 8 hex characters (InventoryService).
local function isGuid(v: any): boolean
	return type(v) == "string" and string.match(v, "^itm_%x%x%x%x%x%x%x%x$") ~= nil
end

-- Party ids: "pty_" + 8 hex characters (PartyService).
local function isPartyId(v: any): boolean
	return type(v) == "string" and string.match(v, "^pty_%x%x%x%x%x%x%x%x$") ~= nil
end

-- Studio's local test server names its players Player1, Player2... with negative UserIds (-1, -2...), so in
-- Studio negative ids are accepted too; live servers only ever see positive ones.
local IS_STUDIO = game:GetService("RunService"):IsStudio()

local function isUserId(v: any): boolean
	if IS_STUDIO and Validate.integer(v, -100, -1) then
		return true
	end
	return Validate.integer(v, 1, 2 ^ 53)
end

-- Trade ids: "trd_" + 8 hex characters (TradeService, Slice 8).
local function isTradeId(v: any): boolean
	return type(v) == "string" and string.match(v, "^trd_%x%x%x%x%x%x%x%x$") ~= nil
end

-- Guild ids: "gld_" + 8 hex characters (GuildService, Slice 8).
local function isGuildId(v: any): boolean
	return type(v) == "string" and string.match(v, "^gld_%x%x%x%x%x%x%x%x$") ~= nil
end

return {
	-- SetSynergy(id): the active school synergy (Skills.Synergies id, "" = none); MasteryService checks the unlock.
	SetSynergy = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(id)
			return type(id) == "string" and #id <= 32
		end,
	},
	-- Armour (A, Plan 1.0): EquipArmor(guid), the slot is the item's own; UnequipArmor(slot); both out of combat.
	-- SetAppearance(hideArmor): Settings.Appearance.HideArmor, what everyone sees on this player.
	-- SetLook(look): the Look screen; look = { Hair, HairColor, Face, EyeColor, Skin, Outfit } (ids of Data/Looks;
	-- the server checks the ids and that the outfit is owned).
	EquipArmor = { Direction = "ToServer", Rate = 4, Validate = function(guid) return isGuid(guid) end },
	UnequipArmor = { Direction = "ToServer", Rate = 4, Validate = function(slot) return Validate.oneOf(slot, ARMOR_SLOTS) end },
	SetAppearance = { Direction = "ToServer", Rate = 2, Validate = function(hideArmor) return type(hideArmor) == "boolean" end },
	SetLook = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(look)
			if type(look) ~= "table" then
				return false
			end
			for _, key in { "Hair", "HairColor", "Face", "EyeColor", "Skin", "Outfit" } do
				if type(look[key]) ~= "string" or #look[key] > 40 then
					return false
				end
			end
			return true
		end,
	},
	-- Origins (A, Plan 1.0 hero): OriginDraw() the Awakening or a Fate Token draw, at the obelisk;
	-- OriginChoose(index) 1..#Pending keeps that draw, 0 = "Keep mine"; OriginSetVariant(variant) 0 = base.
	OriginDraw = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	OriginChoose = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(index) return Validate.finite(index) and index >= 0 and index <= 3 and index % 1 == 0 end,
	},
	OriginSetVariant = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(variant) return Validate.finite(variant) and variant >= 0 and variant <= 3 and variant % 1 == 0 end,
	},
	-- RootStruggle(action): the Forest Guardian Root Prison escape, "Tap" | "Hold" | "Release" (ForestGuardian Brain).
	RootStruggle = {
		Direction = "ToServer",
		Rate = 8,
		Validate = function(action)
			return action == "Tap" or action == "Hold" or action == "Release"
		end,
	},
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

	-- Party (PartyService, Greenhaven; Slice 6). Same-server invites only.
	PartyInvite = { Direction = "ToServer", Rate = 2, Validate = function(userId) return isUserId(userId) end },
	PartyRespond = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(partyId, accept)
			return isPartyId(partyId) and type(accept) == "boolean"
		end,
	},
	PartyLeave = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	PartyKick = { Direction = "ToServer", Rate = 2, Validate = function(userId) return isUserId(userId) end },
	PartyPromote = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
	-- Dungeon entry (TravelService, Greenhaven): DungeonStart(dungeonId) by the leader or a solo player at the entrance;
	-- DungeonCancel() by any member during the countdown.
	DungeonStart = { Direction = "ToServer", Rate = 1, Validate = function(dungeonId) return isId(dungeonId) end },
	DungeonCancel = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	-- Dungeon place (DungeonService): DungeonLeave() = return to Greenhaven now. The chest is a ProximityPrompt.
	DungeonLeave = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	-- Zone travel (TravelService, hub and zones; Slice 9). ZoneTravel(placeKey, confirmed) answers the server's Confirm
	-- (the portal prompt itself is handled on the server); ZoneCancel() stops a charge or a party countdown;
	-- ZoneFollow(travelId) follows the party through the gate; ZoneContinue(accept) answers "Continue in <zone>?".
	ZoneTravel = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(key, confirmed)
			return Validate.shortString(key, 32) and (confirmed == nil or type(confirmed) == "boolean")
		end,
	},
	ZoneCancel = { Direction = "ToServer", Rate = 2, Validate = function() return true end },
	ZoneFollow = { Direction = "ToServer", Rate = 1, Validate = function(travelId) return Validate.shortString(travelId, 40) end },
	ZoneContinue = { Direction = "ToServer", Rate = 1, Validate = function(accept) return type(accept) == "boolean" end },
	-- World boss (WorldBossService relay in the hub; Slice 9): WorldBossGo(bossId) = join the announced Forest server.
	WorldBossGo = { Direction = "ToServer", Rate = 1, Validate = function(bossId) return Validate.shortString(bossId, 32) end },

	-- Trade (TradeService, Greenhaven; Slice 8). Same server, town SafeZone only. Payloads: J-social.md 4.1.
	TradeRequest = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
	TradeRespond = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(id, accept)
			return isTradeId(id) and type(accept) == "boolean"
		end,
	},
	TradeAddItem = {
		Direction = "ToServer",
		Rate = 8,
		Validate = function(id, guid)
			return isTradeId(id) and isGuid(guid)
		end,
	},
	TradeAddStack = {
		Direction = "ToServer",
		Rate = 8,
		Validate = function(id, stackId, count)
			return isTradeId(id) and isId(stackId) and Validate.integer(count, 1, 100000)
		end,
	},
	TradeRemove = {
		Direction = "ToServer",
		Rate = 8,
		Validate = function(id, slot)
			return isTradeId(id) and Validate.integer(slot, 1, Balance.Trade.MaxSlots)
		end,
	},
	TradeSetGold = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(id, amount)
			return isTradeId(id) and Validate.integer(amount, 0, Balance.Trade.MaxGold)
		end,
	},
	TradeReady = {
		Direction = "ToServer",
		Rate = 4,
		Validate = function(id, ready)
			return isTradeId(id) and type(ready) == "boolean"
		end,
	},
	TradeConfirm = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(id, version)
			return isTradeId(id) and Validate.integer(version, 1, 2 ^ 31)
		end,
	},
	TradeCancel = { Direction = "ToServer", Rate = 2, Validate = function(id) return isTradeId(id) end },

	-- Guild (GuildService, Greenhaven; Slice 8). The dungeon place doesn't run it.
	GuildCreate = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function(name, tag, c1, c2)
			local count = #Balance.Guild.Colors
			return Validate.shortString(name, Balance.Guild.NameMax)
				and Validate.shortString(tag, Balance.Guild.TagMax)
				and Validate.integer(c1, 1, count)
				and Validate.integer(c2, 1, count)
		end,
	},
	GuildInvite = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
	-- GuildInviteName(username): cross-server invite by exact Roblox username (online players only).
	GuildInviteName = { Direction = "ToServer", Rate = 1, Validate = function(name) return Validate.shortString(name, 20) end },
	GuildRespond = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(guildId, accept)
			return isGuildId(guildId) and type(accept) == "boolean"
		end,
	},
	GuildLeave = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	GuildKick = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
	GuildSetRank = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function(userId, rank)
			return isUserId(userId) and Validate.oneOf(rank, { "Officer", "Member" })
		end,
	},
	GuildTransfer = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },
	GuildDisband = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	GuildSetMotd = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function(text)
			return type(text) == "string" and #text <= Balance.Guild.MotdMax
		end,
	},
	GuildRoster = { Direction = "ToServer", Rate = 1, Validate = function() return true end }, -- server caches 10 s
	GuildJoinServer = { Direction = "ToServer", Rate = 1, Validate = function(userId) return isUserId(userId) end },

	-- Social (Slice 8)
	SetSocialSetting = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(key, on)
			return Validate.oneOf(key, { "Trades", "GuildInvites", "PartyInvites" }) and type(on) == "boolean"
		end,
	},
	Inspect = { Direction = "ToServer", Rate = 2, Validate = function(userId) return isUserId(userId) end },
	-- Client settings (C/A, profile v6 Settings.Client): music and effects volume 0..1, camera shake, hit-stop.
	-- Sprint intent (A server / C client): usable in combat; the server decides the effective state.
	Sprint = { Direction = "ToServer", Rate = 4, Validate = function(on) return type(on) == "boolean" end },
	MountToggle = { Direction = "ToServer", Rate = 4, Validate = function(on) return type(on) == "boolean" end }, -- session I: call / dismount the mount
	SetClientSettings = {
		Direction = "ToServer",
		Rate = 1,
		Validate = function(music, sfx, shake, hitStop)
			return Validate.finite(music) and music >= 0 and music <= 1
				and Validate.finite(sfx) and sfx >= 0 and sfx <= 1
				and Validate.oneOf(shake, { "Full", "Reduced", "Off" })
				and type(hitStop) == "boolean"
		end,
	},

	TradeState = { Direction = "ToClient" }, -- (view: TradeView?) nil = closed
	TradeRequested = { Direction = "ToClient" }, -- ({ TradeId, FromUserId, FromName, ExpiresIn })
	GuildState = { Direction = "ToClient" }, -- (view: GuildView?) nil = no guild
	GuildInvited = { Direction = "ToClient" }, -- ({ GuildId, Name, Tag, Colors, FromName, ExpiresIn })
	GuildRosterList = { Direction = "ToClient" }, -- ({ RosterRow })
	GuildFeed = { Direction = "ToClient" }, -- ({ Text, At }) system line for the Guild chat tab
	InspectResult = { Direction = "ToClient" }, -- ({ UserId, Name, Level, School, Weapon, Tier, Mastery, Guild? })

	PartyState = { Direction = "ToClient" }, -- (state: PartyView?) nil = not in a party
	PartyInvited = { Direction = "ToClient" }, -- ({ PartyId, FromUserId, FromName, ExpiresIn })
	-- Every 1 s to each member of a party of 2+ (PartyService; C's compass): the other members' positions.
	PartyPositions = { Direction = "ToClient", Unreliable = true }, -- ({ { UserId, Place, Position: Vector3? } })
	DungeonState = { Direction = "ToClient" }, -- (state: DungeonView?) dungeon place only

	Snapshot = { Direction = "ToClient" }, -- (data: table)
	Delta = { Direction = "ToClient" }, -- (key: string, value: any) top-level profile key
	Notify = { Direction = "ToClient" }, -- (kind: string, payload: table)
	Correction = { Direction = "ToClient" }, -- (action: string, reason: string)
	Effect = { Direction = "ToClient", Unreliable = true }, -- (kind: string, payload: table)
	NodeState = { Direction = "ToClient" }, -- (nodeId: string, readyIn: number) per-player ResourceNode state
}
