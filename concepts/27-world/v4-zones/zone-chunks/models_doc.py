"""Writes CHUNK1-MODELS.md: every model both first chunks need, in the order the player sees it. Counts come from the generated data."""
import json, os, re, sys; sys.dont_write_bytecode = True
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, D); import props as P
C = {k: json.load(open(os.path.join(D, k, "pieces-count.json"))) for k in ("forest1", "iron1")}
for k in C:
    t = open(os.path.join(D, k, "05-map-data.lua")).read(); g = lambda n: re.search(n + r"=(\{.*\}),\n", t).group(1); C[k]["ThornWall"] = g("hedge").count("{") - 1; C[k]["ZoneChest"] = g("chests").count("Chest_"); C[k]["Campfire"] = C[k]["Cart"] = C[k]["Waystone"] = 1
    for a, b in (("herb_healing", "HerbVisual"), ("wood_oak", "OakA"), ("ore_iron", "OreIron"), ("ore_silver", "OreSilver")): C[k][b] = g("nodes").count(a)
C["forest1"].update(Portal_Forest=1, K_NPC_npc_hunter_kael=1); C["iron1"].update(Portal_Iron=1, K_NPC_npc_miner_greta=1)
KIT = [k for k in {**C["forest1"], **C["iron1"]} if re.match(r"(Oak[SML]|Birch|Fir|Boulder)", k)]; known = set(P.MODELS) | set(KIT) | {k for k in {**C["forest1"], **C["iron1"]} if k.endswith("_Far") and k != "GiantElder_Far"}
lost = [k for k in {**C["forest1"], **C["iron1"]} if k not in known]; assert not lost, lost; idle = [k for k in P.MODELS if not any(C[z].get(n) for z in C for n in (k, k + "_Far"))]; assert not idle, idle
new = [m for m in P.MODELS.values() if m[4] == P.N]; o = [f"""# Chunk 1 of both zones: one model list

For G, from session K, 2026-12-23. **Sorted by what the player sees first.** It covers Forest chunk 1 (portal, Kael's Camp, Sunlit Glades) and Iron Hills chunk 1 (portal, Greta's Camp, the river). Counts come from the build data, so the list and the scripts match.

- **{len(new)} new models**, {sum(m[3] for m in new):,} triangles in all if each uses its full limit. All Blender, no credits.
- Front faces local -Z, pivot at ground centre, no photo textures. The name in the table is the name the script looks for in `ServerStorage.Assets.Environment`.
- **Shapes:** no crosses or X shapes, also from above: poles don't cross at the top, wheel spokes are uneven, braces run one way.
- The scripts already work without these models: each missing one becomes a marker, and running `pieces.lua` again puts it in.

**If time is short,** do group 1 and the two camps first. They decide the first minute in both zones.
"""]
f = lambda k, n: C[k].get(n, 0)
for i, g in enumerate(P.GROUPS):
    o.append(f"\n## {i+1}. {g}\n\n| Model | Size (studs) | Max triangles | Forest | Iron Hills | State | Notes |\n|---|---|---|---|---|---|---|")
    for k, m in P.MODELS.items():
        if m[0] == i: o.append(f"| `{k}` | {m[2]} | {m[3] and format(m[3], ',') or 'as it is'} | {f('forest1', k) or ''} | {f('iron1', k) or ''} | {m[4]} | {m[5]} |")
    if i == 2: o.append("| Oak, Birch, Fir (S, M, L), Boulder A-D | in the kit | in the kit | %d | %d | in G's nature kit | Iron Hills needs a cooler colour set |" % tuple(sum(C[k].get(n, 0) for n in KIT if not n.endswith("_Far")) for k in ("forest1", "iron1"))); o.append("| Simple copies: the same names with `_Far` | same outline | 320 | %d | %d | new | trees more than 45 studs from any path, and the belt behind the hedges |" % tuple(sum(v for n, v in C[k].items() if n.endswith("_Far") and n != "GiantElder_Far") for k in ("forest1", "iron1")))
open(os.path.join(D, "CHUNK1-MODELS.md"), "w").write("\n".join(o) + "\n"); print("new models", len(new), "triangles", sum(m[3] for m in new))
