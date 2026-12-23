# Greenhaven town wall: placement list (G, 2026-12-16)

> **Superseded piece list:** the portal-gate plan is `WALL-PLACEMENT-v2.md`. Rules and the interior floors below still apply.

Built from H's WALLS-SURVEY.md. Kit staged in `ServerStorage.Assets.Environment.Walls` (one Model per piece, pivot = ground on the wall centre line, LookVector = outside).
Place each row with `model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0))`. Machine-readable copy: `wall_plan.json` (same folder).

Checked in Studio on a temporary copy (removed): collision rays every 1 stud across all 6 runs hit the kit's collision boxes with no gaps; on the north run, together with the NorthGate, MeadowGate and Viewpoint (old wall excluded), the only openings are the two gate passages.

## Rules used
- Yaw: North 0 (outside −Z), South runs 180, West 90, East runs −90.
- Corners: TowerSquare on each corner, pushed 1.5 outward on W/S/E runs and 3 inward on the North run (outer face flush, Training Ground outside). Concave corner (−110, 262): pushed into the outside quadrant.
- Mid-run: TowerRound pushed 1.6 outward (inner edge 3.0 from the centre line); the North mid tower (−313) is a TowerSquare pushed 3 inward.
- Walls end 1+ studs inside towers; at the NorthGate a Bend pier sits on each WallEnd join and the new wall stops under it (no overlap with the WallEnd). The wall continues behind the Viewpoint stairs and ends inside its TowerBody (x −118..−102). At the MeadowGate it ends inside the pylons.
- Berm16 sits on the same CFrame as the Segment16 it fronts: East main (whole run) and South annex x > −75.
- Decor is free: Banner (top-centre origin, hang on the outer face, e.g. y 13 world), LampBracket (inner face, rotate 180), Ivy (bottom-centre on a face).

## Counts

| Piece | Count | Asset id |
|---|---|---|
| TowerSquare | 7 | 136094930926185 |
| TowerRound | 8 | 114863028866477 |
| Bend | 2 | 93493495050314 |
| Segment16 | 55 | 96255638306377 |
| Segment8 | 16 | 101355444901931 |
| Segment4 | 14 | 81212569353878 |
| Berm16 | 9 | 104876128147047 |

