# B → C: boss feel pass (server done, untested; 2026-12-23)

The server side is in MonsterService, the Brains (RuinWarden, ForestGuardian) and WorldBossService. The
coordinator lands the shared patch (remote RootStruggle, Data, CONTRACTS). Until you draw these, nothing breaks:
they are extra fields and new Effect kinds.

## New Effects (Net "Effect", kind, payload)
- **"BossIntro"** `{Target = boss model, MonsterId, Title, Subtitle, Duration = 3}`
  - Show a name card for Duration, plus an optional short camera push for players near Target.
  - The boss is untargetable and does not attack meanwhile.
- **"BossDefeated"** `{Model = a still copy of the boss, MonsterId, Name, Position, Duration = 2.5}`
  - Play a hit-stop of about 0.3 s (slow-mo) for players near Position.
  - Hold the loot popups and toasts until Duration has passed; the loot itself is already granted.
  - The copy is destroyed after 3 s. "MonsterDied" still fires first, as before. For a Boss, use BossDefeated for
    the moment, and swap the placeholder BossDeath sound for a roar.
- **"BossEnrage"** `{Target, MonsterId, Text}`: show a red pulse on the boss and the Text as a message.
  - For the Forest Guardian, the normal Notify "WorldBoss" Event "Enrage" also arrives with its own Text. Show only
    one of the two.
- **"BossStance"** `{Target, MonsterId, Attack = "RaisedShield", Sound = "WardenShieldUp", Duration = 3}`: play a
  shield-up clang.
- **"TelegraphRing"** `{Position (ground), InnerRadius, OuterRadius, Duration, Source, Attack = "LastStand"}`
  - A danger ring from InnerRadius out to OuterRadius (200, so in practice to the arena walls).
  - It comes together with a normal Telegraph disc of r 6 at the same spot. The band between them, r 6 to 16, is
    the safe zone, so make that band read as safe.

## New fields on existing Effects
- Every Brain Telegraph, TelegraphLine, TelegraphCone, RingWave and SafeZone now carries:
  - `Source` (the boss model);
  - `Attack` (the move name);
  - `Sound` (a SoundLibrary key to play at wind-up start);
  - `Weak = true` on the slowed attack after a Posture Break (show it as tired, e.g. a dimmer telegraph).
- **Sound keys to add to the SoundLibrary:**
  - Warden: WardenSlam, WardenBash, WardenRush, WardenWhirlwind, WardenShieldUp, WardenLastStand.
  - Guardian: GuardianRootSlam, GuardianVolley, GuardianStomp, GuardianSporeRing, GuardianWrath, GuardianPrison,
    GuardianSprouts.
  - If a key is missing, play nothing; don't warn on every hit.
- **Normal monster wind-ups:** they already carry `Source` and `AttackKind`, and Specials carry `Special`. They now
  also carry `Weak`.
- **GuardBlock** gains `Shield = true` when the Warden's Raised Shield took the hit, so you can play a bigger clang.

## Attributes
- **Boss model:**
  - `ShieldUntil` (server time) while the Raised Shield is up: show a front shield glow, so players know to circle.
  - `Enraged = true`.
  - The Warden's `Phase` (1 | 2) already exists. The 50 % visual change (rune lines lighting up) can follow it.
- **Player:** `RootStruggle` is a number 0..1 while that player is held by the Root Prison, and nil when freed.
  - Show a big "Break free" button with a progress ring, on mobile and PC (key E or Space).
  - Each tap fires `Net.send("RootStruggle", "Tap")`.
  - Holding sends "Hold" once and "Release" on let-go. That's the accessible path: slower, but no mashing.
  - The server accepts one tap per 0.3 s and counts one per 0.5 s while held. 6 accepted taps free the player.
    Taps faster than that are simply ignored, so don't send more than about 5 per second.

## Notify
- **"BossParticipation"** `{BossId, Qualified = true}`: sent once per fight, when a player counts for the world
  boss reward.
  - Show a small HUD tick ("Reward ✓", or "Participation ✓"). Clear it when the boss's appearance ends.
- **"WorldBoss"** gains Events "Wall2" ("The thorns close in…") and "Enrage". They work like the existing "Wall":
  a hub banner with Text.
