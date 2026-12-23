# Opening texts for C (E, 2026-12-23)

These are the player-facing texts for the new opening (`Quests.Switches.NewOpening`). They are not live until the switch is turned on.

**Rules used throughout:**
- simple English and ASCII only (straight quotes, `-` not a dash);
- one-line barks are at most 60 characters;
- card bodies are at most 2 short lines (about 90 characters);
- buttons are 1-3 words;
- `{name}`, `{n}` and similar are fill-ins.

Quest Offer, Progress and Complete texts are already in Data/Quests (`Quests.NewOpening`). This file covers everything else on screen.

## 1. The Traveller Road (main_on_the_road)

### Hale's speech bubbles
These are shown above Hale, about 3 s each. The client fires them on these triggers:

| When | Line |
|---|---|
| Spawn, before the wolves appear | "Easy now, nearly at Greenhaven..." |
| Wolves appear (the quest auto-accepts) | "Wolves! Off the wagon, traveller!" |
| Loaner blade given | "Take this blade. Swing it, don't admire it!" |
| After the 1st wolf dies | "Good! Hold the button for a heavy blow." |
| After the 2nd wolf dies | "Block when they lunge. Dodge if they circle." |
| After the 3rd wolf dies | "Your skills are under your thumb. Use them!" |
| Player HP under 40% | "Back off and breathe. Then go again." |
| Alpha appears | "That's the big one. Watch its leap!" |
| Alpha dies | "Ha! Greenhaven will want to meet you." |
| Player walks away from Hale before turning in | "Not that way, traveller. Back here." |

### Toasts
- **Loaner given:** "Caravan Blade (borrowed)"
- **Turned in:**
  - "Caravan Blade returned"
  - "Level 2!"
  - "The town gate is open"

### Prompts on the road
- Hale before the fight: "Talk"
- Hale after the fight: "Turn in"
- The town gate: "Enter Greenhaven"

## 2. The Awakening (obelisk, main_elders_welcome)

### Proximity prompt
"Touch the stone"

### Card 1: intro (full screen, opaque panel, no dimming)
- **Title:** "The Awakening"
- **Body:** "The old stone wakes the blood of everyone who touches it. What runs in yours?"
- **Small text:** "3 free draws. Keep the one you like."
- **Button:** "Awaken"

### Card 2: one draw revealed
- **Top:**
  - rarity label in its colour: "COMMON", "UNCOMMON", "RARE", "EPIC" or "LEGENDARY";
  - under it, `{Origin.Name}` and `{Origin.Title}`, e.g. "Stonekin of the Deep Veins".
- **Body:** `{Origin.Blurb}` (already in Data/Origins; all blurbs fit in 60 characters).
- **Two ability lines:**
  - "Passive: {passive line}"
  - "Ability: {active name} - {active line}"
- **Footer:** "Draws left: {n}"
- **Buttons:**
  - "Draw again" (hidden at 0);
  - "Keep this".

### Passive and ability lines
These are templates. **Every number is read from Data/Origins**, so the text stays right when B rebalances; never hard-code it.
- `{P.Value%}` means `Passive.Value` x 100, and `{A.HealPercent%}` means `Active.HealPercent` x 100.
- Round to whole numbers, or to one decimal place under 10.
- `{A.Root}` is in seconds as stored.

| Origin | Passive line | Ability line |
|---|---|---|
| Hearthfolk | "Potions heal {P.Value%} more." | "Second Wind - heal {A.HealPercent%} over {A.Over}s." |
| Stonekin | "+{P.Value%} max health." | "Stand Firm - take {1 - A.DamageTakenMultiplier as %} less damage, can't be staggered." |
| Reedfolk | "+{P.Value%} speed out of combat." | "Gust Step - an extra dodge." |
| Rootborn | "Gather {P.Value%} faster." | "Bramble Snare - hit and root an enemy for {A.Root}s." |
| Moonmarked | "+{P.Value%} crit chance at night." | "Moonveil - fade for {A.Duration}s, enemies lose track of you." |
| Emberblood | "{P.Chance%} of hits set enemies burning." | "Kindle - your next {A.NextHits} hits deal {A.BonusMultiplier%} more." |
| Starwoven | "Find a few more common materials." | "Blink - flash a short way forward." |

The ability's cooldown is also read from `A.Cooldown`, for the tooltip line "Cooldown {A.Cooldown}s".