Decor (no fixed spots): Banner 88928819868288, LampBracket 96867870542837, Ivy 73567751771093. Optional: StepDown 126473699290410, Low16 120397442524954, EndCap 123691363954680, Corner 108528139287427.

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
| 32 | Segment16 | -97 | 2 | 110 | 0 |
| 33 | Segment8 | -85 | 2 | 110 | 0 |
| 34 | Segment16 | -73 | 2 | 110 | 0 |
| 35 | Segment16 | -27.091 | 2 | 110 | 0 |
| 36 | Segment8 | -15.091 | 2 | 110 | 0 |
| 37 | Segment4 | -9.091 | 2 | 110 | 0 |
| 38 | Segment16 | 0.909 | 2 | 110 | 0 |
| 39 | Segment16 | 10 | 2 | 123.792 | -90 |
| 40 | Segment16 | 10 | 2 | 139.792 | -90 |
| 41 | Segment4 | 10 | 2 | 149.792 | -90 |
| 42 | Segment16 | 10 | 2 | 159.792 | -90 |
| 43 | Segment16 | 10 | 2 | 175.792 | -90 |
| 44 | Segment16 | 10 | 2 | 196.472 | -90 |
| 45 | Segment16 | 10 | 2 | 212.472 | -90 |
| 46 | Segment8 | 10 | 2 | 224.472 | -90 |
| 47 | Segment16 | 10 | 2 | 236.472 | -90 |
| 48 | Segment16 | 10 | 2 | 252.472 | -90 |
| 49 | Segment16 | -97 | 2 | 262 | 180 |
| 50 | Segment4 | -87 | 2 | 262 | 180 |
| 51 | Segment16 | -77 | 2 | 262 | 180 |
| 52 | Segment16 | -61 | 2 | 262 | 180 |
| 53 | Segment16 | -39.528 | 2 | 262 | 180 |
| 54 | Segment8 | -27.528 | 2 | 262 | 180 |
| 55 | Segment16 | -15.528 | 2 | 262 | 180 |
| 56 | Segment16 | 0.472 | 2 | 262 | 180 |
| 57 | Segment16 | -110 | 2 | 274.5 | -90 |
| 58 | Segment16 | -110 | 2 | 290.5 | -90 |
| 59 | Segment8 | -110 | 2 | 302.5 | -90 |
| 60 | Segment4 | -110 | 2 | 308.5 | -90 |
| 61 | Segment16 | -110 | 2 | 318.5 | -90 |
| 62 | Segment16 | -110 | 2 | 334.5 | -90 |
| 63 | Segment16 | -110 | 2 | 350.5 | -90 |
| 64 | Segment16 | -351.415 | 2 | 360 | 180 |
| 65 | Segment8 | -339.415 | 2 | 360 | 180 |
| 66 | Segment4 | -333.415 | 2 | 360 | 180 |
| 67 | Segment16 | -323.415 | 2 | 360 | 180 |
| 68 | Segment16 | -307.415 | 2 | 360 | 180 |
| 69 | Segment16 | -288.5 | 2 | 360 | 180 |
| 70 | Segment8 | -276.5 | 2 | 360 | 180 |
| 71 | Segment4 | -270.5 | 2 | 360 | 180 |
| 72 | Segment16 | -260.5 | 2 | 360 | 180 |
| 73 | Segment16 | -244.5 | 2 | 360 | 180 |
| 74 | Segment16 | -225.5 | 2 | 360 | 180 |
| 75 | Segment8 | -213.5 | 2 | 360 | 180 |
| 76 | Segment4 | -207.5 | 2 | 360 | 180 |
| 77 | Segment16 | -197.5 | 2 | 360 | 180 |
| 78 | Segment16 | -181.5 | 2 | 360 | 180 |
| 79 | Segment16 | -162.585 | 2 | 360 | 180 |
| 80 | Segment8 | -150.585 | 2 | 360 | 180 |
| 81 | Segment4 | -144.585 | 2 | 360 | 180 |
| 82 | Segment16 | -134.585 | 2 | 360 | 180 |
| 83 | Segment16 | -118.585 | 2 | 360 | 180 |
| 84 | Segment16 | -360 | 2 | 122.849 | 90 |
| 85 | Segment8 | -360 | 2 | 134.849 | 90 |
| 86 | Segment16 | -360 | 2 | 146.849 | 90 |
| 87 | Segment16 | -360 | 2 | 162.849 | 90 |
| 88 | Segment16 | -360 | 2 | 181.5 | 90 |
| 89 | Segment8 | -360 | 2 | 193.5 | 90 |
| 90 | Segment4 | -360 | 2 | 199.5 | 90 |
| 91 | Segment16 | -360 | 2 | 209.5 | 90 |
| 92 | Segment16 | -360 | 2 | 225.5 | 90 |
| 93 | Segment16 | -360 | 2 | 244.5 | 90 |
| 94 | Segment8 | -360 | 2 | 256.5 | 90 |
| 95 | Segment4 | -360 | 2 | 262.5 | 90 |
| 96 | Segment16 | -360 | 2 | 272.5 | 90 |
| 97 | Segment16 | -360 | 2 | 288.5 | 90 |
| 98 | Segment16 | -360 | 2 | 307.415 | 90 |
| 99 | Segment8 | -360 | 2 | 319.415 | 90 |
| 100 | Segment4 | -360 | 2 | 325.415 | 90 |
| 101 | Segment16 | -360 | 2 | 335.415 | 90 |
| 102 | Segment16 | -360 | 2 | 351.415 | 90 |
| 103 | Berm16 | -61 | 2 | 262 | 180 |
| 104 | Berm16 | -39.528 | 2 | 262 | 180 |
| 105 | Berm16 | -15.528 | 2 | 262 | 180 |
| 106 | Berm16 | 0.472 | 2 | 262 | 180 |
| 107 | Berm16 | -110 | 2 | 274.5 | -90 |
| 108 | Berm16 | -110 | 2 | 290.5 | -90 |
| 109 | Berm16 | -110 | 2 | 318.5 | -90 |
| 110 | Berm16 | -110 | 2 | 334.5 | -90 |
| 111 | Berm16 | -110 | 2 | 350.5 | -90 |

