"""Tiny Zoo: one enclosure per launch zone, each in 3 decoration levels (Simple, Cosy, Decorated).
Every pen is 5x5 blocks (80x80 voxels) with its zone's fence, floor and climbing feature."""
import random
import lib
from lib import Vox, hexc, noise
import blocks as B
import pens as P
import kit
import zoo200

H = hexc
N = 16
S = 80            # pen size in voxels
TOP = 16
GAP = 24          # path between pens
GLASS = set()

def C(*hs):
    return [H(h) for h in hs]

def pick(cols, n):
    if n < 0.36:
        return cols[1 % len(cols)]
    if n > 0.66:
        return cols[2 % len(cols)]
    return cols[0]

# ---------------------------------------------------------------- floors & blocks

def floor_cell(w, x0, y0, cols, seed, edge_sides=(), base=None):
    """one 16x16 ground cell, top 4 layers patterned; full height on diorama edges"""
    base = base or H('#a8744a')
    for x in range(x0, x0 + N):
        for y in range(y0, y0 + N):
            c = pick(cols, noise(x, y, 0, 5, seed))
            if lib._h(x, y, 1, seed) > 0.93 and len(cols) > 3:
                c = cols[3]
            zlo = 0 if ((x == x0 and 'l' in edge_sides) or (x == x0 + N - 1 and 'r' in edge_sides) or
                        (y == y0 and 'f' in edge_sides) or (y == y0 + N - 1 and 'b' in edge_sides)) else 11
            for z in range(zlo, TOP):
                w.d[(x, y, z)] = c if z >= TOP - 3 else base

def cblock(w, x, y, z, cols, seed, top=None, soft=True, h=16):
    """a chunky climbable block (16 wide, h tall) in a colour set, optional top colour"""
    v = Vox()
    for xx in range(N):
        for yy in range(N):
            for zz in range(h):
                c = pick(cols, noise(x + xx, y + yy, z + zz, 4, seed))
                if top and zz >= h - 2 and (zz == h - 1 or noise(x + xx, y + yy, 9, 3, seed) > 0.5):
                    c = top
                v.d[(xx, yy, zz)] = c
    if soft:
        x1, y1 = N - 1, N - 1
        for zz in range(h):
            for p in ((0, 0), (0, y1), (x1, 0), (x1, y1)):
                v.d.pop((p[0], p[1], zz), None)
        for i in range(N):
            for p in ((i, 0), (i, y1), (0, i), (x1, i)):
                v.d.pop((p[0], p[1], h - 1), None)
    w.merge(v, x, y, z)

def climb(w, ox, oy, layout, cols, seed, top=None):
    """layout: list of (x, y, levels) in voxels inside the pen; blocks stack from the floor"""
    for i, item in enumerate(layout):
        x, y, n = item[:3]
        h = item[3] if len(item) > 3 else 16
        for k in range(n):
            cblock(w, ox + x, oy + y, TOP + k * 16, cols, seed + i * 7 + k, top=top if k == n - 1 else None, h=h if k == n - 1 else 16)

def water(w, x0, y0, x1, y1, depth=3, cols=None, seed=0):
    P.sunken_water(w, x0, y0, x1, y1, depth=depth, seed=seed)
    if cols:
        for (x, y, z), c in list(w.d.items()):
            if x0 <= x < x1 and y0 <= y < y1 and c in (B.C['water'], B.C['water_l']):
                w.d[(x, y, z)] = cols[0] if c == B.C['water'] else cols[1]
        B.WATER_COLS.update(cols)

# ---------------------------------------------------------------- fences

def gate_skip(side, t, gate='f'):
    return side == gate and 34 <= t <= 45

def fence_rails(w, x0, y0, post, rail, h=12, every=13, rails=(4, 9), thick=2, cap=None, gate='f', postw=2):
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=thick):
        if gate_skip(side, t, gate):
            continue
        tt = t % every
        if tt < postw or t >= S - 2 - postw:
            for z in range(TOP, TOP + h):
                w.d[(x, y, z)] = post
            if cap:
                w.d[(x, y, TOP + h)] = cap
        else:
            for r in rails:
                for z in (TOP + r, TOP + r + 1):
                    w.d[(x, y, z)] = rail

def fence_wall(w, x0, y0, cols, h=8, thick=3, cap=None, capn=0.5, gate='f', seed=1, brick=6, grout=None, posts=None, posth=12):
    r = random.Random(seed)
    tone = {}
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=thick):
        if gate_skip(side, t, gate):
            continue
        for z in range(TOP, TOP + h):
            row = (z - TOP) // 4
            u = t + (brick // 2 if row % 2 else 0)
            if grout and u % brick == 0:
                c = grout
            else:
                key = (side, u // brick, row)
                if key not in tone:
                    tone[key] = r.choice(cols)
                c = tone[key]
            w.d[(x, y, z)] = c
        if cap and noise(x, y, 0, 4, seed) > capn:
            w.d[(x, y, TOP + h)] = cap
    if posts:
        for px, py in corners(x0, y0, 4):
            w.box(px, py, TOP, px + 4, py + 4, TOP + posth, posts[0])
            w.box(px, py, TOP + posth, px + 4, py + 4, TOP + posth + 2, posts[1])

def corners(x0, y0, s):
    return [(x0 + 1, y0 + 1), (x0 + S - 1 - s, y0 + 1), (x0 + 1, y0 + S - 1 - s), (x0 + S - 1 - s, y0 + S - 1 - s),
            (x0 + 30, y0 + 1), (x0 + 46, y0 + 1)]

def fence_stakes(w, x0, y0, cols, hmin=9, hmax=13, thick=2, gap=0, gate='f', seed=2, tip=None, band=None):
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=thick):
        if gate_skip(side, t, gate):
            continue
        if gap and t % (2 + gap) >= 2:
            if band:
                for z in band[0]:
                    w.d[(x, y, z + TOP)] = band[1]
            continue
        k = t // 2
        h = hmin + int(lib._h(k, side == 'f', 0, seed) * (hmax - hmin + 1))
        c = cols[k % len(cols)]
        for z in range(TOP, TOP + h):
            w.d[(x, y, z)] = c
        if tip:
            w.d[(x, y, TOP + h)] = tip
        if band:
            for z in band[0]:
                w.d[(x, y, z + TOP)] = band[1]

def fence_hedge(w, x0, y0, cols, h=10, thick=4, gate='f', seed=3, dots=None, dotp=0.03):
    r = random.Random(seed)
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=thick):
        if gate_skip(side, t, gate):
            continue
        hh = h + int(noise(x, y, 0, 5, seed) * 3)
        for z in range(TOP, TOP + hh):
            c = pick(cols, noise(x, y, z, 3, seed))
            if dots and z == TOP + hh - 1 and r.random() < dotp:
                c = r.choice(dots)
            w.d[(x, y, z)] = c

