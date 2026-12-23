# B: boss review, Ruin Warden and Forest Guardian against GDD 9.3-9.4 (proposals, no code)

Read against: Brains/RuinWarden.luau, Brains/ForestGuardian.luau, Data/Dungeons.ancient_ruins.Boss,
Data/WorldBosses.forest_guardian, GDD 9.3-9.4 and 5.3-5.6.

**What is already in.**
- Both bosses cover every GDD mechanic: Warden P1 Slam and Rush, P2 Call and Whirlwind with Exposed; Guardian P1
  Root Slam, Thorn Volley and sprouts, P2 Prison and Spore Ring, P3 Thorn Wall and Wrath with safe spots.
- Every strong attack shows a ground telegraph of 0.8-1.5 s, except Wrath, which is 3 s on purpose.
- Posture is new this pass. A Break that lands mid-Wrath or mid-Whirlwind now waits for the channel to end (see
  the notes, "Posture hold").

**The gaps** are in feel, not mechanics. Neither boss has an intro, a death moment, an enrage, a second tell layer
(sound or animation beyond the ground decal), or a punish window outside its one scripted Exposed.

## Shared (both bosses)
1. **An intro, about 3 s.**
   - First engage plays a name card ("RUIN WARDEN, Keeper of the Sealed Hall"), a roar (the Roar state that
     already exists, untargetable) and a short camera push for players inside the arena.
   - Server side: one Effect "BossIntro" `{Target, MonsterId, Title, Subtitle}`. C draws the card, and the B
     animation session plays a roar clip.
   - Skip it on the second engage after a wipe, so retries stay fast.
2. **A death moment, about 2.5 s.**
   - The boss staggers, kneels and falls apart. Warden: armour clatters and the rune light dies. Guardian: it
     withers into bark and leaves.
   - A slow-motion hit-stop of about 0.3 s on the killing blow for players near it.
   - Loot bursts out after the fall, not on the hit.
   - Today it is the normal Died effect plus a placeholder BossDeath sound (the sound file has a "TODO: a roar").
   - Server side: hold the despawn about 2.5 s and fire Effect "BossDefeated". Loot and quest credit stay instant
     on the server.
3. **Sound tells for every strong attack.** Each one gets its own wind-up sound, for players who look away and
   for phones where the decals are small. Same payload, just a per-attack sound key. This is C and the sound
   library's work. It fits the Special `AttackKind` / `Special` fields I just added.
4. **Soft enrage on a timer** (the GDD target is 3-5 min for the Guardian, 15-20 min for the whole dungeon).
   - After 6 min (Guardian) or 5 min (Warden), attacks come 20 % faster and a message says so. No hard wipe:
     a weak group still wins, just later and more painfully.
5. **Posture openings.** Today a Break gives the shared Stun + Mark. Proposal: during a Break the boss's next
   attack after waking is a slow, weak one, so the window doesn't end in a hit for players who stayed in.

## Ruin Warden (GDD 9.3)
- **Phase 1 is thin:** only Slam, Slam, Rush. Proposed additions:
  - **Shield Bash Combo:** two quick frontal swipes at 0.8 s and then 0.5 s. It teaches a timed parry. The
    second hit is parryable for a big Posture fill.
  - **Raised Shield:** a short guard stance in which hits from the front deal 70 % less. It answers players who
    only stand in front and click, and it rewards circling (fromBehind already doubles as a weak-point hit).
- **Phase change at 50 % reads poorly.** The Call of the Ruins roar summons adds, but nothing changes on the boss
  itself. Proposal:
  - rune lines on the armour light up (a model attribute Phase = 2 already exists, so C or G only need to
    react to it);
  - the floor cracks and the music swaps.
- **Whirlwind's opening is the boss's only window.** Suggest it also leaves the Warden dizzy (Exposed +1 s) if a
  player parries one of its ticks. That rewards skill, not waiting.
- **Low-HP moment at 15 %:** a "Last Stand". Once, the Warden slams its shield into the floor and the arena
  edge lights up as rubble falls. It's a dodge check with a 1.2 s tell, no new system: a Slam with a larger
  radius and a ring-shaped safe band.
- **Adds:** the summoned skeletons now have Shield Rush (one per pack). With 4 players that's 5 adds and a
  Warden Rush. Watch it in Play. If it's too much, mark summoned adds `NoSpecial`.
- **Chest moment:** the Full chest opens with a beam. That's C's work; the data already exists.

## Forest Guardian (GDD 9.4)
- **Dormant → engage:** today it simply becomes targetable. Proposal: the intro above, plus the 5-min hub
  announcement already in WorldBossService, plus a 30 s "the forest stirs" ambience on approach. That last one
  is H's environment work.
- **Phase 1:** good coverage. Thorn Volley's cone and Root Slam's line differ well. Sprouts heal through the Sap
  link; make sure the tether is visible (it is drawn by C). Players should learn "kill the sprouts" from the
  tether, not from a tooltip.
- **Phase 2 Root Prison:** the GDD wants allies to free the prisoner. Solo players can't. Proposal: the prisoner
  can mash or tap to weaken the roots by 25 %, so a solo player escapes just before the Crush, and allies speed
  it up. It needs one remote and a small client button (C).
- **Phase 3:** the wall plus Wrath every 24 s, with a 3 s channel. Only one tell layer: the leaf glow.
  Proposals:
  - a rising audio drone during the channel;
  - the safe leaves pulse in time with the countdown.
  - Also check that a Posture Break no longer cancels or overlaps Wrath. That is fixed now: it waits.
- **Missing GDD beat:** "the arena narrows with a wall of thorns" happens once. Proposal: the wall closes in a
  second step at 15 %, from radius 28 to 20, with the 5 s warning reused. Stakes rise without a new attack.
- **Death:** the Guardian withers. Guardian Bark drops visibly from the body. Then a sprout pet (Epic) hops out
  if it rolled, which is the GDD reward table's most shareable moment.
- **Participation feedback:** players don't know whether they qualify (≥ 1 % damage and 30 s alive). Proposal:
  a small HUD tick "Participation ✓" once they qualify. WorldBossService already tracks it; it needs one Notify.

## Priority (my view)
1. Intro and death moments for both (the shared items 1 and 2): biggest feel gain, small server work.
2. Warden phase 1 (Bash Combo, Raised Shield), and the Root Prison solo escape (it breaks the solo case today).
3. Sound tells, the second wall step, the participation tick.
4. Soft enrage, Last Stand, the parry-extends-Exposed bonus.

Owners:
- **B (server):** brains and payloads.
- **C:** intro and death presentation, the HUD tick, the Prison button.
- **B animation:** roar, kneel and wither clips.
- **H:** ambience.