## Interior floors (owner approved 2026-12-16)

Tiles staged in the same folder (`ServerStorage.Assets.Environment.Walls`, attribute Kind = Floor). Pivot = tile centre at ground level, top 0.2, one invisible 0.2 collision box per tile (Threshold4 has none; its high side is local -Z, so its LookVector points into the room).
Place each row with `PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0))`. Rows are in world coordinates, worked out from each building's pivot (all yaw 0 in v62). The same list in each building's local frame is in `floor_plan.json`.
Totals: 6 StoneFlag8 (115138989560779), 68 FloorPlank8 (127567643458331), 34 FloorPlank4 (114217924956447), 15 Threshold4 (136146086391938).
Checked in Studio: every tile corner sits under its own building's roof. Planks overhang into the walls by at most wall thickness - 0.2; where a run doesn't divide into 8s and 4s, the last tile overlaps its neighbour and sits 0.02 lower (or 0.04 at a double overlap), so the tops never fight.
Not floored: the General Store (it has its own 0.35 plinth floor) and the guild tower interior. Anything already standing inside sinks 0.2 into the boards (0.6 in the Tavern); lift only what looks buried.

### Forge (pivot -164, 2, 332) - Smithy hall in stone flags (hearth on them), front edge at the open front is a 0.2 stone lip; store wing in planks.

6 StoneFlag8, 1 FloorPlank8, 3 FloorPlank4, 2 Threshold4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| StoneFlag8 | -177.8 | 2 | 339.8 | 0 |
| StoneFlag8 | -177.8 | 1.98 | 334 | 0 |
| StoneFlag8 | -169.8 | 2 | 339.8 | 0 |
| StoneFlag8 | -169.8 | 1.98 | 334 | 0 |
| StoneFlag8 | -164.2 | 1.98 | 339.8 | 0 |
| StoneFlag8 | -164.2 | 1.96 | 334 | 0 |
| FloorPlank8 | -154.5 | 2 | 337.8 | 0 |
| FloorPlank4 | -154.5 | 1.98 | 332.8 | 90 |
| FloorPlank4 | -148.5 | 2 | 337.8 | 0 |
| FloorPlank4 | -148.5 | 1.96 | 334.8 | 0 |
| Threshold4 | -157 | 2 | 330.4 | 180 |
| Threshold4 | -153 | 2 | 330.4 | 180 |

### AdventurersGuild (pivot -328, 2, 224) - Ground floor of the hall.

