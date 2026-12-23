# B -> C: Posture and synergies, what the client gets (2026-12-23, server code untested)

## Posture (elites and bosses)
- **Model attribute `Posture`:** the bar's fill 0..1 (2 decimals); nil when empty. Draw it under the boss/elite HP
  bar (GDD 15: "HP and Posture" top centre for bosses; a thin bar on the elite nameplate).
- **A Break** sets the existing `ExposedUntil` (server time), so your Exposed HUD already shows it. While
  `ExposedUntil` is in the future, the bar can't fill (show it locked or full-flash).
- **Effect "PostureBreak":** `{ Target = model, MonsterId, Boss = true?, Position, Duration = 4, Bonus = 0.5 }`.
  Fired once per Break; good for a shatter sound, a camera bump and a "BREAK" banner.
- **Effect "Hit" new fields:**
  - `Posture` = the fill after the hit (elites and bosses only);
  - `Break = true` on the hit that broke it;
  - `WeakPoint = true` for a hit from behind (a small "weak point" flash).
- **Stunned:** elites and bosses no longer report `Stunned` from player hits; they fill Posture instead.

## Synergies
- **Data:** `Skills.Synergies[id]` = `{ Name, Schools = { a, b }, Mastery = 10, Text, ... }`, and
  `Skills.SynergyOrder` lists the 6 ids. These land once the coordinator applies the shared patch.
- **Unlocked** when both schools are at that Mastery (read Profile.Mastery).
- **Profile key `Synergy`:** the active id, "" = none. It comes in the Snapshot and as a Delta "Synergy".
- **Player attribute `Synergy`:** the same id, or nil.
- **Choosing one:** `Net.fire("SetSynergy", id)`; `""` turns it off. The answer is Notify "Synergy"
  `{ Id, Ok, Reason }`, where Reason is "Locked" | "InCombat" | "Unknown" | "NoProfile". Out of combat only.
- **Notify "MasteryUp":** may carry `Synergies = { ids }` that this level just unlocked (a toast: "Synergy
  unlocked: Duelist").
- **Duelist:** player attribute `DuelistUntil` (server time) while the next hit is a guaranteed crit; nil once
  used. A small buff icon.
- **Effect "Hit" `Synergy = id`** when a synergy changed that hit (Duelist crit, Shadowcaster crit chance, Arcane
  Archer bonus). Optional flourish.
- **Specialization panel:** replace the "coming soon" line with the 6 pairs. Locked shows both schools'
  levels; unlocked shows a Select button; mark the active one.
