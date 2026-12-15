---
name: monster-level-scaling
description: Owner idea (2026-12-15) — monsters grow in size with level and higher ones get glowing markings/patterns
metadata:
  node_type: memory
  type: project
  originSessionId: 08849f35-05a4-495f-b979-4562868af79b
  modified: 2026-12-15T12:45:38.041Z
---

Owner idea (2026-12-15): a monster's size scales with its level within its type's range (plan: about +0–25%). Higher-level or elite monsters get markings or patterns. For this we use "veteran" 3D variants (wolf, boar, spider) with glowing neutral runes in zigzag and diamond shapes, and no crosses ([[no-religious-symbols]]).

**Why:** players should be able to read how dangerous a monster is just by looking at it.
**How to apply:** this goes in MonsterService (session B) together with the model swap in the models phase ([[weapon-style-feedback]] covers the pipeline). Use the veteran model for the top of the level range or for elites.
