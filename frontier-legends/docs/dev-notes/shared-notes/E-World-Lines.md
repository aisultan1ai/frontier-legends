# Lines that make the world feel alive (E, 2026-12-23)

These are short lines and scenes for C (display), I (small games) and B (the world boss).

**Rules:**
- ASCII only, simple English;
- a bark is at most 60 characters;
- a caption is at most 90 characters;
- `%s` keeps the existing format strings.

**When something shows** is always tied to quest state the profile already has (`Quests.Completed` / `Active`). No new save data is needed.

## Proposed data shape (needs the coordinator's yes; a new shared file)

`src/shared/Data/Lines.luau`: E writes the rows, and C shows them as speech bubbles over the NPC, or over a patron model in the tavern.

```lua
Lines.Rumors = {
	{ Who = "npc_innkeeper_tom", Text = "...", After = "main_deep_veins", Before = "main_the_grey_blight" },
	-- After / Before: quest ids (Completed / not Completed). The client picks one at random when the player
	-- comes within about 14 studs, at most once every 25 s, and never the same line twice in a row.
}
Lines.Scenes = { ruins_first_sight = { ... }, guardian_first_wake = { ... } } -- caption lists, below
```

## 1. Tavern rumours (Greenhaven, The Tavern)

`Who` is `npc_innkeeper_tom`, or `tavern_patron`: a patron model, no NPC data, a bubble only. The stages follow the main chain.

### Stage 1: new arrivals (no After; Before main_deep_veins)

| Who | Line |
|---|---|
| Tom | "New face! Sit, the stew is hot." |
| Tom | "Slimes in the bowl again. Wil swears at them daily." |
| Patron | "Saw a wolf the size of a cart near the forest." |
| Patron | "The old stone in the plaza hummed last night." |
| Patron | "Borin burnt his eyebrows off. Again." |

### Stage 2: tremors (After main_deep_veins, Before main_into_the_ruins)

| Who | Line |
|---|---|
| Tom | "Felt that? Third quake this week." |
| Tom | "Greta's miners won't go deep any more." |
| Patron | "My cups walked off the shelf on their own." |
| Patron | "Lights past the South gate. Old lights." |
| Patron | "They say the Ruins were sealed for a reason." |

### Stage 3: the grey blight (After main_into_the_ruins, Before main_the_grey_blight)

| Who | Line |
|---|---|
| Tom | "Kael came in grey to the elbows. Wouldn't say why." |
| Tom | "Forest herbs taste of ash this season." |
| Patron | "The trees past the East gate are going grey." |
| Patron | "Grey moss, thorns that move. I'm not going back." |
| Patron | "My cousin's goat ate grey moss. It bit me." |
| Patron | "Something under the forest is sick." |

### Stage 4: holding the line (After main_the_grey_blight, Before heart_planting)

| Who | Line |
|---|---|
| Tom | "You held the line? Drinks are on the house. One." |
| Tom | "Kael says the old oak in the forest glows at night." |
| Patron | "The blight stopped. It didn't leave." |
| Patron | "Hunters hear a heartbeat in the deep wood." |

### Stage 5: the Guardian walks (After heart_planting)

| Who | Line |
|---|---|
| Tom | "When the horn blows, the whole town runs east." |
| Tom | "Bring friends to the glade. Lots of friends." |
| Patron | "The forest has a guardian. And it's awake." |
| Patron | "It swung a root as long as this street." |
| Patron | "Took ten of us. I hid behind six of them." |

### Other town barks (same shape, any NPC)

| Who | Stage | Line |
|---|---|---|
| Borin | 2 | "Quakes crack my moulds. Bad for business." |
| Borin | 3 | "Grey sap rusts steel overnight. Keep it clean." |
| Lina | 3 | "No forest herbs this week. Meadow ones only." |
| Lina | 5 | "Guardian bark? I'll pay double for it." |
| Maren | 2 | "The old stone has never hummed like this." |
| Maren | 5 | "The forest is answering us. Listen to it." |

## 2. First sight of the Ruins

**Trigger:** the first time the player enters the Ancient Ruins dungeon (`DungeonService`, first run start). It is shown once per profile. Profile flag: `Quests.Completed.main_into_the_ruins` is not yet set and the player is in the dungeon. Or a `Seen` key, if C prefers.

**Form:**
- 3 captions, 2.5 s each, letterboxed;
- the camera slowly pans the first hall (if I can give one camera path);
- otherwise captions only, over normal play.

1. "Stone halls, older than Greenhaven. Older than anyone."
2. "Lamps that no hand has lit in a thousand years... are lit."
3. "Something below knows you are here."

