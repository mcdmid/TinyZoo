"""Tiny Zoo environment blocks + starter map (car park, entrance, courtyard, ticket booth, 4 plots)."""
import random
import lib
from lib import Vox, hexc, noise, rot
import blocks as B
import animals as A
import pens as P

N = 16
H = hexc
TOP = 16

E = {k: H(v) for k, v in dict(
    tar='#5f6672', tar_l='#6c7380', tar_d='#535a65', line='#f6f2e6', gravel='#7d7468',
    pave='#e2ddd2', pave_l='#ebe7de', pave_d='#d2ccc0', seam='#b9b2a5', kerb='#c4beb2',
    wc_grout='#8f6444', wc1='#c47b48', wc2='#e39a55', wc3='#efc26a', wc4='#d6a45e', wc5='#b8693f',
    lawn='#86cf61', lawn_s='#79c256',
    brick='#c9684b', brick_l='#d97e5e', brick_d='#b25a40', mortar='#ead9c2',
    soil='#7a5236', soil_d='#66432c',
).items()}

def _h(*a):
    return lib._h(*a) if len(a) == 4 else lib._h(a[0], a[1], 0, a[2])

# ---------------- environment blocks (gx, gy = global voxel origin so patterns flow across blocks) ----------------

def tarmac(gx=0, gy=0, seed=1):
    v = Vox()
    def col(x, y, z):
        if z < 4:
            return E['gravel']
        n = noise(gx + x, gy + y, z, 2.5, seed)
        return E['tar_d'] if n < 0.3 else (E['tar_l'] if n > 0.72 else E['tar'])
    v.box(0, 0, 0, N, N, N, col)
    return v

