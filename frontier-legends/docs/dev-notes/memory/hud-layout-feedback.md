---
name: hud-layout-feedback
description: HUD/menu feedback — player card top-left (not bottom); no dark dimming behind menus; panels opaque
metadata:
  type: feedback
---

On 2026-12-15 the owner asked for the player info card (level, HP and the other bars) to move to the top-left of the screen. Right now it sits at the bottom.

**Why:** with touch controls the bottom of the screen belongs to the thumbstick and the action buttons. This is also the common RPG convention.

**How to apply:**
- The HUD layout is top-left for the player card on both PC and mobile.
- Hand it to the client session (fl-client) after the Slice 4 playtest finishes, so it doesn't collide with the code load.
- Keep the quest tracker and the menu buttons clear of it.
- See also [[frontier-legends-gdd-doc]].

**Menus (2026-12-15).** The owner doesn't like the dark dim behind open panels (Quests, Inventory and the rest).
- Each panel's `Backdrop` should be fully transparent.
- It can still catch a tap outside the panel to close it.
- The panels themselves should be opaque. Today the world and HUD text show through them, for example the "Quest Board" sign behind the quest log.
- Apply this to all panels in the same post-test UI pass.

**Menu buttons (2026-12-15).** The 4 menu buttons C, I, K and J (character, inventory, specialization, quests) stand in a vertical column on the left edge of the screen. They sit below the player card in the top-left and keep their badges, such as the stat-points count. The same layout applies on mobile.
