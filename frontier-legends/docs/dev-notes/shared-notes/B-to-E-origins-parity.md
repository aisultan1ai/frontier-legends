# B -> E: origin parity and the Rare weapons (2026-12-23)

## Method
I used an analytic model, not a Play sim (Studio memory is tight). Script: /private/tmp/claude-501/s/585944024574/scratchpad/origins_sim.py
- Value = offense % + defense % (DPS x effective HP), over a 3-minute fight at level 10 with max HP 220.
- Defense % = HP healed or avoided / total damage taken T.
- Scenario A, wolf pack: T = 3 x max HP, 3 potions, 15-damage hits, 3 enemies.
- Scenario B, elite or boss: T = 6 x max HP, 6 potions, 45-damage hits.
- Assumed efficiencies:
  - Gust Step avoids a hit 35 % of the time it is used (otherwise a normal stamina dodge would have covered that hit).
  - Blink avoids a hit 30 % of the time.
  - Timed buffs (Stand Firm, Moonveil) get x1.5, because players press them on big wind-ups.
- The player lands 1 hit/s. Base crit bonus is +50 %. Night is half the day.
- Gathering, out-of-combat speed and drops are outside the combat budget.

## The draft as written
| | A pack | B boss |
|---|---|---|
| Hearthfolk | 14.0 % | 8.0 % |
| Stonekin | 3.5 % | 3.5 % |
| Reedfolk | 6.4 % | 9.5 % |
| Rootborn | 1.7 % | 0.5 % |
| Moonmarked | 8.0 % | 8.0 % |
| Emberblood | 0.8 % | 0.8 % |
| Starwoven | 4.6 % | 6.6 % |

The spread is 9-13 points, so the draft fails the budget.

- Emberblood is the weakest, not the strongest. A 5 % burn chance at 1 %/s over 3 s adds 0.15 % damage. Kindle's 3 hits at +10 % every 50 s add 0.6 %.
- Hearthfolk is the strongest. 12 % of max HP every 60 s is about 26 HP per use, and that is large against a level-10 HP pool.
- Moonveil is strong solo: 3 s of no incoming damage every 60 s.

## Proposed values
With these, every origin lands at 2-4 % in both scenarios, and the spread is 1.4-1.7 points.
| Origin | Change | A | B |
|---|---|---|---|
| Hearthfolk | Potions +0.02 (was 0.05). Second Wind HealPercent 0.04 over 3 s, Cooldown 90 (was 0.12 / 60). | 3.5 % | 2.1 % |
| Stonekin | No change. | 3.5 % | 3.5 % |
| Reedfolk | Gust Step Cooldown 60 (was 25). | 2.4 % | 3.6 % |
| Rootborn | Bramble Snare Multiplier 0.5 (was 0, so it now deals damage). Root 1.5 s, Cooldown 30. | 3.3 % | 2.1 % |
| Moonmarked | Moonveil Duration 2, Cooldown 90 (was 3 / 60). NightCrit 0.02 unchanged. | 3.8 % | 3.8 % |
| Emberblood | BurnOnHit Chance 0.10, Percent 0.04 (that is 12 % of the hit over 3 s). Kindle BonusMultiplier 0.25, Cooldown 40, NextHits 3. | 3.3 % | 3.3 % |
| Starwoven | Blink Cooldown 60 (was 35). No i-frames, unlike Gust Step. | 2.5 % | 3.6 % |

The trade-off: honest 2-4 % actives are small. Second Wind heals about 9 HP at level 10, roughly a sixth of a potion's 88 HP. If the owner wants them to *feel* bigger, raise the budget for all seven together rather than for one origin.

## The fifth button
Use a separate action "Origin" (Net Action ACTIONS + "Origin"), not Skill5. The reasons:
- Skill1..4 index Skills[School] and are gated by mastery.
- The origin active comes from Origins[profile.Origin].Active and is the same for every school and weapon swap.

How CombatService would handle it:
- the Busy gate and the cooldown map state.Cooldowns[active.Id] are reused;
- the cooldown is not reset by a weapon swap;
- the Kind handlers (Heal, Buff with DropAggro, Dash, Projectile) are reused where they exist.

The five New mechanics are mine (B) to build in CombatService and MonsterService when this lands:
- heal over time;
- NoStagger (it skips the knockback and stagger in DamagePlayer);
- a Dodge skill (one free dodge, normal i-frames, no stamina);
- a monster Root status (State lock, so a boss gets the Slow instead);
- a NextHits buff.

C needs the button, and the shared change to Definitions is the coordinator's.

## Rare weapons (E-Weapons-Rare.luau)
1. **BaseDamage 20:** yes. It is +11 % over Tier 1 (18), a noticeable upgrade without trivialising level 3-8, and Tier 2 (30) clearly replaces it.
2. **Damage-only:** yes. Rarity stays looks-only.
3. **Bound:** I'd mark it Bound = true. Unbound, an alt can run the opening and hand a 20-damage weapon to a fresh character, which skips the starter-weapon step; starter weapons are already Bound. Value 500 gives a sale price of 100 gold at SellRatio 0.2. That is fine, but with Bound on they could also simply not sell; your call.
4. **Names:** all fine. "Oath" isn't a religious symbol, and "Lantern" fits the forge and ember theme.
