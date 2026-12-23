> **Status 2026-12-23:** §1–§10 have landed (with the coordinator's Arcane T1 and name changes); `src/shared` is the
> truth now. Still open: the one-argument `SetAppearance`, `SetLook`, `Data/Looks` (§4, §4b) and the profile **v10**
> CONTRACTS text (§10). See "Open patches (v10)" at the end.

# Armour: shared-file patches (session A to the coordinator, 2026-12-23)

My server code (CharacterService, PlayerDataService v9, InventoryService, FirstPersonController) is already in the
working tree.
- It works only once patches 1–4 land.
- Before then:
  - no armour items exist;
  - the remotes are not registered (one warn);
  - `GetStats` gets no gear (it checks for `Formulas.ArmorStats`).

## 1. New file `src/shared/Data/Armor.luau`
Copy `docs/dev-notes/sessions/A-armor-patches/Armor.luau` as it is (selene clean).

## 2. `src/shared/Data/Weapons.luau`: merge armour into the unique items
Add just before `return Weapons`:
```lua
-- Armour (Data/Armor) joins the unique items, so inventory, forge, trade, shop, loot and quests handle it unchanged.
-- Code that means "a weapon" checks def.School (armour has Slot instead).
local Armor = require(script.Parent:WaitForChild("Armor"))
for id, def in (Armor :: any).Items do
	assert((Weapons.Items :: any)[id] == nil, "armour id collides with a weapon id: " .. id)
	(Weapons.Items :: any)[id] = def
end
```
Also change the comment above `Weapons.Items` from "Category is always \"Weapons\"" to:
"Category is "Weapons" here; merged armour (bottom of file) has "Armor"."

## 3. `src/shared/Formulas.luau`: `Formulas.ArmorStats`
Add the function in `A-armor-patches/ArmorStats.formulas.luau` after `Formulas.DamageTaken`. It uses
`Balance.QualityMultiplier`, `Balance.EnhancePerLevel` and `Balance.Forge.EnhanceMax`, which exist already.
`DerivedStats` needs no change: its `gear` argument already adds Strength, Agility, Intelligence and Defense, Health
to MaxHealth and Stamina to MaxStamina.

## 4. `src/shared/Net/Definitions.luau`
Next to `Equip`; `ARMOR_SLOTS` is a new local next to `WEAPON_SLOTS`:
```lua
local ARMOR_SLOTS = { "Helmet", "Chest", "Boots", "Accessory" }
```
```lua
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
```

## 4b. New file `src/shared/Data/Looks.luau` (the own avatar)
- Copy `A-armor-patches/Looks.luau`: the standard body (`Body.Scales`, `Body.Parts`), `Default`, and the lists
  Hair (12), HairColor (10), Face (8), EyeColor (8), Skin (12), Outfit (Traveller + 4 school outfits), SchoolOutfit.
- C and G own the lists after it lands. CharacterService has a built-in fallback if the module is missing, so the
  game runs before it lands (one look only).
- The ids must stay in step with the PlayerDataService v9 template (`Look`, `Outfits`).

## 5. `src/shared/Data/Recipes.luau`
- Paste `A-armor-patches/Recipes.armor.luau` inside `Recipes.Craft`, after `craft_staff_inferno`. I checked every
  input id against Items and every output against Armor.
- Append to `Recipes.CraftOrder`:
```lua
	"craft_heavy_helmet_1", "craft_heavy_chest_1", "craft_heavy_boots_1",
	"craft_light_helmet_1", "craft_light_chest_1", "craft_light_boots_1",
	"craft_arcane_helmet_1", "craft_arcane_chest_1", "craft_arcane_boots_1",
	"craft_heavy_helmet_2", "craft_heavy_chest_2", "craft_heavy_boots_2",
	"craft_light_helmet_2", "craft_light_chest_2", "craft_light_boots_2",
	"craft_arcane_helmet_2", "craft_arcane_chest_2", "craft_arcane_boots_2",
```
- Change the comment "Creates one unique weapon" to "Creates one unique weapon or armour piece".

## 6. `src/shared/Data/ItemDisplay.luau`
Add the `"Armor"` tab after `"Weapons"`:
```lua
ItemDisplay.Categories = { "Weapons", "Armor", "Ore", "Crystal", "Wood", "Herbs", "Monster Parts", "Materials", "Consumables", "Quest" }
```

## 7. Items, Balance
- No change needed.
- Optional: `part_spider_silk` in Items has the comment "Cave Spider (later)". The spiders exist now, so the comment
  can go.

## 8. ForgeService and ShopService (not my files; one line each)
Their local `isEquipped` checks only the Loadout, so an equipped armour piece reaches `RemoveItem`. That refuses it,
so nothing is lost, but the player gets "Could not ..." instead of "Unequip it first". Replace the bodies with
InventoryService's check, which covers the Loadout and every Armor slot:
- ForgeService ~101:
  ```lua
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
  ```
  In ForgeService ~349, after an Enhance, `isEquipped` then also covers armour, so `RefreshGear` runs for it.
  CharacterService's ItemChanged handler also covers armour now, so this is only belt and braces.
- ShopService ~119:
  ```lua
  local function isEquipped(player: Player, guid: string): boolean
  	return InventoryService:IsEquipped(player, guid)
  end
  ```
  `InventoryService:IsEquipped(player, guid)` is new (A).

## 9. CombatService, MonsterService, DamageCalculator: no patch
- Outgoing damage reads `GetStats()[school.Stat]` and `CritChance`.
- Incoming damage reads `GetStats().Defense` through `Formulas.DamageTaken`.
- Both now include armour. Nothing to change in B's files.

## 10. CONTRACTS ("CharacterService (session A)", plus a new "Armour" block)
- **Data:**
  - `Data/Armor`: `Items`, `Slots`, `Sets`, `Order`.
  - Armour items are merged into `Weapons.Items`, with `Category = "Armor"`, a `Slot` and no `School`.
  - **Any code that means "a weapon" must check `def.School ~= nil`.**
- **Profile v9:**
  - `Armor = { Helmet?, Chest?, Boots?, Accessory? }` (guids);
  - `Settings.Appearance = { HideArmor }`;
  - (v10) `Look = { Hair, HairColor, Face, EyeColor, Skin, Outfit, Chosen }`, `Outfits = { [outfitId] = true }`,
    `Origin = { Id, Variant, Book, Tokens, Draws, Pity = { Rare, Epic, Legendary }, Pending, Granted }` (E's design;
    OriginService owns the Origin rules);
  - replicated keys `Armor`, `Settings`, `Look`, `Outfits` (and `Origin` from OriginService).
- **Remotes:**
  - `EquipArmor(guid)`: the item's own slot, out of combat;
  - `UnequipArmor(slot)`: out of combat;
  - `SetAppearance(hideArmor)`;
  - `SetLook(look)`: all six ids known, the outfit owned, out of combat; sets `Look.Chosen = true`.
- **Standard body:** every character is loaded by CharacterService with `LoadCharacterWithHumanoidDescriptionAsync`
  from `Data/Looks.Body` plus the player's Look. The player's Roblox avatar (clothing, accessories, body parts,
  scales, animation packs) is never used. Nobody else may call `LoadCharacter`.
- **Outfits:** `CharacterService:GrantOutfit(player, outfitId) -> boolean`. The school weapon racks grant
  `Looks.SchoolOutfit[school]` on the first visit.
- **Stats:** `Formulas.ArmorStats(pieces)` is the `gear` of `DerivedStats`, with quality and +5 %/Enhance level per
  stat.
- **Equipped check:** `InventoryService:IsEquipped(player, guid)` covers the Loadout and Armor. Use it before
  removing an item.
- **Character model:**
  - each piece is a Model under the character with attribute `ArmorPiece = slot` and `ArmorId`;
  - its parts carry `ArmorBodyPart` (the R15 part they are welded to) and are Massless, CanCollide, CanQuery and
    CanTouch off;
  - the Look pieces are Models with attribute `LookPiece = "Hair" | "Outfit"` (same part rules); the face decals
    `LookFace` / `LookEyes` sit on the Head;
  - an outfit part is left out while armour covers its slot; a helmet with `Hides = { "Hair" }` hides the hair.
  - Don't destroy or reparent these from other services.
- **Armour models:** `ServerStorage.Assets.Armor["Armor_<Set>_<Slot>_<Tier>"]`. Each is a Model with one child Model
  per covered body part (named exactly like the R15 part). Its WorldPivot is that part's CFrame on the standard body,
  and its Vector3 attribute `RefSize` is that part's size there. Everyone has the standard body, so the runtime scale
  is 1; RefSize only absorbs a later retune of `Looks.Body`. A missing model falls back to the code-built stand-in.
  Hair models (`ServerStorage.Assets.Hair`) use the same format.

## Open patches (v10, own avatar)
1. `src/shared/Net/Definitions.luau`: replace `SetAppearance` with the one-argument version and add `SetLook`
   (the code block in §4). Comment line: `-- SetAppearance(hideArmor): Settings.Appearance.HideArmor.`
2. New `src/shared/Data/Looks.luau` = `A-armor-patches/Looks.luau` (§4b).
3. CONTRACTS: the §10 "Profile" lines now say **v10** for `Look`, `Outfits` and `Origin`. `Settings.Appearance` is
   `{ HideArmor }`; v10 removes HideClothing. Keep the standard-body, outfit and `SetLook` lines from §10.
4. Optional cleanup in `Data/Armor.luau`: `Hides` only matters for `"Hair"`, so `HAT` can go and `HAT_HAIR` becomes
   `{ "Hair" }`. The code ignores `"Hat"`, so leaving it does no harm.