def pavement(gx=0, gy=0, seed=2):
    v = Vox()
    def col(x, y, z):
        X, Y = gx + x, gy + y
        if z == N - 1:
            if X % 8 == 0 or Y % 8 == 0:
                return E['seam']
            t = lib._h(X // 8, Y // 8, 0, seed)
            return E['pave_l'] if t > 0.66 else (E['pave_d'] if t < 0.25 else E['pave'])
        if z < 4:
            return E['gravel']
        return E['pave_d'] if (z // 4 + (x if y in (0, N - 1) else y) // 8) % 2 else E['pave']
    v.box(0, 0, 0, N, N, N, col)
    for x in range(N):
        for y in range(N):
            if (gx + x) % 8 == 0 or (gy + y) % 8 == 0:
                v.d.pop((x, y, N - 1), None)
    return v

WC = None
def _wc_stone(X, Y, seed):
    row = Y // 5
    off = int(lib._h(row, 0, 1, seed) * 6)
    u = X + off
    if Y % 5 == 0 or u % 6 == 0:
        return None
    t = lib._h(u // 6, row, 2, seed)
    return [E['wc1'], E['wc2'], E['wc3'], E['wc4'], E['wc5'], E['wc2'], E['wc3']][int(t * 7) % 7]

def warm_cobble(gx=0, gy=0, seed=3):
    v = Vox()
    def col(x, y, z):
        if z == N - 1:
            c = _wc_stone(gx + x, gy + y, seed)
            return c if c else E['wc_grout']
        if z < 4:
            return E['wc_grout']
        a = (gx + x) if y in (0, N - 1) else (gy + y)
        c = _wc_stone(a, z * 5 // 3 + 100, seed)
        return c if c else E['wc_grout']
    v.box(0, 0, 0, N, N, N, col)
    for x in range(N):
        for y in range(N):
            if _wc_stone(gx + x, gy + y, seed) is None:
                v.d.pop((x, y, N - 1), None)
    return v

def lawn_plot(gx=0, gy=0, seed=4):
    """mown-stripe lawn: an empty plot waiting for a pen"""
    v = Vox()
    def col(x, y, z):
        if z >= N - 3:
            return E['lawn'] if ((gx + x) // 4) % 2 == 0 else E['lawn_s']
        return B._dirtcol(gx + x, z * 3 + y, z, seed)
    v.box(0, 0, 0, N, N, N, col)
    return v

def brick(gx=0, gy=0, seed=5):
    v = Vox()
    def face(a, z):
        row = z // 4
        u = a + (4 if row % 2 else 0)
        if z % 4 == 3 or u % 8 == 7:
            return E['mortar']
        t = lib._h(u // 8, row, 3, seed)
        return E['brick_l'] if t > 0.7 else (E['brick_d'] if t < 0.25 else E['brick'])
    def col(x, y, z):
        if z == N - 1:
            return E['brick_l'] if (x + y) % 5 else E['brick']
        return face(x if y in (0, N - 1) else y, z)
    v.box(0, 0, 0, N, N, N, col)
    return v

def flower_bed(gx=0, gy=0, seed=6):
    r = random.Random(seed)
    v = Vox()
    def col(x, y, z):
        if x in (0, N - 1) or y in (0, N - 1):
            return E['brick'] if z < N - 1 else E['brick_l']
        if z == N - 2:
            return E['soil'] if (x + y) % 3 else E['soil_d']
        return E['soil'] if z < N - 2 else None
    v.box(0, 0, 0, N, N, N, col)
    petals = [B.C['petal_p'], B.C['petal_w'], B.C['petal_y'], B.C['petal_b'], H('#ff7b6b')]
    for i in range(7):
        x, y = r.randint(3, 12), r.randint(3, 12)
        for z in (N - 1, N):
            v.set(x, y, z, B.C['stem'])
        v.set(x + 1, y, N - 1, B.C['leaf_l'])
        p = petals[i % 5]
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            v.set(x + dx, y + dy, N + 1, B.C['center'] if (dx, dy) == (0, 0) else p)
    return v

def tall_hedge(gx=0, gy=0, seed=7):
    v = B.hedge(seed)
    v.merge(B.hedge(seed + 1), 0, 0, N)
    return v

ENV_BLOCKS = [
    ('Tarmac', lambda: tarmac()),
    ('Tarmac + Bay Line', None),
    ('Pavement', lambda: pavement()),
    ('Warm Cobble', lambda: warm_cobble()),
    ('Lawn Plot', lambda: lawn_plot()),
    ('Brick', lambda: brick()),
    ('Flower Bed', lambda: flower_bed()),
    ('Tall Hedge (2 high)', lambda: tall_hedge()),
]

def tarmac_line():
    v = tarmac(seed=9)
    for y in range(N):
        for x in (7, 8):
            v.d[(x, y, N - 1)] = E['line']
    return v
ENV_BLOCKS[1] = ('Tarmac + Bay Line', tarmac_line)

# ---------------- props ----------------

def car(body, body_d):
    """chunky toy car, 16 wide x 30 long, facing +y"""
    v = Vox()
    glass, glass_d, tyre, hub, light, tail, bump = H('#bfe6f7'), H('#94cde9'), H('#3a3640'), H('#d9d4cc'), H('#fff2a8'), H('#ff7b6b'), H('#e8e3da')
    v.box(1, 0, 2, 15, 30, 8, body)
    v.box(1, 0, 2, 15, 30, 3, body_d)
    v.box(2, 8, 8, 14, 22, 14, body)           # cabin
    v.box(2, 9, 9, 14, 21, 13, glass)          # windows all round
    v.box(3, 8, 9, 13, 9, 13, glass_d)
    v.box(3, 21, 9, 13, 22, 13, glass_d)
    v.box(2, 14, 9, 14, 15, 13, body)          # pillar
    v.box(3, 8, 14, 13, 22, 15, body_d)        # roof cap
    for p in ((1, 8, 13), (14, 8, 13), (1, 21, 13), (14, 21, 13)):
        v.d.pop(p, None)
    for yy in (3, 21):                         # wheels
        for xx in (0, 13):
            v.box(xx, yy, 0, xx + 3, yy + 6, 5, tyre)
            v.box(xx if xx == 0 else xx + 2, yy + 2, 2, (xx if xx == 0 else xx + 2) + 1, yy + 4, 4, hub)
    v.box(2, 30, 3, 5, 31, 5, light); v.box(11, 30, 3, 14, 31, 5, light)
    v.box(2, -1, 3, 5, 0, 5, tail); v.box(11, -1, 3, 14, 0, 5, tail)
    v.box(1, 30, 2, 15, 31, 3, bump); v.box(1, -1, 2, 15, 0, 3, bump)
    return v

def lamp(w, x, y):
    pole, cap, glow = H('#2f6b55'), H('#285c49'), H('#fff0b0')
    for z in range(TOP, TOP + 36):
        for dx in (0, 1):
            for dy in (0, 1):
                w.d[(x + dx, y + dy, z)] = cap if z in (TOP, TOP + 1, TOP + 20) else pole
    for dx in range(-2, 4):
        for dy in range(-2, 4):
            w.d[(x + dx, y + dy, TOP + 36)] = cap
            w.d[(x + dx, y + dy, TOP + 41)] = cap
            for z in range(TOP + 37, TOP + 41):
                if dx in (-2, 3) or dy in (-2, 3):
                    w.d[(x + dx, y + dy, z)] = glow
    w.d[(x, y, TOP + 42)] = cap; w.d[(x + 1, y + 1, TOP + 42)] = cap

def bench(w, x, y, along_x=True):
    wood, wood_d, leg = H('#d99d5f'), H('#c08549'), H('#3a3640')
    L = 22
    for i in range(L):
        for j in range(6):
            p = (x + i, y + j) if along_x else (x + j, y + i)
            w.d[(p[0], p[1], TOP + 5)] = wood if j % 2 == 0 else wood_d
        for z in range(TOP + 6, TOP + 11):
            p = (x + i, y + 6) if along_x else (x + 6, y + i)
            if z != TOP + 8:
                w.d[(p[0], p[1], z)] = wood
    for i in (1, L - 2):
        for j in (0, 5):
            for z in range(TOP, TOP + 5):
                p = (x + i, y + j) if along_x else (x + j, y + i)
                w.d[(p[0], p[1], z)] = leg

def planter(w, x, y, seed=0):
    w.merge(flower_bed(seed=seed), x, y, 0)

def put_block(w, v, x, y, z):
    w.merge(v, x, y, z)

def pixel_text(w, text, x0, y, z0, col, scale=2):
    F = {
        'T': ['111', '010', '010', '010', '010'],
        'I': ['111', '010', '010', '010', '111'],
        'N': ['1001', '1101', '1011', '1001', '1001'],
        'Y': ['101', '101', '010', '010', '010'],
        'Z': ['111', '001', '010', '100', '111'],
        'O': ['010', '101', '101', '101', '010'],
        ' ': ['00', '00', '00', '00', '00'],
    }
    x = x0
    for ch in text:
        g = F[ch]
        for r, row in enumerate(g):
            for c, bit in enumerate(row):
                if bit == '1':
                    for sx in range(scale):
                        for sz in range(scale):
                            w.d[(x + c * scale + sx, y, z0 + (4 - r) * scale + sz)] = col
        x += (len(g[0]) + 1) * scale
    return x - x0 - scale

def paw(w, cx, y, cz, col):
    for dx in range(-2, 3):
        for dz in range(-2, 1):
            if abs(dx) + abs(dz + 1) <= 2:
                w.d[(cx + dx, y, cz + dz)] = col
    for dx, dz in ((-3, 2), (-1, 3), (1, 3), (3, 2)):
        w.d[(cx + dx, y, cz + dz)] = col

def entrance_arch(w, x0, x1, y):
    """brick pillars at x0 and x1-16 (1 block each), sign beam across; y = front face of hedge row"""
    for px in (x0, x1 - N):
        for lvl in range(3):
            put_block(w, brick(seed=lvl + px), px, y, TOP + lvl * N)
        # pillar cap
        for dx in range(-1, N + 1):
            for dy in range(-1, N + 1):
                w.d[(px + dx, y + dy, TOP + 3 * N)] = E['brick_l']
        w.d[(px + 7, y + 7, TOP + 3 * N + 1)] = H('#ffd84d')
    # sign board spanning the gap
    green, green_d, cream, gold = H('#2f7a4f'), H('#276843'), H('#fff4e4'), H('#ffd84d')
    zb = TOP + 2 * N + 2
    for x in range(x0 + N, x1 - N):
        for yy in range(y + 5, y + 11):
            for z in range(zb, zb + 18):
                edge = z in (zb, zb + 17)
                w.d[(x, yy, z)] = gold if edge else (green if (x + z) % 7 else green_d)
    width = pixel_text(w, 'TINY ZOO', 0, -999, 0, cream)
    for k in [k for k in w.d if k[1] == -999]:
        del w.d[k]
    mid = (x0 + x1) // 2
    tx = mid - width // 2
    pixel_text(w, 'TINY ZOO', tx, y + 4, zb + 4, cream)
    paw(w, tx - 7, y + 4, zb + 8, gold)
    paw(w, tx + width + 6, y + 4, zb + 8, gold)
    # leafy garland on top
    for x in range(x0 + N, x1 - N):
        for yy in range(y + 6, y + 10):
            w.d[(x, yy, zb + 18)] = B.C['leaf'] if (x + yy) % 3 else B.C['leaf_l']
        if x % 5 == 0:
            w.d[(x, y + 7, zb + 19)] = [B.C['petal_p'], B.C['petal_y'], B.C['petal_w']][(x // 5) % 3]

def ticket_booth(w, x, y):
    """32 wide x 22 deep booth; window faces -y. x,y = front-left corner"""
    wall, wall_d, trim, glass, counter = H('#fff4e4'), H('#f0dfc6'), H('#2f7a4f'), H('#bfe6f7'), H('#d99d5f')
    aw1, aw2, roof = H('#f08a4b'), H('#fff4e4'), H('#e3743c')
    W, D, Ht = 32, 22, 26
    for xx in range(x, x + W):
        for yy in range(y, y + D):
            for z in range(TOP, TOP + Ht):
                edge = xx in (x, x + W - 1) or yy in (y, y + D - 1)
                if not edge and z > TOP:
                    continue
                c = trim if z < TOP + 3 else (wall_d if (xx + z) % 6 == 0 else wall)
                w.d[(xx, yy, z)] = c
    # big service window + counter on the front
    for xx in range(x + 5, x + W - 5):
        for z in range(TOP + 11, TOP + 21):
            w.d.pop((xx, y, z), None)
            w.d[(xx, y + 3, z)] = glass if z > TOP + 12 else counter
        for yy in (y - 2, y - 1, y):
            w.d[(xx, yy, TOP + 10)] = counter
    # side door
    for yy in range(y + 6, y + 14):
        for z in range(TOP + 1, TOP + 18):
            w.d[(x + W - 1, yy, z)] = H('#8f5a35')
    w.d[(x + W, y + 12, TOP + 9)] = H('#ffd84d')
    # striped awning sloping out over the window
    for i, xx in enumerate(range(x - 2, x + W + 2)):
        c = aw1 if (i // 4) % 2 == 0 else aw2
        for k in range(6):
            w.d[(xx, y - 1 - k, TOP + Ht - 2 - k // 2)] = c
    # roof
    for k in range(5):
        for xx in range(x - 1 + k, x + W + 1 - k):
            for yy in range(y - 1 + k, y + D + 1 - k):
                w.d[(xx, yy, TOP + Ht + k)] = roof if k % 2 == 0 else aw1
    # roof sign: a ticket with a paw
    sx = x + W // 2 - 8
    for xx in range(sx, sx + 16):
        for z in range(TOP + Ht + 5, TOP + Ht + 15):
            notch = xx in (sx, sx + 15) and z in (TOP + Ht + 9, TOP + Ht + 10)
            if not notch:
                w.d[(xx, y + 10, z)] = H('#ffd84d') if z in (TOP + Ht + 5, TOP + Ht + 14) else H('#fff4e4')
    paw(w, sx + 8, y + 9, TOP + Ht + 9, H('#e3743c'))

def turnstile(w, x, y):
    """lane gate across x..x+16 at row y"""
    metal, bar = H('#9aa3ad'), H('#2f7a4f')
    for px in (x, x + 14):
        for z in range(TOP, TOP + 10):
            for dx in (0, 1):
                for dy in (0, 1):
                    w.d[(px + dx, y + dy, z)] = metal
        w.d[(px, y, TOP + 10)] = bar; w.d[(px + 1, y + 1, TOP + 10)] = bar
    for xx in range(x + 2, x + 14):
        w.d[(xx, y, TOP + 7)] = bar
    for z in range(TOP + 3, TOP + 7):
        w.d[(x + 7, y, z)] = bar

def railing(w, x0, x1, y):
    post, rail = H('#c08549'), H('#d99d5f')
    for x in range(x0, x1):
        if (x - x0) % 8 == 0 or x == x1 - 1:
            for z in range(TOP, TOP + 9):
                w.d[(x, y, z)] = post
        w.d[(x, y, TOP + 8)] = rail
        w.d[(x, y, TOP + 4)] = rail

def plot_marker(w, x, y, size, star=False):
    """corner stakes + rope border + a 'build here' sign facing -y at the front middle"""
    stake, rope, sign, plus = H('#c08549'), H('#f2e2bf'), H('#fff4e4'), H('#5fb84f')
    corners = [(x + 1, y + 1), (x + size - 3, y + 1), (x + 1, y + size - 3), (x + size - 3, y + size - 3)]
    for cx, cy in corners:
        for z in range(TOP, TOP + 9):
            for dx in (0, 1):
                for dy in (0, 1):
                    w.d[(cx + dx, cy + dy, z)] = stake
    for t in range(x + 3, x + size - 3):
        for yy in (y + 1, y + size - 2):
            w.d[(t, yy, TOP + 6)] = rope
    for t in range(y + 3, y + size - 3):
        for xx in (x + 1, x + size - 2):
            w.d[(xx, t, TOP + 6)] = rope
    # sign
    mx = x + size // 2 - 1
    for z in range(TOP, TOP + 12):
        w.d[(mx, y + 3, z)] = stake; w.d[(mx + 1, y + 3, z)] = stake
    for xx in range(mx - 5, mx + 7):
        for z in range(TOP + 12, TOP + 22):
            w.d[(xx, y + 3, z)] = H('#ffd84d') if z in (TOP + 12, TOP + 21) or xx in (mx - 5, mx + 6) else sign
    c = H('#ffb52e') if star else plus
    if star:
        for dx, dz in ((0, 4), (0, 3), (-1, 2), (0, 2), (1, 2), (-3, 1), (-2, 1), (-1, 1), (0, 1), (1, 1), (2, 1), (3, 1),
                       (-2, 0), (-1, 0), (0, 0), (1, 0), (2, 0), (-2, -1), (-1, -1), (1, -1), (2, -1), (-3, -2), (3, -2)):
            w.d[(mx + dx, y + 2, TOP + 16 + dz)] = c
    else:
        for d in range(-3, 4):
            w.d[(mx + d, y + 2, TOP + 16)] = c; w.d[(mx + d, y + 2, TOP + 17)] = c
            w.d[(mx, y + 2, TOP + 16 + d)] = c; w.d[(mx + 1, y + 2, TOP + 16 + d)] = c

def fountain(w, cx, cy):
    stone, stone_l = B.C['stone'], B.C['stone_l']
    R = 14
    for x in range(cx - R, cx + R):
        for y in range(cy - R, cy + R):
            d = ((x - cx + 0.5) ** 2 + (y - cy + 0.5) ** 2) ** 0.5
            if d < R:
                if d > R - 3:
                    for z in range(TOP, TOP + 5):
                        w.d[(x, y, z)] = stone_l if z == TOP + 4 else stone
                else:
                    w.d[(x, y, TOP + 2)] = B.C['water_l'] if (x * 3 + y) % 7 == 0 else B.C['water']
            if d < 3:
                for z in range(TOP, TOP + 12):
                    w.d[(x, y, z)] = stone
            if d < 5:
                w.d[(x, y, TOP + 12)] = stone_l
            if d < 2:
                for z in range(TOP + 13, TOP + 18):
                    w.d[(x, y, z)] = B.C['water_l']
    B.WATER_COLS.update({B.C['water'], B.C['water_l']})

def spawn_pad(w, cx, cy, R=12):
    ring, ring2 = H('#ffd84d'), H('#fff4e4')
    for x in range(cx - R, cx + R):
        for y in range(cy - R, cy + R):
            d = ((x - cx + 0.5) ** 2 + (y - cy + 0.5) ** 2) ** 0.5
            if R - 3 < d < R:
                w.d[(x, y, TOP - 1)] = ring
            elif d < R - 5 and (x + y) % 4 == 0:
                w.d[(x, y, TOP - 1)] = ring2

def map_board(w, x, y):
    post, frame = H('#8f5a35'), H('#c08549')
    for px in (x, x + 18):
        for z in range(TOP, TOP + 26):
            w.d[(px, y, z)] = post; w.d[(px + 1, y, z)] = post
    for xx in range(x, x + 20):
        for z in range(TOP + 10, TOP + 26):
            edge = xx in (x, x + 19) or z in (TOP + 10, TOP + 25)
            if edge:
                c = frame
            else:
                u, vv = xx - x, z - TOP - 10
                c = B.C['grass']
                if 8 <= u <= 11:
                    c = E['wc3']
                if 3 <= vv <= 5 or 9 <= vv <= 11:
                    if not (8 <= u <= 11):
                        c = H('#f2e2bf')
                if vv == 1 or vv == 14:
                    c = B.C['leaf_d']
            w.d[(xx, y - 1, z)] = c
        w.d[(xx, y, TOP + 26)] = H('#e3743c')

# ---------------- the starter map ----------------

MAP_W, MAP_D = 16, 26
CAR_ROWS = range(0, 6)
PAVE_ROW = 6
HEDGE_ROW = 7
COURT_ROWS = range(8, 13)
GAP = range(6, 10)          # entrance gap in the hedge (block x)
PLOTS = [(1, 13), (10, 13), (1, 20), (10, 20)]   # block origins (5x5)

def build_map():
    w = Vox()
    def kind_at(bx, by):
        if by in CAR_ROWS:
            return 'tar'
        if by == PAVE_ROW:
            return 'pave'
        if by == HEDGE_ROW:
            return 'wc' if bx in GAP else 'grass'
        if by in COURT_ROWS:
            return 'wc' if 3 <= bx <= 12 else 'grass'
        for (px, py) in PLOTS:
            if px <= bx < px + 5 and py <= by < py + 5:
                return 'lawn'
        if 6 <= bx <= 9 and by < MAP_D - 1:
            return 'wc'
        if by in (18, 19) and 1 <= bx <= 14:
            return 'wc'
        return 'grass'
    seed = 100
    for bx in range(MAP_W):
        for by in range(MAP_D):
            seed += 1
            edge = bx in (0, MAP_W - 1) or by in (0, MAP_D - 1)
            Vox.zmin = -999 if edge else 12
            gx, gy = bx * N, by * N
            k = kind_at(bx, by)
            v = {'tar': lambda: tarmac(gx, gy), 'pave': lambda: pavement(gx, gy), 'wc': lambda: warm_cobble(gx, gy),
                 'lawn': lambda: lawn_plot(gx, gy), 'grass': lambda: B.grass(seed, flowers=1 if seed % 5 == 0 else 0)}[k]()
            Vox.zmin = -999
            w.merge(v, gx, gy, 0)
    # --- car park: bay lines, spawn pad, cars
    bay = 24
    for x in range(4, MAP_W * N - 4):
        for y in range(0, 2 * N):              # front bay row
            if (x - 4) % bay == 0:
                w.d[(x, y, TOP - 1)] = E['line']; w.d[(x + 1, y, TOP - 1)] = E['line']
        for y in range(4 * N, 6 * N - 2):      # back bay row
            if (x - 4) % bay == 0:
                w.d[(x, y, TOP - 1)] = E['line']; w.d[(x + 1, y, TOP - 1)] = E['line']
    # drive lane dashes
    for x in range(8, MAP_W * N - 8):
        if (x // 6) % 2 == 0:
            for y in (3 * N - 1, 3 * N):
                w.d[(x, y, TOP - 1)] = E['line']
    cols = [(H('#7fd6b9'), H('#63c09f')), (H('#ff8f80'), H('#e8756a')), (H('#ffd166'), H('#f0b93a')),
            (H('#8fb8ff'), H('#739ee8')), (H('#c9a2f0'), H('#b088dc'))]
    front_bays = [0, 1, 3, 5, 8]
    for i, b in enumerate(front_bays):
        x = 4 + b * bay + 5
        P.place(w, car(*cols[i % len(cols)]), x, 1, 0)
    back_bays = [1, 2, 6, 7]
    for i, b in enumerate(back_bays):
        x = 4 + b * bay + 5
        w.merge(rot(car(*cols[(i + 2) % len(cols)]), 2, 32), x - 16, 4 * N - 1, TOP)
    spawn_pad(w, 8 * N, int(2.6 * N))
    # --- pavement: kerb line + lamps + planters
    for x in range(MAP_W * N):
        w.d[(x, PAVE_ROW * N, TOP)] = E['kerb']
    for bx in (1, 5, 10, 14):
        lamp(w, bx * N + 7, PAVE_ROW * N + 8)
    # --- tall hedge wall with the entrance arch
    for bx in range(MAP_W):
        if bx in GAP:
            continue
        hv = tall_hedge(seed=bx * 3)
        w.merge(hv, bx * N, HEDGE_ROW * N, TOP)
    # pillars sit in the hedge line beside the gap
    for bx in (GAP[0] - 1, GAP[-1] + 1):
        w.erase(bx * N, HEDGE_ROW * N, TOP, bx * N + N, HEDGE_ROW * N + N, TOP + 2 * N + 4)
    entrance_arch(w, (GAP[0] - 1) * N, (GAP[-1] + 2) * N, HEDGE_ROW * N)
    # --- courtyard: railing with turnstiles either side of the booth, booth, planters, benches, map board
    ry = 10 * N + 4
    booth_x = 7 * N
    ticket_booth(w, booth_x, 10 * N - 2)
    turnstile(w, 6 * N, ry); turnstile(w, 9 * N, ry)
    railing(w, 3 * N, 6 * N, ry); railing(w, 10 * N, 13 * N, ry)
    for (bx, by, s) in ((3, 8, 1), (12, 8, 2), (3, 12, 3), (12, 12, 4)):
        planter(w, bx * N, by * N, s)
    bench(w, 4 * N + 4, 8 * N + 2); bench(w, 10 * N + 6, 8 * N + 2)
    map_board(w, 5 * N - 4, 9 * N - 2)
    for (bx, by) in ((1, 9), (14, 10), (1, 12), (14, 8)):
        P.tree(w, bx * N + 8, by * N + 8, seed=bx + by, apples=False, height=18, rad=10)
    # --- plots + paths
    for i, (px, py) in enumerate(PLOTS):
        plot_marker(w, px * N, py * N, 5 * N, star=(i == 0))
    fountain(w, 8 * N, 19 * N)
    for (bx, by) in ((6, 15), (9, 15), (6, 22), (9, 22)):
        lamp(w, bx * N + (2 if bx == 6 else 12), by * N + 6)
    bench(w, 6 * N + 2, 13 * N + 2, along_x=False)
    for (bx, by) in ((0, 15), (15, 17), (0, 23), (15, 24), (5, 25), (11, 25)):
        P.tree(w, bx * N + 8, by * N + 8, seed=bx * 7 + by, apples=False, height=16, rad=9)
    # --- visitors: arriving, queueing, inside
    V = A.visitor()
    for (x, y, k) in ((8 * N - 8, int(2.6 * N) - 8, 0), (7 * N, PAVE_ROW * N + 2, 2), (9 * N + 2, PAVE_ROW * N + 4, 1),
                      (6 * N, 9 * N + 4, 2), (9 * N, 9 * N + 2, 2), (7 * N + 8, 14 * N, 2), (8 * N + 4, 17 * N, 1),
                      (3 * N, 18 * N + 2, 3)):
        P.place(w, V, x, y, k)
    return w
