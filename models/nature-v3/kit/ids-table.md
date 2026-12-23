
## Nature kit v3 — Meadow (G, 2026-12-24; coordinator: kit v3 accepted as the region look; `tools/blender/nature_export_v3.py`)

GLBs + `manifest.json` (per part: tris, size, min, collision, Roblox setup) in `models/nature-v3/kit/`. All 38 Approved.
Import test pieces (superseded): OakL 77766717801261, FirL 108244776192289, CliffWall 139163532252484, normal probe
109042067051112.

**Setup after InsertService:LoadAsset** (verified in the Meadow, 2026-12-24):
- Every part: `Color` = white (imports grey), Anchored. Model `WorldPivot = CFrame.new()` in the asset frame = the
  pivot (trunk base / bottom centre); then PivotTo. The GLB arrives yawed 180° (Blender +Y front → Roblox +Z).
- **SA alpha** (leaf / needle cards): add `SurfaceAppearance` with `ColorMap` = the part's TextureID,
  `AlphaMode = Transparency`; part `Transparency 0`, `DoubleSided` on; no collision. Tint with `SurfaceAppearance.Color`.
- **SA blend** (waterfall sheets / foam / mist): same SurfaceAppearance; part `Transparency 0.02`+ to blend.
  Sheets: scroll the texture along V for flow, or swap for a ParticleEmitter spray.
- **TextureID** (bark, rock): keep TextureID, **no** SurfaceAppearance (SA drops the vertex shading).
- **VC** (inner volumes, turf, flowers, grass, boulders, reeds): vertex colour only; grass/flowers/reeds DoubleSided.
- Custom normals survive the import (probe test). Collision only on the parts marked collide.

