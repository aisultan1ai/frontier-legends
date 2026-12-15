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
