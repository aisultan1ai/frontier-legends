---
name: frontier-legends-gdd-doc
description: "Where the FRONTIER: LEGENDS GDD/TDD lives and how we work on it (visual approval before any code)"
metadata:
  node_type: memory
  type: project
  originSessionId: 08849f35-05a4-495f-b979-4562868af79b
  modified: 2026-12-15T05:16:26.547Z
---

The game spec for FRONTIER: LEGENDS (Roblox fantasy action RPG) is a Claude Docs doc: https://claude.ai/artifact/X3ZB1ATyYEQVERiKxXaCAb (doc id f34d796d-4cd2-4df5-ab31-01e6c27ba020). Main tab = GDD/TDD v1.1; tab «Визуал» = 12 visual approval sheets with statuses.

Team is the user + Claude only (user works in Roblox Studio, Claude writes Luau code, docs, concepts via Higgsfield). Concept images are saved in `concepts/` in the project folder.

**Why:** the user decided (2026-12-15) that every visual (design system, town, locations, weapons, monsters, bosses, pets) gets approved before development starts.
**How to apply:** don't start coding until the «Визуал» sheets are approved; visual direction is stylized realism that looks like a real Roblox game — the user rejected cartoon/anime/toy-like/flat styles. Reply in Russian.

Higgsfield concepts (2026-12-15): project "FRONTIER LEGENDS — Visual", folders 01–12 match the sheets in the doc's «Визуал» tab. User liked models A (GPT Image 2.6, `auto`) and D (Soul Location). D failed on characters, bosses and FX (wrong subject, dark frames, a photo of a monitor), so A is the working model for everything. Keep D only for pure environments/backgrounds.

UI decision (2026-12-15): the user rejected the wood/stone/parchment UI as "too ancient" and approved direction C, "Elegant Dark Fantasy": charcoal panels with sharp corners, thin gold lines, serif titles and sans-serif numbers, emerald glow. Files: concepts/10-ui/C-elegant-*.png. Sheet 3 in the «Визуал» tab is set to Утверждено (the first sheet approved).
Doc dropdowns: set a value by replacing the paragraph with markdown `<?claude block st?>` plus the block {"type":"dropdown","enum":"<id>","index":N}. "value" leaves it empty.

All 12 visual sheets approved (2026-12-15); every status in the «Визуал» tab is Утверждено. The visual stage is done; next comes moving the art into Roblox.
Store page drafts are in concepts/13-store and Higgsfield folder "13 Store page": 3 icons and 3 thumbnails in punchier key-art style, with a gold-and-emerald "FRONTIER" logo whose letter I is a sword. The user has not picked one yet.
Store art feedback: the user rejected the green, wooden, forest look ("всё зелёное, всё деревянное") for the icon and thumbnails; it is archived in concepts/13-store/v1-green-rejected. A new round of 3 directions (Steel & Sapphire, Fire & Gold, Arcane) is in concepts/13-store with no green or wood, awaiting the user's pick.
Store art, round 3: the user does not want a single color theme. They want the art to convey "open world, adventure", and they supplied a reference: a bright painterly vista with a party seen from behind, a snowy mountain, a pink blossom tree and yellow flowers (Higgsfield media 4ae05713-2372-4e70-910d-f8ed29fa512f). The result is in concepts/13-store; the earlier theme round is in concepts/13-store/v2-themes.
Store page decided (2026-12-15): bright painterly "open world" art in the style of the user's reference. Logo is option 3, "modern minimal": white wide geometric sans-serif FRONTIER with a compass star, a thin line, and LEGENDS in spaced capitals; taglines use the same clean white sans-serif. Upload-ready files in concepts/13-store/final: 2 icons at 512 px and 3 thumbnails at 1920x1080 (open world, boss, pets). The user still has to pick between the two icons.
Icon chosen: icon-1-hero (a lone hero seen from behind, looking at the mountain). The party icon is in final/alt.
2026-12-15: the bright painterly style was REJECTED for the game itself and the UI ("too toy-like, too AI-looking"). In-game visuals stay stylized realism and UI stays C (elegant dark fantasy). The bright painterly look is used only for the store art. The test images are in concepts/14-bright-style-test-rejected.
Town direction (2026-12-15, owner): Greenhaven Town must be a social hub where all players gather, guilds meet, people chat and walk around. It should not be just a row of service buildings. That means:
- a big central plaza;
- a guild quarter;
- a walk-in tavern with seats;
- a park, a viewpoint and a stage;
- wide streets.

The first 100×100 blockout felt too small, so it is being enlarged to about 180–200 studs.
School halls idea (2026-12-15, owner): each of the 4 weapon schools gets its own building in Greenhaven Town. In the models phase a school crest hangs over each entrance. Players gather by the school they chose and hang out with others of the same school. The halls also fit the school trainer from GDD 3.3. Recorded in the GDD under 2.2. Build the blockouts when the town is next edited; crests come with the models.
