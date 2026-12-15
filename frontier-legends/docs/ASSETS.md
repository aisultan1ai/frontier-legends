# 3D assets (models phase)

All are Roblox Model assets owned by the place creator. They are made with Higgsfield (GPT Image 2.6 for a clean reference, then Hyper3D Rodin Gen-2.5 Fast, 10K tris, PBR), uploaded via Open Cloud, and normalized into `ServerStorage.Assets` (see `docs/CONTRACTS.md` → Models phase).
The source GLBs are in `../models/`. Reference PNGs are in `../concepts/15-3d/refs/`.

| Asset in place | Roblox asset id | Source GLB |
|---|---|---|
| Weapons/Sword_0 | 105136797501311 | sword-starter.glb |
| Weapons/Sword_1 | 126568162523775 | sword-iron.glb |
| Weapons/Sword_2 | 91815464696340 | sword-royal.glb (pilot) |
| Weapons/Daggers_0 | 100538861135649 | dagger-starter.glb |
| Weapons/Daggers_1 | 113155281139258 | dagger-iron.glb |
| Weapons/Daggers_2 | 80352050128942 | dagger-royal.glb |
| Weapons/Bow_0 | 128886867275401 | bow-starter.glb |
| Weapons/Bow_1 | 73435562285055 | bow-iron.glb |
| Weapons/Bow_2 | 126463115220589 | bow-royal.glb |
| Weapons/Staff_0 | 136846008039302 | staff-starter.glb |
| Weapons/Staff_1 | 134022722978345 | staff-iron.glb |
| Weapons/Staff_2 | 123425848079778 | staff-royal.glb |
| Weapons/Shield_0 | 124502113233430 | shield-starter.glb |
| Weapons/Shield_1 | 102897657911853 | shield-iron.glb |
| Weapons/Shield_2 | 140564533197240 | shield-royal.glb |
| Monsters/forest_slime | 98216478614552 | slime.glb |
| Monsters/wild_wolf | 97964372283250 | wolf.glb (pilot) |
| Monsters/wild_wolf_veteran | 83455729189520 | wolf-veteran.glb |
| Monsters/thornback_boar | 123583074592878 | boar.glb |
| Monsters/thornback_boar_veteran | 135459209398610 | boar-veteran.glb |
| Monsters/cave_spider | 77784173114755 | spider.glb |
| Monsters/cave_spider_veteran | 70698992048496 | spider-veteran.glb |
| Monsters/meadow_rabbit | 138801382308242 | rabbit.glb |

To re-insert one: `insert_asset` by id. It arrives as a package, so delete its PackageLink. Then apply the conventions in CONTRACTS (pivot, orientation, size).
