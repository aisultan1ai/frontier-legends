# Forgekeeper: boss brief for session B

From session K, 2026-12-23. Level 13, Iron Hills, the Forge Hall inside Anvil Mountain. Decided by the coordinator: Blender model without credits, and the rewards in section 7. **Every number is a start value, scaled from the Ruin Warden (level 15); B decides the final ones.**

## 1. Who he is

An iron giant the old smiths built to work the forge. They are gone; he still works. He doesn't hate you: you are standing in his workshop.

- **Size:** 16 tall, stooped, about 11 wide. Give him a hitbox of 8 x 15 x 7.
- **Outline:** right arm ends in a square hammer head as big as a hut door, left arm in a ladle. A furnace burns in his chest behind a grate. Flat helmet, no horns, no crest.
- **Weak spot:** the chest grate. It opens for the Bellows Blast and while he is Exposed.
- **Model:** plates and boxes, about 8,000 triangles, bones for hips, spine, head, both arms, both legs and the grate. The glow is a separate Neon part so code can change its colour.

## 2. Arena

All positions are in the Iron Hills Place, and in `forge` in `ironhills_v4_layout.json`.

| Thing | Where |
|---|---|
| Centre, floor | (0, 118, -420), flat, radius 46, roof about y 205 |
| Snow chutes (3), landing circle radius 7 | (16.6, -398.7), (-22.4, -435.1), (20.1, -438.1) |
| Levers (3), on the wall | (38, -399.8), (-22.8, -456.5), (40.9, -433.3) |
| Raised plates (3), radius 9, safe from overflow | (-19.3, -397), (-9.3, -448.5), (29.7, -415.8) |
| Doors | Forge Gate (south), Cooling Tunnels (west), Bellows Shaft (north) |

- **Three of each, never four,** so nothing in the hall forms an X from above. The floor channels are curved and never cross.
- Each lever is 21 studs from its own chute, so one player can bait while another pulls.
- Doors stay open. He never leaves the hall. With no living player in the arena for 15 s he goes back to full health.
- Slaglings outside: 3 behind the gate, 3 in the Cooling Tunnels, 2 in the Bellows Shaft. They must not join the fight.

## 3. Health and size of fight

- 1-6 players. `BaseHealth 5000`, `PerPlayer 0.75` (the Warden's formula, which has 6000).
- Set at the first engage; players who join in phase 1 top it up, as with the Guardian.
- Respawn 10 minutes. Soft enrage after 7 minutes, speed 1.15.
- Aim: 2.5-4 minutes for a group of level 12-13, about 5 solo.

## 4. Attacks

| Attack | Tell | Shape | Damage | Your answer |
|---|---|---|---|---|
| **Hammer Fall** | hammer goes up and glows, 1.2 s | disc r 10 in front, then a shock line 30 x 6 straight on | 42, then 32 | step to the side, not back; the disc can be parried |
| **Ladle Pour** | he dips the ladle in a channel, 1.0 s | a strip 30 x 6 stays hot for 6 s | 25 on hit, 8 every 0.5 s inside | walk him away from the middle so the strips lie at the edge |
| **Bellows Blast** | the grate opens, air pulls in, 1.4 s | cone 24 long, 70 degrees | 26 and a strong push (45) | stand with a wall behind you, or circle; ranged players hit the open grate |
| **Backhand** | short shoulder turn, 0.6 s | behind him, r 8 | 24 | only when someone stands behind him for more than 3 s |

- 2.2 s between attacks. Phase 1 order: Hammer Fall, Hammer Fall, Ladle Pour, Bellows Blast.
- **Channels:** touching metal does 12 every 0.5 s and pushes you to the nearest edge. It never kills in one hit.
- At most two hot strips at once, so a solo player always has room.

## 5. Openings

1. **Snow chute (the main one).** Pull a lever: 1.5 s later snow falls in its circle. If he stands there he hisses, his crust cracks, and he is **Exposed** for 5 s, taking 50 % more damage, with the grate open.
   - Each chute refills in 40 s. The circle on the floor shows full or empty.
   - A miss costs only the refill. Players in the circle are slowed for 2 s, not hurt.
   - Solo works: he follows you, and 1.5 s is enough to pull and step through the circle.
2. **Hammer stuck:** if the second Hammer Fall in a row hits nobody, the hammer sticks for 2 s. No bonus damage, free hits.
3. **Posture:** the normal rules, with an ordinary Break. A Break during a tell waits for that attack to end, as with the Warden.

## 6. Phases

- **Intro (3 s, first time only):** he turns from the anvil. Card: "Forgekeeper", "He never stopped working".
- **Phase 1, 100-50 %:** the four attacks. The first Exposed teaches the chute.
- **At 50 %, Overflow:** he strikes the anvil. After a 2.5 s warning the floor outside the three plates burns for 6 s (12 every 0.5 s). It repeats every 35 s. Two slaglings crawl out (level 12, no loot, no XP), but only if fewer than two are alive.
- **Phase 2, 50-0 %:** the pause between attacks is 1.8 s, and the hammer beat in the music speeds up. Hammer Fall gets a second shock line 25 degrees to one side. Two lines from one point make a V, not an X.
- **At 15 %, Last Heat, once:** the grate stays open and he glows white. He takes 20 % more damage, and the pause drops to 1.4 s. A race, no new move.
- **Defeat:** he kneels, sets the hammer on the anvil and goes dark. The hall light turns from red to amber for a minute.

## 7. Rewards

| | First kill of the UTC day | Later kills that day |
|---|---|---|
| Gold | 220-320 (Warden: 250-350) | 55-80 |
| XP | 1,700 (Warden: 2,000) | 425 |
| **Forgekeeper Steel** (new, Rare, value 60) | 2-3 | 1 |
| Enhancement Stone I | 2-3 | none |
| Elemental blueprint | 15 %, guaranteed on the 7th full reward; own counter | none |

- **Forgekeeper Steel** (`mat_forge_steel`, proposed id) is for upgrades. Which upgrades use it is for A and B. Suggestion: the steps after Enhancement Stone I stops being enough.
- Personal loot, with the Guardian's contribution rule: at least 1 % of the health in damage or support, and 30 s alive in the arena.
- The blueprint helps before it can be used: Elemental recipes need Blacksmith 15. Say so in the item text, so a level 13 player isn't confused.

## 8. Sound and look

- Keys for C: ForgeHammer, ForgePour, ForgeBellows, ForgeChute, ForgeHiss, ForgeOverflow, ForgeDefeat.
- The hammer beat is the music: slow in phase 1, faster in phase 2.
- Tells use warm white, never plain orange, because orange is already the metal on the floor. Test this on a phone first.

## 9. What B needs from others

- **H:** arena part, spawn, chute, lever and plate markers. Please choose the tag names.
- **G:** the model, a chute and a lever.
- **A / coordinator:** the new material and the blueprint counter.
- **C:** boss bar, name card and sound entries.

## 10. Check in Play

1. Solo at level 13 with Iron gear: is one chute hit possible every 40-60 s?
2. Six players: is there still floor to stand on during Overflow with two strips out?
3. Does he ever stop inside a door or a channel?
4. Can the tells be read on a phone against the glowing floor?
