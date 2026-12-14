"""Tiny Zoo themed enclosures, laid out as a little zoo corner (2x2 pens around a cobble path)."""
import random, math
import lib
from lib import Vox, hexc, noise, rot
import blocks as B
import animals as A

N = 16
H = hexc
PEN = 5           # pen footprint in blocks
PATH = 2          # path width in blocks
BORDER = 1
TOP = 16          # ground top z

def ground(world, bx, by, kind, seed, edge):
    """place one ground block at block coords; only top layers unless it's on the diorama edge"""
    Vox.zmin = -999 if edge else 12
    gen = {
        'grass': lambda: B.grass(seed),
        'flowers': lambda: B.grass(seed, flowers=2),
        'dirt': lambda: B.dirt(seed),
        'cobble': lambda: B.cobble(seed),
        'mud': lambda: B.mud(seed),
        'snow': lambda: B.snow(seed),
        'rock': lambda: B.mossy_rock(seed),
        'sand': lambda: B.sand(seed),
        'planks': lambda: B.planks(seed),
    }[kind]
    v = gen()
    Vox.zmin = -999
    world.merge(v, bx * N, by * N, 0)

def sunken_water(world, x0, y0, x1, y1, depth=4, seed=0):
    """carve a pond into the ground top (voxel coords) and fill with water"""
    r = random.Random(seed)
    for x in range(x0, x1):
        for y in range(y0, y1):
            for z in range(TOP - depth, TOP + 2):
                world.d.pop((x, y, z), None)
            for z in range(TOP - depth - 2, TOP - depth):
                world.d[(x, y, z)] = B.C['sand_d']
            for z in range(TOP - depth, TOP - 1):
                c = B.C['water_l'] if z == TOP - 2 and ((x + 2 * y) % 9 == 0 or (3 * x + y) % 13 == 0) else B.C['water']
                world.d[(x, y, z)] = c
    B.WATER_COLS.update({B.C['water'], B.C['water_l'], B.C['water_d']})

def perimeter(x0, y0, size, inset=0, thick=1):
    """yield (x, y, side, t) along the inside edge of a square pen; t = position along side"""
    a, b = x0 + inset, x0 + size - inset
    c, d = y0 + inset, y0 + size - inset
    for x in range(a, b):
        for y in range(c, d):
            on = x < a + thick or x >= b - thick or y < c + thick or y >= d - thick
            if on:
                side = 'f' if y < c + thick else ('b' if y >= d - thick else ('l' if x < a + thick else 'r'))
                t = x - a if side in 'fb' else y - c
                yield x, y, side, t

# ---------------- fences ----------------

