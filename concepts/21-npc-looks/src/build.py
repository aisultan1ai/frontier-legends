import sys, time, os
from paint import run, to_luau
import designs
OUT = sys.argv[1]; OPS = sys.argv[2]
only = sys.argv[3:] 
os.makedirs(OUT, exist_ok=True); os.makedirs(OPS, exist_ok=True)
def parse(s):
    ops = []
    for part in s.split(';'):
        f = part.split(',')
        ops.append(tuple([f[0]] + [float(v) if ('.' in v) else int(v) for v in f[1:]]))
    return ops
for nid, fn in designs.NPCS:
    if only and nid not in only: continue
    t = time.time()
    s, p = fn()
    for kind, d in (('shirt', s), ('pants', p)):
        enc = to_luau(d.ops)
        open(f'{OPS}/{nid}_{kind}.txt', 'w').write(enc)
        run(parse(enc)).save(f'{OUT}/{nid}_{kind}.png')
    print(nid, len(s.ops), len(p.ops), round(time.time() - t, 1), 's')
