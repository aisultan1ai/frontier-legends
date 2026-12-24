---
name: studio-mcp-workflow
description: "How code gets into the user's Roblox Studio places (Rojo since 2026-12-16; MCP loader before) and the state of the places"
metadata:
  node_type: memory
  type: project
  originSessionId: 08849f35-05a4-495f-b979-4562868af79b
  modified: 2026-12-15T08:28:52.712Z
---

Since 2026-12-15 Claude works in the user's Roblox Studio through Studio's built-in MCP server. On the old Windows machine it was registered as `roblox-studio` (`StudioMCP.exe` under `%LOCALAPPDATA%\Roblox\Versions\...`). On the home Mac the Studio MCP shows up as the `Roblox_Studio` tools in Claude Code.

The repo on the Mac is at `~/Desktop/frontier-legends` (cloned 2026-12-15); the game code is in its `frontier-legends/` subfolder.

**Since 2026-12-16 code syncs with Rojo.** Rokit and Rojo 7.4.4 are installed, the Studio plugin is in, and `rojo serve` runs from `frontier-legends/` on port 34872.
- The owner clicks Connect in each Place.
- The same project file serves Greenhaven and the zone Places (Meadow Fields, Whispering Forest, Iron Hills). Do not put Lighting overrides in project files.

Before that, without Rojo, code was loaded into Studio like this:
1. Serve the repo: `python3 tools/serve.py` from `frontier-legends/` (127.0.0.1:34877, `/__manifest` lists files with sizes).
2. Run `tools/load_studio.luau` through `execute_luau` in the Edit DataModel. It fetches each file with HttpService and rebuilds four roots using Rojo 7 rules: `ReplicatedStorage.Shared`, `ServerScriptService.Server`, `ServerStorage.Data` and `StarterPlayerScripts.Client`.

The full recipe and gotchas are in the side-session notes file `D-studio-load-playtest.md`. Among them:
- `Lighting.Technology` cannot be set from code. Use LightingStyle=Realistic instead.
- Use a temporary Script for live services during Play.

The user saved the place with "Save to Roblox", so it is in their account. The first vertical slice is loaded and passed a playtest with no script errors, and the user likes it.

**Why:** loading code this way lets Claude test without the user doing anything by hand.

**How to apply:** do Studio work through `roblox-studio` MCP sessions. The user must keep Studio open with the place. Never publish the place or change Game Settings without asking.

Related: [[coordinator-workflow]]

**Work PC (Windows), checked 2026-12-24:** Blender 5.3.1 is installed (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`); Rokit, Rojo and selene are not. `screen_capture` works in the Meadow; HTTP is off in that Place, so data goes inline in the script. Its approved Open Cloud upload folder is `C:\Users\a.aikyn\Desktop\FRONTIER LEGENDS\models`. Check before relying on `rojo serve` on that machine.
