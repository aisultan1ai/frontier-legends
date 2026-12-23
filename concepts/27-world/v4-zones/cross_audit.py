"""Plus and cross shapes seen from the air: path over water, path over path, and junctions with four arms.
A crossing reads as a cross when the lines meet at 65 degrees or more. A junction reads as a cross when two pairs of arms run nearly straight through it."""
import math
def crossings(z, limit=65):
    S = [];
    for c in z.chains:
        if c["surface"] == "cave": continue
        P = c["pts"]; S += [("way", c, a, b, i, len(P)) for i, (a, b) in enumerate(zip(P, P[1:]))]
    Wt = [("water", w, a, b, 0, 0) for w in z.water for a, b in zip(w["pts"], w["pts"][1:])]
    o = lambda u, v, w: (v[0] - u[0]) * (w[1] - u[1]) - (v[1] - u[1]) * (w[0] - u[0]); out = []
    def ang(a, b, p, q):
        d = abs(math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]) - math.atan2(q[1] - p[1], q[0] - p[0]))) % 180; return min(d, 180 - d)
    for i, (k, c, a, b, n, N) in enumerate(S):
        for (k2, e, p, q, n2, N2) in Wt + S[:i]:
            if c is e or max(a[0], b[0]) < min(p[0], q[0]) or max(p[0], q[0]) < min(a[0], b[0]) or max(a[1], b[1]) < min(p[1], q[1]) or max(p[1], q[1]) < min(a[1], b[1]): continue
            if o(a, b, p) * o(a, b, q) < 0 and o(p, q, a) * o(p, q, b) < 0:
                if k2 == "way" and (n < 4 or n > N - 5 or n2 < 4 or n2 > N2 - 5): continue
                out.append((round(ang(a, b, p, q)), f'{c["name"] or c["ids"][0] + ".."} / {e["name"] or e["ids"][0] + ".."}', (round(a[0]), round(a[1])), c["ids"][a[3]] + ">" + c["ids"][min(a[3] + 1, len(c["ids"]) - 1)]))
    return sorted(out, reverse=True)
def junctions(z, tol=28):
    """Arms are measured 30 studs out along the real curves, and nodes closer than 26 studs count as one junction."""
    arms = {}
    for c in z.chains:
        if c["surface"] == "cave": continue
        P = c["pts"]
        for k, i in enumerate(c["ids"]):
            idx = next(j for j, p in enumerate(P) if math.hypot(p[0] - z.nodes[i]["x"], p[1] - z.nodes[i]["z"]) < 1.5)
            for s in (1, -1):
                j = idx; L = 0
                while 0 <= j + s < len(P) and L < 30: L += math.hypot(P[j + s][0] - P[j][0], P[j + s][1] - P[j][1]); j += s
                if L > 8: arms.setdefault(i, []).append(math.degrees(math.atan2(P[j][1] - P[idx][1], P[j][0] - P[idx][0])) % 360)
    out = []
    for i, A in arms.items():
        if len(A) < 4: continue
        op = [(p, q) for k, p in enumerate(A) for q in A[:k] if abs(abs(p - q) - 180) < tol]
        for k, (p, q) in enumerate(op):
            for r, s in op[:k]:
                d = min(abs(p - r) % 180, 180 - abs(p - r) % 180)
                if len({p, q, r, s}) == 4 and d > 45: out.append((round(d), i, (z.nodes[i]["x"], z.nodes[i]["z"]), sorted(round(t) for t in A))); break
            else: continue
            break
    return sorted(out, reverse=True), {i: len(A) for i, A in arms.items() if len(A) >= 4}
if __name__ == "__main__":
    import sys; sys.dont_write_bytecode = True; import importlib
    z = importlib.import_module(sys.argv[1]).z
    print(sys.argv[1], "CROSSINGS >= 45"); [print("  ", q) for q in crossings(z) if q[0] >= 45]
    J, four = junctions(z); print(" CROSS JUNCTIONS"); [print("  ", q) for q in J]; print(" 4+ arms:", four)