def fence_glass(w, x0, y0, frame, glass, h=14, trim=None):
    GLASS.add(glass)
    B.WATER_COLS.add(glass)
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=1):
        corner = t < 2 or t >= S - 4
        for z in range(TOP, TOP + h):
            w.d[(x, y, z)] = frame if (corner or z < TOP + 3 or z >= TOP + h - 1) else glass
    if trim:
        for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=1):
            if t % 6 in (0, 1, 2) and lib._h(t, 3, 0, 4) > 0.4:
                w.d[(x, y, TOP + h)] = trim[t % len(trim)]

def fence_puffs(w, x0, y0, cols, post, cap):
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=4):
        if gate_skip(side, t):
            continue
        ph = (t % 10) - 5
        hh = 8 - abs(ph) // 2 + (1 if noise(x, y, 0, 3, 5) > 0.5 else 0)
        for z in range(TOP, TOP + hh):
            w.d[(x, y, z)] = cols[0] if z > TOP + 2 or noise(x, y, z, 3, 2) > 0.4 else cols[1]
    for px, py in corners(x0, y0, 3):
        w.box(px, py, TOP, px + 3, py + 3, TOP + 13, post)
        w.box(px - 1, py - 1, TOP + 13, px + 4, py + 4, TOP + 14, cap)
        w.set(px + 1, py + 1, TOP + 15, cap)

# ---------------------------------------------------------------- props

def blob(w, x, y, z, rx, ry, rz, cols, seed=0, under=True):
    for xx in range(x - rx, x + rx + 1):
        for yy in range(y - ry, y + ry + 1):
            for zz in range(z - rz, z + rz + 1):
                if not under and zz < TOP:
                    continue
                d = ((xx - x) / (rx + .5)) ** 2 + ((yy - y) / (ry + .5)) ** 2 + ((zz - z) / (rz + .5)) ** 2
                n = noise(xx, yy, zz, 3, seed)
                if d < 0.8 + 0.3 * n:
                    w.d[(xx, yy, zz)] = pick(cols, n)

