# Handoff: continuing on another computer

> **Start here (2026-12-24).** This section is the current state. The older sections below are history: where they disagree, this one is right.

## Current state (2026-12-24)

**Direction.** The owner approved `docs/PLAN-1.0.md`: a finished game, not an MVP, with one region (levels 1-20) at high quality. Read it first. The owner judges the whole result at the end, in the game, by "is it beautiful and fun?".

**Standing rules**
- Claude never publishes a Place or the package, changes Game Settings, buys credits or commits, unless the owner asks for it.
- No crosses, plus or X shapes (also from above), crescents, spires, hooded or religious figures. No "coming soon" text and no prompt that does nothing.
- No Roblox skins: everyone uses the same standard blocky R15 body (`Data/Looks.Body`). The custom "Hero" body and the two-body choice were dropped by the owner on 2026-12-24.
- selene misses some syntax errors. After every shared change, compile all scripts in a Studio Edit session with `loadstring(script.Source)`, and never start a line with `(` after another statement.

### Set up another computer
1. `git pull`. Everything except the Places is in git: code, docs, concepts, models, Blender scripts.
2. Claude memory: copy `docs/dev-notes/memory/*` into this project's memory folder on the new machine.
3. Notes that sessions shared outside the repo are copied to `docs/dev-notes/shared-notes/`. When a doc says "shared notes" or "side-session notes", look there.
4. Tools: Rokit, then `rokit install` in `frontier-legends/` (Rojo, selene, stylua). Blender 5.3.1. The Rojo plugin in Studio.
5. Run `rojo serve default.project.json` in `frontier-legends/`, open the Places from Roblox, and click Connect in each. Rojo writes the current code into every open Place.
6. `tools/blender/run_one.sh` is for the 8 GB Mac only (one Blender at a time, macOS `lockf`). Elsewhere call Blender directly.
7. The Claude sessions stay on the old machine. Start new ones from the notes in `docs/dev-notes/sessions/`.

### Places
| Place | Id | State |
|---|---|---|
| Greenhaven | 133593704297365 | v87: round town; rigged wolf and veteran in `ServerStorage.Assets` |
| Meadow Fields | 139481899045341 | **v28, saved, not published.** Slice and chunk 2 in nature kit v3, 15 new props, stone circle, Wishing Well, Bubble Springs, chests 1-5, current code. Block test passed on 2026-12-24 (below) |
| Whispering Forest | 119046862395163 | empty; plan and chunk 1 scripts ready |
| Iron Hills | 122570930330717 | empty; plan and chunk 1 scripts ready |
| Ancient Ruins | 82154494921947 | playable; the new Warden fight passed there |

- `ServerStorage.Assets` is a package (104853456848585, v4, published by the owner on 2026-12-24). Greenhaven and the Meadow both have the rigged wolves.
- In Studio, each Place has its own test save store, and Greenhaven uses `PlayerData_v1_studio`.
- The Meadow has a temporary pad `H_DevStart` (test start at the gate, works only in Studio). Remove it once the slice is accepted.

### Done on 2026-12-23
| Area | State |
|---|---|
| Posture, Break, six synergies | in game, tested (Spellblade only plausible) |
| Monster Specials | tested for skeleton, thornling, frost wolf and golem |
| Ruin Warden and Forest Guardian: new moves, intro, death | server side tested, the Warden in its real arena; client presentation not run |
| Sword body animation | works in game; the Heavy still draws a sword arc instead of a shield shove |
| Rigged wolf (22 bones, posed from code) | works in game |
| Standard body, looks, armour (18 pieces, stand-in shapes) | spawn, migration, equip tested; crafting armour not tested |
| Origins (7 peoples, free draws, active skills) | skills tested; no player screen has been run yet; draws need the `area_obelisk` part |
| New opening quests, texts, rumours | written; `Quests.Switches.NewOpening = false` |
| Eight small games, world chests, one XP blessing a day | code only; markers go in with chunk 2 step 6 |
| Mount (Woolhorn) | code only; off until the model exists |
| Kill effects, flying rewards, nature sounds, wildlife | code; see `C-client.md` for what was tested |
| Nature kit v3 (`concepts/26-nature-kit-v2/v3-slice/`) | all 38 models uploaded (ids in `ASSETS.md`, "Nature kit v3"); placed on 2026-12-24 in the slice (507 pieces, about 240K triangles) and chunk 2 (910 pieces, about 354K); not measured on a phone |
| Monsters: moss golem, its veteran, thornling, brute (`concepts/28-monsters-v2/`) | models done; no rig, not in game |
| Custom hero body (`concepts/29-hero/`) | **dropped** (owner, 2026-12-24). Do not import it; the files stay as an archive |
| Zone plans: Meadow 1200, Forest 1500, Iron Hills 1400 (`concepts/27-world/v4-zones/`) | approved |

