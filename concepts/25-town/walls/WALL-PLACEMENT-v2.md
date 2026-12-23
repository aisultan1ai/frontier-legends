> **Superseded by WALL-PLACEMENT-v3.md** (round town, plan v4, owner-approved 2026-12-16).

# Greenhaven town wall v2: placement with the 4 portal gates (G, 2026-12-16)

Supersedes the piece list in `WALL-PLACEMENT.md` (v1, MeadowGate era). Rules, yaw convention and the interior-floor
sections there still apply. Gate centres are H's final set (rose of roads). **Planning only: nothing placed or saved.**
Machine-readable copy: `wall_plan_v2.json`. Planner: G scratchpad `wall_plan_v2.py` (v1 planner plus gate stops).

## Portal gates

Place `ServerStorage.Assets.Environment.Portals.<gate>` with `PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0))`.
Gate = 26 x 8, pivot on the wall centre line at ground, LookVector outward (towards the zone). Wall pieces stop at
+-13 or tuck at most 2 studs into the pylons (largest tuck 1.3). The MeadowGate (x -63..-37) is retired; the
NorthGate (-230, 110) and the Viewpoint stay.

| Gate | Zone colour | x | y | z | yaw | Wall run | Opening |
|---|---|---|---|---|---|---|---|
| Portal_Meadow | gold | -50 | 2 | 110 | 0 | North | x -63..-37 |
| Portal_Forest | emerald | 10 | 2 | 228 | -90 | EastAnnex | z 215..241 |
| Portal_Iron | ice-blue | -360 | 2 | 136 | 90 | West | z 123..149 |
| Portal_Ruins | violet | -196 | 2 | 360 | 180 | SouthMain | x -209..-183 |

## Runs

- North: corner (-360,110) -> mid (-313,110), -359.2..-315.2 (44.0), 16 8 4 16
- North: mid (-313,110) -> NorthGate + Bend piers, -311.0..-267.0 (44.0), 16 8 4 16
- North: NorthGate + Bend piers -> Viewpoint, -192.2..-116.2 (76.0), 16 16 8 4 16 16
- North: Viewpoint -> Portal_Meadow, -103.0..-63.0 (40.0), 16 8 16
- North: Portal_Meadow -> corner (10,110), -38.3..9.7 (48.0), 16 16 16
- EastAnnex: corner (10,110) -> mid (10,186), 115.8..183.8 (68.0), 16 16 4 16 16
- EastAnnex: mid (10,186) -> Portal_Forest, 187.8..215.8 (28.0), 8 4 16
- EastAnnex: Portal_Forest -> corner (10,262), 240.6..260.6 (20.0), 16 4
- SouthAnnex: corner (-110,262) -> mid (-50,262), -105.0..-53.0 (52.0), 16 4 16 16
- SouthAnnex: mid (-50,262) -> corner (10,262), -47.5..8.5 (56.0), 16 8 16 16
- EastMain: corner (-110,262) -> corner (-110,360), 266.5..358.5 (92.0), 16 16 8 4 16 16 16
- SouthMain: corner (-360,360) -> mid (-298,360), -359.4..-299.4 (60.0), 16 8 4 16 16
- SouthMain: mid (-298,360) -> mid (-235,360), -296.5..-236.5 (60.0), 16 8 4 16 16
- SouthMain: mid (-235,360) -> Portal_Ruins, -232.6..-208.6 (24.0), 16 8
- SouthMain: Portal_Ruins -> mid (-172,360), -183.0..-175.0 (8.0), 8
- SouthMain: mid (-172,360) -> corner (-110,360), -170.6..-110.6 (60.0), 16 8 4 16 16
- West: corner (-360,110) -> Portal_Iron, 115.7..123.7 (8.0), 8
- West: Portal_Iron -> mid (-360,172), 149.0..169.0 (20.0), 16 4
- West: mid (-360,172) -> mid (-360,235), 173.5..233.5 (60.0), 16 8 4 16 16
- West: mid (-360,235) -> mid (-360,298), 236.5..296.5 (60.0), 16 8 4 16 16
- West: mid (-360,298) -> corner (-360,360), 299.4..359.4 (60.0), 16 8 4 16 16

## Counts

