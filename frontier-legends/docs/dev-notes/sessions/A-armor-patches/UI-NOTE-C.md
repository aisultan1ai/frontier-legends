# Armour: note for C (UI), from A, 2026-12-23

**Server remotes** (once the coordinator lands them):
- `EquipArmor(guid)`: the item's own slot; it replaces that slot.
- `UnequipArmor(slot)`: slot is Helmet, Chest, Boots or Accessory. Both are refused in combat with a Message.
- `SetAppearance(hideArmor)`: one toggle, "Hide my armour" (the "Hide my Roblox clothing" toggle is gone: nobody wears
  Roblox clothing any more).
- `SetLook({ Hair, HairColor, Face, EyeColor, Skin, Outfit })`: the Look screen and the Inn mirror outfit picker.
  Ids from `Data/Looks`; only owned outfits (`Outfits`) are accepted. Refused in combat with a Message. Sets
  `Look.Chosen = true`.

**Data:**
- Armour items are in `Weapons.Items`, also in `Data/Armor.Items`, with `Category = "Armor"`, `Slot`, `Set`, `Tier`
  and `Stats`, and no `School` or `BaseDamage`.
- The profile `Armor = { Helmet = guid?, ... }` is replicated as key `Armor`.
- `Settings.Appearance = { HideArmor }` is replicated as key `Settings`.
- `Look` and `Outfits` are replicated as keys `Look` and `Outfits`. `Look.Chosen == false` means the player has
  never confirmed the Look screen.

**What the UI needs:**
1. **Inventory:**
   - an "Armor" tab (ItemDisplay patch);
   - an armour item opens with Equip or Unequip, like weapons;
   - it is marked equipped when its guid is in `Armor`.
2. **Character panel:** 4 armour slots (Helmet, Chest, Boots, Accessory), empty or the item with its quality colour.
   Clicking an empty slot filters the inventory to that slot.
3. **ItemInfo and ForgePanel:**
   - for armour show the `Stats` lines instead of "Damage";
   - use `Formulas.ArmorStats({ { Def = def, Quality = q, Enhance = e } })` for the real numbers, and the same call
     for the Enhance preview (+1);
   - compare with what is equipped in that slot (green or red arrows).
4. **Stat sheet:** `GetStats` on the server now includes armour. If the client computes DerivedStats itself, pass
   `Formulas.ArmorStats(...)` of the equipped pieces as `gear`.
5. **Forge:** the 18 armour recipes come in `Recipes.CraftOrder`. Group them by set, with a set tab or header. The
   craft call is unchanged.
6. **Weapon-only code:** anything that treats every `Weapons.Items` entry as a weapon must check `def.School`. These
   are your files:
   - CombatController ~384 (Primary only, so fine);
   - ItemInfo, ForgePanel, TradePanel, QuestInfo, PlayerMenu (they show damage).
7. **First person:** FirstPersonController (mine) already keeps arm armour visible with the arms.
