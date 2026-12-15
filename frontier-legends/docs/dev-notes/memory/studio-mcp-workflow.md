---
name: studio-mcp-workflow
description: "How code gets into the user's Roblox Studio place (Studio MCP, no Rojo yet) and the state of the place"
metadata:
  node_type: memory
  type: project
  originSessionId: 08849f35-05a4-495f-b979-4562868af79b
  modified: 2026-12-15T08:28:52.712Z
---

Since 2026-12-15 Claude works in the user's Roblox Studio through Studio's built-in MCP server. The server is registered in the Claude Code user config as `roblox-studio` and runs `StudioMCP.exe` from `%LOCALAPPDATA%\Roblox\Versions\...`. Its path changes when Studio updates.

Rojo and Rokit are not installed. Code is loaded into Studio like this:
1. Serve the repo over HTTP: `py -3 -m http.server 34877 --bind 127.0.0.1`.
2. Run `execute_luau` in the Edit DataModel. It fetches each file with HttpService and rebuilds four roots using Rojo 7 rules: `ReplicatedStorage.Shared`, `ServerScriptService.Server`, `ServerStorage.Data` and `StarterPlayerScripts.Client`.

The full recipe and gotchas are in the side-session notes file `D-studio-load-playtest.md`. Among them:
- `Lighting.Technology` cannot be set from code. Use LightingStyle=Realistic instead.
- Use a temporary Script for live services during Play.

The user saved the place with "Save to Roblox", so it is in their account. The first vertical slice is loaded and passed a playtest with no script errors, and the user likes it.

**Why:** loading code this way lets Claude test without the user doing anything by hand.

**How to apply:** do Studio work through `roblox-studio` MCP sessions. The user must keep Studio open with the place. Never publish the place or change Game Settings without asking.

Related: [[coordinator-workflow]]