def rock(w, x, y, s=4, cols=None, seed=1, z=None):
    blob(w, x, y, (z or TOP) + s // 2 - 1, s, s - 1, s // 2 + 1, cols or C('#b5b0a6', '#9a958c', '#cfcac0'), seed, under=False)

def flowers(w, x, y, n=6, cols=None, seed=1, r=5, z=TOP):
    rr = random.Random(seed)
    cols = cols or C('#ff9ec4', '#ffd84d', '#ffffff', '#8fb8ff')
    for i in range(n):
        fx, fy = x + rr.randint(-r, r), y + rr.randint(-r, r)
        w.set(fx, fy, z, H('#4e9a3d'))
        w.set(fx, fy, z + 1, rr.choice(cols))

def tuft(w, x, y, col, h=3, z=TOP):
    for dx, dy, hh in ((0, 0, h), (1, 0, h - 1), (-1, 1, h - 1), (0, -1, h - 2)):
        for zz in range(z, z + max(hh, 1)):
            w.set(x + dx, y + dy, zz, col)

def cactus(w, x, y, h=12, col=None, arms=0):
    # arms: voxels to lift both arms by, for a taller cactus
    col = col or H('#5fa850'); d = H('#4a8a3e')
    w.box(x, y, TOP, x + 3, y + 3, TOP + h, lambda a, b, c: d if (a + c) % 3 == 0 else col)
    a = TOP + arms
    w.box(x - 3, y + 1, a + 5, x, y + 2, a + 6, col); w.box(x - 3, y + 1, a + 6, x - 2, y + 2, a + 9, col)
    w.box(x + 3, y + 1, a + 7, x + 5, y + 2, a + 8, col); w.box(x + 4, y + 1, a + 8, x + 5, y + 2, a + 11, col)
    w.set(x + 1, y + 1, TOP + h, H('#ff9ec4'))

def palm(w, x, y, h=20, z=TOP):
    bark = H('#b8865a')
    for i in range(h):
        w.box(x + i // 8, y, z + i, x + 2 + i // 8, y + 2, z + i + 1, bark if i % 3 else H('#9a6a42'))
    tx = x + h // 8
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
        for k in range(1, 7):
            w.set(tx + dx * k, y + dy * k, z + h - (k * k) // 10, H('#4fa846') if k % 2 else H('#66b85a'))
    w.box(tx, y, z + h - 2, tx + 2, y + 2, z + h, H('#7a5a32'))

def bamboo(w, x, y, h=24, z=TOP):
    for i in range(h):
        w.box(x, y, z + i, x + 2, y + 2, z + i + 1, H('#a8d06a') if i % 6 else H('#7ab04a'))
    for k in (8, 14, 20):
        if k < h:
            w.set(x + 2, y, z + k, H('#6cc65a')); w.set(x + 3, y, z + k + 1, H('#6cc65a'))

def reeds(w, x, y, n=5, seed=1):
    rr = random.Random(seed)
    for i in range(n):
        rx, ry, h = x + rr.randint(-3, 3), y + rr.randint(-3, 3), rr.randint(5, 9)
        for z in range(TOP - 2, TOP + h):
            w.set(rx, ry, z, H('#6a9a4a'))
        w.set(rx, ry, TOP + h, H('#7a5232')); w.set(rx, ry, TOP + h + 1, H('#7a5232'))

def glowshroom(w, x, y, cap, s=2, z=TOP):
    for zz in range(z, z + s + 1):
        w.set(x, y, zz, H('#f0e8d8'))
    w.box(x - s + 1, y - s + 1, z + s + 1, x + s, y + s, z + s + 2, cap)
    w.set(x, y, z + s + 2, cap)

def crystal(w, x, y, cols, h=7, z=TOP):
    for i in range(h):
        r = 1 if i < h - 2 else 0
        w.box(x - r, y - r, z + i, x + r + 1, y + r + 1, z + i + 1, cols[i % 2])

def coral(w, x, y, col, h=8, seed=1, z=TOP):
    rr = random.Random(seed)
    w.box(x, y, z, x + 2, y + 2, z + h, col)
    for k in range(3):
        zz = z + 3 + k * 2
        dx, dy = rr.choice(((1, 0), (-1, 0), (0, 1), (0, -1)))
        for j in range(0, 4):  # from the stem outwards
            w.set(x + dx * (j + 1), y + dy * (j + 1), zz + j, col)

def shell(w, x, y, col):
    w.box(x, y, TOP, x + 3, y + 2, TOP + 1, col); w.set(x + 1, y, TOP + 1, col)

def bone(w, x, y, col=None):
    col = col or H('#fff4e4')
    w.box(x, y, TOP, x + 7, y + 1, TOP + 1, col)
    for xx in (x - 1, x + 7):
        w.box(xx, y - 1, TOP, xx + 1, y + 2, TOP + 2, col)

def logp(w, x, y, length=12, col=None, axis=0, z=TOP):
    col = col or H('#9a6542'); end = H('#e6c08a')
    for i in range(length):
        for a in range(4):
            for b in range(4):
                if (a, b) in ((0, 0), (0, 3), (3, 0), (3, 3)):
                    continue
                p = (x + i, y + a, z + b) if axis == 0 else (x + a, y + i, z + b)
                w.d[p] = end if i in (0, length - 1) else col

def big_stump(w, x, y, h=16, r=7):
    bark, dk, top, ring = H('#9a6542'), H('#7a4b31'), H('#e6c08a'), H('#c89a62')
    for xx in range(x - r, x + r):
        for yy in range(y - r, y + r):
            d = (xx - x + .5) ** 2 + (yy - y + .5) ** 2
            if d < r * r:
                for z in range(TOP, TOP + h):
                    w.d[(xx, yy, z)] = dk if (xx + yy + z // 3) % 5 == 0 else bark
                w.d[(xx, yy, TOP + h - 1)] = ring if int(d ** 0.5) % 3 == 0 else top
    for dx, dy in ((r, 0), (-r - 1, 0), (0, r), (0, -r - 1)):
        w.box(x + dx, y + dy, TOP, x + dx + 1, y + dy + 1, TOP + 3, dk)

def stump(w, x, y, h=5):
    blob(w, x, y, TOP + h // 2, 3, 3, h // 2, C('#9a6542', '#7a4b31', '#b5794a'), 3, under=False)
    w.box(x - 2, y - 2, TOP + h, x + 3, y + 3, TOP + h + 1, H('#e6c08a'))

def bowl(w, x, y, food):
    w.box(x, y, TOP, x + 5, y + 5, TOP + 2, H('#ef8a6a'))
    w.box(x + 1, y + 1, TOP + 1, x + 4, y + 4, TOP + 2, food)

def trough(w, x, y, length=10):
    w.box(x, y, TOP, x + length, y + 4, TOP + 3, H('#b5794a'))
    w.box(x + 1, y + 1, TOP + 2, x + length - 1, y + 3, TOP + 3, H('#5bbbe9'))
    B.WATER_COLS.add(H('#5bbbe9'))

def sign(w, x, y, board):
    w.box(x, y, TOP, x + 1, y + 1, TOP + 10, H('#8f5a35'))
    w.box(x - 4, y - 1, TOP + 7, x + 5, y, TOP + 12, board)

def lantern(w, x, y, glow):
    w.box(x, y, TOP, x + 1, y + 1, TOP + 12, H('#5a4a3a'))
    w.box(x - 1, y - 1, TOP + 12, x + 2, y + 2, TOP + 15, glow)

def nest(w, x, y, z, eggs):
    w.box(x - 3, y - 3, z, x + 4, y + 4, z + 2, lambda a, b, c: H('#c9a26a') if (a + b) % 2 else H('#a8844a'))
    w.box(x - 2, y - 2, z + 1, x + 3, y + 3, z + 2, None)
    for i, (dx, dy) in enumerate(((0, 0), (1, 1), (-1, 1))):
        w.set(x + dx, y + dy, z + 1, eggs); w.set(x + dx, y + dy, z + 2, eggs)

def cloud(w, x, y, z, s=5, col=None):
    blob(w, x, y, z, s, s - 1, s // 2 + 1, [col or H('#ffffff'), H('#eef4ff'), H('#ffffff')], 7)

def stars(w, x0, y0, z, n, seed):
    rr = random.Random(seed)
    for i in range(n):
        w.set(x0 + rr.randint(4, 75), y0 + rr.randint(4, 75), z, H('#fff27a'))

def animal(w, idx, zi, x, y, z=TOP, k=0):
    spec = dict(zoo200.ZONES[zi][1][idx][2]); spec['aquatic'] = False
    v = kit.make(spec)
    if k:
        v = lib.rot(v, k)
    w.merge(v, x, y, z)

# ---------------------------------------------------------------- zones
# Each zone: floor colours, fence(w,x,y), feature(w,x,y) (climbing layout), cosy(w,x,y), deco(w,x,y),
# and animals [(index, x, y, z_levels)] for simple / cosy / decorated.

def Z(**k):
    return k

GRASS = C('#7ccb5c', '#63b24a', '#98dc72', '#ffd84d')

ZONES = [
 Z(name='Garden Meadow', floor=GRASS,
   fence=lambda w, x, y: P.picket_fence(w, x, y, S),
   feature=lambda w, x, y: climb(w, x, y, [(4, 60, 1), (20, 60, 1), (36, 60, 2), (52, 60, 1)], C('#a8744a', '#8f6040', '#bf8c5e'), 11, top=H('#7ccb5c')),
   cosy=lambda w, x, y: (P.hutch(w, x + 54, y + 34), flowers(w, x + 20, y + 30, 8)),
   deco=lambda w, x, y: (flowers(w, x + 10, y + 44, 10, seed=3), flowers(w, x + 62, y + 44, 10, seed=4), P.carrot(w, x + 30, y + 22), P.carrot(w, x + 34, y + 26),
                         [rock(w, x + 8 + i * 9, y + 30 - i * 3, 2, C('#e0dcd2', '#cfcac0', '#f0ece4'), i) for i in range(3)], P.tree(w, x + 66, y + 66, seed=2, height=18, rad=9)),
   animals=[[(0, 30, 30, 0)], [(0, 28, 34, 0), (1, 38, 60, 2)], [(0, 28, 34, 0), (1, 38, 60, 2), (2, 16, 26, 0), (9, 6, 60, 1)]]),
 Z(name='Farm Paddock', floor=C('#c9a26a', '#a8744a', '#e0c27a', '#7a5236'),
   fence=lambda w, x, y: fence_rails(w, x, y, H('#9a6542'), H('#c08549'), h=12, rails=(4, 8)),
   feature=lambda w, x, y: climb(w, x, y, [(24, 44, 1), (40, 44, 1), (32, 44, 0), (32, 28, 1), (32, 44, 2)][:2] + [(32, 60, 1), (16, 60, 1), (48, 60, 1), (32, 60, 2)], C('#f1cf5c', '#dcb340', '#f8df85'), 21),
   cosy=lambda w, x, y: (trough(w, x + 8, y + 20), water(w, x + 56, y + 10, x + 74, y + 26, 2, C('#7a5236', '#8d6444'), 1)),
   deco=lambda w, x, y: (sign(w, x + 66, y + 50, H('#ef6b62')), bowl(w, x + 22, y + 10, H('#ffd84d')), [tuft(w, x + 6 + i * 7, y + 40 + (i % 2) * 6, H('#e8c060')) for i in range(4)],
                         flowers(w, x + 56, y + 40, 6, C('#ffffff', '#ffd84d'), 5)),
   animals=[[(0, 30, 16, 0)], [(0, 30, 16, 0), (2, 32, 60, 2)], [(0, 30, 16, 0), (2, 32, 60, 2), (3, 50, 30, 0), (1, 2, 50, 0)]]),
 Z(name='Lily Pond', floor=GRASS,
   fence=lambda w, x, y: P.stone_wall(w, x, y, S, gate='f'),
   feature=lambda w, x, y: (water(w, x + 6, y + 6, x + 74, y + 56, 3, seed=2),
                             climb(w, x, y, [(10, 14, 1, 6), (26, 22, 1, 10), (42, 30, 1, 14), (56, 40, 1)], C('#a7a59d', '#8e8c85', '#bdbbb3'), 31, top=H('#86b84e'))),
   cosy=lambda w, x, y: (P.lilypad(w, x + 20, y + 40, True), P.lilypad(w, x + 64, y + 14), P.lilypad(w, x + 40, y + 12, True)),
   deco=lambda w, x, y: (reeds(w, x + 70, y + 50, 6, 1), reeds(w, x + 8, y + 50, 5, 2), P.mushroom(w, x + 14, y + 66, True), flowers(w, x + 40, y + 66, 8, seed=6), P.lilypad(w, x + 30, y + 30), P.lilypad(w, x + 54, y + 22, True)),
   animals=[[(0, 22, 40, 0)], [(0, 22, 36, 0), (4, 56, 40, 1)], [(0, 22, 54, 0), (4, 56, 40, 1), (5, 40, 62, 0), (9, 10, 54, 0)]]),
 Z(name='Woodland Hollow', floor=C('#8a6a3a', '#a8744a', '#6f9e3e', '#e0703a'),
   fence=lambda w, x, y: fence_rails(w, x, y, H('#7a4b31'), H('#9a6542'), h=11, rails=(3, 7), thick=3, cap=H('#86b84e')),
   feature=lambda w, x, y: (big_stump(w, x + 14, y + 58, 16), big_stump(w, x + 64, y + 58, 22), logp(w, x + 18, y + 56, 44, z=TOP + 16), logp(w, x + 18, y + 56, 44, z=TOP + 19) if False else None),
   cosy=lambda w, x, y: (P.tree(w, x + 40, y + 68, seed=7, apples=False, height=20, rad=10), P.leaf_pile(w, x + 20, y + 22)),
   deco=lambda w, x, y: (P.mushroom(w, x + 60, y + 20, True), P.mushroom(w, x + 64, y + 26), rock(w, x + 8, y + 30, 3, C('#a7a59d', '#86b84e', '#8e8c85')), P.leaf_pile(w, x + 46, y + 14), logp(w, x + 30, y + 30, 10)),
   animals=[[(0, 30, 22, 0)], [(0, 30, 20, 0), (4, 34, 48, 0)], [(0, 24, 22, 0), (4, 34, 46, 0), (1, 54, 30, 0), (9, 42, 60, 0)]]),
 Z(name='Mountain Ledge', floor=C('#a7a59d', '#8e8c85', '#bdbbb3', '#f6f9fc'),
   fence=lambda w, x, y: fence_wall(w, x, y, C('#b5b0a6', '#9a958c', '#cfcac0', '#a7a59d'), h=9, cap=H('#f6f9fc'), seed=5),
   feature=lambda w, x, y: climb(w, x, y, [(8, 40, 1), (24, 50, 2), (40, 60, 3), (56, 60, 2), (56, 44, 1)], C('#a7a59d', '#8e8c85', '#bdbbb3'), 41, top=H('#f6f9fc')),
   cosy=lambda w, x, y: (P.pine(w, x + 14, y + 66), rock(w, x + 62, y + 20, 4)),
   deco=lambda w, x, y: (P.pine(w, x + 70, y + 30, seed=3), P.snowballs(w, x + 30, y + 16), flowers(w, x + 14, y + 20, 6, C('#ffffff', '#c8a0ff'), 3), rock(w, x + 40, y + 30, 3)),
   animals=[[(0, 40, 60, 3)], [(0, 40, 60, 3), (1, 24, 22, 0)], [(0, 40, 60, 3), (1, 24, 22, 0), (7, 8, 40, 1), (9, 56, 44, 1)]]),
 Z(name='Savanna Plain', floor=C('#e0c070', '#c9a24a', '#ecd48a', '#c8603a'),
   fence=lambda w, x, y: fence_stakes(w, x, y, C('#b5794a', '#9a6542', '#c9905a'), 9, 13, gap=1, band=((5,), H('#e8c060'))),
   feature=lambda w, x, y: climb(w, x, y, [(32, 44, 1, 10), (48, 44, 1, 10), (32, 60, 1, 10), (48, 60, 1, 10)], C('#c8603a', '#a84e2e', '#d87a4a'), 51),
   cosy=lambda w, x, y: (palm_acacia(w, x + 66, y + 38, base=0),),
   deco=lambda w, x, y: (water(w, x + 6, y + 8, x + 26, y + 22, 2, seed=3), [tuft(w, x + 8 + i * 8, y + 32 + (i % 2) * 5, H('#d8b050'), 4) for i in range(3)], rock(w, x + 66, y + 18, 3, C('#d87a4a', '#c8603a', '#e8a070'))),
   animals=[[(0, 18, 30, 0)], [(0, 18, 30, 0), (7, 36, 24, 0)], [(0, 14, 28, 0), (7, 36, 24, 0), (1, 56, 14, 0), (9, 38, 45, 0.625)]]),
 Z(name='Jungle Canopy', floor=C('#4f9f4a', '#3e8540', '#7a5236', '#66b85a'),
   fence=lambda w, x, y: fence_stakes(w, x, y, C('#a8d06a', '#8ab858', '#c0e080'), 11, 14, gap=1, band=((4, 9), H('#3e8540'))),
   feature=lambda w, x, y: treehouse(w, x + 40, y + 46),
   cosy=lambda w, x, y: (water(w, x + 4, y + 20, x + 76, y + 30, 2, seed=5), bamboo(w, x + 8, y + 66, 26)),
   deco=lambda w, x, y: (blob(w, x + 12, y + 44, TOP + 3, 5, 4, 3, C('#3e8540', '#4f9f4a', '#66b85a'), 2), blob(w, x + 68, y + 14, TOP + 3, 4, 4, 3, C('#3e8540', '#4f9f4a', '#66b85a'), 3),
                         flowers(w, x + 22, y + 12, 7, C('#ff5a8a', '#ffb03a', '#c060ff'), 9), palm(w, x + 70, y + 60)),
   animals=[[(0, 30, 52, 2)], [(0, 30, 52, 2), (2, 20, 36, 0)], [(0, 30, 52, 2), (2, 20, 30, 0), (6, 56, 34, 0), (9, 46, 10, 0)]]),
 Z(name='Desert Dunes', floor=C('#f2d58f', '#e3c072', '#f8e5b0', '#d8a860'),
   fence=lambda w, x, y: (fence_wall(w, x, y, C('#e8b878', '#d8a060', '#f0c890'), h=8, seed=8, grout=H('#c08850')), [cactus(w, px, py, 10) for px, py in corners(x, y, 3)[:4]]),
   feature=lambda w, x, y: climb(w, x, y, [(20, 52, 1, 8), (36, 52, 1, 8), (36, 60, 2, 8), (52, 60, 2, 8), (52, 60, 3, 8)][:0] + [(18, 56, 1, 8), (34, 56, 2, 8), (50, 56, 3, 8), (50, 40, 2, 8)], C('#e8a868', '#d88a50', '#f0c080'), 61),
   cosy=lambda w, x, y: (cactus(w, x + 12, y + 20, 14), rock(w, x + 64, y + 20, 3, C('#e8a868', '#d88a50', '#f0c080'))),
   deco=lambda w, x, y: (bone(w, x + 30, y + 20), cactus(w, x + 70, y + 36, 9), flowers(w, x + 40, y + 30, 4, C('#ff9ec4', '#ffd84d'), 2), bowl(w, x + 8, y + 40, H('#5bbbe9'))),
   animals=[[(0, 34, 22, 0)], [(0, 34, 22, 0), (8, 50, 56, 3 * 0.5)], [(0, 34, 22, 0), (8, 36, 56, 1.5), (4, 18, 36, 0), (9, 34, 56, 1)]]),
 Z(name='Bamboo Grove', floor=C('#86b84e', '#6f9e3e', '#c9c0a8', '#a8d06a'),
   fence=lambda w, x, y: fence_stakes(w, x, y, C('#a8d06a', '#7ab04a'), 12, 12, gap=1, band=((3, 8), H('#c08549'))),
   feature=lambda w, x, y: deck_terraces(w, x, y),
   cosy=lambda w, x, y: ([bamboo(w, x + 6 + i * 5, y + 68 - (i % 2) * 3, 22 + i * 2) for i in range(3)], water(w, x + 50, y + 8, x + 74, y + 26, 2, seed=8)),
   deco=lambda w, x, y: ([bamboo(w, x + 70, y + 40 + i * 6, 20 + i * 3) for i in range(3)], rock(w, x + 30, y + 16, 3), flowers(w, x + 20, y + 30, 6, C('#ffb0cf', '#ffffff'), 5), bowl(w, x + 10, y + 12, H('#a8d06a'))),
   animals=[[(3, 30, 26, 0)], [(3, 30, 26, 0), (9, 40, 50, 1)], [(3, 30, 26, 0), (9, 40, 50, 1), (8, 10, 20, 0), (4, 56, 30, 0)]]),
 Z(name='Outback Scrub', floor=C('#d87a4a', '#c8603a', '#e8a070', '#8a9a4a'),
   fence=lambda w, x, y: fence_wall(w, x, y, C('#c8603a', '#a84e2e', '#d87a4a'), h=8, seed=10),
   feature=lambda w, x, y: outcrop(w, x, y),
   cosy=lambda w, x, y: ([tuft(w, x + 10 + i * 12, y + 20 + (i % 2) * 8, H('#8a9a4a'), 4) for i in range(4)], stump(w, x + 64, y + 18, 4)),
   deco=lambda w, x, y: (P.tree(w, x + 12, y + 64, seed=11, apples=False, height=16, rad=7), logp(w, x + 44, y + 12, 14, H('#b8865a')), rock(w, x + 70, y + 36, 3, C('#d87a4a', '#c8603a', '#e8a070')), flowers(w, x + 30, y + 14, 5, C('#ffd84d', '#ff7a5a'), 4)),
   animals=[[(0, 20, 20, 0)], [(0, 20, 20, 0), (4, 40, 50, 2)], [(0, 20, 20, 0), (4, 40, 50, 2), (9, 56, 26, 0), (1, 6, 36, 0)]]),
 Z(name='Arctic Floe', floor=C('#f6f9fc', '#dde9f4', '#ffffff'),
   fence=lambda w, x, y: P.ice_fence(w, x, y, S, gate='f'),
   feature=lambda w, x, y: (water(w, x + 6, y + 6, x + 74, y + 48, 3, seed=11), climb(w, x, y, [(10, 12, 1, 6), (32, 22, 1, 10), (54, 14, 1, 8), (40, 50, 2), (56, 50, 1)], C('#e3f6fd', '#bfe6f7', '#ffffff'), 71, top=H('#ffffff'))),
   cosy=lambda w, x, y: (P.snowballs(w, x + 14, y + 60), P.pine(w, x + 70, y + 68)),
   deco=lambda w, x, y: (P.pine(w, x + 10, y + 70, seed=4), [rock(w, x + 24 + i * 5, y + 62, 2, C('#e3f6fd', '#bfe6f7', '#ffffff'), i) for i in range(2)], trough(w, x + 30, y + 64, 8)),
   animals=[[(2, 30, 26, 0.6)], [(2, 30, 26, 0.6), (1, 40, 50, 2)], [(2, 30, 26, 0.6), (1, 40, 50, 2), (0, 16, 58, 0), (9, 56, 48, 1)]]),
 Z(name='Seashore Cove', floor=C('#f2d58f', '#f8e5b0', '#e3c072', '#fbe9df'),
   fence=lambda w, x, y: fence_rails(w, x, y, H('#c8b8a0'), H('#e0d0b0'), h=12, rails=(5, 9), cap=H('#5a8ab0')),
   feature=lambda w, x, y: (water(w, x + 6, y + 6, x + 74, y + 30, 2, seed=12), climb(w, x, y, [(12, 46, 2, 16), (12, 46, 0), (28, 50, 1), (56, 40, 1, 12)], C('#9a958c', '#b5b0a6', '#7a756c'), 81, top=H('#86b84e'))),
   cosy=lambda w, x, y: ([shell(w, x + 30 + i * 9, y + 36 + (i % 2) * 4, [H('#ffb0cf'), H('#fbe9df'), H('#ffd0a0')][i % 3]) for i in range(4)], palm(w, x + 68, y + 64)),
   deco=lambda w, x, y: (water(w, x + 36, y + 56, x + 50, y + 68, 2, seed=13), P.lilypad(w, x + 42, y + 60), [shell(w, x + 16 + i * 11, y + 70, H('#ffb0cf')) for i in range(2)], sign(w, x + 64, y + 40, H('#5a8ab0'))),
   animals=[[(3, 30, 36, 0)], [(3, 30, 36, 0), (4, 12, 46, 2)], [(3, 18, 26, 0), (4, 12, 46, 2), (0, 56, 40, 0.75), (9, 36, 14, -0.1)]]),
 Z(name='Coral Reef', floor=C('#f2d58f', '#e3c072', '#f8e5b0'),
   fence=lambda w, x, y: fence_glass(w, x, y, H('#3f7aa8'), H('#bfe8ff'), h=20, trim=C('#ff7a8a', '#ffb03a', '#ff9ec4')),
   feature=lambda w, x, y: [water(w, x + 2, y + 2, x + 78, y + 78, 2, seed=21)] + [coral_tower(w, x + px, y + py, h, c) for px, py, h, c in ((16, 56, 14, H('#ff7a8a')), (36, 62, 22, H('#ffb03a')), (58, 54, 10, H('#c060ff')))],
   cosy=lambda w, x, y: ([coral(w, x + 12 + i * 14, y + 24 + (i % 2) * 8, [H('#ff7a8a'), H('#ffd84d'), H('#ff9ec4'), H('#60d0c0')][i % 4], 7, i) for i in range(4)],),
   deco=lambda w, x, y: ([shell(w, x + 20 + i * 12, y + 12, H('#ffb0cf')) for i in range(4)], rock(w, x + 66, y + 22, 3, C('#a7a59d', '#ff9ec4', '#8e8c85')), [P.lilypad(w, x + 30 + i * 10, y + 40) for i in range(0)], [tuft(w, x + 8 + i * 30, y + 40, H('#4f9f4a'), 6) for i in range(3)]),
   animals=[[(0, 30, 30, 0.6)], [(0, 30, 30, 0.6), (4, 50, 20, 0.3)], [(0, 30, 30, 0.6), (4, 50, 20, 0.3), (5, 10, 10, 0.5), (9, 22, 38, 0.2)]],
   water_fill=False),
 Z(name='Misty Swamp', floor=C('#6a6a3a', '#5a5a30', '#7a7a48', '#4f9f4a'),
   fence=lambda w, x, y: fence_hedge(w, x, y, C('#6b4a32', '#5a3e28', '#7a5a3a'), h=9, thick=3, seed=14),
   feature=lambda w, x, y: (water(w, x + 6, y + 6, x + 74, y + 74, 3, C('#6a8a5a', '#8aa878'), 14), boardwalk(w, x, y)),
   cosy=lambda w, x, y: (reeds(w, x + 40, y + 40, 7, 3), reeds(w, x + 66, y + 12, 5, 4)),
   deco=lambda w, x, y: (P.lilypad(w, x + 44, y + 22, True), P.lilypad(w, x + 30, y + 46), stump(w, x + 40, y + 60, 6), P.mushroom(w, x + 14, y + 40), reeds(w, x + 20, y + 30, 4, 5)),
   animals=[[(6, 52, 30, -0.2)], [(6, 52, 30, -0.2), (0, 10, 10, 0.25)], [(6, 52, 30, -0.2), (0, 10, 10, 0.25), (4, 60, 62, 0.25), (9, 28, 60, 0.25)]]),
 Z(name='Night House', floor=C('#3f5a4a', '#2f4a3a', '#4f6a5a', '#7ae0ff'),
   fence=lambda w, x, y: fence_hedge(w, x, y, C('#2f4a3a', '#24402e', '#3f5a4a'), h=11, seed=15, dots=C('#fff27a', '#7ae0ff'), dotp=0.06),
   feature=lambda w, x, y: hollow_tree(w, x + 40, y + 56),
   cosy=lambda w, x, y: ([glowshroom(w, x + 10 + i * 9, y + 20 + (i % 2) * 6, [H('#7ae0ff'), H('#c88aff'), H('#8affc0')][i % 3]) for i in range(4)],),
   deco=lambda w, x, y: (stars(w, x, y, TOP + 30, 18, 1), [glowshroom(w, x + 64, y + 12 + i * 7, H('#7ae0ff'), 1) for i in range(3)], logp(w, x + 10, y + 40, 12, H('#5a4a3a')), flowers(w, x + 66, y + 44, 6, C('#7ae0ff', '#fff27a'), 3)),
   animals=[[(1, 24, 26, 0)], [(1, 24, 26, 0), (8, 34, 50, 2.2)], [(1, 24, 26, 0), (8, 34, 50, 2.2), (4, 54, 30, 0), (9, 12, 54, 0)]],
   night=True),
 Z(name='Dino Valley', floor=C('#4a6a3a', '#3a5a2e', '#5a7a44', '#7a5236'),
   fence=lambda w, x, y: (fence_hedge(w, x, y, C('#4f9f4a', '#3e8540', '#66b85a'), h=12, seed=16), [bone_post(w, px, py) for px, py in corners(x, y, 3)[:4]]),
   feature=lambda w, x, y: (climb(w, x, y, [(10, 58, 1), (26, 58, 2), (42, 58, 2), (58, 58, 1)], C('#c8b8a0', '#a89880', '#e0d4c0'), 91, top=H('#7a7a48')), nest(w, x + 34, y + 66, TOP + 32, H('#bfe8d8'))),
   cosy=lambda w, x, y: ([fern(w, x + 10 + i * 20, y + 26 + (i % 2) * 10) for i in range(3)],),
   deco=lambda w, x, y: (bone(w, x + 40, y + 14), palm(w, x + 70, y + 30, 22), water(w, x + 6, y + 6, x + 22, y + 20, 2, seed=17), rock(w, x + 52, y + 40, 3), fern(w, x + 66, y + 12)),
   animals=[[(2, 30, 22, 0)], [(2, 30, 22, 0), (0, 52, 30, 0)], [(2, 30, 22, 0), (0, 52, 30, 0), (5, 26, 58, 2), (1, 10, 36, 0)]]),
 Z(name='Ice Age Tundra', floor=C('#dde9f4', '#c8d8e8', '#f6f9fc', '#8a9a7a'),
   fence=lambda w, x, y: fence_rails(w, x, y, H('#8aa0b0'), H('#b0c8d8'), h=12, rails=(4, 8), thick=3, cap=H('#ffffff')),
   feature=lambda w, x, y: climb(w, x, y, [(6, 58, 2), (22, 58, 2), (38, 58, 1), (54, 58, 1), (38, 42, 1, 8)], C('#bfe6f7', '#94cde9', '#e3f6fd'), 101, top=H('#ffffff')),
   cosy=lambda w, x, y: (P.pine(w, x + 70, y + 20), P.snowballs(w, x + 12, y + 24)),
   deco=lambda w, x, y: (tusk_arch(w, x + 40, y + 2), [rock(w, x + 28 + i * 8, y + 22, 2, C('#8a9a7a', '#a7a59d', '#dde9f4'), i) for i in range(3)], P.pine(w, x + 64, y + 40, seed=5)),
   animals=[[(1, 30, 26, 0)], [(1, 30, 26, 0), (0, 10, 58, 2)], [(1, 30, 26, 0), (0, 10, 58, 2), (4, 44, 20, 0), (9, 40, 42, 0.5)]]),
 Z(name='Fairy Glade', floor=C('#98dc72', '#7ccb5c', '#b8e890', '#ffb0cf'),
   fence=lambda w, x, y: fairy_fence(w, x, y),
   feature=lambda w, x, y: [toadstool(w, x + px, y + py, h, c) for px, py, h, c in ((16, 60, 14, H('#ef5b4f')), (38, 62, 24, H('#c88aff')), (60, 56, 18, H('#ff9ec4')))],
   cosy=lambda w, x, y: (flowers(w, x + 20, y + 24, 10, C('#ff9ec4', '#c88aff', '#fff27a', '#7ae0ff'), 7), glowshroom(w, x + 60, y + 24, H('#c88aff'))),
   deco=lambda w, x, y: (flowers(w, x + 46, y + 36, 10, C('#ffffff', '#ffb0cf'), 8), [glowshroom(w, x + 8 + i * 6, y + 44, H('#7ae0ff'), 1) for i in range(3)], stars(w, x, y, TOP + 26, 10, 3), rock(w, x + 68, y + 30, 2, C('#e0d0ff', '#c8b8f0', '#ffffff'))),
   animals=[[(0, 30, 26, 0)], [(0, 30, 26, 0), (9, 30, 56, 1.69)], [(0, 30, 26, 0), (9, 30, 56, 1.69), (2, 52, 34, 0), (5, 10, 30, 0)]]),
 Z(name='Volcano Rim', floor=C('#4a4048', '#3a3238', '#5a5058', '#ff7a3a'),
   fence=lambda w, x, y: fence_wall(w, x, y, C('#3a3238', '#2a2428', '#4a4048'), h=9, seed=19, cap=H('#ff7a3a'), capn=0.7),
   feature=lambda w, x, y: climb(w, x, y, [(8, 60, 1), (22, 60, 2, 12), (36, 60, 3, 8), (50, 60, 2), (62, 44, 1, 10)], C('#3a3238', '#2a2428', '#4a4048'), 111, top=H('#5a5058')),
   cosy=lambda w, x, y: (lava(w, x + 8, y + 10, x + 30, y + 24),),
   deco=lambda w, x, y: ([crystal(w, x + 50 + i * 7, y + 16 + (i % 2) * 5, C('#ff7a3a', '#ffb03a'), 6 + i) for i in range(3)], rock(w, x + 40, y + 34, 3, C('#3a3238', '#ff7a3a', '#2a2428')), lava(w, x + 60, y + 32, x + 74, y + 40)),
   animals=[[(0, 34, 26, 0)], [(0, 34, 26, 0), (9, 30, 56, 2.5)], [(0, 34, 26, 0), (9, 30, 56, 2.5), (4, 12, 32, 0), (7, 52, 34, 0)]]),
 Z(name='Sky Islands', floor=C('#a8e890', '#98dc72', '#c0f0a8', '#fff27a'),
   fence=lambda w, x, y: fence_puffs(w, x, y, C('#ffffff', '#eef4ff'), H('#ffd84d'), H('#ffe880')),
   feature=lambda w, x, y: [cloud(w, x + px, y + py, TOP + pz, s) for px, py, pz, s in ((18, 56, 8, 7), (40, 60, 20, 7), (62, 52, 32, 7))],
   cosy=lambda w, x, y: (stars(w, x, y, TOP, 16, 5), flowers(w, x + 20, y + 24, 8, C('#fff27a', '#ffffff', '#8fb8ff'), 9)),
   deco=lambda w, x, y: (cloud(w, x + 66, y + 20, TOP + 30, 4), cloud(w, x + 12, y + 30, TOP + 26, 3), crystal(w, x + 60, y + 34, C('#fff27a', '#ffd84d'), 8), flowers(w, x + 46, y + 30, 8, C('#c8b8f0', '#ffffff'), 11)),
   animals=[[(0, 30, 24, 0)], [(0, 30, 24, 0), (2, 40, 56, 1.8)], [(0, 30, 24, 0), (2, 40, 56, 1.8), (5, 60, 26, 0), (9, 40, 20, 1.2)]],
   floating=True),
]

# ---------------------------------------------------------------- zone-specific features

def palm_acacia(w, x, y, base=10):
    """flat-topped savanna tree; base = height of the ground it stands on"""
    bark = H('#8a5a38')
    for i in range(30 - base):
        w.box(x + (i * 20 // (30 - base) // 7), y, TOP + base + i, x + 2 + (i * 20 // (30 - base) // 7), y + 2, TOP + base + i + 1, bark)
    blob(w, x + 3, y + 1, TOP + 32, 11, 9, 2, C('#7a9a3a', '#6a8a2e', '#8aaa4a'), 4)

def treehouse(w, x, y):
    wood, dk = H('#b5794a'), H('#8f5a35')
    for px, py in ((x - 14, y - 6), (x + 12, y - 6), (x - 14, y + 18), (x + 12, y + 18)):
        w.box(px, py, TOP, px + 2, py + 2, TOP + 30, dk)
    w.box(x - 16, y - 8, TOP + 30, x + 16, y + 22, TOP + 32, lambda a, b, c: dk if a % 4 == 0 else wood)
    for k in range(30):  # vine ladder
        w.set(x - 18, y + 4, TOP + k, H('#3e8540'))
        if k % 4 == 0:
            w.box(x - 19, y + 3, TOP + k, x - 17, y + 6, TOP + k + 1, H('#66b85a'))
    blob(w, x, y + 12, TOP + 54, 14, 10, 6, C('#3e8540', '#4f9f4a', '#66b85a'), 9)
    for px in (x - 12, x + 10):
        w.box(px, y + 18, TOP + 32, px + 2, y + 20, TOP + 50, dk)

def deck_terraces(w, x, y):
    wood, dk = H('#c08549'), H('#8f5a35')
    for (x0, y0, x1, y1, h) in ((8, 46, 34, 74, 8), (44, 52, 74, 74, 16)):
        w.box(x + x0, y + y0, TOP, x + x1, y + y1, TOP + h - 1, dk)
        w.box(x + x0, y + y0, TOP + h - 1, x + x1, y + y1, TOP + h, lambda a, b, c: dk if a % 4 == 0 else wood)
    # little bridge between the decks
    w.box(x + 34, y + 58, TOP + 11, x + 44, y + 64, TOP + 12, wood)
    w.box(x + 34, y + 58, TOP + 12, x + 44, y + 59, TOP + 15, dk)
    w.box(x + 34, y + 63, TOP + 12, x + 44, y + 64, TOP + 15, dk)

def outcrop(w, x, y):
    cols = C('#c8603a', '#a84e2e', '#d87a4a')
    climb(w, x, y, [(24, 46, 2), (40, 46, 2), (24, 62, 1), (40, 62, 1), (56, 54, 1)], cols, 121)
    # tunnel through the bottom of the outcrop
    for xx in range(x + 24, x + 56):
        for yy in range(y + 50, y + 58):
            for z in range(TOP, TOP + 9):
                w.d.pop((xx, yy, z), None)

def coral_tower(w, x, y, h, col):
    d = (col[0] * 0.8, col[1] * 0.8, col[2] * 0.8, 1)
    for i in range(h):
        r = 3 if i < h - 6 else 2
        w.box(x - r, y - r, TOP + i, x + r, y + r, TOP + i + 1, col if (i // 3) % 2 else d)
    w.box(x - 5, y - 5, TOP + h, x + 5, y + 5, TOP + h + 1, col)

def boardwalk(w, x, y):
    wood, dk = H('#a8844a'), H('#7a5a32')
    path = [(x + 8 + i, y + 40) for i in range(0, 60)] + [(x + 66, y + 40 + i) for i in range(0, 30)] + [(x + 8 + i, y + 68) for i in range(0, 60)]
    for (px, py) in path:
        for a in range(-3, 4):
            p = (px, py + a) if py in (y + 40, y + 68) and px != x + 66 else (px + a, py)
            w.d[(p[0], p[1], TOP + 6)] = dk if (px + py) % 3 == 0 else wood
    for (px, py) in path[::10]:
        w.box(px, py, TOP - 3, px + 1, py + 1, TOP + 6, dk)
    climb(w, x, y, [(4, 4, 1, 8), (20, 4, 1, 8)], C('#7a7a48', '#6a6a3a', '#8a8a58'), 131, top=H('#4f9f4a'))

def hollow_tree(w, x, y):
    bark, dk = H('#5a4a3a'), H('#4a3a2e')
    for xx in range(x - 8, x + 8):
        for yy in range(y - 8, y + 8):
            d = (xx - x + .5) ** 2 + (yy - y + .5) ** 2
            if d < 64:
                for z in range(TOP, TOP + 40):
                    inner = d < 25
                    if inner and z < TOP + 34:
                        continue
                    w.d[(xx, yy, z)] = dk if (xx + z) % 4 == 0 else bark
    for z in range(TOP, TOP + 10):  # doorway
        for xx in range(x - 3, x + 3):
            w.d.pop((xx, y - 8, z), None); w.d.pop((xx, y - 7, z), None); w.d.pop((xx, y - 6, z), None)
    for (px, pz, side) in ((x - 8, 14, -1), (x + 7, 26, 1)):  # perches at two heights
        w.box(min(px, px + side * 8), y - 2, TOP + pz, max(px, px + side * 8) + 1, y + 2, TOP + pz + 2, H('#7a5a42'))
    blob(w, x, y, TOP + 46, 12, 11, 6, C('#2f4a3a', '#3f5a4a', '#24402e'), 15)
    for i in range(6):
        w.set(x - 10 + i * 4, y - 9, TOP + 44 + (i % 2), H('#fff27a'))

def bone_post(w, x, y):
    w.box(x, y, TOP, x + 3, y + 3, TOP + 13, H('#fff4e4'))
    w.box(x - 1, y - 1, TOP + 13, x + 4, y + 4, TOP + 15, H('#f0e4d0'))

def fern(w, x, y):
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1)):
        for k in range(1, 7):
            w.set(x + dx * k, y + dy * k, TOP + 1 + (6 - abs(k - 3)) // 2, H('#4f9f4a') if k % 2 else H('#3e8540'))
    w.box(x, y, TOP, x + 1, y + 1, TOP + 4, H('#3e8540'))

def tusk_arch(w, x, y):
    col = H('#fff4e4')
    for side in (-1, 1):
        for i in range(16):
            xx = x + side * (12 - (i * i) // 22)
            w.box(xx, y, TOP + 8 + i, xx + 2, y + 2, TOP + 9 + i, col)
        w.box(x + side * 12, y, TOP, x + side * 12 + 2, y + 2, TOP + 8, H('#8aa0b0'))

def fairy_fence(w, x0, y0):
    stem, cap, dot = H('#f6e7cf'), H('#ff9ec4'), H('#ffffff')
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=2):
        if gate_skip(side, t):
            continue
        for z in (TOP + 5,):
            w.d[(x, y, z)] = H('#c8e8a0')
        if t % 8 in (0, 1):
            for z in range(TOP, TOP + 8):
                w.d[(x, y, z)] = stem
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=1):
        if t % 8 == 0 and not gate_skip(side, t):
            for dx in range(-2, 4):
                for dy in range(-2, 4):
                    w.d[(x + dx, y + dy, TOP + 8)] = dot if (dx + dy) % 3 == 0 else cap
            w.box(x - 1, y - 1, TOP + 9, x + 3, y + 3, TOP + 10, cap)

def toadstool(w, x, y, h, cap):
    w.box(x - 2, y - 2, TOP, x + 2, y + 2, TOP + h, H('#f6e7cf'))
    for dx in range(-8, 8):
        for dy in range(-8, 8):
            if dx * dx + dy * dy < 60:
                w.set(x + dx, y + dy, TOP + h, cap)
                w.set(x + dx, y + dy, TOP + h + 1, H('#ffffff') if (dx * 3 + dy) % 7 == 0 else cap)
                if dx * dx + dy * dy < 30:
                    w.set(x + dx, y + dy, TOP + h + 2, cap)

def lava(w, x0, y0, x1, y1):
    for x in range(x0, x1):
        for y in range(y0, y1):
            w.d[(x, y, TOP - 1)] = H('#ff7a3a') if (x + y) % 5 else H('#ffd84d')

# ---------------------------------------------------------------- assemble a zone sheet

def build_zone(zi):
    z = ZONES[zi]
    w = Vox()
    labels = []
    for v in range(3):
        ox = v * (S + GAP)
        oy = 0
        # floor + path around
        for bx in range(-1, 6):
            for by in range(-1, 6):
                inside = 0 <= bx < 5 and 0 <= by < 5
                edges = ''.join(s for s, c in (('l', bx == -1), ('r', bx == 5), ('f', by == -1), ('b', by == 5)) if c)
                if v > 0 and bx == -1:
                    continue
                cols = z['floor'] if inside else C('#e0b070', '#c99060', '#f0c890')
                floor_cell(w, ox + bx * N, oy + by * N, cols, zi * 100 + v * 30 + bx * 7 + by, edge_sides=edges, base=H('#a8744a'))
        if v > 0:  # fill the path gap between pens
            for x in range(ox - GAP, ox - N):
                for y in range(-N, S + N):
                    for zz in range(0 if y in (-N, S + N - 1) else 11, TOP):
                        w.d[(x, y, zz)] = H('#e0b070') if zz >= TOP - 3 else H('#a8744a')
        z['feature'](w, ox, oy)
        if v >= 1:
            z['cosy'](w, ox, oy)
        if v == 2:
            z['deco'](w, ox, oy)
        z['fence'](w, ox, oy)
        for (idx, ax, ay, lev) in z['animals'][v]:
            animal(w, idx, zi, ox + ax, oy + ay, TOP + int(round(lev * 16)))
        if z.get('water_fill'):
            wc = H('#7cc8ef'); B.WATER_COLS.add(wc)
            for x in range(ox + 2, ox + S - 2):
                for y in range(oy + 2, oy + S - 2):
                    for zz in range(TOP + 26, TOP + 27):
                        if (x, y, zz) not in w.d:
                            w.d[(x, y, zz)] = wc
        labels.append(ox)
    return w