20 FloorPlank8, 5 FloorPlank4, 3 Threshold4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| FloorPlank8 | -336.8 | 2 | 244 | 0 |
| FloorPlank8 | -336.8 | 2 | 236 | 0 |
| FloorPlank8 | -336.8 | 2 | 228 | 0 |
| FloorPlank8 | -336.8 | 2 | 220 | 0 |
| FloorPlank4 | -336.8 | 2 | 214 | 90 |
| FloorPlank8 | -328.8 | 2 | 244 | 0 |
| FloorPlank8 | -328.8 | 2 | 236 | 0 |
| FloorPlank8 | -328.8 | 2 | 228 | 0 |
| FloorPlank8 | -328.8 | 2 | 220 | 0 |
| FloorPlank4 | -328.8 | 2 | 214 | 90 |
| FloorPlank8 | -320.8 | 2 | 244 | 0 |
| FloorPlank8 | -320.8 | 2 | 236 | 0 |
| FloorPlank8 | -320.8 | 2 | 228 | 0 |
| FloorPlank8 | -320.8 | 2 | 220 | 0 |
| FloorPlank4 | -320.8 | 2 | 214 | 90 |
| FloorPlank8 | -312.8 | 2 | 244 | 0 |
| FloorPlank8 | -312.8 | 2 | 236 | 0 |
| FloorPlank8 | -312.8 | 2 | 228 | 0 |
| FloorPlank8 | -312.8 | 2 | 220 | 0 |
| FloorPlank4 | -312.8 | 2 | 214 | 90 |
| FloorPlank8 | -304.8 | 2 | 244 | 0 |
| FloorPlank8 | -304.8 | 2 | 236 | 0 |
| FloorPlank8 | -304.8 | 2 | 228 | 0 |
| FloorPlank8 | -304.8 | 2 | 220 | 0 |
| FloorPlank4 | -304.8 | 2 | 214 | 90 |
| Threshold4 | -300.4 | 2 | 234 | 90 |
| Threshold4 | -300.4 | 2 | 230 | 90 |
| Threshold4 | -300.4 | 2 | 226 | 90 |

### Tavern (pivot -160, 2, 268) - Floor lifted 0.4 (top 0.6) to meet the porch deck; no threshold.

12 FloorPlank8, 8 FloorPlank4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| FloorPlank8 | -173 | 2.4 | 277 | 0 |
| FloorPlank8 | -173 | 2.4 | 269 | 0 |
| FloorPlank8 | -173 | 2.4 | 261 | 0 |
| FloorPlank4 | -173 | 2.4 | 255 | 90 |
| FloorPlank8 | -165 | 2.4 | 277 | 0 |
| FloorPlank8 | -165 | 2.4 | 269 | 0 |
| FloorPlank8 | -165 | 2.4 | 261 | 0 |
| FloorPlank4 | -165 | 2.4 | 255 | 90 |
| FloorPlank8 | -157 | 2.4 | 277 | 0 |
| FloorPlank8 | -157 | 2.4 | 269 | 0 |
| FloorPlank8 | -157 | 2.4 | 261 | 0 |
| FloorPlank4 | -157 | 2.4 | 255 | 90 |
| FloorPlank8 | -149 | 2.4 | 277 | 0 |
| FloorPlank8 | -149 | 2.4 | 269 | 0 |
| FloorPlank8 | -149 | 2.4 | 261 | 0 |
| FloorPlank4 | -149 | 2.4 | 255 | 90 |
| FloorPlank4 | -143 | 2.4 | 277 | 0 |
| FloorPlank4 | -143 | 2.4 | 269 | 0 |
| FloorPlank4 | -143 | 2.4 | 261 | 0 |
| FloorPlank4 | -143 | 2.38 | 257 | 0 |

### HallOfTheShield (pivot -84, 2, 188) - Hall planks + the gate keep passage.

9 FloorPlank8, 8 FloorPlank4, 3 Threshold4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| FloorPlank8 | -95 | 2 | 198 | 0 |
| FloorPlank8 | -95 | 2 | 190 | 0 |
| FloorPlank8 | -95 | 2 | 182 | 0 |
| FloorPlank4 | -95 | 2 | 176 | 90 |
| FloorPlank8 | -87 | 2 | 198 | 0 |
| FloorPlank8 | -87 | 2 | 190 | 0 |
| FloorPlank8 | -87 | 2 | 182 | 0 |
| FloorPlank4 | -87 | 2 | 176 | 90 |
| FloorPlank8 | -79 | 2 | 198 | 0 |
| FloorPlank8 | -79 | 2 | 190 | 0 |
| FloorPlank8 | -79 | 2 | 182 | 0 |
| FloorPlank4 | -79 | 2 | 176 | 90 |
| FloorPlank4 | -73 | 2 | 198 | 0 |
| FloorPlank4 | -73 | 2 | 190 | 0 |
| FloorPlank4 | -73 | 2 | 182 | 0 |
| FloorPlank4 | -73 | 1.98 | 178 | 0 |
| FloorPlank4 | -69.8 | 1.98 | 188 | 0 |
| Threshold4 | -67.4 | 2 | 192 | 90 |
| Threshold4 | -67.4 | 2 | 188 | 90 |
| Threshold4 | -67.4 | 2 | 184 | 90 |

