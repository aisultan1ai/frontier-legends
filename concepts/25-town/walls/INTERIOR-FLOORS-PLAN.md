# Interior floors: H's layout plan (Greenhaven v62 survey)
Floor tiles: pivot = centre at ground level, top 0.2, one collision box each. The ground is y 2, so the tile top is at 2.2.
Indoor NPCs and tagged items stand at y 2.0. After the floors go in, lift them by 0.2 (attribute `H_FloorLift`). Waystone and outdoor items are untouched.

| Building | Inner rect (x, z) | Door (threshold) | Tile | Notes |
|---|---|---|---|---|
| Forge main | x -180.8..-161.2, z 331.4..342.8 | yard side open along z 330.8 (between the posts); into the wing at x -160.6, z 330.7..335.3 | StoneFlag8 | Hearth (-178.6, 338) 4.7×7.6; Anvil (-170.6, 330); Borin (-176, 326) is in the open yard (no floor) |
| Forge wing | x -158.1..-146, z 331..341 | gap at z 330.5, x -157..-153 | FloorPlank8 | |
| Adventurers' Guild | x -340.4..-301.6, z 211.6..248.4 (minus the Tower x ≤ -338, z ≤ 216) | east, x -300.8, z 224..236 | FloorPlank8 + StoneFlag8 runner at the door | RegistrarDesk (-303.2, 221.9); Rhea (-306.5, 219) |
| Tavern | x -176.8..-141.2, z 253.2..280.8 | north, z 252.6, x -163.5..-154.5 | FloorPlank8 | BarCounter (-159, 277); Tom (-175, 277.5); the porch deck is already 2.6 |
| General Store | already has Floor collision top 2.35 (x -180.4..-155.6, z 196.8..210.4) | open south front | check visually first | Lina feet 2.35; Ledger |
| Hall of the Shield | x -98.6..-71.4, z 174.4..201.6 + vestibule x -75.3..-67.7, z 182.8..193.2 | east, x -67.7, z 183.6..192.4 | StoneFlag8 | Bastian (-94.5, 188); Sword rack (-88, 175.4) |
| Hall of the Arcane | x -100.4..-70, z 129.4..150.6 | east, x -69.3, z 136.2..143.8 | StoneFlag8 | Orrin (-91.6, 140); Staff rack (-83, 130.7) |
| Hall of Shadows | x -28.8..-0.8, z 129.9..148.1 | west, x -29.5, z 135.6..142.4 | FloorPlank8 | Nyx (-4.5, 139); Daggers rack (-10, 131.4) |
| Hall of the Hunt | x -28.8..0.2, z 173.4..200.6 | west, x -29.5, z 182.6..191.4 | FloorPlank8 | Ilsa (-5, 190.5); Bow rack (-14, 199.3); Target and Barrel props |