### Card 3: choose (after the last draw, or when the player taps "Keep this")
This card appears only when more than one origin was drawn.
- **Title:** "Choose your bloodline"
- **Body:** a row of the drawn cards, small. Tap one to select it.
- **Button:** "Awaken as {Origin.Name}"
- **Confirm sheet:**
  - "Become {Origin.Name}? You can change it later with an Awakening token."
  - Buttons: "Yes" / "Back".

### Card 4: done
- **Title:** "{Origin.Name} awakens"
- **Body:** "Your bloodline will grow as you do. Look for new marks at levels 6, 12 and 18."
- **Button:** "Continue"
- **Toast:** "New ability: {active name}"

### Odds panel (an "Odds" link on cards 1 and 2)
Both lines must be shown. Both are true: base odds per draw, plus the guarantee.
- **Title:** "Awakening odds"
- **Rows:**
  - "Common - Hearthfolk 28%, Stonekin 26%"
  - "Uncommon - Reedfolk 16%, Rootborn 15%"
  - "Rare - Moonmarked 8%"
  - "Epic - Emberblood 5%"
  - "Legendary - Starwoven 2%"
- **Guarantee text:** "Guaranteed: Rare or better within 5 draws, Epic or better within 12, Legendary within 25."
- **Counters (one line each, from profile Origin.Pity):**
  - "Rare or better in {n} draws"
  - "Epic or better in {n} draws"
  - "Legendary in {n} draws"
- **Footer:** "Draws are free. They are earned by playing and can't be bought."

### Tokens later in the game
- **Toast when one is earned:** "Awakening token earned ({n}/5)"
- **Obelisk prompt when the player has a token:** "Awaken again"
- **Message at 5 tokens:** "You hold 5 tokens. Use one at the obelisk."

## 3. Choosing a school (main_first_steps)

### Hall signs (one short line under each hall name)

| Hall | Line |
|---|---|
| Hall of the Shield (Sword) | "Stand your ground. Protect your friends." |
| Hall of Shadows (Daggers) | "Strike fast. Vanish faster." |
| Hall of the Hunt (Bow) | "Pick them off before they get close." |
| Hall of the Arcane (Staff) | "Bend the elements. Hit from range." |

### Weapon rack
- **Prompt:** "Take {weapon name}"
- **Sheet before taking:**
  - **Title:** "{School} school"
  - **Body:** "{hall line}. You can learn the other schools later."
  - **Buttons:** "Take it" / "Look around"
- **Toast after taking:** "{weapon name} equipped. Your old blade goes back to Hale."
  - This applies only if the loaner is still held. If not, the toast is just "{weapon name} equipped".

### Trainer lines (one bark when the player enters the yard)

| Trainer | Line |
|---|---|
| Sword | "Shield up. Now hit the dummy, not the air." |
| Daggers | "Quick cuts. Don't stand still." |
| Bow | "Draw, breathe, loose. Again." |
| Staff | "Feel the charge. Let it go at the dummy." |

### Toasts and quest-log line
- **Toast after the turn-in:** "Welcome to the {School} school!"
- **QuestTracker line for the Equip "Any" objective:** "Take up a weapon in a school hall" (QuestService already builds this).
- **QuestTracker line for the Origin objective:** "Awaken at the obelisk" (already built).

## 4. The first Rare weapon (main_quenching_gel reward at Borin)

### Reward reveal
This is a full card, shown once.
- **Label:** "RARE" (blue, `ItemDisplay.Rare`)
- **Name:** "{weapon name}"
- **Body:** "The first blade quenched in the new gel. Made for you."
- **Stats line:** "Damage 20 (yours: {current})"
- **Buttons:** "Equip now" / "Later"
- **Toast after equipping:** "Take it to Borin's forge: +1 never fails."

### Weapon one-liners (inventory tooltip)

| Weapon | Line |
|---|---|
| Greenhaven Oathblade | "Sworn steel and a buckler with the town's crest." |
| Twinfang Daggers | "Two bites, one heartbeat apart." |
| Skyreach Bow | "Light string, long reach." |
| Lantern Staff | "A warm light that never quite goes out." |

### The first +1
- **Forge toast on the first +1 (this run only):** "+1! Your weapon is stronger."
- **The quest's Enhance objective:** QuestService builds this text already.
