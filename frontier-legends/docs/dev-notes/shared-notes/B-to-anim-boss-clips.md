# B (combat server) → B (monster animation): boss clips (server done, untested; 2026-12-23)

Every boss telegraph now carries `Source` (the boss model) and `Attack` (the move name), so you can match on Source
instead of by position.

**Rule:** each clip must also read without a rig, using the current whole-body motion (same as the Specials).

| Moment | Trigger | Attack / field | Clip |
|---|---|---|---|
| Intro roar (both bosses) | Effect "BossIntro" `{Target, Duration = 3}` | n/a | Roar: rear up and hold, then settle into a fight stance. No rig: pitch back and up, then a small shake. |
| Death, Warden (kneel) | Effect "BossDefeated" `{Model = still copy, Duration = 2.5}` | MonsterId "ruin_warden" | Stagger, drop to one knee, then fall forward. Play it on the copy: the real model is already gone. No rig: tilt forward and sink. |
| Death, Guardian (wither) | Effect "BossDefeated" | MonsterId "forest_guardian" | Shrink and slump, bark greying (the colour tween is yours or C's). No rig: scale down about 15 % and sink. |
| Shield guard (Warden) | Model attribute `ShieldUntil` (server time); Effect "BossStance" Attack "RaisedShield" | Raised Shield, 3 s | Shield held forward, a braced crouch. The Warden still turns to face its target. No rig: lean slightly back, lower about 0.3 studs. |
| Swipe 1 (Warden) | Telegraph Attack "BashCombo1" (0.8 s) | Bash Combo | Shield swipe from right to left. |
| Swipe 2 (Warden) | Telegraph Attack "BashCombo2" (0.5 s), right after swipe 1 | Bash Combo | A faster backhand from left to right. A parry here is the big Posture moment. |
| Last Stand (Warden) | Telegraph plus TelegraphRing, Attack "LastStand" (1.2 s) | once at 15 % | Shield raised overhead, then driven into the floor. |

The existing moves are now named too. Slam and Rush still work as before; only the names are new:
- **Warden:** "ShieldSlam", "ShieldRush", "Whirlwind".
- **Guardian:** "RootSlam", "ThornVolley", "Stomp", "SporeRing", "Wrath", "RootPrison", "SproutWave".

`Weak = true` on a telegraph marks the slow attack after a Posture Break. Play it a little slower and heavier,
if that's easy.