| Piece | Count | Asset id |
|---|---|---|
| TowerSquare | 7 | 136094930926185 |
| TowerRound | 8 | 114863028866477 |
| Bend | 2 | 93493495050314 |
| Segment16 | 50 | 96255638306377 |
| Segment8 | 16 | 101355444901931 |
| Segment4 | 15 | 81212569353878 |
| Berm16 | 9 | 104876128147047 |

v1 -> v2: Segment16 55 -> 50, Segment4 14 -> 15, total 111 -> 107.

## Pieces (x, y, z, yaw)

| # | Piece | x | y | z | yaw |
|---|---|---|---|---|---|
| 1 | TowerSquare | -361.5 | 2 | 113 | 0 |
| 2 | TowerSquare | 11.5 | 2 | 113 | 0 |
| 3 | TowerSquare | 11.5 | 2 | 263.5 | -90 |
| 4 | TowerSquare | -108.5 | 2 | 263.5 | 180 |
| 5 | TowerSquare | -108.5 | 2 | 361.5 | -90 |
| 6 | TowerSquare | -361.5 | 2 | 361.5 | 180 |
| 7 | TowerSquare | -313 | 2 | 113 | 0 |
| 8 | TowerRound | -361.6 | 2 | 172 | 90 |
| 9 | TowerRound | -361.6 | 2 | 235 | 90 |
| 10 | TowerRound | -361.6 | 2 | 298 | 90 |
| 11 | TowerRound | -298 | 2 | 361.6 | 180 |
| 12 | TowerRound | -235 | 2 | 361.6 | 180 |
| 13 | TowerRound | -172 | 2 | 361.6 | 180 |
| 14 | TowerRound | 11.6 | 2 | 186 | -90 |
| 15 | TowerRound | -50 | 2 | 263.6 | 180 |
| 16 | Bend | -266.3 | 2 | 110 | 0 |
| 17 | Bend | -193.7 | 2 | 110 | 0 |
| 18 | Segment16 | -351.25 | 2 | 110 | 0 |
| 19 | Segment8 | -339.25 | 2 | 110 | 0 |
| 20 | Segment4 | -333.25 | 2 | 110 | 0 |
| 21 | Segment16 | -323.25 | 2 | 110 | 0 |
| 22 | Segment16 | -302.988 | 2 | 110 | 0 |
| 23 | Segment8 | -290.988 | 2 | 110 | 0 |
| 24 | Segment4 | -284.988 | 2 | 110 | 0 |
| 25 | Segment16 | -274.988 | 2 | 110 | 0 |
| 26 | Segment16 | -184.221 | 2 | 110 | 0 |
| 27 | Segment16 | -168.221 | 2 | 110 | 0 |
| 28 | Segment8 | -156.221 | 2 | 110 | 0 |
| 29 | Segment4 | -150.221 | 2 | 110 | 0 |
| 30 | Segment16 | -140.221 | 2 | 110 | 0 |
| 31 | Segment16 | -124.221 | 2 | 110 | 0 |
| 32 | Segment16 | -95 | 2 | 110 | 0 |
| 33 | Segment8 | -83 | 2 | 110 | 0 |
| 34 | Segment16 | -71 | 2 | 110 | 0 |
| 35 | Segment16 | -30.333 | 2 | 110 | 0 |
| 36 | Segment16 | -14.333 | 2 | 110 | 0 |
| 37 | Segment16 | 1.667 | 2 | 110 | 0 |
| 38 | Segment16 | 10 | 2 | 123.792 | -90 |
| 39 | Segment16 | 10 | 2 | 139.792 | -90 |
| 40 | Segment4 | 10 | 2 | 149.792 | -90 |
| 41 | Segment16 | 10 | 2 | 159.792 | -90 |
| 42 | Segment16 | 10 | 2 | 175.792 | -90 |
| 43 | Segment8 | 10 | 2 | 191.833 | -90 |
| 44 | Segment4 | 10 | 2 | 197.833 | -90 |
| 45 | Segment16 | 10 | 2 | 207.833 | -90 |
| 46 | Segment16 | 10 | 2 | 248.556 | -90 |
| 47 | Segment4 | 10 | 2 | 258.556 | -90 |
| 48 | Segment16 | -97 | 2 | 262 | 180 |
| 49 | Segment4 | -87 | 2 | 262 | 180 |
| 50 | Segment16 | -77 | 2 | 262 | 180 |
| 51 | Segment16 | -61 | 2 | 262 | 180 |
| 52 | Segment16 | -39.528 | 2 | 262 | 180 |
| 53 | Segment8 | -27.528 | 2 | 262 | 180 |
| 54 | Segment16 | -15.528 | 2 | 262 | 180 |
| 55 | Segment16 | 0.472 | 2 | 262 | 180 |
| 56 | Segment16 | -110 | 2 | 274.5 | -90 |
| 57 | Segment16 | -110 | 2 | 290.5 | -90 |
| 58 | Segment8 | -110 | 2 | 302.5 | -90 |
| 59 | Segment4 | -110 | 2 | 308.5 | -90 |
| 60 | Segment16 | -110 | 2 | 318.5 | -90 |
| 61 | Segment16 | -110 | 2 | 334.5 | -90 |
| 62 | Segment16 | -110 | 2 | 350.5 | -90 |
| 63 | Segment16 | -351.415 | 2 | 360 | 180 |
| 64 | Segment8 | -339.415 | 2 | 360 | 180 |
| 65 | Segment4 | -333.415 | 2 | 360 | 180 |
| 66 | Segment16 | -323.415 | 2 | 360 | 180 |
| 67 | Segment16 | -307.415 | 2 | 360 | 180 |
| 68 | Segment16 | -288.5 | 2 | 360 | 180 |
| 69 | Segment8 | -276.5 | 2 | 360 | 180 |
| 70 | Segment4 | -270.5 | 2 | 360 | 180 |
| 71 | Segment16 | -260.5 | 2 | 360 | 180 |
| 72 | Segment16 | -244.5 | 2 | 360 | 180 |
| 73 | Segment16 | -224.583 | 2 | 360 | 180 |
| 74 | Segment8 | -212.583 | 2 | 360 | 180 |
| 75 | Segment8 | -179 | 2 | 360 | 180 |
| 76 | Segment16 | -162.585 | 2 | 360 | 180 |
| 77 | Segment8 | -150.585 | 2 | 360 | 180 |
| 78 | Segment4 | -144.585 | 2 | 360 | 180 |
| 79 | Segment16 | -134.585 | 2 | 360 | 180 |
| 80 | Segment16 | -118.585 | 2 | 360 | 180 |
| 81 | Segment8 | -360 | 2 | 119.667 | 90 |
| 82 | Segment16 | -360 | 2 | 157 | 90 |
| 83 | Segment4 | -360 | 2 | 167 | 90 |
| 84 | Segment16 | -360 | 2 | 181.5 | 90 |
| 85 | Segment8 | -360 | 2 | 193.5 | 90 |
| 86 | Segment4 | -360 | 2 | 199.5 | 90 |
| 87 | Segment16 | -360 | 2 | 209.5 | 90 |
| 88 | Segment16 | -360 | 2 | 225.5 | 90 |
| 89 | Segment16 | -360 | 2 | 244.5 | 90 |
| 90 | Segment8 | -360 | 2 | 256.5 | 90 |
| 91 | Segment4 | -360 | 2 | 262.5 | 90 |
| 92 | Segment16 | -360 | 2 | 272.5 | 90 |
| 93 | Segment16 | -360 | 2 | 288.5 | 90 |
| 94 | Segment16 | -360 | 2 | 307.415 | 90 |
| 95 | Segment8 | -360 | 2 | 319.415 | 90 |
| 96 | Segment4 | -360 | 2 | 325.415 | 90 |
| 97 | Segment16 | -360 | 2 | 335.415 | 90 |
| 98 | Segment16 | -360 | 2 | 351.415 | 90 |
| 99 | Berm16 | -61 | 2 | 262 | 180 |
| 100 | Berm16 | -39.528 | 2 | 262 | 180 |
| 101 | Berm16 | -15.528 | 2 | 262 | 180 |
| 102 | Berm16 | 0.472 | 2 | 262 | 180 |
| 103 | Berm16 | -110 | 2 | 274.5 | -90 |
| 104 | Berm16 | -110 | 2 | 290.5 | -90 |
| 105 | Berm16 | -110 | 2 | 318.5 | -90 |
| 106 | Berm16 | -110 | 2 | 334.5 | -90 |
| 107 | Berm16 | -110 | 2 | 350.5 | -90 |
