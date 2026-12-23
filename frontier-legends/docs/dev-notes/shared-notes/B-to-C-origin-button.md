# B -> C: the Origin button (the 5th button) (2026-12-23)

The server is ready: Net Action "Origin" (Definitions ACTIONS), handled in CombatService castOrigin.
Send it as `Action:FireServer("Origin", aimDir, seq)` with the same aimDir/seq as Skill1..4. Data: Data/Origins Active.

## Binding (my suggestion; your call)
- **Keyboard:** R. It's free and next to 1-4. 5 also works as an alias.
- **Gamepad:** ButtonL3 (left stick press), if you don't use it for sprint. Otherwise DPad is taken, so L1+R1 together.
- **Touch:** a fifth round button above the skill arc, slightly larger, with the origin's icon and trait colour.
- **Hide the button** while the player has no origin. That's OriginService:GetOrigin, or on the client the replicated "Origin" key with Id == "".

## State to show
- **Cooldown:** the player attribute `OriginReadyAt` (server time) gives the cooldown sweep. It is its own cooldown: Ranger and Bloodrush never cut it, and a weapon swap or death doesn't reset it.
- **Rejections:** Correction("Origin", reason), with reason "Locked" (no origin), "Cooldown", "Busy" or "Rooted".
- **On every cast:** Effect `"OriginCast"` { Character, Id, Kind }, for a flourish in the origin's trait colour.

## Per origin
| Id | Kind | What the client does |
|---|---|---|
| origin_second_wind | Heal | Server heals 20 % of max HP over 3 s. Effect "Heal" { Position, Radius = 0, Character, Duration = 3 }: a soft glow for Duration. |
| origin_stand_firm | Buff | Effect "Buff" Kind "Stance", plus attributes StanceUntil and `NoStaggerUntil`. While NoStaggerUntil is in the future, PlayerHit has no Knockback and a guard break doesn't stun. |
| origin_gust_step | Dodge | **Play your normal dodge motion locally** (same distance and animation), then send "Origin" instead of "Dodge". It costs no stamina and ignores the dodge cooldown; the server grants the i-frames. |
| origin_bramble_snare | Projectile | Projectile Kind **"Bramble"** (new; ProjectileVisuals can fall back to the Arrow until there's a vine model), range 30. On a hit the monster model gets `RootUntil` (server time), so show roots around its feet. Elites and bosses get a Slow (SlowUntil) instead. |
| origin_moonveil | Buff | Effect "Buff" Kind "Smoke" and SmokeUntil (DropAggro 20). Data has `Fade = true`: fade the character while SmokeUntil lasts. |
| origin_kindle | Buff | Effect "Buff" Kind "Kindle" { Duration = 8 }; player attribute `KindleHits` (4..1, nil when spent or expired). Effect "Hit" gains `Kindle = true` on each boosted hit: add a fire burst. |
| origin_blink | Dash | Effect "Dash" Kind "origin_blink". **Move the character 14 studs along the aim** (a near-instant teleport, Duration 0.05). The server accepts up to Distance + grace and deals no damage. |

## Passives (server, no UI needed)
- NightCrit adds crit at night (Lighting ClockTime < 6 or >= 18).
- BurnOnHit can set a Burn on hit (BurnUntil on the monster, like other burns).
- Not built yet, and not mine: MaxHealth and OutOfCombatSpeed (CharacterService), PotionHealing (potion use).
- Not built yet, mine for later: GatherSpeed and BonusCommonDrop.