def picket_fence(w, x0, y0, size, gate=True):
    white, white_d, rail, post_cap = H('#fffaf0'), H('#ece3d3'), H('#f2ead9'), H('#ff9fb3')
    mid = size // 2
    for x, y, side, t in perimeter(x0, y0, size, inset=1, thick=1):
        if gate and side == 'f' and abs(t - (mid - 1)) <= 5:
            continue
        post = t % 13 == 0 or t >= size - 3
        if post:
            for z in range(TOP, TOP + 13):
                w.d[(x, y, z)] = white_d if z == TOP else white
            w.d[(x, y, TOP + 13)] = post_cap
            continue
        # rails
        for z in (TOP + 3, TOP + 8):
            w.d[(x, y, z)] = rail
        # pickets: 2 on, 1 off, with a stepped point
        if t % 3 != 2:
            h = 10 + (1 if t % 3 == 0 else 0)
            for z in range(TOP, TOP + h):
                w.d[(x, y, z)] = white_d if z == TOP else white
    # gate posts with a little arch of flowers
    if gate:
        gx = x0 + mid - 1
        for gxx in (gx - 6, gx + 6):
            for z in range(TOP, TOP + 20):
                w.d[(gxx, y0 + 1, z)] = white
                w.d[(gxx, y0 + 2, z)] = white
        for xx in range(gx - 6, gx + 7):
            dz = 20 + (2 if abs(xx - gx) < 4 else (1 if abs(xx - gx) < 6 else 0))
            for z in range(TOP + 19, TOP + dz + 1):
                w.d[(xx, y0 + 1, z)] = white
                w.d[(xx, y0 + 2, z)] = white
            if xx % 2 == 0:
                w.d[(xx, y0 + 0, TOP + dz)] = [H('#ff9fb3'), H('#ffd84d'), H('#ffffff'), H('#8fb8ff')][(xx // 2) % 4]
                w.d[(xx, y0 + 3, TOP + dz - 1)] = H('#6cc65a')

def hedge_fence(w, x0, y0, size, seed=3):
    r = random.Random(seed)
    mid = size // 2
    wood, wood_d = H('#b5794a'), H('#8f5a35')
    for x, y, side, t in perimeter(x0, y0, size, inset=1, thick=4):
        if side == 'f' and abs(t - (mid - 1)) <= 6:
            continue
        h = 9 + int(noise(x, y, 0, 5, seed) * 3)
        for z in range(TOP, TOP + h):
            n = noise(x, y, z, 3, seed)
            c = B.C['leaf_d'] if n < 0.38 else (B.C['leaf_l'] if n > 0.68 else B.C['leaf'])
            if z == TOP + h - 1 and r.random() < 0.04:
                c = B.C['blossom']
            w.d[(x, y, z)] = c
        if r.random() < 0.012:
            w.d[(x, y, TOP + h)] = B.C['berry']
    # wooden gate arch with two little doors
    gx = x0 + mid - 1
    for gxx in (gx - 7, gx + 6):
        for z in range(TOP, TOP + 22):
            for yy in range(y0 + 1, y0 + 5):
                w.d[(gxx, yy, z)] = wood_d if z % 6 == 0 else wood
            w.d[(gxx + (1 if gxx < gx else -1), y0 + 2, z)] = wood
    for xx in range(gx - 7, gx + 7):
        for yy in range(y0 + 1, y0 + 5):
            for z in (TOP + 22, TOP + 23):
                w.d[(xx, yy, z)] = wood
        w.d[(xx, y0 + 0, TOP + 24)] = B.C['leaf'] if xx % 3 else B.C['blossom']
    for xx in range(gx - 5, gx + 5):
        if xx == gx - 1 or xx == gx:
            continue
        for z in range(TOP, TOP + 9):
            if xx % 2 == 0 or z in (TOP + 2, TOP + 7):
                w.d[(xx, y0 + 2, z)] = H('#d99d5f')

def stone_wall(w, x0, y0, size, seed=5, gate='b'):
    r = random.Random(seed)
    mid = size // 2
    tone = {}
    for x, y, side, t in perimeter(x0, y0, size, inset=1, thick=3):
        if side == gate and abs(t - (mid - 1)) <= 5:
            continue
        for z in range(TOP, TOP + 8):
            row = (z - TOP) // 4
            u = t + (3 if row % 2 else 0)
            if u % 6 == 0 or (z - TOP) % 4 == 3 and False:
                c = B.C['grout']
            else:
                key = (side, u // 6, row)
                if key not in tone:
                    tone[key] = r.choice([B.C['stone'], B.C['stone_l'], B.C['stone_d'], B.C['rock_l']])
                c = tone[key]
            if z == TOP + 7 and noise(x, y, 0, 4, seed) > 0.5:
                c = B.C['moss']
            w.d[(x, y, z)] = c
    # chunky posts with flowerpots
    pot, pot_l, soil = H('#e07a4c'), H('#ee9363'), H('#6b4a2e')
    posts = [(x0 + 1, y0 + 1), (x0 + size - 5, y0 + 1), (x0 + 1, y0 + size - 5), (x0 + size - 5, y0 + size - 5),
             (x0 + mid - 10, y0 + size - 5), (x0 + mid + 6, y0 + size - 5)]
    for (px, py) in posts:
        for x in range(px, px + 4):
            for y in range(py, py + 4):
                for z in range(TOP, TOP + 11):
                    w.d[(x, y, z)] = B.C['stone_d'] if z in (TOP, TOP + 10) else B.C['stone']
                for z in (TOP + 11, TOP + 12, TOP + 13):
                    w.d[(x, y, z)] = pot_l if z == TOP + 13 else pot
                w.d[(x, y, TOP + 14)] = soil if (x in (px, px + 3) or y in (py, py + 3)) else B.C['stem']
        w.d[(px + 1, py + 1, TOP + 15)] = B.C['leaf']; w.d[(px + 2, py + 2, TOP + 15)] = B.C['leaf']
        w.d[(px + 1, py + 2, TOP + 16)] = H('#ffb0cf'); w.d[(px + 2, py + 1, TOP + 16)] = H('#ffd84d')

def ice_fence(w, x0, y0, size, seed=9, gate='b'):
    mid = size // 2
    ice, ice_l, ice_d = H('#bfe6f7'), H('#e3f6fd'), H('#94cde9')
    for x, y, side, t in perimeter(x0, y0, size, inset=1, thick=4):
        if side == gate and abs(t - (mid - 1)) <= 5:
            continue
        pillar = (t // 4) % 4 == 0
        h = 13 if pillar else 8
        for z in range(TOP, TOP + h):
            u = t % 4
            c = ice_l if (u == 0 or (z - TOP) % 8 == 0) else (ice_d if u == 3 else ice)
            w.d[(x, y, z)] = c
        # snow cap with drips
        cap = 1 + (1 if noise(x, y, 0, 3, seed) > 0.5 else 0)
        for z in range(TOP + h, TOP + h + cap):
            w.d[(x, y, z)] = B.C['snow']
        if noise(x, y, 1, 2, seed) > 0.62:
            w.d[(x, y, TOP + h - 1)] = B.C['snow']

# ---------------- props ----------------

def hutch(w, x, y):
    wood, wood_d, roof, roof_d, door = H('#e6b077'), H('#c08549'), H('#ef6b62'), H('#d35650'), H('#5a3a28')
    for xx in range(x, x + 20):
        for yy in range(y, y + 14):
            for z in range(TOP, TOP + 12):
                w.d[(xx, yy, z)] = wood_d if (xx - x) % 4 == 0 else wood
    # arched door on front
    for xx in range(x + 7, x + 13):
        for z in range(TOP, TOP + 8):
            if not (z == TOP + 7 and xx in (x + 7, x + 12)):
                w.d.pop((xx, y, z), None); w.d[(xx, y + 1, z)] = door
    # round window
    w.d[(x + 3, y - 0, TOP + 7)] = H('#bfe6f7'); w.d[(x + 16, y, TOP + 7)] = H('#bfe6f7')
    # stepped roof
    for i in range(8):
        for xx in range(x - 1, x + 21):
            for yy in range(y - 1 + i, y + 15 - i):
                c = roof_d if i % 2 else roof
                w.d[(xx, yy, TOP + 12 + i)] = c
    # chimney flower
    w.d[(x + 10, y + 7, TOP + 20)] = H('#ffd84d')

def carrot(w, x, y):
    for z in range(TOP, TOP + 2):
        w.d[(x, y, z)] = H('#ff9a3c')
    w.d[(x, y, TOP + 2)] = H('#6cc65a'); w.d[(x + 1, y, TOP + 3)] = H('#6cc65a'); w.d[(x - 1, y, TOP + 3)] = H('#4fa846')

def tree(w, x, y, seed=1, apples=True, height=22, rad=12):
    r = random.Random(seed)
    bark, bark_d = H('#9a6542'), H('#7a4b31')
    for xx in range(x - 2, x + 2):
        for yy in range(y - 2, y + 2):
            for z in range(TOP, TOP + height):
                w.d[(xx, yy, z)] = bark_d if (xx + z) % 4 == 0 else bark
    cz = TOP + height + 4
    for xx in range(x - rad, x + rad):
        for yy in range(y - rad, y + rad):
            for z in range(cz - 8, cz + 9):
                d = ((xx - x + 0.5) / rad) ** 2 + ((yy - y + 0.5) / rad) ** 2 + ((z - cz) / 8.5) ** 2
                n = noise(xx, yy, z, 4, seed)
                if d < 0.85 + 0.35 * n:
                    c = B.C['leaf_d'] if n < 0.35 else (B.C['leaf_l'] if n > 0.65 else B.C['leaf'])
                    w.d[(xx, yy, z)] = c
    if apples:
        pts = [p for p in w.d if abs(p[0] - x) <= rad and abs(p[1] - y) <= rad and p[2] >= cz - 8 and w.d[p] in (B.C['leaf'], B.C['leaf_l'], B.C['leaf_d'])]
        for p in r.sample(pts, 14):
            # only outward-facing ones
            w.d[p] = B.C['berry']

def pine(w, x, y, seed=2):
    bark = H('#7a4b31'); g, gd = H('#3f8a5a'), H('#2f7048')
    for z in range(TOP, TOP + 6):
        for xx in (x - 1, x):
            for yy in (y - 1, y):
                w.d[(xx, yy, z)] = bark
    tiers = [(TOP + 6, 11), (TOP + 13, 8), (TOP + 19, 5), (TOP + 24, 2)]
    for z0, rad in tiers:
        for k in range(7):
            rr = rad - k * rad / 7.0
            for xx in range(x - rad, x + rad):
                for yy in range(y - rad, y + rad):
                    if abs(xx - x + 0.5) + abs(yy - y + 0.5) <= rr * 1.25 and max(abs(xx - x + 0.5), abs(yy - y + 0.5)) <= rr:
                        top = k >= 5 or abs(xx - x + 0.5) + abs(yy - y + 0.5) > rr * 1.25 - 1.5
                        w.d[(xx, yy, z0 + k)] = B.C['snow'] if (top and k % 2 == 0) else (gd if (xx + yy + k) % 3 == 0 else g)

def lilypad(w, x, y, flower=False):
    for dx in range(-1, 2):
        for dy in range(-1, 2):
            if (dx, dy) != (1, 1):
                w.d[(x + dx, y + dy, TOP - 1)] = H('#5fb84f')
    if flower:
        w.d[(x, y, TOP)] = H('#ffb0cf'); w.d[(x, y, TOP + 1)] = H('#ffd84d')

def mushroom(w, x, y, big=False):
    cap, dot, stem = H('#ef5b4f'), H('#fff4e4'), H('#f6e7cf')
    s = 3 if big else 2
    for z in range(TOP, TOP + s + 1):
        w.d[(x, y, z)] = stem
    for dx in range(-s + 1, s):
        for dy in range(-s + 1, s):
            w.d[(x + dx, y + dy, TOP + s + 1)] = dot if (dx + dy) % 3 == 0 and (dx or dy) else cap
    w.d[(x, y, TOP + s + 2)] = cap

def leaf_pile(w, x, y):
    cols = [H('#f0a040'), H('#e0703a'), H('#f6c850')]
    for dx in range(-3, 4):
        for dy in range(-3, 4):
            hh = 2 - (abs(dx) + abs(dy)) // 2
            for z in range(TOP, TOP + max(hh, 0) + 1):
                w.d[(x + dx, y + dy, z)] = cols[(dx * 3 + dy + z) % 3]

def snowballs(w, x, y):
    for (dx, dy, z0, s) in ((0, 0, 0, 5), (1, 1, 5, 3)):
        for xx in range(s):
            for yy in range(s):
                for z in range(s):
                    if (xx in (0, s - 1)) + (yy in (0, s - 1)) + (z in (0, s - 1)) < 2:
                        w.d[(x + dx + xx, y + dy + yy, TOP + z0 + z)] = B.C['snow']
    w.d[(x + 2, y + 1, TOP + 9)] = H('#ff9a3c')

def place(w, vox, x, y, k=0, level=0):
    w.merge(rot(vox, k), x, y, TOP + level * N)

def stack(w, kind, x, y, level, seed=0):
    """a full, softened block sitting on the pen floor (level 0 = first block up)"""
    v = {'grass': lambda: B.grass(seed + 50, flowers=1), 'hay': lambda: B.hay(seed + 60),
         'rock': lambda: B.mossy_rock(seed + 70), 'snow': lambda: B.snow(seed + 80)}[kind]()
    lib.soften(v, 0, 0, 0)
    w.merge(v, x, y, TOP + level * N)

def levels(w, x, y, kind, seed=0):
    """two-step climb in the back-left corner: three blocks at level 0, one on top"""
    for i, (dx, dy) in enumerate(((5, 56), (21, 56), (5, 40))):
        stack(w, kind, x + dx, y + dy, 0, seed + i)
    stack(w, kind, x + 5, y + 56, 1, seed + 9)

# ---------------- layout ----------------

THEMES = []

def build_world():
    w = Vox()
    span = BORDER * 2 + PEN * 2 + PATH
    origins = {
        'garden': (BORDER, BORDER + PEN + PATH),
        'orchard': (BORDER + PEN + PATH, BORDER + PEN + PATH),
        'pond': (BORDER, BORDER),
        'frost': (BORDER + PEN + PATH, BORDER),
    }
    floors = {
        'garden': lambda i, j: 'flowers' if (i + j * 3) % 5 == 0 else 'grass',
        'orchard': lambda i, j: 'dirt' if (i, j) in ((1, 1), (3, 2), (2, 3), (1, 3)) else 'grass',
        'pond': lambda i, j: 'rock' if (i + j) % 4 == 0 else 'grass',
        'frost': lambda i, j: 'snow',
    }
    seed = 0
    for bx in range(span):
        for by in range(span):
            seed += 1
            edge = bx in (0, span - 1) or by in (0, span - 1)
            kind = None
            for name, (ox, oy) in origins.items():
                if ox <= bx < ox + PEN and oy <= by < oy + PEN:
                    kind = floors[name](bx - ox, by - oy)
            if kind is None:
                path = BORDER + PEN <= bx < BORDER + PEN + PATH or BORDER + PEN <= by < BORDER + PEN + PATH
                kind = 'cobble' if path else 'grass'
            ground(w, bx, by, kind, seed, edge)
    S = PEN * N
    vo = {k: (ox * N, oy * N) for k, (ox, oy) in origins.items()}
    # Garden meadow: picket fence, hutch, grassy climbing steps, puffbuns
    x, y = vo['garden']
    picket_fence(w, x, y, S)
    hutch(w, x + 48, y + 52)
    levels(w, x, y, 'grass', 1)
    for cx, cy in ((x + 34, y + 40), (x + 40, y + 46), (x + 30, y + 50)):
        carrot(w, cx, cy)
    place(w, A.puffbun(), x + 18, y + 20)
    place(w, A.puffbun(), x + 21, y + 56, 1, level=1)
    place(w, A.puffbun(), x + 5, y + 56, 0, level=2)
    # Orchard: hedge fence, apple tree, hay bale climb, bristles
    x, y = vo['orchard']
    hedge_fence(w, x, y, S)
    tree(w, x + 56, y + 52, seed=4)
    levels(w, x, y, 'hay', 2)
    leaf_pile(w, x + 36, y + 30)
    place(w, A.bristle(), x + 20, y + 16)
    place(w, A.bristle(), x + 5, y + 56, 0, level=2)
    place(w, A.bristle(), x + 50, y + 26, 3)
    # Pond: stone wall with flowerpot posts, pond, mossy rock climb, pottles
    x, y = vo['pond']
    stone_wall(w, x, y, S)
    sunken_water(w, x + 36, y + 30, x + 70, y + 70, seed=1)
    lilypad(w, x + 44, y + 40, True); lilypad(w, x + 58, y + 56); lilypad(w, x + 62, y + 38, True)
    levels(w, x, y, 'rock', 3)
    mushroom(w, x + 26, y + 34, True); mushroom(w, x + 30, y + 26)
    place(w, A.pottle(), x + 10, y + 12)
    place(w, A.pottle(), x + 5, y + 56, 0, level=2)
    # Frost: ice block fence, pines, snow climb (future zone preview)
    x, y = vo['frost']
    ice_fence(w, x, y, S)
    levels(w, x, y, 'snow', 4)
    pine(w, x + 52, y + 58); pine(w, x + 62, y + 30, seed=3)
    sunken_water(w, x + 20, y + 10, x + 44, y + 30, depth=1)
    for xx in range(x + 20, x + 44):
        for yy in range(y + 10, y + 30):
            w.d[(xx, yy, TOP - 2)] = H('#cdeefa') if (xx + yy) % 7 else H('#ffffff')
    snowballs(w, x + 8, y + 26)
    # visitors on the path for scale
    place(w, A.visitor(), (BORDER + PEN) * N + 4, (BORDER + PEN) * N - 22 + 16)
    place(w, A.visitor(), (BORDER + PEN) * N + 12, (BORDER + PEN + PATH) * N + 30, 3)
    return w, vo