**Orrin's line when the player turns in main_gate_of_the_ancients** (already in the quest Complete text; no change). Optional bark at the South gate after accept: "Mind the shields. The dead still remember drills."

**After the first Warden kill**, one caption: "The Warden falls. Deeper doors stay shut... for now."

## 3. The Guardian wakes

### 3a. Replacements for WorldBossService TEXT
The format strings are kept; B owns the file. My suggestion: shorter and phone-friendly.

| Key | Current | Proposed |
|---|---|---|
| Soon | "%s stirs in the Whispering Forest glade" | "The ground shakes. %s stirs in the glade." |
| SoonAgain | "%s wakes in 1 minute!" | "%s wakes in 1 minute! Gather at the glade." |
| Awake | "%s has awakened in the glade!" | "%s is awake! To the glade!" |
| Defeated | "%s has fallen. The forest rests." | "%s kneels. The forest rests." |
| Fled | "%s sinks back into the earth." | keep |
| Reset | "No one stands in the glade: %s's wounds close." | "The glade is empty. %s heals." |
| Wall | "Thorns rise around %s: stay inside the ring!" | "Thorns rise! Stay inside the ring!" |
| Wall2 | "The thorns close in around %s!" | keep |
| Enrage | "%s's patience ends: its attacks quicken!" | "%s is enraged! Its attacks quicken!" |

### 3b. The first wake on a server (once, after the first heart_planting turn-in)
- **Triggers:** WorldBossService already starts the first awakening `Announce` seconds after that turn-in. At that moment, every player in the Forest gets 3 captions, and players elsewhere get the toast only.
  1. "The Heartwood's seed takes root. The whole forest breathes in."
  2. "Under the glade, something very old opens its eyes."
  3. "The Forest Guardian is waking. It will not be gentle."
- **Heartwood line, to the player who planted:** "You gave it a heart. Now it must learn who its friends are."
- **Kael bark near the camp, while the boss is up:** "Hear that? Go. I'll keep the fire lit."
- **Town horn** (if C or I plays a horn in the hub on Awake): caption "A horn from the east. The Guardian walks."

### 3c. The first Guardian kill (per player, once)
- Caption: "The Guardian kneels, then rises slowly. It does not attack again. Today."
- Heartwood line next time the player talks to it: "It remembers you now. That is a kind of friendship."

## 4. The eight Meadow small games (session I, ActivityService)

The ids and the existing text keys come from I's `ZoneEvents.Activities` (I-activities.md). Existing keys are kept as I wrote them; the new lines are below.
- **HintText** is a small caption the first time a player enters the game's Radius each session.
- **Done** is the line on success.

If I prefers other key names, the texts stay the same.

| Game id | HintText (first visit) | Done line (on success) | Note |
|---|---|---|---|
| `stone_circle` | "Seven stones, seven notes. Low to high." | "The circle sings. Something clicks open." | WrongText kept |
| `wishing_well` | "Old coins glint at the bottom. Toss one in?" | "A warm wish settles on you. (+XP for 10 min)" | Prompt "Toss a coin" kept |
| `bubble_springs` | "The ground gurgles. Stand on a swelling spring!" | (on a launch) "Whee!" or no text | no prompt; first launch only |
| `lost_lamb` | "Baa... A lamb is stuck far from the camp." | WonText kept | Start, Smelled and Won texts kept |
| `frog_choir` | "The frogs are practising. Can you keep up?" | "The choir bows. Well, they blink." | WrongText kept |
| `flour_chute` | "The mill's old flour chute. It looks fast." | (at the bottom) "Again? Again." | Prompt "Slide down" kept |
| `raided_stores` | "Claw marks on the store door. Wolves come here." | WonText kept | Start, Won and Lost texts kept |
| `signal_fire` | "A beacon, ready to light. Towns once answered." | HornText kept | the horn line is already good |

**One NPC line per game** to point players at the games (stage 1 rumours or the owner's bark):

| Who | Line | Game |
|---|---|---|
| Wil | "The old stones hum if you hit them right." | stone_circle |
| Tom | "Toss a coin in the camp well. Works for me." | wishing_well |
| Patron | "The springs in the bowl threw my hat to the moon." | bubble_springs |
| Wil | "Lost a lamb again. Bring her home if you see her?" | lost_lamb |
| Patron | "There's a pond where the frogs sing in tune." | frog_choir |
| Patron | "Kids slide down the mill chute. So do I." | flour_chute |
| Wil | "Wolves keep raiding the mill store up the ridge." | raided_stores |
| Maren | "Light the old signal on the cliffs. We'll answer." | signal_fire |
