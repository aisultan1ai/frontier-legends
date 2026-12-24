---
name: lean-testing
description: Skip full Studio playtests for small, obvious changes (UI tweaks, map props); batch fixes and test only risky systems
metadata:
  type: feedback
---

On 2026-12-15 the owner said testing takes too much time. For small changes where the fix is clear, they don't want a test round.

On 2026-12-24 the owner went further: finish one big block first, then test the whole block once. They also reminded Claude to keep using parallel sessions.

**Why:** the owner wants faster progress, and a full 12-item playtest for each small fix wastes hours.

**How to apply:**
- One playtest per finished big block (such as the whole Meadow), not per change. Tell sessions this in their briefs, and keep a list of what the block test must cover.
- Batch small fixes together, such as UI layout, panel transparency, map symbols and props.
- After a batch, load the code and run a quick smoke check: the console is clean and the touched screen opens. Skip the full checklist.
- Keep full playtests for new systems or risky server changes: data migration, combat, economy, quests.
- The owner checks the look and feel themselves.
- See also [[coordinator-workflow]] and [[studio-mcp-workflow]].
