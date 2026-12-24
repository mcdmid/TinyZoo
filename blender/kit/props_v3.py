"""Third pass on enclosure props and fences (Cam, 21 Dec: "do another pass of the other decor,
buildings, and enclosure decor & barriers", same quality as the redone coral, crystals, bone post,
tusk arch and lamp). Everything draws on the pen kit grid: ground top at z = TOP, a prop fits a
16 x 16 cell starting at (x0, y0). Fences draw one 80-voxel run (pens20.S) along the perimeter.
"""
import math
import random

from lib import hexc as H, noise
import pens as P
import pens20 as Z

TOP = Z.TOP
S = Z.S


# ----------------------------------------------------------------------------- helpers

def ball(w, cx, cy, cz, r, col, sz=1.0, floor=TOP):
    for x in range(int(cx - r) - 1, int(cx + r) + 2):
        for y in range(int(cy - r) - 1, int(cy + r) + 2):
            for z in range(int(cz - r * sz) - 1, int(cz + r * sz) + 2):
                if z >= floor and (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 + ((z + .5 - cz) / sz) ** 2 <= r * r:
                    c = col(x, y, z) if callable(col) else col
                    if c is not None:
                        w.d[(x, y, z)] = c


def tube(w, pts, r0, r1, col, floor=TOP):
    n = len(pts) - 1
    steps = max(4, n * 4)
    for i in range(steps + 1):
        t = i / steps
        k = min(int(t * n), n - 1)
        u = t * n - k
        a, b = pts[k], pts[k + 1]
        cx, cy, cz = (a[j] + (b[j] - a[j]) * u for j in range(3))
        r = r0 + (r1 - r0) * t
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            for y in range(int(cy - r) - 1, int(cy + r) + 2):
                for z in range(int(cz - r) - 1, int(cz + r) + 2):
                    if z >= floor and (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 + (z + .5 - cz) ** 2 <= r * r:
                        w.d[(x, y, z)] = col(x, y, z, t) if callable(col) else col


def line(w, a, b, col, floor=TOP):
    n = int(max(abs(b[i] - a[i]) for i in range(3))) + 1
    for i in range(n + 1):
        t = i / n
        p = tuple(int(round(a[j] + (b[j] - a[j]) * t)) for j in range(3))
        if p[2] >= floor:
            w.d[p] = col(t) if callable(col) else col


def pick(cols, x, y, z, seed=0):
    return cols[int(noise(x, y, z, 2.5, seed) * len(cols) * 0.999)]


GRASS = [H('#6fbf5a'), H('#5fae4a'), H('#86cf6a')]
LEAF = [H('#5fae4a'), H('#4f9a40'), H('#7cc95f')]


# ----------------------------------------------------------------------------- plants

def carrots(w, x0, y0):
    """A little carrot patch: a soil mound with three carrots poking out under feathery tops."""
    soil = [H('#a8744a'), H('#8f6040'), H('#bf8c5e')]
    for x in range(x0 + 1, x0 + 15):
        for y in range(y0 + 3, y0 + 13):
            if ((x + .5 - x0 - 8) / 7.2) ** 2 + ((y + .5 - y0 - 8) / 5.2) ** 2 <= 1:
                w.d[(x, y, TOP)] = soil[(x * 3 + y) % 3]
    for i, (dx, dy) in enumerate(((4, 7), (8, 9), (12, 6))):
        cx, cy = x0 + dx, y0 + dy
        for k, r in enumerate((1.6, 1.2)):
            for x in range(cx - 2, cx + 2):
                for y in range(cy - 2, cy + 2):
                    if (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 <= r * r:
                        w.d[(x, y, TOP + 1 + k)] = H('#ff8c2a') if k == 0 else H('#ffa64d')
        for j, (lx, ly) in enumerate(((0, 0), (-1, 0), (1, -1), (0, 1), (-1, -1))):
            for h in range(2):
                w.d[(cx + lx - 1 + (h * lx), cy + ly - 1 + (h * ly), TOP + 3 + j % 3 + h)] = LEAF[(j + h) % 3]


def pebbles(w, x0, y0):
    """Five smooth river pebbles in warm creams and greys, with a tuft of grass between them."""
    cols = [H('#e8e2d6'), H('#d6cfc2'), H('#f2ede4'), H('#c9c2b6'), H('#ddd3c0')]
    for i, (dx, dy, r) in enumerate(((4, 5, 2.6), (9, 4, 2.0), (12, 9, 2.8), (6, 11, 2.2), (9, 8, 1.5))):
        c = cols[i]
        ball(w, x0 + dx, y0 + dy, TOP + 0.6, r, lambda x, y, z, c=c: c if z == TOP else H('#ffffff') if (x + y) % 5 == 0 and z > TOP else c, sz=0.55)


def tufts(cols, seed=1, spots=((4, 5), (11, 4), (8, 11)), h=6, heads=None):
    """Grass tufts: fans of thin blades leaning outwards, two-tone, with optional seed heads."""
    def draw(w, x0, y0):
        r = random.Random(seed)
        for (sx, sy) in spots:
            cx, cy = x0 + sx, y0 + sy
            for b in range(12):
                a = b / 12 * math.tau + r.uniform(-0.25, 0.25)
                hh = h + r.randint(-2, 1)
                lean = r.uniform(0.7, 1.1)
                c = cols[b % len(cols)]
                for k in range(hh):
                    f = lean * (k / hh) ** 1.6 * hh * 0.45
                    px = cx + math.cos(a) * f
                    py = cy + math.sin(a) * f
                    w.d[(int(round(px)), int(round(py)), TOP + k)] = c
                if heads and b % 3 == 0:
                    px = cx + math.cos(a) * lean * hh * 0.45
                    py = cy + math.sin(a) * lean * hh * 0.45
                    w.d[(int(round(px)), int(round(py)), TOP + hh)] = heads
    return draw


def reeds(stem, head, water=None, seed=1):
    """Cattails: tall stems with chunky brown heads and long arching leaves, in a mossy clump."""
    def draw(w, x0, y0):
        r = random.Random(seed)
        cx, cy = x0 + 8, y0 + 8
        for x in range(x0 + 3, x0 + 13):
            for y in range(y0 + 3, y0 + 13):
                if math.hypot(x + .5 - cx, y + .5 - cy) <= 4.8:
                    w.d[(x, y, TOP)] = (water or GRASS)[(x + y) % len(water or GRASS)]
        for i, (dx, dy, h) in enumerate(((-2, -1, 20), (1, 1, 24), (3, -2, 17), (-1, 3, 15), (2, 3, 21))):
            px, py = cx + dx, cy + dy
            for k in range(h):
                w.d[(px, py, TOP + k)] = stem
            for k in range(4):
                for (ax, ay) in (((0, 0), (1, 0), (0, 1), (1, 1)) if k in (1, 2) else ((0, 0),)):
                    w.d[(px + ax, py + ay, TOP + h - 3 + k)] = head
            w.d[(px, py, TOP + h + 1)] = stem
        # long leaves arching out
        for b in range(10):
            a = b / 10 * math.tau + r.uniform(-0.2, 0.2)
            L = r.randint(9, 14)
            for k in range(L):
                t = k / L
                px = cx + math.cos(a) * t * 6
                py = cy + math.sin(a) * t * 6
                pz = TOP + 1 + math.sin(t * math.pi * 0.8) * L * 0.7
                w.d[(int(round(px)), int(round(py)), int(round(pz)))] = LEAF[b % 3]
    return draw


def toadstools(cap, cap_d, seed=1, specs=((8, 9, 6, 4.2), (4, 5, 4, 2.8), (12, 4, 3, 2.2))):
    """A cluster of toadstools with domed caps, white spots, cream stems with a little skirt."""
    def draw(w, x0, y0):
        stem, stem_d = H('#fff4e4'), H('#ead8bf')
        for (dx, dy, h, r) in specs:
            cx, cy = x0 + dx, y0 + dy
            sr = max(1.0, r * 0.38)
            for z in range(TOP, TOP + h + 1):
                for x in range(int(cx - sr) - 1, int(cx + sr) + 2):
                    for y in range(int(cy - sr) - 1, int(cy + sr) + 2):
                        if (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 <= sr * sr:
                            w.d[(x, y, z)] = stem if (x + z) % 4 else stem_d
            if h >= 4:  # skirt ring
                for x in range(int(cx - sr) - 2, int(cx + sr) + 3):
                    for y in range(int(cy - sr) - 2, int(cy + sr) + 3):
                        if (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 <= (sr + 1) ** 2:
                            w.d[(x, y, TOP + h - 2)] = stem
            base = TOP + h
            for x in range(int(cx - r) - 1, int(cx + r) + 2):
                for y in range(int(cy - r) - 1, int(cy + r) + 2):
                    for z in range(base, base + int(r) + 2):
                        d = (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 + ((z - base + .5) * 1.5) ** 2
                        if d <= r * r:
                            spot = (x * 7 + y * 5 + z * 3) % 11 == 0 and d > (r - 1.3) ** 2
                            w.d[(x, y, z)] = H('#ffffff') if spot else (cap_d if z == base else cap)
        for (sx, sy) in ((2, 12), (14, 10)):
            for k in range(2):
                w.d[(x0 + sx, y0 + sy, TOP + k)] = GRASS[k]
    return draw


def log(bark, bark_d, end, ring, moss=None, seed=1, length=14, shrooms=True):
    """A round log lying along x: grooved bark, ringed cut ends, a stub branch, moss and mushrooms."""
    def draw(w, x0, y0):
        cy, cz, r = y0 + 8, TOP + 4.2, 4.4
        xa, xb = x0 + 1, x0 + 1 + length
        for x in range(xa, xb):
            for y in range(y0 + 2, y0 + 15):
                for z in range(TOP, TOP + 10):
                    d = math.hypot(y + .5 - cy, z + .5 - cz)
                    if d <= r:
                        if x in (xa, xb - 1):
                            c = ring if abs(d - 1.6) < 0.55 or d < 0.6 else (bark_d if d > r - 0.9 else end)
                        else:
                            c = bark_d if (y + x // 3) % 3 == 0 else bark
                            if moss and z >= cz + 2 and noise(x, y, z, 3, seed) > 0.55:
                                c = moss
                        w.d[(x, y, z)] = c
        for k in range(4):  # stub branch sticking up and out
            for dx in (0, 1):
                w.d[(x0 + 10 + dx, cy - 2 - k // 2, TOP + 8 + k)] = bark if dx else bark_d
        if shrooms:
            for (sx, sy) in ((4, 1), (6, 2)):
                top = TOP + 9
                w.d[(x0 + sx, cy + sy, top)] = H('#fff4e4')
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        if abs(dx) + abs(dy) < 2:
                            w.d[(x0 + sx + dx, cy + sy + dy, top + 1)] = H('#ffffff') if (dx, dy) == (0, 0) else H('#ef6b62')
    return draw


def frond(w, base, ang, length, droop, col_a, col_b, width=2.2, rise=0.0):
    """One palm frond: a curved rib with leaflets either side that taper to the tip."""
    bx, by, bz = base
    for k in range(length):
        t = k / length
        px = bx + math.cos(ang) * k
        py = by + math.sin(ang) * k
        pz = bz + rise * k - droop * t * t * length * 0.6
        w.d[(int(round(px)), int(round(py)), int(round(pz)))] = col_a
        wid = width * (1 - t) + 0.6
        for s in (-1, 1):
            for j in range(1, int(wid) + 1):
                qx = px - math.sin(ang) * s * j
                qy = py + math.cos(ang) * s * j
                w.d[(int(round(qx)), int(round(qy)), int(round(pz - j * 0.5)))] = col_b if j % 2 else col_a


def palm(trunk, trunk_d, seed=1, h=30, lean=(5, 2), nuts=True, frond_n=7):
    """A curved, ringed palm trunk with a crown of arching fronds and coconuts."""
    def draw(w, x0, y0):
        cx, cy = x0 + 6, y0 + 6
        pts = [(cx + lean[0] * (i / 6) ** 1.6, cy + lean[1] * (i / 6) ** 1.6, TOP + i * h / 6) for i in range(7)]
        tube(w, pts, 2.0, 1.3, lambda x, y, z, t: trunk_d if z % 3 == 0 else trunk)
        top = pts[-1]
        tx, ty, tz = top
        ball(w, tx, ty, tz, 1.8, H('#6b4a32'))
        r = random.Random(seed)
        for i in range(frond_n):
            a = i / frond_n * math.tau + r.uniform(-0.2, 0.2)
            frond(w, (tx, ty, tz + 1), a, r.randint(10, 13), r.uniform(1.0, 1.5), H('#4f9f4a'), H('#6cc65a'), rise=0.35)
        if nuts:
            for (dx, dy) in ((1, 0), (-1, 1), (0, -1)):
                ball(w, tx + dx * 1.6, ty + dy * 1.6, tz - 1.5, 1.2, H('#8a5a3c'))
    return draw


def acacia(w, x0, y0):
    """Savanna acacia: a forked leaning trunk and two layers of flat, wide umbrella canopy."""
    bark, bark_d = H('#8a5a3c'), H('#6e4434')
    cx, cy = x0 + 16, y0 + 16
    tube(w, [(cx, cy, TOP), (cx + 1, cy, TOP + 10), (cx - 4, cy - 1, TOP + 20)], 1.8, 1.0, lambda x, y, z, t: bark_d if z % 4 == 0 else bark)
    tube(w, [(cx + 1, cy, TOP + 10), (cx + 6, cy + 2, TOP + 19)], 1.2, 0.9, bark)
    tube(w, [(cx, cy, TOP + 13), (cx + 1, cy - 5, TOP + 18)], 1.0, 0.8, bark)
    greens = [H('#8ab84a'), H('#9cc95a'), H('#78a63e'), H('#b0d070')]
    for (px, py, pz, rx, ry) in ((cx - 3, cy, TOP + 21, 11, 8), (cx + 5, cy + 2, TOP + 20, 8, 7), (cx, cy - 2, TOP + 23, 7, 5.5)):
        for x in range(int(px - rx) - 1, int(px + rx) + 2):
            for y in range(int(py - ry) - 1, int(py + ry) + 2):
                d = ((x + .5 - px) / rx) ** 2 + ((y + .5 - py) / ry) ** 2
                n = noise(x, y, 0, 3, 7)
                if d <= 0.85 + 0.25 * n and x0 <= x < x0 + 32 and y0 <= y < y0 + 32:
                    w.d[(x, y, pz)] = greens[2]
                    w.d[(x, y, pz + 1)] = greens[int(n * 3.99) % 4] if d > 0.3 else greens[3]
                    if d < 0.45:
                        w.d[(x, y, pz + 2)] = greens[1]


def eucalyptus(w, x0, y0):
    """Outback gum tree: a pale, smooth, patchy trunk that splits into branches, with airy
    grey-green leaf clumps."""
    bark = [H('#efe8dc'), H('#d8cbb8'), H('#c9a88a')]
    cx, cy = x0 + 16, y0 + 16
    col = lambda x, y, z, t: bark[int(noise(x, y, z, 2.5, 5) * 2.99)]
    tube(w, [(cx, cy, TOP), (cx, cy, TOP + 12), (cx - 5, cy + 1, TOP + 22)], 2.0, 1.0, col)
    tube(w, [(cx, cy, TOP + 12), (cx + 5, cy - 2, TOP + 24)], 1.4, 0.9, col)
    tube(w, [(cx, cy, TOP + 14), (cx + 1, cy + 5, TOP + 21)], 1.0, 0.8, col)
    greens = [H('#8fae8a'), H('#7a9a78'), H('#a6c09a')]
    for (px, py, pz, r) in ((cx - 6, cy + 1, TOP + 24, 5.2), (cx + 6, cy - 2, TOP + 26, 5.5), (cx + 1, cy + 6, TOP + 22, 4.2), (cx, cy - 1, TOP + 29, 4.4)):
        ball(w, px, py, pz, r, lambda x, y, z: greens[int(noise(x, y, z, 2, 9) * 2.99)] if noise(x, y, z, 1.6, 4) > 0.22 else None, sz=0.8)


def tropical_bush(w, x0, y0):
    """Jungle bush: big glossy fan leaves from the middle, with two red hibiscus flowers."""
    cx, cy = x0 + 8, y0 + 8
    r = random.Random(4)
    for i in range(11):
        a = i / 11 * math.tau + r.uniform(-0.15, 0.15)
        L = r.randint(6, 8)
        rise = r.uniform(0.5, 1.1)
        for k in range(L):
            t = k / L
            px, py = cx + math.cos(a) * k, cy + math.sin(a) * k
            pz = TOP + 1 + rise * k - t * t * 4
            wid = 2.2 * math.sin(math.pi * min(1, t + 0.15))
            for j in range(-int(wid), int(wid) + 1):
                qx = px - math.sin(a) * j
                qy = py + math.cos(a) * j
                c = H('#2f8a3a') if j == 0 else (H('#3fa048') if (i + j) % 2 else H('#4fb055'))
                w.d[(int(round(qx)), int(round(qy)), int(round(pz)))] = c
    for (fx, fy, fz) in ((cx - 2, cy - 3, TOP + 5), (cx + 3, cy + 2, TOP + 5)):
        for (dx, dy) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            w.d[(fx + dx, fy + dy, fz)] = H('#ef4a5a')
        w.d[(fx, fy, fz + 1)] = H('#ffd84d')


def broken_stump(bark, bark_d, top, moss, seed=1):
    """A mossy broken stump: jagged top, flared roots, a shelf fungus and a hollow."""
    def draw(w, x0, y0):
        cx, cy = x0 + 8, y0 + 8
        for x in range(x0, x0 + 16):
            for y in range(y0, y0 + 16):
                d = math.hypot(x + .5 - cx, y + .5 - cy)
                a = math.atan2(y - cy, x - cx)
                root = 5.2 + 1.8 * max(0, math.cos(a * 5 + seed))
                if d <= 4.6:
                    h = 9 + int(4 * noise(x, y, 0, 1.8, seed))
                    for z in range(TOP, TOP + h):
                        c = bark_d if (x + y + z // 2) % 4 == 0 else bark
                        if z == TOP + h - 1:
                            c = top if d < 3.4 else bark_d
                        if noise(x, y, z, 3, seed + 2) > 0.62 and z > TOP + 2:
                            c = moss
                        w.d[(x, y, z)] = c
                elif d <= root:
                    for z in range(TOP, TOP + int(2.5 - (d - 4.6))):
                        w.d[(x, y, z)] = bark
        for x in range(cx - 1, cx + 1):  # hollow
            for z in range(TOP + 2, TOP + 5):
                for y in range(cy - 5, cy - 3):
                    w.d.pop((x, y, z), None)
                w.d[(x, cy - 3, z)] = H('#3a2a20')
        for (dx, dz) in ((-1, 0), (0, 0), (1, 0), (0, 1)):  # shelf fungus
            w.d[(cx + 4 + 1, cy + dx, TOP + 6 + dz)] = H('#f2c27a')
    return draw


def rock_cluster(cols, cap=None, seed=1, specs=((6, 7, 4.2), (11, 9, 3.0), (5, 12, 2.4))):
    """Three rounded boulders with soft noise colouring and an optional snowy or mossy cap."""
    def draw(w, x0, y0):
        for i, (dx, dy, r) in enumerate(specs):
            cx, cy = x0 + dx, y0 + dy
            for x in range(int(cx - r) - 1, int(cx + r) + 2):
                for y in range(int(cy - r) - 1, int(cy + r) + 2):
                    for z in range(TOP, TOP + int(r * 1.4) + 1):
                        d = ((x + .5 - cx) / r) ** 2 + ((y + .5 - cy) / r) ** 2 + ((z - TOP + .5) / (r * 1.15)) ** 2
                        n = noise(x, y, z, 2.2, seed + i)
                        if d <= 0.85 + 0.25 * n:
                            w.d[(x, y, z)] = cols[int(n * len(cols) * 0.999)]
        if cap:
            tops = {}
            for (x, y, z) in w.d:
                if z >= TOP and x0 <= x < x0 + 16 and y0 <= y < y0 + 16:
                    tops[(x, y)] = max(tops.get((x, y), 0), z)
            for (x, y), z in tops.items():
                if z >= TOP + 3:
                    w.d[(x, y, z)] = cap
                    if z >= TOP + 5 and (x + y) % 2:
                        w.d[(x, y, z + 1)] = cap
    return draw


def cloud(w, x0, y0):
    """A fluffy cumulus floating a block up: round puffs, bright tops, soft lilac shading below."""
    cz = TOP + 9
    for (dx, dy, dz, r) in ((8, 8, 1.5, 5.4), (4, 9, 0, 3.8), (12, 7, 0.3, 4.2), (7, 4, 0, 3.4), (9, 12, 0, 3.4), (10, 8, 3.8, 3.6)):
        ball(w, x0 + dx, y0 + dy, cz + dz, r, lambda x, y, z: H('#ffffff') if z >= cz + 1 else (H('#eef2ff') if z >= cz - 1 else H('#dde2f6')))
    for (sx, sy) in ((3, 7), (11, 12), (12, 4)):  # little stars resting on the puffs
        top = max(p[2] for p in w.d if p[:2] == (x0 + sx, y0 + sy))
        w.d[(x0 + sx, y0 + sy, top + 1)] = H('#ffe880')


def kelp(w, x0, y0):
    """Coral Reef seaweed: wavy kelp strands with leafy blades and little gas floats."""
    r = random.Random(6)
    cols = [H('#4f9f4a'), H('#6cb85a'), H('#3e8540')]
    for i, (dx, dy, h) in enumerate(((4, 6, 22), (8, 9, 28), (12, 5, 18), (10, 12, 14), (5, 11, 20))):
        for k in range(h):
            px = x0 + dx + round(1.4 * math.sin(k / 3.2 + i))
            py = y0 + dy + round(0.8 * math.cos(k / 4.1 + i))
            w.d[(px, py, TOP + k)] = cols[i % 3]
            if k % 4 == 2:
                s = 1 if (k // 4) % 2 else -1
                for j in (1, 2):
                    w.d[(px + s * j, py, TOP + k + j - 1)] = cols[(i + 1) % 3]
            if k % 7 == 6:
                w.d[(px, py - 1, TOP + k)] = H('#d8c05a')
    for x in range(x0 + 2, x0 + 14):
        for y in range(y0 + 3, y0 + 14):
            if (x + y) % 3 == 0:
                w.d[(x, y, TOP)] = H('#e8d4a0')


def corals(w, x0, y0):
    """Coral Reef coral: a pink tube-coral clump, a teal fan and a yellow brain-coral dome."""
    for (dx, dy, h) in ((4, 5, 9), (6, 4, 12), (5, 7, 7), (3, 3, 6)):
        cx, cy = x0 + dx, y0 + dy
        for k in range(h):
            for (ax, ay) in ((0, 0), (1, 0), (0, 1), (1, 1)):
                inner = k == h - 1 and (ax, ay) == (0, 0)
                w.d[(cx + ax, cy + ay, TOP + k)] = H('#c0507a') if inner else (H('#ff8fb1') if k % 3 else H('#f27aa8'))
    for x in range(x0 + 7, x0 + 15):
        for z in range(TOP, TOP + 11):
            if math.hypot(x + .5 - x0 - 11, (z - TOP) * 0.8) <= 5 and (x + z) % 2 == 0:
                w.d[(x, y0 + 12, z)] = H('#5cc2b8')
    for z in range(TOP, TOP + 3):
        w.d[(x0 + 11, y0 + 12, z)] = H('#45a79e')
    ball(w, x0 + 11, y0 + 6, TOP, 3.2, lambda x, y, z: H('#ffd84d') if (x + z) % 2 else H('#f2b632'))


def fern(w, x0, y0):
    """Dino Valley tree-fern: a shaggy little trunk and a crown of long drooping fronds."""
    cx, cy = x0 + 8, y0 + 8
    for z in range(TOP, TOP + 7):
        for (ax, ay) in ((0, 0), (1, 0), (0, 1), (1, 1)):
            w.d[(cx + ax - 1, cy + ay - 1, z)] = H('#6b4a32') if (z + ax) % 2 else H('#7a5a3a')
    for i in range(9):
        a = i / 9 * math.tau + 0.2
        frond(w, (cx - .5, cy - .5, TOP + 7), a, 8, 1.6, H('#3e8540'), H('#5aa84a'), width=1.8, rise=0.4)
    for i in range(3):  # curled new fronds in the middle
        w.d[(cx - 1 + i % 2, cy - 1, TOP + 8 + i)] = H('#86c95a')


# ----------------------------------------------------------------------------- fences

def _posts(t, every=16, w=3):
    tt = t % every
    return tt < w or t >= S - 2 - w


def fence_drystone(w, x0, y0, **_):
    """Mountain: a dry-stone wall of chunky mixed stones, a wooden rail on stone pillars, snow caps."""
    stones = [H('#b5b0a6'), H('#9a958c'), H('#cfcac0'), H('#a7a59d')]
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=3):
        pillar = _posts(t)
        h = 14 if pillar else 7
        for z in range(TOP, TOP + h):
            row = (z - TOP) // 3
            k = (t + (row % 2) * 2) // 4
            c = stones[(k * 7 + row * 3) % 4]
            if (t + (row % 2) * 2) % 4 == 0 and not pillar:
                c = H('#8a857c')
            w.d[(x, y, z)] = c
        if pillar:
            w.d[(x, y, TOP + h)] = H('#f6f9fc')
        else:
            w.d[(x, y, TOP + h)] = H('#f6f9fc') if (t // 3) % 3 else stones[2]
            if (side in 'fb' and (y - y0) % 80 in (1, 78)) or (side in 'lr' and (x - x0) % 80 in (1, 78)):
                pass
    # wooden rail along the middle of the wall top, between pillars
    for x, y, side, t in P.perimeter(x0, y0, S, inset=2, thick=1):
        if not _posts(t + 1):
            w.d[(x, y, TOP + 11)] = H('#9a6542')
            w.d[(x, y, TOP + 12)] = H('#b5794a')


def fence_adobe(w, x0, y0, **_):
    """Desert: a smooth adobe wall with rounded crenels, terracotta tile caps and blue tile inlays."""
    adobe = [H('#e8b878'), H('#f0c890'), H('#dca868')]
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=3):
        tt = t % 10
        h = 10 if tt < 6 else 8
        for z in range(TOP, TOP + h):
            c = adobe[int(noise(x, y, z, 4, 8) * 2.99)]
            if z == TOP:
                c = H('#c89058')
            if (t % 20) in (14, 15) and z in (TOP + 4, TOP + 5):
                c = H('#5bbbe9') if (t + z) % 2 else H('#ffffff')
            w.d[(x, y, z)] = c
        w.d[(x, y, TOP + h)] = H('#e07a4c') if tt < 6 else H('#c8603a')


def fence_outback(w, x0, y0, **_):
    """Outback: rough red-gum posts, three sagging wire strands and a weathered top rail."""
    post, post_d, wire, rail = H('#8a5a3c'), H('#6e4434'), H('#c9c2b6'), H('#b08a64')
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=2):
        if _posts(t, every=13, w=2):
            for z in range(TOP, TOP + 13):
                w.d[(x, y, z)] = post_d if (z + t) % 4 == 0 else post
            w.d[(x, y, TOP + 13)] = H('#c8603a')
        else:
            tt = t % 13
            sag = 1 if 4 <= tt <= 9 else 0
            for z0 in (3, 6):
                w.d[(x, y, TOP + z0 - sag)] = wire
            w.d[(x, y, TOP + 10)] = rail
            w.d[(x, y, TOP + 11)] = rail if (t % 5) else H('#9a7a54')


def fence_swamp(w, x0, y0, **_):
    """Swamp: crooked driftwood stakes lashed with rope, hung with moss, two twisted rails."""
    wood = [H('#7a5a3a'), H('#6b4a32'), H('#8a6a48')]
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=2):
        if t % 5 in (0, 1):
            h = 10 + int(noise(t // 5, side == 'f', 0, 1, 14) * 5)
            for z in range(TOP, TOP + h):
                w.d[(x, y, z)] = wood[(t // 5 + z // 3) % 3]
            w.d[(x, y, TOP + h)] = H('#5a3e28')
            if t % 15 == 0:
                for z in range(TOP + h - 5, TOP + h - 1):
                    w.d[(x, y, z)] = H('#86b84e')
        else:
            for z0 in (4, 8):
                wob = 1 if (t // 7) % 2 else 0
                w.d[(x, y, TOP + z0 + wob)] = wood[t % 3]
            if t % 5 == 2:
                for z in range(TOP + 5, TOP + 8):
                    w.d[(x, y, z)] = H('#c8b08a')  # rope lashing


def fence_night(w, x0, y0, **_):
    """Night House: dark stained boards with a pointed top, posts every block with little
    glowing lanterns and a crescent-moon cut-out."""
    board, board_d, post = H('#3f3a4a'), H('#34303e'), H('#2a2632')
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=2):
        if _posts(t):
            for z in range(TOP, TOP + 14):
                w.d[(x, y, z)] = post
            tt = t % 16
            if tt == 1:
                for z in (TOP + 14, TOP + 15):
                    w.d[(x, y, z)] = H('#ffe27a')
                w.d[(x, y, TOP + 16)] = post
        else:
            tt = t % 16
            h = 10 + (1 if tt % 4 == 2 else 0)
            for z in range(TOP, TOP + h):
                c = board_d if tt % 4 == 0 else board
                if tt in (8, 9) and z in (TOP + 6, TOP + 7) and (tt + z) % 2 == 0:
                    c = H('#ffe27a')  # moon cut-out glowing
                w.d[(x, y, z)] = c


def fence_dino(w, x0, y0, **_):
    """Dino Valley: chunky mossy boulder pillars joined by rails of giant fossil bones, with vines."""
    stone = [H('#8a8478'), H('#a49e90'), H('#7a7468')]
    bone, bone_d = H('#fff1d8'), H('#e8d4b0')
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=3):
        if _posts(t, w=4):
            for z in range(TOP, TOP + 13):
                c = stone[int(noise(x, y, z, 2, 16) * 2.99)]
                if z >= TOP + 11:
                    c = H('#6fa04a')
                w.d[(x, y, z)] = c
        else:
            tt = t % 16
            for z0 in (4, 9):
                knob = tt in (4, 15)
                w.d[(x, y, TOP + z0)] = bone if not knob else bone_d
                if knob:
                    w.d[(x, y, TOP + z0 + 1)] = bone
                    w.d[(x, y, TOP + z0 - 1)] = bone
            if (t * 7) % 9 == 0:
                for z in range(TOP + 5, TOP + 9):
                    w.d[(x, y, z)] = H('#4f9f4a')


def fence_basalt(w, x0, y0, **_):
    """Volcano: hexagonal basalt columns of stepped heights with glowing lava seams."""
    rock = [H('#3a3238'), H('#4a4048'), H('#2e282e')]
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=3):
        col = t // 4
        h = 9 + (col * 5) % 5
        for z in range(TOP, TOP + h):
            c = rock[(col + z // 4) % 3]
            if t % 4 == 0 and (z + col) % 5 < 2:
                c = H('#ff7a3a')
            w.d[(x, y, z)] = c
        w.d[(x, y, TOP + h)] = H('#5a5058') if (t + col) % 4 else H('#ffb03a')


def fence_cloud(w, x0, y0, **_):
    """Sky Islands: a puffy cloud bank along the bottom, golden balusters and a gold handrail,
    with star finials on the posts."""
    gold, gold_l = H('#ffd84d'), H('#ffe880')
    for x, y, side, t in P.perimeter(x0, y0, S, inset=1, thick=3):
        puff = 3 + int(2 * abs(math.sin(t / 3.2)))
        for z in range(TOP, TOP + puff):
            w.d[(x, y, z)] = H('#ffffff') if z > TOP else H('#e6ecff')
    for x, y, side, t in P.perimeter(x0, y0, S, inset=2, thick=1):
        if _posts(t + 1):
            for z in range(TOP + 3, TOP + 13):
                w.d[(x, y, z)] = gold
            w.d[(x, y, TOP + 13)] = gold_l
        else:
            if t % 3 == 0:
                for z in range(TOP + 4, TOP + 11):
                    w.d[(x, y, z)] = gold if z % 3 else gold_l
            w.d[(x, y, TOP + 11)] = gold
