---
name: coordinator-workflow
description: "The user wants Claude to act as coordinator, splitting code work across parallel sessions while the user sends tasks to Claude"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 08849f35-05a4-495f-b979-4562868af79b
  modified: 2026-12-15T06:24:42.813Z
---

On 2026-12-15 the user asked Claude to run agent sessions for development. Claude acts as the coordinator: it hands out tasks, checks the results and integrates them. The user sends their tasks to the coordinator. The user has created the Place in Roblox Studio.

**Why:** the user wants parallel work and a single point of contact.

**How to apply:**
- Claude keeps the shared foundation and `docs/CONTRACTS.md` in `frontier-legends/` frozen.
- Each session owns separate files (no two sessions write the same file), shares the project folder, and does not commit.
- Claude reviews each session's report and the code before telling the user it is done.

Related: [[frontier-legends-gdd-doc]]

2026-12-15: the git repo root is the whole `FRONTIER LEGENDS` folder (code + concepts + models + GDD docx), not just `frontier-legends/`. The owner commits and pushes from PyCharm and works from a Mac at home. The owner publishes the place themself to test on a phone; Claude only saves.

**Session letters (owner's choice, 2026-12-15).** Name every work session by its letter, with the title starting "X: ...". Each letter owns an area and keeps its notes in `docs/dev-notes/sessions/<letter>-*.md`:
- A: data and character services;
- B: combat, monsters, loot, gathering, forge;
- C: client controllers and UI;
- D: Studio (map, code load, playtests);
- E: quests;
- F: the slice 2 client;
- G: 3D assets (Higgsfield to the place).

A new area gets the next free letter. The table lives in `docs/HANDOFF.md`.

- Blender 5.3.1 is installed (brew cask, 2026-12-15). It runs headless with: blender --background --factory-startup --python script.py, and exports FBX. The owner decided: spend Higgsfield/Rodin credits on monsters and bosses; make simple geometric props (columns, crates, plinths) with Blender scripts or Studio's own generator.
- Blender GLB to Roblox gotchas, verified in Studio on 2026-12-15:
  - Roblox reads glTF COLOR_0 as sRGB. Linear values come out far too dark, so store the sRGB values as they are (tools/blender/_forest_lib.py).
  - MeshPart.Color multiplies the vertex colours, so set it to white.
  - The Blender +Y face lands on Roblox +Z, so turn the model 180 degrees about Y.
  - With a PrimaryPart, set PivotOffset to the bottom centre.
  - Uploads are Open Cloud Model assets from ~/Desktop/frontier-legends/models/ (an approved folder). Each GLB object becomes its own MeshPart.