### Meadow block test (2026-12-24, Studio Play, v28)
The owner wants one test per finished block, not one per change.
**Passed:**
- Walk without jumping: gate, ford, ramp, wolf terrace, giant oak, spur viewpoint and back; the Oak Stream crossing both ways; chunk 2 from the springs to the Old Border Wall.
- Stone circle solved and rewarded, Wishing Well blessing, chest 1 opens with the lid the right way, spring 1 launches about 20 studs.
- Moonveil fades without speed (`VeilUntil`); unused Kindle hits end after 8 s. The Daggers' Smoke was not cast.
- About 52-55 frames a second on the work PC (worst frame 95 ms). No script errors.

**Fixed from the test:** a stone shelf under the ford stones (the bed was 4.6 deep) and two stone steps up to the spur: `Map.Slice.WalkFixes`, script `v4-slice/studio/17-walk-fixes.lua`.

**Lesson:** `Terrain:WriteVoxels` drops the custom ground materials (grass turns yellow). Use parts or `FillBlock`, and look at the result.

**Not tested:** arrival through the real portal, the loading screen (the Meadow's `ReplicatedFirst` is still empty: `src/first` was never loaded there, a Rojo Connect will bring it), chests 2-5 and springs 2-4, riding (no mount model yet), a real phone.

**Seen, harmless so far:** the console repeats "No asset content representation found" for three TexturePack ids that no object in the Place names. Textures look right on screen.

### Next, in order
1. **Owner:** walk the Meadow and judge the look. Then publish and measure on a real phone. After that **H** builds chunk 3.
2. **G:** the rest of `MEADOW-MODELS.md`, then `CHUNK1-MODELS.md`.
   After placing the kit, **H** adds to Greenhaven: `npc_stablekeeper_nell`, NoMount areas, `area_obelisk`.
3. **A:** test armour crafting in the Forge. Then the 3D armour, hair, faces and outfits, made for the blocky body only.
4. **B animation:** a clean sword clip; the other three schools and all skills; rigs for the golem, thornling and brute, then the other monsters and the boss clips.
5. **B combat:** the Forgekeeper boss (`concepts/27-world/v4-zones/FORGEKEEPER-BRIEF.md`) and the zone monsters.
6. **C:** finish and test the Awakening and look screens, then check the boss presentation and sounds in the Ruins.
7. **I:** Play tests of the small games and chests; the mount with its model (attribute `Rig = "Woolhorn"`, no Animator).
8. **K:** Forest chunk 1, then Iron Hills chunk 1, when their first-view models exist.
9. Later: pets, Codex, shop, invite codes, trailer. Before release: a real phone, and two accounts on a published build.

### For the owner
- Say what you think of the golem design before it is animated.
- The published game is old, so the owner's own account is kicked there until a new version is published.
- Notes per session: `docs/dev-notes/sessions/` (L-hero-body and L-monsters are the Blender models).

---

# Older handoff notes (history)

Read this first when you start a new Claude session in this repo, for example on the owner's Mac.

## Team and way of working
- The owner (game design, playtests, decisions) and Claude (code, map, coordination). Talk to the owner in Russian, informally ("ты").
- Claude coordinates. It splits work across parallel sessions, each owning its own files.
  - Shared files under `src/shared` and `docs/CONTRACTS.md` are frozen; only the coordinator edits them.
  - Sessions do not commit. The owner commits from PyCharm.
- The GDD is a Claude Doc called "FRONTIER: LEGENDS", in the owner's Claude account. It is the design source of truth.
- Owner preferences are in `docs/dev-notes/memory/`:
  - copy those files into the new machine's Claude memory folder for this project, or just read them;
  - in short: lean testing, no religious symbols, HUD layout, the town as a social hub, school halls.

## Sessions by letter
Each work session is named by its letter (title "X: ..."). It owns its area and writes its notes in `docs/dev-notes/sessions/`. A new area gets the next free letter.

| Letter | Area | Notes |
|---|---|---|
| A | Data and character services: profile, economy, inventory, CharacterService (weapons in the hands), professions, shop, mastery, Waystones, login rewards | `session-A-data-services.md` |
| B | Combat, monsters (MonsterService plus the client MonsterAnimator), loot, gathering, forge | `B-combat-monsters-loot.md` |
| C | Client: controllers and all of `src/client/UI` (HUD, panels, nameplates) | `C-client.md` |
| D | Studio: map, loading code, playtests and smoke checks (the coordinator does this itself now) | `D-studio-load-playtest.md` |
| E | Quests: `Data/Quests`, QuestService | `E-quests.md` |
| F | Slice 2 client: InteractionController, inventory, forge and shop panels (now part of C) | in `C-client.md` |
| G | 3D assets: Higgsfield to Open Cloud to `ServerStorage.Assets`, crests on the map | `G-assets.md` |
| H | Landscape and locations: the map art pass from blockout to stylized realism, zone by zone (terrain, props, lighting) | `H-environment.md` |
| I | The Ancient Ruins dungeon (place "Ancient Ruins", 82154494921947) and the party: PartyService, DungeonService, teleport | `I-dungeon.md` |

## Where things live
- **Git repo root** is the whole `FRONTIER LEGENDS` folder (moved up on 2026-12-15):
  - `frontier-legends/`: the game code (this folder);
  - `concepts/`: 2D concept art and the clean 3D reference PNGs (`concepts/15-3d/refs/`);
  - `models/`: the source GLBs from Higgsfield;
  - `FRONTIER LEGENDS — GDD и TDD v1.1.docx`: an old export of the GDD. The live GDD is the Claude Doc.
- **Code**: this repo, Rojo 7 layout (`default.project.json`). APIs for every service and client module are in `docs/CONTRACTS.md`, slices 1–4.
- **Map and 3D assets**: exist only in the Roblox place, saved to Roblox (File → Open from Roblox), version 17+. The 3D models are in `ServerStorage.Assets` (list and ids in `docs/ASSETS.md`, conventions in CONTRACTS → Models phase). The owner publishes themself when they want to test on a phone; Claude never publishes.
- **Session notes** (detailed per-area logs, gotchas, the Studio load recipe): `docs/dev-notes/sessions/`. `D-studio-load-playtest.md` has the full recipe for loading code into Studio.

## Loading code into Studio without Rojo (old way)
1. Register Studio's built-in MCP server with Claude Code once per machine:
   - **Windows**: `claude mcp add --scope user roblox-studio -- "<%LOCALAPPDATA%\Roblox\Versions\version-…\StudioMCP.exe>"`.
   - **Mac**: find the StudioMCP binary inside the RobloxStudio.app bundle, or use the setup in Studio → Assistant settings → MCP Servers.
2. In Studio:
   - Assistant settings → MCP permissions → HTTP allowlist: `127.0.0.1:34877`;
   - Experience Settings → Security → Enable Studio Access to API Services (already on for this place).
3. Serve the repo: `python3 tools/serve.py` from the repo root (on Windows, `py -3 tools/serve.py`). It serves on 127.0.0.1:34877, and `/__manifest` lists every `src/**/*.luau` with its byte size.
4. Run the contents of `tools/load_studio.luau` through `execute_luau` (Edit mode), or paste it into the Studio command bar.
   - It rebuilds `ReplicatedStorage.Shared`, `ServerScriptService.Server`, `ServerStorage.Data` and `StarterPlayerScripts.Client`, checking every file's size. It never touches `ServerStorage.Assets` or the map.
   - Then save the place, and stop the server with Ctrl+C.
   - Background notes are in `D-studio-load-playtest.md`.
   - Alternative: install Rokit and Rojo and run `rojo serve`.

## Status (2026-12-15)
- **Done and playtested:**
  - Slice 1: combat core, monsters, XP, UI.
  - Slice 2: town hub, forge, shop, gathering, inventory, professions.
  - Slice 3: 4 weapon schools, 16 skills, mastery, target lock.
  - Slice 4: 33 quests, Waystones, XP potion, login rewards, boar/spider/rabbit, wolf packs, skinning, 4 school halls with trainers.
- **Also done after slice 4 (place v13, code loaded, smoke-checked):**
  - UI layout pass: player card top-left; C/I/K/J menu column on the left (2x2 on phones); no dim behind panels; opaque panels; quest tracker top-right; "Requires level N" in the quest dialog.
  - Map: Waystone rune is now a ring with a diamond; the cross-like Arcane tower windows are fixed; Lina and the Trade prompt are separated.
  - The Roblox chat window sits bottom-right.
  - Wolves softened (damage 14 -> 9).
- **Models phase, part 1 (slice 5a, place v16–17, smoke-checked, not yet eyeballed by the owner):**
  - There are 23 3D models (Higgsfield GPT Image, then Rodin Gen-2.5 Fast, 10K tris): weapons for 4 schools × Starter/Iron/Royal Sapphire, 3 shields, slime/wolf/boar/spider/rabbit, plus "veteran" wolf/boar/spider with glowing runes.
  - Characters hold the models (CharacterService). It falls back to the placeholder parts if an asset is missing.
  - Monsters use the models, with an invisible hitbox root and a `Visual` child. Size grows by +0–25% across the level range (`Balance.MonsterScale`). At the top level of a range they use the veteran model (attribute `Veteran`).
  - Pipeline and costs: memory `weapon-style-feedback.md`. Rodin Fast costs 3 credits per model, and a clean reference image costs 1.
- **Owner should eyeball** (Studio screenshots render white for Claude):
  - which way the models face, and how weapons sit in the hands (sword blade forward, shield front outward, bow string toward the player);
  - wolves and boars facing the way they move;
  - the veterans;
  - the Waystone symbol and the halls.
- **Small UI note:** 900 px centred panels cover part of the player card's gold/weapon row while open.
- **Next, per the agreed plan:**
  1. Models phase, rest:
     - fixes from the owner's eyeball check;
     - carcass as a model: B implemented it, but the smoke check still saw the block carcass, so check why;
     - the starter and iron bows look too alike;
     - higher weapon tiers (Elemental/Legendary/Celestial/Mythic, see the GDD weapon ladder);
     - school crests over the halls, buildings, NPC looks.
  2. Social: party, trade, guilds.
  - Deferred: synergies, Posture, Ancient Ruins and bosses (main quests 7–12), Codex, pets.
- **Slice 5b/5c (place v18-21, smoke-checked):**
  - monster gaits (MonsterAnimator);
  - first-person weapons;
  - compact UI and nameplates;
  - new Bow_0/Bow_1;
  - 4 school crests (set A);
  - Elemental tier: data, the veteran blueprint drop with pity, forge craft checked; its 3D models are not made yet;
  - the XP potion is refused instead of wasted;
  - the "Ready to turn in" toast now comes after the last progress toast;
  - bows renamed Runed Iron / Royal Silver;
  - terrain under the 19 town buildings is changed from Grass to Ground, so grass no longer shows inside.
- **Agreed order (owner, 2026-12-15):**
  1. G: Elemental weapon and shield models (in progress), then skill icons (16), then NPC looks.
  2. In parallel, a new code session: the dungeon plus the Forest Guardian boss. This adds a second Elemental blueprint source and the party.
  3. The map art pass ("преображение"): today the town and zones are a blockout of placeholder parts (CONTRACTS "Studio (map)"), and they move to stylized realism (buildings, walls, props, terrain) following the approved «Визуал» sheets.
  - Small, DONE in v38: the Hall of the Hunt `NameBoard` was moved to hang under the porch roof's front edge, at (-35.6, 11.75, 187).
  - For H's town pass: tall terrain grass grows on the street in front of the Hall of the Hunt and hides its doorstep.
- **Open design questions from the slice 4 playtest:**
  - The XP potion wastes time over the 60-minute cap when drunk with more than 45 minutes left.
  - "Ready to turn in" can appear before the final progress toast.


## Slice 6 started (2026-12-15)

The owner approved the design for the dungeon and the party (I-dungeon.md). The owner's answers and the owners of each part are in CONTRACTS "Slice 6".

- **Shared data:** landed. It covers Places, Dungeons, the two Ruin monsters, the `ws_ruins` waystone, `Balance.Party`, `Balance.Dungeon`, `Balance.Data`, and the new Net remotes. `PlaceConfig` now picks Hub or Dungeon, and `ClientBootstrap` loads PartyController if it exists.
- **A, B, C, E and I:** working on their Slice 6 parts.
- **H:** doing Step 2, the Training Ground and Meadow art pass, with the new lighting. The dungeon map comes after that.
- **G:** uploading the 16 skill icons (frame cropped), then the 11 environment models for H. The Ruin models come after that.
- **Skill icons:** G uploaded the 16 icons, and the coordinator added `Icon` to `Skills.luau`. C is showing them in `SkillSlot`.
- **Environment models:** G's 11 models are in `ServerStorage.Assets.Environment` (place v27), plus `Monsters.training_dummy`.

### Ancient Ruins content (owner decisions, 2026-12-15)

- **Ruin models (G):**
  - in Greenhaven `ServerStorage.Assets`, place v31: skeleton B, the veteran, Warden A and the chest;
  - G is redoing the Warden's shield emblem, because it read like an ankh or cross.
- **Map plan (H):** approved.
  - The entrance is on the south saddle, between the Iron Cave and the forest.
  - The ruins are roofless, at dusk.
  - H is now building the Greenhaven entrance and the blockout of the dungeon place.
- **Dungeon props (G):** about 33 credits, with no statue. G shows the refs to the owner first, then makes the 3D.
- **Coordinator:** load the code roots into the Ancient Ruins place once H's blockout is saved.
- **Owner:** set `Lighting.Technology = Future` in the Ruins place by hand (scripts can't).

### 3D without credits (2026-12-15)
- Blender 5.3.1 is installed (`/opt/homebrew/bin/blender`). Headless works: `blender --background --factory-startup --python x.py`, with FBX export.
- **Simple geometric props:** build them with Blender scripts and upload them the same way as G's models.
- **Monsters and bosses:** keep the Higgsfield/Rodin credits for these. About 35 credits are left after the Ruins props.
- **First Blender asset:** `Environment.RuinGateSlab`, replaced by the coordinator in v36 with mesh 101603414725245. Its source is `tools/blender/ruin_gate_slab.py`, about 1.5K tris; G's Rodin ring sits on top.
  - **Pipeline:** run `blender --background --factory-startup --python <script> -- models/<name>.glb`, upload as an Open Cloud "Model" from `models/`, then `InsertService:LoadAsset` in Edit.
  - **Gotcha 1 (facing):** the Blender +Y face comes out at +Z in Roblox. Turn the MeshPart 180° so its front is -Z.
  - **Gotcha 2 (pivot):** with a PrimaryPart set, the model's pivot is the PrimaryPart's pivot. Set `PivotOffset` to the bottom centre, with no rotation relative to the world.
  - **Material:** use the Roblox material (Slate) instead of a texture.
  - **Old placeholder:** kept in `ServerStorage.RuinGateSlab_Placeholder` until the owner signs off.

### Ancient Ruins: first Studio playtest (coordinator, 2026-12-15)

- **Saved:** the code roots (79 files) are loaded into the Ruins place, saved as v4. The art pass was H's v3.
- **Startup:** the dungeon server starts with 12 services. The console is clean, apart from one error that came from my own test script.
- **Halls:**
  - Solo packs of 2: hall 1 has 4 skeletons, halls 2 and 3 have 6 each. All have the mesh visuals.
  - Killing a hall through `ApplyDamage` (the real kill path) gives loot and XP and opens the next gate.
  - The gates sink to y -6.1 and become non-collidable. A closed gate's slab blocks movement, and its ring doesn't.
- **Boss:**
  - The Ruin Warden spawns after hall 3 at 6000 HP (solo).
  - It engages in the arena and hits the player. Telegraphs and the boss bar HUD show.
  - At 48 % it goes to phase 2 with 2 adds.
  - Killing it: phase Cleared, the adds despawn, the chest shows with an "Open" prompt, and the exit prompt reads "Return to Greenhaven".
- **Chest:** opened with a real E press. It gave the full daily reward: 331 gold and 4 stone_enhance_1, with "The Warden's chest: today's full reward."
- **Not tested:**
  - teleport and the profile handover (need a published test with 2 accounts);
  - the reduced second chest;
  - wipe and reset;
  - the time-out;
  - a party bigger than 1;
  - Whirlwind and the Exposed window, since the test skipped straight to the kill.
- **Owner:** set Lighting.Technology = Future in the Ruins place. It is still pending, and the halls read dark.

### Next wave started (owner, 2026-12-15)
- **G:** NPC looks from Roblox catalog items (free). Step 1 is options shown on sheets in `concepts/21-npc-looks/`.
- **H:** the Whispering Forest art pass, step 1 plan. It reserves a boss clearing and a hidden shrine.
- **B and E:** the Forest Guardian world boss and the "Сердце леса" hidden chain. Step 1 is a design for each, in B-combat-monsters-loot.md and E-quests.md.

### Forest props built in Blender (coordinator, 2026-12-15)
- **What:** 9 free props from `tools/blender/forest_*.py` (shared helpers in `_forest_lib.py`), uploaded as Open Cloud Model assets into Greenhaven `ServerStorage.Assets.Environment`:
  - ForestStumpL 93328564961797
  - ForestStumpS 107991226018767
  - BlightStump 114850080199220
  - ForestMossLog 104399982547065
  - ForestMushroom 84488420592220
  - ForestMushroomGlow 74257008532650 (`Caps` part is Neon)
  - WardStone 126465264032216 (`Rune` part is Neon)
  - ForestRootArch 94218514791195
  - DeadBranches 83840610967362
- **Gotchas:**
  - Roblox reads vertex colours (COLOR_0) as sRGB, so the scripts store the sRGB values as they are.
  - `MeshPart.Color` multiplies the vertex colours, so keep it white.
  - Each model is turned 180 degrees and its pivot is at the bottom centre.
- **Next:** H places them in the Whispering Forest.

### Forest Guardian finished (coordinator, 2026-12-15, Greenhaven v46)
- **Blender models in place of the placeholders:**
  - thorn wall: `tools/blender/guardian_thorn_wall.py`, asset 86052447431184. It replaces the 14 tagged `GuardianThornWall` parts as MeshParts with the same tags and CFrames. A template is in `Assets.Environment`.
  - `Assets.Monsters.guardian_root`: `guardian_root.py`, asset 96226155517947. The middle is kept clear for the trapped player.
  - `Assets.Monsters.guardian_sprout`: `guardian_sprout.py`, asset 132540880238669. The `Eyes` part is Neon.
- **Test without god mode (player at 3000 HP), all passed:**
  - **Fresh server, real `heart_planting` turn-in:** a "Soon" warning appears and the timer is set to 300 s.
  - **A kill with no contribution:** no reward and no record.
  - **First qualifying kill:** full loot (+444 g, 3 bark, blueprint, 2 stones) and +4000 XP.
  - **Second kill the same day:** reduced loot (+113 g, 1 bark) and XP.
  - **Arena left empty:** after 15 s the boss goes back to Dormant at full HP, phase 1.
  - **Real damage seen:**
    - sprouts 21;
    - boss melee 52;
    - other attacks 43 and 67;
    - Spore Ring 48;
    - Root Prison crush 86;
    - Wrath 210, followed by Exposed.

  The test profile is restored.

### Slice 8 Social: trade and guilds landed (2026-12-16)
- **Built by:**
  - J: TradeService, GuildService, SocialChatService, SocialController and the panels;
  - A: profile v5, TakeItem and PutItem;
  - C: the G menu, hooks, toasts and chat tabs;
  - I: the party and travel hooks;
  - H: the Guild Quarter. The 2 door benches were removed at the owner's request.
- **Checked:**
  - **Coordinator, solo:** profile v5 migration; TakeItem/PutItem (refuses bound, equipped and missing items; a moved item keeps its fields under a new guid); founding and disbanding a guild (2 500 Gold, the banner recolours, the GuildId/GuildTag attributes).
  - **Owner:** the 2-player local-server checklist (`J-2player-checklist.md`), "все норм". The local server is laggy in Studio.
- **Studio-only extras:**
  - `isUserId` accepts -100..-1, the local test players;
  - SocialChatService gives negative-id players level 12, 5 000 Gold, 2 weapons and 10 ore.
- **Not testable in Studio:** cross-server invites by username, "Join their server", the cross-server guild feed. They need a published test with 2 accounts (the owner).
- **Save:** Greenhaven v49 carries this code.

### Carcass and Elemental models (coordinator, 2026-12-16)
- **Carcass:** it is the model now, not the block. A wolf kill and a boar kill in Greenhaven Play both left a carcass with `CarcassModel = true`: the darkened model lying on its side, plus the Skin prompt. The block in the old smoke check came from stale code.
- **Elemental weapons:** the models exist. `Assets.Weapons` has `<Type>_3_Frost` and `<Type>_3_Inferno` for Sword, Bow, Daggers, Staff and Shield. The line above that says "3D models are not made yet" is out of date.

### Main quests 7–12, Ruins roof, glade bounds (coordinator, 2026-12-16)
- **Main quests 7–12, "Echoes of the Ancients":**
  - Owner-approved design (E-quests.md).
  - Code by E (Data/Quests, QuestService `DungeonClear`), C (QuestInfo text) and B (MonsterService: `Slam`, `Summon`, `Elite`, `Asset`/`AssetScale`, spawn `LevelMin`/`LevelMax`).
  - Monster data landed by the coordinator: `ancient_spider`, `moss_golem`, and `heartbound_golem.Asset`.
  - Markers by H: Iron Cave lower-tier nest, `area_spider_nest`, `area_ruins_approach`, 2 hub skeleton spawns, Moss Golem clearing at (46, -176).
  - **Checked in Play (Greenhaven v51):** all new monsters spawn at the right levels/HP; the Ancient Spider summons spiderlings at 66%; DungeonClear completes quest 10; quest 11 gives 1 `blueprint_elemental` stack.
  - **Fix:** MonsterService `pickHome` now rays from 8 above the marker first, so cave markers no longer spawn on the hill above the cave.
- **Ancient Ruins:** roofed by H; the Ruins place has `CameraMaxZoomDistance = 45` and fresh code roots. Saved as Ruins v5.
- **Guardian glade:** invisible `GladeBounds` (ring r 65, gate wings, `GateCap_1..3` tagged `GuardianGate`), so the gate can't be jumped or bypassed over the hills. Greenhaven v50.
- **Open:** golem model choice (G concepts A/B/C, ~4 credits), the thornling model (Blender), placing the nest and tablet props.