Size = whole model in studs (X × Y up × Z), native (before H's layout scale).

| Piece | Asset id | Tris | Size | Parts (tris, setup) |
|---|---|---|---|---|
| OakS | 111658667781629 | 1208 | 16.4 × 11.8 × 13.1 | Trunk 486 (TextureID, collide), Crown 562 (SA alpha), CrownInner 160 (VC) |
| OakM | 137571054047370 | 1212 | 23.3 × 18.1 × 24.0 | Trunk 486 (TextureID, collide), Crown 560 (SA alpha), CrownInner 166 (VC) |
| OakL | 89476914113137 | 1792 | 30.1 × 26.7 × 36.4 | Trunk 486 (TextureID, collide), Crown 1012 (SA alpha), CrownInner 294 (VC) |
| BirchS | 104614023225688 | 1166 | 10.5 × 16.4 × 7.6 | Trunk 322 (VC, collide), Crown 674 (SA alpha), CrownInner 170 (VC) |
| BirchM | 71793615614990 | 1170 | 15.3 × 24.0 × 12.5 | Trunk 322 (VC, collide), Crown 696 (SA alpha), CrownInner 152 (VC) |
| BirchL | 80623277851244 | 1712 | 20.0 × 33.0 × 16.6 | Trunk 322 (VC, collide), Crown 1090 (SA alpha), CrownInner 300 (VC) |
| FirS | 134339823770798 | 1054 | 9.4 × 16.5 × 9.5 | Trunk 108 (TextureID, collide), Crown 776 (SA alpha), CrownInner 170 (VC) |
| FirM | 114178910714537 | 1052 | 14.9 × 26.8 × 15.5 | Trunk 108 (TextureID, collide), Crown 774 (SA alpha), CrownInner 170 (VC) |
| FirL | 92430367452232 | 1756 | 22.9 × 38.6 × 22.6 | Trunk 108 (TextureID, collide), Crown 1360 (SA alpha), CrownInner 288 (VC) |
| OakL_far | 76079473048485 | 368 | 32.7 × 26.8 × 39.9 | Trunk 110 (TextureID, collide), Crown 168 (SA alpha), CrownInner 90 (VC) |
| OakM_far | 82592426025883 | 364 | 26.3 × 19.2 × 24.4 | Trunk 110 (TextureID, collide), Crown 164 (SA alpha), CrownInner 90 (VC) |
| BirchL_far | 97466538633940 | 382 | 22.2 × 36.8 × 19.1 | Trunk 110 (VC, collide), Crown 182 (SA alpha), CrownInner 90 (VC) |
| FirL_far | 123714882501498 | 418 | 23.8 × 41.4 × 24.8 | Trunk 108 (TextureID, collide), Crown 220 (SA alpha), CrownInner 90 (VC) |
| FirM_far | 110400640947146 | 418 | 17.4 × 28.3 × 16.9 | Trunk 108 (TextureID, collide), Crown 220 (SA alpha), CrownInner 90 (VC) |
| BushRound | 92961036738474 | 456 | 10.8 × 6.7 × 10.5 | BushRound 324 (SA alpha), Inner 132 (VC) |
| BushFlower | 91315322016500 | 552 | 9.3 × 5.6 × 7.8 | BushFlower 196 (SA alpha), Inner 136 (VC), Buds 220 (VC) |
| BushLow | 87943911033120 | 388 | 15.6 × 6.3 × 6.1 | BushLow 248 (SA alpha), Inner 140 (VC) |
| CliffWall | 115362138443264 | 1382 | 18.2 × 13.0 × 10.7 | CliffWall 754 (TextureID, collide), Turf 628 (VC) |
| CliffWallB | 97666311959963 | 999 | 17.4 × 13.4 × 9.9 | CliffWallb 554 (TextureID, collide), Turf 445 (VC) |
| CliffTall | 136924679601814 | 1043 | 17.6 × 26.0 × 11.4 | CliffTall 548 (TextureID, collide), Turf 495 (VC) |
| CliffCorner | 122179997030894 | 969 | 14.4 × 13.6 × 13.2 | CliffCorner 444 (TextureID, collide), Turf 525 (VC) |
| CliffSpur | 75585889540242 | 630 | 14.3 × 35.1 × 13.0 | CliffSpur 584 (TextureID, collide), Turf 46 (VC) |
| Waterfall | 94028302348999 | 1326 | 23.2 × 38.2 × 28.9 | Sheets 768 (SA blend), Foam 38 (SA blend), Mist 14 (SA blend), Rocks 506 (VC) |
| GiantOak | 93094309693297 | 18802 | 71.8 × 86.8 × 70.2 | Bark 9292 (VC, collide), Crown 7640 (SA alpha), CrownInner 1870 (VC) |
| FlowersDaisy | 124589886959944 | 159 | 1.8 × 1.5 × 1.5 | FlowersDaisy 159 (VC) |
| FlowersButtercup | 74034540207390 | 153 | 1.5 × 1.1 × 1.2 | FlowersButtercup 153 (VC) |
| FlowersLavender | 135930750705314 | 124 | 0.9 × 1.9 × 1.3 | FlowersLavender 124 (VC) |
| FlowersPoppy | 104107271280669 | 105 | 1.3 × 1.5 × 1.7 | FlowersPoppy 105 (VC) |
| FlowersPink | 90428230329651 | 144 | 1.4 × 1.5 × 1.6 | FlowersPink 144 (VC) |
| FlowersBlue | 77376235236890 | 153 | 1.6 × 1.3 × 1.2 | FlowersBlue 153 (VC) |
| BoulderA | 87076029933872 | 48 | 3.6 × 2.1 × 2.9 | BoulderA 48 (VC) |
| BoulderB | 84233478111514 | 64 | 6.6 × 3.6 × 6.0 | BoulderB 64 (VC) |
| BoulderC | 103582327362123 | 130 | 12.3 × 5.8 × 8.8 | BoulderC 130 (VC) |
| BoulderD | 83264030925654 | 140 | 18.0 × 8.5 × 11.7 | BoulderD 140 (VC) |
| GrassA | 89791836668077 | 99 | 2.6 × 1.6 × 2.3 | GrassA 99 (VC) |
| GrassB | 96145206087029 | 84 | 2.5 × 2.4 × 2.6 | GrassB 84 (VC) |
| GrassC | 106650522039679 | 99 | 2.5 × 1.2 × 2.3 | GrassC 99 (VC) |
| Reeds | 101161670020480 | 122 | 2.9 × 5.5 × 3.3 | Reeds 122 (VC) |