### HallOfTheArcane (pivot -81.8, 2, 140)

8 FloorPlank8, 4 FloorPlank4, 2 Threshold4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| FloorPlank8 | -97.4 | 2 | 146 | 0 |
| FloorPlank8 | -97.4 | 2 | 138 | 0 |
| FloorPlank4 | -97.4 | 2 | 132 | 90 |
| FloorPlank8 | -89.4 | 2 | 146 | 0 |
| FloorPlank8 | -89.4 | 2 | 138 | 0 |
| FloorPlank4 | -89.4 | 2 | 132 | 90 |
| FloorPlank8 | -81.4 | 2 | 146 | 0 |
| FloorPlank8 | -81.4 | 2 | 138 | 0 |
| FloorPlank4 | -81.4 | 2 | 132 | 90 |
| FloorPlank8 | -73.4 | 2 | 146 | 0 |
| FloorPlank8 | -73.4 | 2 | 138 | 0 |
| FloorPlank4 | -73.4 | 2 | 132 | 90 |
| Threshold4 | -69 | 2 | 142 | 90 |
| Threshold4 | -69 | 2 | 138 | 90 |

### HallOfShadows (pivot -15.4, 2, 139)

6 FloorPlank8, 2 FloorPlank4, 2 Threshold4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| FloorPlank8 | -25.1 | 2 | 143 | 0 |
| FloorPlank8 | -25.1 | 2 | 135 | 0 |
| FloorPlank8 | -17.1 | 2 | 143 | 0 |
| FloorPlank8 | -17.1 | 2 | 135 | 0 |
| FloorPlank8 | -9.1 | 2 | 143 | 0 |
| FloorPlank8 | -9.1 | 2 | 135 | 0 |
| FloorPlank4 | -3.1 | 2 | 143 | 0 |
| FloorPlank4 | -3.1 | 2 | 135 | 0 |
| Threshold4 | -29.8 | 2 | 141 | -90 |
| Threshold4 | -29.8 | 2 | 137 | -90 |

### HallOfTheHunt (pivot -16.4, 2, 187)

12 FloorPlank8, 4 FloorPlank4, 3 Threshold4

| Piece | x | y | z | yaw |
|---|---|---|---|---|
| FloorPlank8 | -25.4 | 2 | 197 | 0 |
| FloorPlank8 | -25.4 | 2 | 189 | 0 |
| FloorPlank8 | -25.4 | 2 | 181 | 0 |
| FloorPlank4 | -25.4 | 2 | 175 | 90 |
| FloorPlank8 | -17.4 | 2 | 197 | 0 |
| FloorPlank8 | -17.4 | 2 | 189 | 0 |
| FloorPlank8 | -17.4 | 2 | 181 | 0 |
| FloorPlank4 | -17.4 | 2 | 175 | 90 |
| FloorPlank8 | -9.4 | 2 | 197 | 0 |
| FloorPlank8 | -9.4 | 2 | 189 | 0 |
| FloorPlank8 | -9.4 | 2 | 181 | 0 |
| FloorPlank4 | -9.4 | 2 | 175 | 90 |
| FloorPlank8 | -2.6 | 1.98 | 197 | 0 |
| FloorPlank8 | -2.6 | 1.98 | 189 | 0 |
| FloorPlank8 | -2.6 | 1.98 | 181 | 0 |
| FloorPlank4 | -2.6 | 1.98 | 175 | 90 |
| Threshold4 | -29.8 | 2 | 191 | -90 |
| Threshold4 | -29.8 | 2 | 187 | -90 |
| Threshold4 | -29.8 | 2 | 183 | -90 |

