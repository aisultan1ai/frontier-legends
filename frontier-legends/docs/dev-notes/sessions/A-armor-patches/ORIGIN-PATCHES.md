# OriginService: patches for the coordinator (A, 2026-12-23)

`src/server/Services/OriginService.luau` is new and belongs to A. Until the patches below land, it loads and
warns once per missing remote. Nothing is tested in Studio.

## 1. `src/shared/Net/Definitions.luau`
```lua
	-- Origins (A, Plan 1.0 hero): OriginDraw() the Awakening or a Fate Token draw, at the obelisk;
	-- OriginChoose(index) 1..#Pending keeps that draw, 0 = "Keep mine"; OriginSetVariant(variant) 0 = base.
	OriginDraw = { Direction = "ToServer", Rate = 1, Validate = function() return true end },
	OriginChoose = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(index) return Validate.finite(index) and index >= 0 and index <= 3 and index % 1 == 0 end,
	},
	OriginSetVariant = {
		Direction = "ToServer",
		Rate = 2,
		Validate = function(variant) return Validate.finite(variant) and variant >= 0 and variant <= 3 and variant % 1 == 0 end,
	},
```
Notify kinds sent to the client:
- `"OriginDrawn" { Ids = { originId }, Forced = boolean }` after every draw (3 ids at the Awakening, else 1);
- `"FateToken" { Tokens = n, Key = sourceKey }` on every token grant (C toasts it).

## 2. `src/server/PlaceConfig.luau`
- Add `"OriginService"` to `CORE`, after `"CharacterService"`.
  - **Why every Place:** tokens are paid in the zones too, for example the world-boss kill in WhisperingForest, the
    dungeon clear and level-ups.
  - Draws themselves only work at the obelisk, so this is harmless elsewhere.
- Also add `OriginService = true` to `OPTIONAL`, if you want it to be skippable.

## 3. WorldBossService (owned by B/I): one line, recommended
In `rewardPlayer`, for each qualified player:
```lua
GameEvents.Fire(player, "WorldBossKill", boss.Config.MonsterId)
```
- Without this line, OriginService counts only the killer's `"Kill"` of a world-boss monster id, so helpers miss the
  weekly token.
- Add `"WorldBossKill"` (monsterId) to the kinds list in `Systems/GameEvents.luau`, and `"Origin"` (originId) too.

## 4. CONTRACTS: a new "Origins (session A)" block
- **Profile v10:** `Origin = { Id, Variant, Book, Tokens, Draws, Pity = { Rare, Epic, Legendary }, Pending, Granted }`,
  replicated as `Origin`. OriginService is the only writer.
- **Remotes:** `OriginDraw()`, `OriginChoose(index)`, `OriginSetVariant(variant)`.
- **Draw rules:**
  - draws happen at the obelisk, inside or within 12 studs of the `QuestArea` part with `AreaId = "area_obelisk"`;
  - the Awakening gives 3 free draws and you keep one;
  - each later draw costs 1 Fate Token. The same origin is kept automatically; a different one waits for Take new or
    Keep mine;
  - `Pending` survives a rejoin, and a new draw waits until it is answered;
  - pity forces the draw that would reach `Draw.Pity[rank]` to that rank or better;
  - colour variants unlock at `Draw.VariantAt` draws of your own origin.
- **Tokens:**
  - `OriginService:GrantToken(player, key) -> boolean` pays once per key: `level<N>`, `quest:<id>`, `login7`,
    `week:<n>` (UTC `os.time() // 604800`) or `code:<id>`;
  - at the 5-token cap the key stays unpaid. Levels, quests and login are paid later; a weekly source pays on the next
    qualifying event in the same week;
  - level, quest and login sources are checked on load, on QuestComplete and every 15 s;
  - weekly sources are `GameEvents` `"DungeonClear"`, `"WorldBossKill"`, and for now the killer's `"Kill"` of a
    world-boss monster;
  - tokens are never sold, traded or bought, directly or through a currency (GDD 21.1).
- **For combat (B):** `OriginService:GetOrigin(player) -> (id?, def?, variant)`. The passives and the Origin skill
  live in CombatService.
- **Event:** `GameEvents.Fire(player, "Origin", originId)` on every confirmed origin, at the Awakening pick and on
  Take new.
- **Dev hooks (Server):** `DevGiveTokens(player, n)`, `DevReset(player)`, and `DevSimulate(n) -> counts` (odds with
  pity).

## 5. Note for C (Awakening panel)
- **Odds panel:** show the `Weight` values as the base odds.
- **Pity lines:** the pity counters are `Pity.Rare`, `Pity.Epic` and `Pity.Legendary`. Draws left until a guarantee
  = `Draw.Pity[rank] - Pity[rank]`, giving text such as "Rare+ guaranteed in N draws".
- **Real share of draws:** with pity, the share each origin actually gets is higher for the rarer ones. A 100 000-player
  sim of 15 draws each gave:

  | Origin | Share of draws |
  |---|---|
  | Hearthfolk | 24.4 % |
  | Stonekin | 22.7 % |
  | Reedfolk | 13.9 % |
  | Rootborn | 13.1 % |
  | Moonmarked | 13.0 % |
  | Emberblood | 9.3 % |
  | Starwoven | 3.7 % |

  Starwoven was seen by 45.7 % of players within 15 draws.
- **Screen states:**
  - `Origin.Id == ""` with `Pending` set: the 3 Awakening cards;
  - `Origin.Id ~= ""` with `#Pending == 1`: Keep mine (`OriginChoose(0)`) or Take new (`OriginChoose(1)`).
