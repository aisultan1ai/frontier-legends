# Handoff: continuing on another computer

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

## Where things live
- **Git repo root** is the whole `FRONTIER LEGENDS` folder (moved up on 2026-12-15):
  - `frontier-legends/`: the game code (this folder);
  - `concepts/`: 2D concept art and the clean 3D reference PNGs (`concepts/15-3d/refs/`);
  - `models/`: the source GLBs from Higgsfield;
  - `FRONTIER LEGENDS — GDD и TDD v1.1.docx`: an old export of the GDD. The live GDD is the Claude Doc.
- **Code**: this repo, Rojo 7 layout (`default.project.json`). APIs for every service and client module are in `docs/CONTRACTS.md`, slices 1–4.
- **Map and 3D assets**: exist only in the Roblox place, saved to Roblox (File → Open from Roblox), version 17+. The 3D models are in `ServerStorage.Assets` (list and ids in `docs/ASSETS.md`, conventions in CONTRACTS → Models phase). The owner publishes themself when they want to test on a phone; Claude never publishes.
- **Session notes** (detailed per-area logs, gotchas, the Studio load recipe): `docs/dev-notes/sessions/`. `D-studio-load-playtest.md` has the full recipe for loading code into Studio.

## Loading code into Studio (no Rojo installed)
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
- **Open design questions from the slice 4 playtest:**
  - The XP potion wastes time over the 60-minute cap when drunk with more than 45 minutes left.
  - "Ready to turn in" can appear before the final progress toast.
