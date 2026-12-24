"""Zoo decoration ideas (Cam, 16 Dec: "significantly more decoration suggestions").

Voxel concepts in the cosy building style (16 voxels = 1 block = 5 studs, z up, front -y).
Rendered as a labelled sheet by blender/render_decor_ideas.py. Once Cam picks favourites
they can join Config.ZooDecor (same builders, exported like the buildings).
"""
import math
from lib import Vox, hexc as H, drop_loose, settle
from buildings import C, box, rbox

X = {k: H(v) for k, v in dict(
    blossom='#ffc2d6', blossom_d='#f59ab8', maple='#f6a65a', maple_d='#e2803c',
    palm='#7cc66a', palm_d='#5fa852', bark='#b98256', coconut='#8a5a3c',
    moss='#9fcf7a', rock='#c9c3bb', rock_d='#a9a29a', bamboo='#9ad37a', bamboo_d='#79b85e',
    water='#8fd3ee', water_d='#6cbfe0', lily='#7ccf7a', shroom='#f2746b', hay='#f2d27a', hay_d='#dcb558',
    bulb1='#ffe27a', bulb2='#ff9ec0', bulb3='#9fd8ff', bulb4='#b8f0a0', lantern='#ff9a7a', lantern2='#ffd66b',
    balloon1='#ff8fb1', balloon2='#9cc4ff', balloon3='#ffe066', balloon4='#b8e986', bin='#7cc8a6', bin_d='#5fae8c',
    panda='#ffffff', panda_d='#4a3b45', berry='#f0829f',
).items()}


def ball(v, cx, cy, cz, r, col, sz=1.0):
    ri = int(math.ceil(r)) + 1
    for x in range(int(cx) - ri, int(cx) + ri + 1):
        for y in range(int(cy) - ri, int(cy) + ri + 1):
            for z in range(int(cz - r * sz) - 1, int(cz + r * sz) + 2):
                dx, dy, dz = x + 0.5 - cx, y + 0.5 - cy, (z + 0.5 - cz) / sz
                if dx * dx + dy * dy + dz * dz <= r * r:
                    v.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def cyl(v, cx, cy, z0, z1, r, col):
    ri = int(math.ceil(r)) + 1
    for x in range(int(cx) - ri, int(cx) + ri + 1):
        for y in range(int(cy) - ri, int(cy) + ri + 1):
            if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                for z in range(z0, z1):
                    v.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def shade(top, bottom, zsplit):
    return lambda x, y, z: top if z >= zsplit else bottom


def speckle(base, dot, every=7, seed=1):
    def col(x, y, z):
        if ((x * 7 + y * 13 + z * 5 + seed) % every) == 0:
            return dot
        return base(x, y, z) if callable(base) else base
    return col


# ------------------------------------------------------------------ nature

def blossom_tree():
    v = Vox()
    cyl(v, 16, 16, 0, 22, 2.2, C['wood'])
    for (x, y, z, r) in ((16, 16, 30, 11), (8, 14, 26, 7), (24, 18, 27, 7), (15, 22, 34, 6)):
        ball(v, x, y, z, r, speckle(shade(X['blossom'], X['blossom_d'], 24), C['white'], 9))
    return v


def maple_tree():
    v = Vox()
    cyl(v, 16, 16, 0, 20, 2.2, C['wood_d'])
    for (x, y, z, r) in ((16, 16, 28, 10), (9, 16, 22, 6), (23, 15, 23, 6)):
        ball(v, x, y, z, r, speckle(shade(X['maple'], X['maple_d'], 24), C['sun'], 11), 0.9)
    return v


def palm_tree():
    v = Vox()
    for z in range(0, 34):
        off = int((z / 34.0) ** 2 * 6)
        cyl(v, 16 + off, 16, z, z + 1, 2.0, X['bark'] if (z // 3) % 2 else C['wood_l'])
    top = (22, 16, 34)
    for ang in range(0, 360, 60):
        a = math.radians(ang)
        for t in range(1, 13):
            x = top[0] + math.cos(a) * t
            y = top[1] + math.sin(a) * t
            z = top[2] + 2 - (t * t) / 18.0
            for w in (-1, 0, 1):
                v.d[(int(x - math.sin(a) * w), int(y + math.cos(a) * w), int(z))] = X['palm'] if w == 0 else X['palm_d']
    for dx, dy in ((-2, -1), (1, 2), (2, -2)):
        ball(v, top[0] + dx, top[1] + dy, top[2] - 2, 1.5, X['coconut'])
    return v


def flower_bush():
    """Second pass (18 Dec review): a lumpy cluster of leafy balls, darker underneath, dotted
    with proper five-petal blossoms instead of a pink zigzag."""
    v = Vox()
    leaves = lambda x, y, z: C['leaf_d'] if z < 5 else (C['leaf_l'] if (x * 7 + y * 3 + z * 5) % 11 == 0 else C['leaf'])
    for cx, cy, cz, r in ((12, 12, 8, 7.5), (7, 10, 6, 5.5), (17, 13, 6, 5.5), (11, 17, 6, 5.0), (13, 9, 12, 5.0)):
        ball(v, cx, cy, cz, r, leaves, 0.9)
    v.d = {p: c for p, c in v.d.items() if p[2] >= 0}
    spots = [(12, 4, 9), (6, 5, 7), (18, 7, 8), (4, 11, 9), (20, 14, 9), (9, 20, 8), (15, 20, 8), (12, 12, 17), (8, 8, 13), (16, 10, 14)]
    cols = [C['flower_p'], C['white'], C['flower_p'], X['berry']]
    for i, (x, y, z) in enumerate(spots):
        # push each blossom out onto the bush surface
        while (x, y, z + 1) in v.d and z < 24:
            z += 1
        col = cols[i % len(cols)]
        for dx, dy, dz in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1)):
            v.d[(x + dx, y + dy, z + dz)] = col
        v.d[(x, y, z)] = C['flower_y']
    return settle(v)


def sunflowers():
    v = Vox()
    for i, (x, h) in enumerate(((5, 22), (13, 28), (21, 19))):
        box(v, x, 8, 0, x + 1, 9, h, C['leaf_d'])
        box(v, x - 3, 8, h // 2, x, 9, h // 2 + 2, C['leaf'])
        for dx in range(-4, 5):
            for dz in range(-4, 5):
                d = math.hypot(dx, dz)
                if d <= 4.4:
                    v.d[(x + dx, 7, h + dz)] = C['choc'] if d <= 2 else C['sun']
    box(v, 0, 4, 0, 26, 13, 3, C['wood'])
    return v


def mushrooms():
    v = Vox()
    for (x, y, h, r) in ((8, 10, 10, 6), (17, 14, 7, 4.5), (13, 5, 5, 3.5)):
        cyl(v, x, y, 0, h, 1.8, C['cream'])
        for z in range(h, h + int(r)):
            cyl(v, x, y, z, z + 1, r * math.sqrt(1 - ((z - h) / r) ** 2) + 0.6,
                lambda xx, yy, zz: C['white'] if (xx * 5 + yy * 3 + zz * 7) % 9 == 0 else X['shroom'])
    return v


def mossy_rocks():
    v = Vox()
    for (x, y, z, r) in ((10, 12, 4, 7), (19, 10, 3, 5), (14, 18, 2, 4)):
        ball(v, x, y, z, r, lambda xx, yy, zz, z0=z: X['moss'] if zz >= z0 + 2 else (X['rock'] if (xx + zz) % 4 else X['rock_d']), 0.8)
    v.erase(-20, -20, -20, 60, 60, 0)
    return v


def bamboo():
    """The enclosure kit's leafy bamboo clump (build_penkit.bamboo_clump), just taller
    (Cam, 20 Dec): slim 2x2 stalks with dark joints, leaf sprays off the upper joints and a
    tuft on top. No stone slab: the stalks meet the grass, so clumps can sit close together."""
    import random
    green = [H('#8fcf6a'), H('#7ab85a'), H('#a8dc7a')]
    node = H('#8f8a40')
    leaf = [H('#5fae4a'), H('#4f9a40'), H('#7cc95f')]
    v = Vox()

    def stalk(x, y, h, lean, seed):
        r = random.Random(seed)
        for i in range(h):
            px = x + (i * lean) // 12
            c = node if i % 6 == 5 else green[(i // 6) % 3]
            for dx in (0, 1):
                for dy in (0, 1):
                    v.d[(px + dx, y + dy, i)] = c
            if i % 6 == 5 and i > 8:
                sx, sy = r.choice(((1, 0), (-1, 0), (0, 1), (0, -1)))
                for k in range(1, 6):
                    lx = px + (2 if sx > 0 else -1 if sx < 0 else 0) + sx * k
                    ly = y + (2 if sy > 0 else -1 if sy < 0 else 0) + sy * k
                    lz = i + k // 2
                    v.d[(lx, ly, lz)] = leaf[k % 3]
                    v.d[(lx + sy, ly + sx, lz)] = leaf[(k + 1) % 3]
        top = x + (h * lean) // 12
        for k, (dx, dy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (2, 1), (0, -1), (1, 2))):
            v.d[(top + dx, y + dy, h + (1 if k < 4 else 0))] = leaf[k % 3]

    # Same five stalks as the enclosure clump, about half again as tall.
    for i, (dx, dy, h, lean) in enumerate(((4, 5, 44, -2), (8, 9, 54, 0), (11, 4, 40, 3), (5, 11, 34, -1), (12, 11, 48, 2))):
        stalk(dx + 2, dy + 2, h, lean, i)
    # a few fallen leaves round the foot
    for x in range(4, 19):
        for y in range(4, 19):
            if math.hypot(x - 10, y - 10) < 6.5 and (x * 3 + y) % 4 == 0 and (x, y, 0) not in v.d:
                v.d[(x, y, 0)] = leaf[(x + y) % 3]
    return v


# ------------------------------------------------------------------ seats and tables

def picnic_table():
    v = Vox()
    box(v, 0, 10, 10, 32, 22, 12, C['plank'])
    for x in (3, 27):
        box(v, x, 12, 0, x + 2, 20, 10, C['wood'])
    for y in (3, 25):
        box(v, 0, y, 6, 32, y + 4, 8, C['wood_l'])
        for x in (3, 27):
            box(v, x, y + 1, 0, x + 2, y + 3, 6, C['wood_d'])
    box(v, 12, 13, 12, 20, 19, 13, C['coral'])  # checked cloth
    box(v, 14, 15, 13, 18, 17, 15, C['red'])  # picnic basket
    return v


def log_bench():
    v = Vox()
    for x in range(0, 30):
        for y in range(0, 12):
            for z in range(6, 14):
                d = math.hypot(y - 5.5, z - 9.5)
                if d <= 4.6 and z <= 11:
                    v.d[(x, y, z)] = C['wood_l'] if (x in (0, 29)) else (C['wood'] if d > 3.6 else C['plank'])
    for x in (3, 23):
        cyl(v, x + 2, 6, 0, 7, 3, C['wood_d'])
    return v


def parasol_table():
    v = Vox()
    cyl(v, 16, 16, 0, 10, 1.2, C['dark'])
    cyl(v, 16, 16, 10, 12, 9, C['white'])
    cyl(v, 16, 16, 12, 30, 0.8, C['wood'])
    for z in range(30, 36):
        r = 15 - (z - 30) * 2.4
        cyl(v, 16, 16, z, z + 1, r, lambda x, y, zz: C['coral'] if (int(math.degrees(math.atan2(y - 16, x - 16)) + 360) // 45) % 2 else C['white'])
    for x in (2, 28):
        cyl(v, x + 1, 16, 0, 7, 3, C['wood_l'])
    return v


def hay_bales():
    """Second pass (18 Dec review): two round bales lying on their sides with a third on top,
    rolled ends showing a spiral, and twine bands. Still a comfy seat."""
    v = Vox()

    def bale(cx, cz, y0, y1, r):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            for z in range(max(0, int(cz - r) - 1), int(cz + r) + 2):
                d = math.hypot(x + 0.5 - cx, z + 0.5 - cz)
                if d > r:
                    continue
                for y in range(y0, y1):
                    end = y in (y0, y1 - 1)
                    if end:
                        ring = int(d * 1.15 + math.atan2(z + 0.5 - cz, x + 0.5 - cx) * 0.55) % 3 == 0
                        c = X['hay_d'] if ring else X['hay']
                    elif y in (y0 + 3, y1 - 4) and d > r - 1.2:
                        c = C['wood_d']
                    else:
                        c = X['hay_d'] if (x * 3 + y + z * 5) % 9 == 0 else X['hay']
                    v.d[(x, y, z)] = c
    bale(6.5, 6, 4, 18, 6.2)
    bale(20, 6, 4, 18, 6.2)
    bale(13.2, 15.5, 5, 17, 5.6)
    for i, (x, y) in enumerate(((2, 3), (25, 19), (12, 2))):  # a few loose straws
        v.d[(x, y, 0)] = X['hay']
        v.d[(x + 1, y, 0)] = X['hay_d']
    return v


# ------------------------------------------------------------------ signs and fun

def signpost():
    v = Vox()
    box(v, 15, 15, 0, 18, 18, 40, C['wood'])
    for i, (col, direction) in enumerate(((C['coral'], 1), (C['sky'], -1), (C['leaf_l'], 1))):
        z = 34 - i * 7
        x0 = 18 if direction > 0 else 2
        box(v, x0, 15, z, x0 + 13, 18, z + 5, col)
        tip = x0 + 13 if direction > 0 else x0 - 1
        for k in range(3):
            box(v, tip + direction * k, 15, z + k, tip + direction * k + 1, 18, z + 5 - k, col)
        box(v, x0 + 3, 14, z + 2, x0 + 10, 15, z + 3, C['white'])
    ball(v, 16.5, 16.5, 41, 2.2, C['sun'])
    return v


def bunny_topiary():
    v = Vox()
    box(v, 4, 4, 0, 24, 24, 8, C['coral'])
    box(v, 3, 3, 7, 25, 25, 9, C['coral_d'])
    lf = speckle(C['leaf'], C['leaf_d'], 5)
    ball(v, 14, 14, 17, 8, lf)
    ball(v, 14, 10, 28, 5.5, lf)
    for x in (11, 17):
        for z in range(32, 42):
            ball(v, x, 11, z, 1.8, lf)
    v.d[(12, 5, 29)] = C['dark']; v.d[(16, 5, 29)] = C['dark']
    ball(v, 14, 22, 13, 3, C['white'])  # tail
    return v


def info_board():
    v = Vox()
    for x in (2, 28):
        box(v, x, 14, 0, x + 3, 17, 30, C['wood'])
    box(v, 1, 14, 12, 34, 17, 32, C['wood_d'])
    box(v, 3, 13, 14, 32, 14, 30, C['cream'])
    # a paw and some "text" lines
    for (dx, dz, r) in ((9, 22, 3), (5, 27, 1.4), (9, 28, 1.4), (13, 27, 1.4)):
        for x in range(-4, 5):
            for z in range(-4, 5):
                if math.hypot(x, z) <= r:
                    v.d[(int(dx + x), 12, int(dz + z))] = C['choc']
    for z in (26, 23, 20, 17):
        box(v, 17, 12, z, 30 if z != 17 else 25, 13, z + 1, C['grey'])
    box(v, 0, 13, 32, 35, 18, 35, C['coral'])
    return v


def photo_board():
    """Panda photo spot (Cam, 18 Dec: cuter panda, in the game's look): a chunky round panda
    sitting on a wooden stage, hugging a bamboo stalk, beside a heart-topped photo frame that
    visitors pose in."""
    v = Vox()
    W, Bk = X['panda'], X['panda_d']
    # wooden stage
    for x in range(0, 38):
        for y in range(2, 18):
            v.d[(x, y, 0)] = C['wood_d']
            v.d[(x, y, 1)] = C['wood'] if (x // 5) % 2 else C['wood_l']
    z0 = 2
    px, py = 26, 10
    # body: a soft round barrel, black shoulder band and arms
    ball(v, px, py, z0 + 7, 7.2, lambda x, y, z: Bk if z0 + 9 <= z <= z0 + 11 and abs(x + 0.5 - px) > 2 else W, sz=0.95)
    # legs sticking forward, black with pink paw pads
    for lx in (px - 4, px + 4):
        ball(v, lx, py - 5, z0 + 2.5, 3.0, Bk)
        for dx in (-1, 0):
            v.d[(lx + dx, py - 8, z0 + 2)] = X['berry']
    # head: big and round, a bit wider than tall
    hz = z0 + 18
    ball(v, px, py, hz, 7.6, W, sz=0.9)
    for ex in (px - 6, px + 6):
        ball(v, ex, py + 1, hz + 6, 2.6, Bk)
    # face on the front: paint the front-most voxels of the head
    front = {}
    for (x, y, z) in v.d:
        if hz - 7 <= z <= hz + 7 and abs(x + 0.5 - px) <= 7:
            if (x, z) not in front or y < front[(x, z)]:
                front[(x, z)] = y

    def paint(x, z, c):
        if (x, z) in front:
            v.d[(x, front[(x, z)], z)] = c
    for side in (-1, 1):
        cx, cz = px + side * 3.4, hz + 0.5
        for x in range(px - 7, px + 8):
            for z in range(hz - 3, hz + 4):
                if ((x + 0.5 - cx) / 2.1) ** 2 + ((z + 0.5 - cz) / 2.7) ** 2 <= 1:
                    paint(x, z, Bk)  # round eye patches
    for x in (22, 29):
        paint(x, hz + 2, C['white'])  # eye shine
    for x in (20, 21, 30, 31):
        paint(x, hz - 3, X['berry'])  # blush
    for x in (25, 26):
        paint(x, hz - 2, Bk)  # nose
    paint(24, hz - 4, Bk)  # little smile
    paint(27, hz - 4, Bk)
    paint(25, hz - 5, Bk)
    paint(26, hz - 5, Bk)
    # bamboo stalk in its arms, with leaves
    for z in range(z0, z0 + 30):
        for dx in (0, 1):
            v.d[(px + 7 + dx, py - 4, z)] = C['leaf_d'] if z % 7 == 6 else X['bamboo']
    for k in range(1, 5):
        v.d[(px + 8 + k, py - 4, z0 + 24 + k // 2)] = X['bamboo_d']
        v.d[(px + 7 - k, py - 4, z0 + 29 + k // 2)] = C['leaf']
    ball(v, px + 6, py - 5, z0 + 10, 2.4, Bk)  # paw round the stalk
    ball(v, px - 6, py - 3, z0 + 9, 2.4, Bk)
    # photo frame on the left: two posts, a thick rounded frame, a pink heart on top
    fx0, fx1, fz0, fz1 = 1, 15, z0 + 8, z0 + 26
    for x in (fx0 + 2, fx1 - 3):
        box(v, x, 9, z0, x + 2, 11, fz0, C['wood_d'])
    for x in range(fx0, fx1):
        for z in range(fz0, fz1):
            edge = x < fx0 + 2 or x >= fx1 - 2 or z < fz0 + 2 or z >= fz1 - 2
            corner = (x in (fx0, fx1 - 1)) and (z in (fz0, fz1 - 1))
            if edge and not corner:
                for y in (9, 10):
                    v.d[(x, y, z)] = C['coral'] if (x + z) % 6 else C['coral_d']
    heart = ['.XX.XX.', 'XXXXXXX', 'XXXXXXX', '.XXXXX.', '..XXX..', '...X...']
    for row, line in enumerate(heart):
        for col, ch in enumerate(line):
            if ch == 'X':
                z = fz1 + len(heart) - 1 - row
                for y in (9, 10):
                    v.d[(fx0 + 4 + col, y, z)] = C['rose'] if (row, col) not in ((1, 1), (1, 2)) else C['pink']
    # little flowers along the front of the stage
    for i, x in enumerate(range(2, 37, 5)):
        v.d[(x, 2, 2)] = C['leaf']
        v.d[(x, 2, 3)] = [C['flower_p'], C['flower_y'], C['flower_w'], C['flower_b']][i % 4]
    return v


def lamp_post():
    """Zoo street lamp (Cam, 21 Dec: redo it): a stepped stone base, a fluted green iron post with
    gold rings, a curly bracket holding a hanging flower basket, and a lantern head with warm
    glowing panes under a little peaked roof."""
    v = Vox()
    iron, iron_d, gold = H('#2f6b55'), H('#245644'), H('#e8b85a')
    glow, glow_l = H('#ffe08a'), H('#fff4c8')
    cx, cy = 6, 6
    box(v, 1, 1, 0, 11, 11, 2, C['stone_d'])
    box(v, 2, 2, 2, 10, 10, 4, C['stone'])
    box(v, 3, 3, 4, 9, 9, 6, iron_d)
    for z in range(6, 34):
        for x in range(4, 8):
            for y in range(4, 8):
                corner = x in (4, 7) and y in (4, 7)
                if corner:
                    continue
                v.d[(x, y, z)] = gold if z in (14, 26) else (iron_d if (x + y) % 2 and 8 < z < 30 else iron)
    box(v, 3, 3, 34, 9, 9, 35, iron_d)
    # lantern: glass panes framed in iron
    for z in range(35, 43):
        for x in range(2, 10):
            for y in range(2, 10):
                edge = x in (2, 9) or y in (2, 9)
                if not edge:
                    v.d[(x, y, z)] = glow_l if z in (38, 39) and 4 <= x <= 7 and 4 <= y <= 7 else glow
                    continue
                frame = (x in (2, 9) and y in (2, 9)) or z in (35, 42) or (x in (5, 6) and y in (2, 9)) or (y in (5, 6) and x in (2, 9))
                v.d[(x, y, z)] = iron if frame else glow
    # peaked roof with a gold finial
    for i, z in enumerate(range(43, 47)):
        box(v, 1 + i, 1 + i, z, 11 - i, 11 - i, z + 1, iron if i % 2 == 0 else iron_d)
    v.d[(5, 5, 47)] = gold; v.d[(6, 6, 47)] = gold; v.d[(5, 6, 47)] = gold; v.d[(6, 5, 47)] = gold
    v.d[(5, 5, 48)] = gold
    # curly bracket out to the right with a hanging flower basket
    for x in range(8, 15):
        v.d[(x, 5, 28)] = iron
        v.d[(x, 6, 28)] = iron
    for (x, z) in ((9, 27), (10, 26), (11, 26), (12, 27)):
        v.d[(x, 5, z)] = iron  # little curl under the arm
    v.d[(14, 5, 27)] = iron_d
    v.d[(14, 5, 26)] = iron_d
    for z in range(19, 25):
        r = 3.2 if z < 23 else 3.6
        for x in range(10, 19):
            for y in range(1, 10):
                d = math.hypot(x + 0.5 - 14.5, y + 0.5 - 5.5)
                if d <= r and (z < 23 or d > r - 1.2):
                    v.d[(x, y, z)] = C['wood'] if (x + z) % 2 else C['wood_d']
    cols = [C['flower_p'], C['flower_w'], C['flower_y'], C['rose']]
    for i, (x, y) in enumerate(((12, 3), (16, 3), (12, 7), (16, 7), (14, 5), (14, 2), (17, 5), (11, 5))):
        v.d[(x, y, 25)] = C['leaf'] if i % 2 else C['leaf_d']
        v.d[(x, y, 26)] = cols[i % 4]
    for (x, y, z) in ((10, 5, 22), (18, 4, 21), (13, 1, 21), (15, 9, 22)):
        v.d[(x, y, z)] = C['leaf']
        v.d[(x, y, z - 1)] = C['leaf_d']
    return v


def flower_bed_half():
    """Zoo Flower bed, half a block tall (Cam, 18 Dec): a low brick planter brimming with flowers."""
    v = Vox()
    brick, brick_l = H('#e9855a'), H('#f6a57a')
    for x in range(16):
        for y in range(16):
            rim = x in (0, 15) or y in (0, 15)
            for z in range(0, 6):
                if rim:
                    v.d[(x, y, z)] = brick_l if z == 5 else (H('#d8744a') if (x + y + z // 2) % 4 == 0 else brick)
                elif z < 5:
                    v.d[(x, y, z)] = C['choc'] if (x + y) % 3 else H('#7a4b36')
    # leafy mound
    for x in range(1, 15):
        for y in range(1, 15):
            h = 5 + (1 if math.hypot(x - 7.5, y - 7.5) < 5 else 0) + (1 if (x * 3 + y * 5) % 7 == 0 else 0)
            for z in range(5, h + 1):
                v.d[(x, y, z)] = [C['leaf'], C['leaf_d'], C['leaf_l']][(x + y + z) % 3]
    cols = [C['flower_p'], C['flower_y'], C['flower_w'], C['flower_b'], C['rose']]
    for i, (x, y) in enumerate(((3, 3), (8, 4), (12, 3), (5, 8), (10, 8), (3, 12), (8, 12), (12, 12), (12, 7))):
        c = cols[i % len(cols)]
        top = max(z for (xx, yy, z) in v.d if xx == x and yy == y) + 1
        v.d[(x, y, top)] = C['leaf_d']
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            v.d[(x + dx, y + dy, top + 1)] = C['sun'] if (dx, dy) == (0, 0) else c
    return v


# ------------------------------------------------------------------ water and lights

def bird_bath():
    v = Vox()
    cyl(v, 12, 12, 0, 3, 6, C['stone_d'])
    cyl(v, 12, 12, 3, 14, 2.5, C['stone'])
    cyl(v, 12, 12, 14, 17, 9, C['stone'])
    cyl(v, 12, 12, 16, 17, 7.6, X['water'])
    ball(v, 16, 10, 19, 2.2, C['sky'])  # little bird
    ball(v, 17, 8.5, 21, 1.6, C['sky'])
    v.d[(17, 7, 21)] = C['sun']
    return v


def lily_pond():
    v = Vox()
    for x in range(0, 40):
        for y in range(0, 30):
            d = math.hypot((x - 19.5) / 19.5, (y - 14.5) / 14.5)
            if d <= 1.0:
                if d > 0.82:
                    v.d[(x, y, 0)] = C['stone']
                    v.d[(x, y, 1)] = C['stone_d'] if (x + y) % 3 else C['stone']
                else:
                    v.d[(x, y, 0)] = X['water_d'] if (x * 3 + y) % 11 == 0 else X['water']
    for (px, py) in ((12, 10), (24, 18), (28, 9)):
        cyl(v, px, py, 1, 2, 3, X['lily'])
    ball(v, 24, 18, 3, 1.6, C['flower_p'])
    return v


def string_lights():
    v = Vox()
    for x in (0, 44):
        box(v, x, 6, 0, x + 3, 9, 34, C['wood'])
    cols = [X['bulb1'], X['bulb2'], X['bulb3'], X['bulb4']]
    for x in range(3, 44):
        t = (x - 3) / 41.0
        z = int(32 - 7 * math.sin(math.pi * t))
        v.d[(x, 7, z)] = C['dark']
        if x % 5 == 0:
            ball(v, x + 0.5, 7.5, z - 1.6, 1.4, cols[(x // 5) % 4])
    return v


def lantern_post():
    v = Vox()
    box(v, 10, 10, 0, 14, 14, 36, C['wood_d'])
    box(v, 4, 10, 34, 30, 14, 37, C['wood'])
    for i, x in enumerate((6, 16, 26)):
        box(v, x, 11, 30, x + 1, 13, 34, C['dark'])
        ball(v, x + 0.5, 12, 26.5, 3.4, X['lantern'] if i % 2 == 0 else X['lantern2'], 1.25)
        box(v, x - 1, 11, 30, x + 2, 13, 31, C['wood_d'])
    box(v, 7, 7, 0, 17, 17, 2, C['stone'])
    return v


def balloon_cart():
    v = Vox()
    rbox(v, 2, 6, 6, 22, 18, 16, C['sky'], 2)
    box(v, 1, 5, 16, 23, 19, 18, C['white'])
    for (wx, wy) in ((4, 5), (4, 18), (19, 5), (19, 18)):  # little wheels
        for z in range(0, 6):
            for k in range(-3, 4):
                if math.hypot(k, z - 2.5) <= 2.8:
                    v.d[(wx + k, wy, z)] = C['hub'] if abs(k) <= 1 and abs(z - 2.5) <= 1 else C['tyre']
    cols = [X['balloon1'], X['balloon2'], X['balloon3'], X['balloon4'], C['lilac'] if 'lilac' in C else X['balloon2']]
    for i, (bx, by, bz) in enumerate(((6, 10, 36), (12, 12, 40), (18, 11, 35), (9, 14, 30), (15, 8, 31))):
        for z in range(18, bz - 3):
            v.d[(int(12 + (bx - 12) * (z - 18) / (bz - 21)), int(12 + (by - 12) * (z - 18) / (bz - 21)), z)] = C['dark']
        ball(v, bx, by, bz, 3.4, cols[i % len(cols)], 1.2)
    return v


def flower_arch():
    v = Vox()
    for x in (0, 30):
        box(v, x, 6, 0, x + 3, 9, 26, C['white'])
    for x in range(0, 33):
        for z in range(24, 40):
            d = math.hypot(x - 16.5, (z - 24) * 1.0)
            if 14.5 <= d <= 17.5:
                v.d[(x, 7, z)] = C['white']
                v.d[(x, 6, z)] = C['leaf'] if (x + z) % 3 else C['flower_p']
                v.d[(x, 8, z)] = C['leaf'] if (x * 2 + z) % 4 else C['flower_y']
    for z in range(2, 26, 3):
        for x in (-1, 3, 29, 33):
            v.d[(x, 7, z)] = C['leaf'] if (x + z) % 2 else C['flower_p']
    return v


def bunting():
    v = Vox()
    for x in (0, 46):
        box(v, x, 6, 0, x + 2, 8, 30, C['wood'])
        ball(v, x + 1, 7, 31, 1.6, C['sun'])
    cols = [C['coral'], C['sun'], C['sky'], C['leaf_l'], C['pink']]
    for x in range(2, 46):
        t = (x - 2) / 44.0
        z = int(28 - 5 * math.sin(math.pi * t))
        v.d[(x, 7, z)] = C['white']
    for i, x0 in enumerate(range(4, 43, 5)):
        t = (x0 + 2 - 2) / 44.0
        z = int(28 - 5 * math.sin(math.pi * t))
        for k in range(5):
            w = 2 - abs(k - 2) * 0
            for dz in range(0, 5 - abs(k - 2) * 2 + 1):
                v.d[(x0 + k, 7, z - 1 - dz)] = cols[i % len(cols)]
    return v


def zoo_bin():
    v = Vox()
    cyl(v, 8, 8, 0, 14, 6, lambda x, y, z: X['bin_d'] if z % 5 == 0 else X['bin'])
    cyl(v, 8, 8, 14, 16, 7, X['bin_d'])
    ball(v, 8, 8, 17, 2, C['sun'])
    for (dx, dz) in ((0, 0), (-1, 1), (1, 1), (0, 2), (0, -1)):
        v.d[(8 + dx, 1, 8 + dz)] = C['white']
    return v


def viewer():
    """Second pass (18 Dec review): a seaside coin-op viewer. Stone step, a fluted post, a round
    teal head with two barrels looking out (front = -y), a hood and a little gold coin slot."""
    v = Vox()
    cyl(v, 10, 12, 0, 2, 5.5, C['stone_d'])
    cyl(v, 10, 12, 2, 3, 4.5, C['stone'])
    cyl(v, 10, 12, 3, 16, 1.8, lambda x, y, z: C['grey'] if (x + z) % 3 else C['grey_d'])
    cyl(v, 10, 12, 16, 18, 2.8, C['teal_d'])
    ball(v, 10.5, 12.5, 22, 5.0, lambda x, y, z: C['teal'] if z > 19 else C['teal_d'], 0.85)
    for bx in (7.5, 13.5):  # barrels poking out of the front
        for y in range(3, 9):
            for x in range(int(bx) - 2, int(bx) + 3):
                for z in range(19, 25):
                    d = math.hypot(x + 0.5 - bx, z + 0.5 - 22)
                    if d <= 2.4:
                        v.d[(x, y, z)] = (C['glass'] if d < 1.3 else C['dark']) if y == 3 else C['teal']
    for x in (9, 10, 11):  # eyepiece cup at the back
        for z in (21, 22, 23):
            v.d[(x, 17, z)] = C['dark']
    box(v, 9, 7, 24, 12, 8, 25, C['sun'])  # coin slot glint on top
    v.d[(10, 7, 25)] = C['sun_d']
    return v


def pinwheels():
    v = Vox()
    box(v, 0, 4, 0, 30, 14, 4, C['wood'])
    box(v, 1, 5, 4, 29, 13, 5, C['leaf'])
    for i, (x, h) in enumerate(((6, 20), (15, 26), (24, 18))):
        box(v, x, 8, 5, x + 1, 9, h, C['white'])
        cols = [(C['coral'], C['sun']), (C['sky'], C['pink']), (C['leaf_l'], C['lilac'] if 'lilac' in C else C['sky'])][i]
        for k in range(4):
            a = math.radians(k * 90 + 20)
            for t in range(1, 6):
                for w in range(0, 3):
                    px = x + math.cos(a) * t - math.sin(a) * w * 0.7
                    pz = h + math.sin(a) * t + math.cos(a) * w * 0.7
                    v.d[(int(round(px)), 7, int(round(pz)))] = cols[k % 2]
        v.d[(x, 6, h)] = C['sun']
    return v


def picket_fence():
    v = Vox()
    for x in range(0, 40, 5):
        box(v, x, 8, 0, x + 3, 10, 16, C['white'])
        box(v, x + 1, 8, 16, x + 2, 10, 18, C['white'])
    for z in (5, 12):
        box(v, 0, 10, z, 38, 11, z + 2, C['cream_d'])
    for x in range(1, 38, 3):
        ball(v, x, 6, 3, 2.2, C['leaf'])  # snug against the pickets
        v.d[(x, 5, 5)] = (C['flower_p'], C['flower_y'], C['flower_b'])[x % 3]
    return v


def wishing_well():
    v = Vox()
    for x in range(0, 26):
        for y in range(0, 26):
            d = math.hypot(x - 12.5, y - 12.5)
            if d <= 12.5:
                for z in range(0, 10):
                    if d >= 9.5:
                        v.d[(x, y, z)] = C['stone'] if (x + y + z) % 4 else C['stone_d']
                    elif z == 6:
                        v.d[(x, y, z)] = X['water']
    for x in (1, 22):
        box(v, x, 11, 10, x + 3, 14, 30, C['wood'])
    box(v, 0, 11, 26, 26, 14, 28, C['wood_d'])
    for z in range(28, 36):
        k = z - 28
        box(v, -2 + k, 6, z, 28 - k, 19, z + 1, C['coral'] if k % 2 == 0 else C['coral_d'])
    box(v, 11, 11, 14, 15, 14, 18, C['wood_l'])  # bucket
    box(v, 12, 12, 18, 14, 13, 26, C['dark'])
    return v


# (title, builder, price idea, group)
IDEAS = [
    ('Blossom tree', blossom_tree, 40, 'Nature'),
    ('Autumn maple', maple_tree, 40, 'Nature'),
    ('Palm tree', palm_tree, 60, 'Nature'),
    ('Flowering bush', flower_bush, 15, 'Nature'),
    ('Sunflower box', sunflowers, 30, 'Nature'),
    ('Toadstools', mushrooms, 20, 'Nature'),
    ('Mossy rocks', mossy_rocks, 15, 'Nature'),
    ('Bamboo clump', bamboo, 50, 'Nature'),
    ('Picnic table', picnic_table, 60, 'Seats'),
    ('Log bench', log_bench, 25, 'Seats'),
    ('Parasol table', parasol_table, 80, 'Seats'),
    ('Hay bales', hay_bales, 20, 'Seats'),
    ('Signpost', signpost, 30, 'Signs & fun'),
    ('Bunny topiary', bunny_topiary, 120, 'Signs & fun'),
    ('Animal fact board', info_board, 45, 'Signs & fun'),
    ('Panda photo board', photo_board, 90, 'Signs & fun'),
    ('Balloon cart', balloon_cart, 150, 'Signs & fun'),
    ('Coin viewer', viewer, 70, 'Signs & fun'),
    ('Bird bath', bird_bath, 45, 'Water & lights'),
    ('Lily pond', lily_pond, 100, 'Water & lights'),
    ('Wishing well', wishing_well, 200, 'Water & lights'),
    ('String lights', string_lights, 60, 'Water & lights'),
    ('Paper lanterns', lantern_post, 55, 'Water & lights'),
    ('Bunting', bunting, 35, 'Water & lights'),
    ('Flower arch', flower_arch, 140, 'Garden'),
    ('Picket fence', picket_fence, 10, 'Garden'),
    ('Pinwheel bed', pinwheels, 30, 'Garden'),
    ('Zoo bin', zoo_bin, 15, 'Garden'),
]


# ------------------------------------------------------------------ third pass (Cam, 21 Dec)
# Same quality bar as the redone lamp post: shaped canopies with light tops and shaded
# undersides, real joinery on wooden pieces, little lived-in details.

def _canopy(v, clumps, cols, seed=1, holes=0.0):
    """Overlapping lumpy clumps: (x, y, z, r). cols = (light, mid, dark, accent or None)."""
    from lib import noise
    light, mid, dark, accent = cols
    for (cx, cy, cz, r) in clumps:
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            for y in range(int(cy - r) - 1, int(cy + r) + 2):
                for z in range(int(cz - r) - 1, int(cz + r) + 2):
                    d = math.sqrt(((x + .5 - cx) / r) ** 2 + ((y + .5 - cy) / r) ** 2 + ((z + .5 - cz) / (r * 0.85)) ** 2)
                    n = noise(x, y, z, 3, seed)
                    if d < 0.8 + 0.28 * n and z >= 0:
                        rel = (z + .5 - cz) / r
                        c = light if rel > 0.35 + 0.2 * (n - 0.5) else (dark if rel < -0.3 else mid)
                        if accent and n > 0.86:
                            c = accent
                        v.d[(x, y, z)] = c


def _trunk(v, pts, r0, r1, col):
    n = len(pts) - 1
    for i in range(n * 6 + 1):
        t = i / (n * 6)
        k = min(int(t * n), n - 1)
        u = t * n - k
        a, b = pts[k], pts[k + 1]
        cx, cy, cz = (a[j] + (b[j] - a[j]) * u for j in range(3))
        r = r0 + (r1 - r0) * t
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            for y in range(int(cy - r) - 1, int(cy + r) + 2):
                for z in range(int(cz - r) - 1, int(cz + r) + 2):
                    if z >= 0 and (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 + (z + .5 - cz) ** 2 <= r * r:
                        v.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def _roots(v, cx, cy, col):
    for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for k in range(3):
            for s in (0, 1):
                v.d[(cx + dx * (2 + k) - (1 if dx < 0 else 0) + (s if dy else 0) - 1, cy + dy * (2 + k) - (1 if dy < 0 else 0) + (s if dx else 0) - 1, max(0, 1 - k // 2))] = col


def _bark(c, d):
    return lambda x, y, z: d if (x + z * 2) % 5 == 0 else c


def round_tree_v2():
    """Zoo Round tree: a sturdy trunk with root flare and two limbs into a full, clumpy crown."""
    v = Vox()
    cx, cy = 16, 16
    col = _bark(C['wood'], C['wood_d'])
    _trunk(v, [(cx, cy, 0), (cx, cy, 12)], 2.3, 1.8, col)
    _trunk(v, [(cx, cy, 9), (cx - 5, cy + 1, 17)], 1.3, 1.0, col)
    _trunk(v, [(cx, cy, 10), (cx + 5, cy - 1, 18)], 1.3, 1.0, col)
    _roots(v, cx, cy, C['wood_d'])
    _canopy(v, [(cx - 5, cy + 1, 20, 7.5), (cx + 5, cy - 1, 21, 7.5), (cx, cy + 2, 26, 8.5), (cx, cy - 4, 22, 6.5)],
            (C['leaf_l'], C['leaf'], C['leaf_d'], None), seed=3)
    return v


def little_tree_v2():
    """Zoo Little tree: a young apple tree on a slim trunk, with red apples."""
    v = Vox()
    cx, cy = 12, 12
    _trunk(v, [(cx, cy, 0), (cx, cy, 12)], 1.2, 1.0, _bark(C['wood'], C['wood_d']))
    _canopy(v, [(cx, cy, 17, 6), (cx - 3, cy + 1, 15, 4), (cx + 3, cy - 1, 15, 4)],
            (C['leaf_l'], C['leaf'], C['leaf_d'], None), seed=5)
    for i in range(7):
        a = i * 2.4
        ax, ay, az = int(cx + 5.6 * math.cos(a)), int(cy + 5.6 * math.sin(a)), 13 + (i * 3) % 7
        for d in ((0, 0, 0), (1, 0, 0), (0, 1, 0), (1, 1, 0), (0, 0, 1), (1, 0, 1), (0, 1, 1), (1, 1, 1)):
            v.d[(ax + d[0], ay + d[1], az + d[2])] = C['red'] if d != (1, 1, 1) else C['red_d']
        v.d[(ax, ay, az + 2)] = C['choc']
    return v


def blossom_tree_v2():
    """Blossom tree: a dark, curving trunk with spreading limbs and soft pink clouds of blossom,
    a few petals scattered round its foot."""
    v = Vox()
    cx, cy = 16, 16
    col = _bark(H('#7a5a4a'), H('#5e4438'))
    _trunk(v, [(cx, cy, 0), (cx + 1, cy, 10), (cx - 1, cy + 1, 15)], 2.0, 1.5, col)
    _trunk(v, [(cx + 1, cy, 10), (cx + 8, cy - 1, 19)], 1.2, 0.9, col)
    _trunk(v, [(cx - 1, cy + 1, 15), (cx - 8, cy + 2, 21)], 1.2, 0.9, col)
    _roots(v, cx, cy, H('#5e4438'))
    _canopy(v, [(cx - 8, cy + 2, 23, 6.5), (cx + 8, cy - 1, 22, 6.5), (cx, cy, 27, 7.5), (cx + 2, cy + 5, 23, 5.5)],
            (H('#ffd6e4'), X['blossom'], X['blossom_d'], C['white']), seed=7)
    for (x, y) in ((6, 9), (25, 22), (9, 25), (27, 8), (20, 4)):
        v.d[(x, y, 0)] = X['blossom']
    return v


def maple_tree_v2():
    """Autumn maple: a tall oval crown in reds, oranges and gold, with leaves fallen at its feet."""
    v = Vox()
    cx, cy = 16, 16
    col = _bark(H('#8a5a3c'), H('#6e4434'))
    _trunk(v, [(cx, cy, 0), (cx, cy, 15)], 2.0, 1.5, col)
    _trunk(v, [(cx, cy, 11), (cx - 4, cy + 2, 19)], 1.1, 0.9, col)
    _roots(v, cx, cy, H('#6e4434'))
    _canopy(v, [(cx, cy, 24, 8.5), (cx - 3, cy + 2, 21, 6.5), (cx + 3, cy - 2, 22, 6.5), (cx, cy, 30, 6.5)],
            (H('#ffc04a'), X['maple'], X['maple_d'], H('#e0523a')), seed=9)
    for (x, y, c) in ((7, 10, H('#e0523a')), (24, 21, X['maple']), (10, 24, H('#ffc04a')), (26, 9, X['maple_d']), (21, 26, H('#e0523a'))):
        v.d[(x, y, 0)] = c
        v.d[(x + 1, y, 0)] = c
    return v


def palm_tree_v2():
    """Palm tree: a curved, ringed trunk with a crown of arching fronds and coconuts."""
    import props_v3 as V3
    w = Vox()
    V3.palm(H('#d8a878'), H('#b88a5a'), 5, h=32, lean=(6, 3))(w, 10, 10)
    v = Vox()
    for (x, y, z), c in w.d.items():
        v.d[(x, y, z - V3.TOP)] = c
    return drop_loose(v)


def bamboo_v2():
    """Bamboo clump: jointed stalks of different heights leaning a little, with leafy sprays."""
    import random as _r
    v = Vox()
    g = [H('#8fcf6a'), H('#7ab85a'), H('#a8dc7a')]
    node = H('#5f8a3a')
    leaf = [H('#5fae4a'), H('#4f9a40'), H('#7cc95f')]
    for i, (x, y, h, lean) in enumerate(((10, 10, 44, -2), (15, 13, 52, 0), (19, 9, 38, 3), (12, 16, 32, -1), (19, 16, 46, 2), (15, 7, 28, 1))):
        r = _r.Random(i)
        for k in range(h):
            px = x + (k * lean) // 16
            c = node if k % 7 == 6 else g[(k // 7) % 3]
            for dx in (0, 1):
                for dy in (0, 1):
                    v.d[(px + dx, y + dy, k)] = c
            if k % 7 == 6 and k > 10:
                sx, sy = r.choice(((1, 0), (-1, 0), (0, 1), (0, -1)))
                for j in range(0, 6):  # from the stalk outwards
                    lx = px + (2 if sx > 0 else -1 if sx < 0 else 0) + sx * j
                    ly = y + (2 if sy > 0 else -1 if sy < 0 else 0) + sy * j
                    lz = k + j // 2
                    if j in (2, 4):  # a step under each rise keeps the leaf in one piece
                        v.d[(lx, ly, lz - 1)] = leaf[j % 3]
                    v.d[(lx, ly, lz)] = leaf[j % 3]
                    v.d[(lx + sy, ly + sx, lz)] = leaf[(j + 1) % 3]
        top = x + (h * lean) // 16
        for j, (dx, dy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (2, 1))):
            v.d[(top + dx, y + dy, h + (1 if j < 4 else 0))] = leaf[j % 3]
    for x in range(7, 23):
        for y in range(5, 20):
            if (x * 3 + y) % 5 == 0:
                v.d[(x, y, 0)] = leaf[(x + y) % 3]
    return v


def park_bench_v2():
    """Zoo Bench: a park bench with wooden slats on curly green cast-iron ends."""
    v = Vox()
    iron, iron_d = H('#2f6b55'), H('#245644')
    W = 22
    for x in (0, 1, W - 2, W - 1):
        for (y, z) in ((0, 0), (0, 1), (1, 2), (1, 3), (1, 4), (5, 0), (5, 1), (5, 2), (5, 3), (5, 4), (6, 5), (6, 6), (6, 7), (6, 8), (6, 9), (6, 10), (6, 11)):
            v.d[(x, y, z)] = iron if x in (0, W - 1) else iron_d
        for (y, z) in ((0, 7), (1, 7), (2, 7), (0, 6), (0, 8), (1, 8)):  # armrest scroll
            v.d[(x, y, z)] = iron
        for y in range(0, 6):
            v.d[(x, y, 5)] = iron
    for x in range(2, W - 2):
        for y in (0, 2, 4):  # seat slats
            for yy in (y, y + 1) if y < 4 else (y,):
                v.d[(x, yy, 5)] = C['wood'] if y % 4 == 0 else C['wood_l']
        for z in (7, 9, 11):  # back slats
            v.d[(x, 6, z)] = C['wood'] if z % 4 == 3 else C['wood_l']
            v.d[(x, 7, z)] = C['wood_d']
    return v


def log_bench_v2():
    """Log bench: a split half-log seat with bark sides and ringed ends, on two stumps."""
    v = Vox()
    for sx in (3, 22):
        for x in range(sx, sx + 6):
            for y in range(2, 9):
                if math.hypot(x + .5 - sx - 3, y + .5 - 5.5) <= 3.2:
                    for z in range(0, 7):
                        v.d[(x, y, z)] = C['wood_d'] if (x + z) % 3 == 0 else C['choc']
    for x in range(0, 31):
        for y in range(0, 11):
            for z in range(7, 12):
                d = math.hypot(y + .5 - 5.5, (z - 6.5) * 1.1)
                if d <= 5.6 and z <= 11:
                    top = z == 11
                    end = x in (0, 30)
                    if top:
                        c = C['wood_l'] if (x // 4) % 2 else C['plank']
                    elif end:
                        c = C['wood_l'] if abs(d - 3) < 0.6 else (C['choc'] if d > 4.8 else C['plank'])
                    else:
                        c = C['choc'] if (x + z) % 4 == 0 else C['wood_d']
                    v.d[(x, y, z)] = c
    return v


def picnic_table_v2():
    """Picnic table: chunky planked top and benches on A-frame legs, a gingham runner, a basket
    and a jug of lemonade."""
    v = Vox()
    plank = lambda x: C['wood'] if (x // 2) % 3 else C['wood_l']
    for x in range(2, 30):
        for y in range(9, 23):
            if (y - 9) % 5 != 4:
                v.d[(x, y, 12)] = plank(y)
        for y in list(range(1, 6)) + list(range(26, 31)):
            if y not in (3, 28):
                v.d[(x, y, 7)] = plank(y + x // 7)
    for lx in (5, 26):  # A-frame legs
        for z in range(0, 12):
            for y in (9 - (11 - z) // 2, 22 + (11 - z) // 2):
                v.d[(lx, y, z)] = C['wood_d']
                v.d[(lx + 1, y, z)] = C['wood_d']
        for y in range(1, 31):
            v.d[(lx, y, 6)] = C['wood_d']
    for x in range(8, 24):  # gingham runner
        for y in range(13, 19):
            v.d[(x, y, 13)] = C['red'] if (x // 2 + y // 2) % 2 else C['white']
    for x in range(9, 14):  # basket
        for y in range(14, 18):
            for z in range(14, 17):
                v.d[(x, y, z)] = C['straw'] if (x + z) % 2 else H('#dcb558')
    for x in (9, 13):
        for z in (17, 18):
            v.d[(x, 16, z)] = H('#a8744a')
    for x in range(10, 13):
        v.d[(x, 16, 19)] = H('#a8744a')
    for z in range(14, 19):  # jug
        for x in (19, 20):
            for y in (15, 16):
                v.d[(x, y, z)] = C['lemon'] if z < 17 else C['glass']
    return v


def sunflowers_v2():
    """Sunflower box: a planked wooden planter with three tall sunflowers, big seed faces ringed
    with petals, leaves on the stems."""
    v = Vox()
    for x in range(0, 26):
        for y in range(4, 13):
            for z in range(0, 6):
                edge = x in (0, 25) or y in (4, 12)
                if edge or z == 0:
                    v.d[(x, y, z)] = C['wood_d'] if z in (0, 5) or x in (0, 25) else (C['wood'] if z % 2 else C['wood_l'])
                elif z == 4:
                    v.d[(x, y, z)] = C['choc']
    for i, (x, h) in enumerate(((5, 26), (13, 32), (20, 22))):
        y = 8
        for z in range(5, h):
            v.d[(x, y, z)] = C['leaf_d']
        for (lz, s) in ((h - 12, 1), (h - 18, -1)):
            for k in range(1, 4):
                v.d[(x + s * k, y, lz + (k > 1))] = C['leaf']
                v.d[(x + s * k, y - 1, lz + (k > 1))] = C['leaf_l']
        fz = h + 3
        for dx in range(-4, 5):
            for dz in range(-4, 5):
                d = math.hypot(dx, dz)
                if d <= 4.4:
                    c = H('#7a4a2a') if d <= 2.0 else (C['sun'] if d > 3.2 or (dx + dz) % 2 else C['sun_d'])
                    v.d[(x + dx, y - 1, fz + dz)] = c
                    if d <= 2.0:
                        v.d[(x + dx, y - 2, fz + dz)] = H('#5e3a22') if (dx + dz) % 2 else H('#7a4a2a')
    return v


def fountain_v2():
    """Zoo Fountain: a round stone basin with a scalloped rim, a fluted pedestal, an upper bowl
    spilling water down, and a little bud finial spouting at the top. Water is part of the mesh."""
    v = Vox()
    st, sd, cr = C['stone'], C['stone_d'], C['cream']
    water, ripple = X['water'], H('#bfe9ff')
    c0 = 14
    for x in range(0, 29):
        for y in range(0, 29):
            d = math.hypot(x + .5 - c0, y + .5 - c0)
            if d <= 14:
                v.d[(x, y, 0)] = sd
                if d > 11.5:
                    for z in range(1, 5):
                        v.d[(x, y, z)] = st if z < 4 else (cr if int(math.degrees(math.atan2(y - c0, x - c0)) // 20) % 2 else st)
                else:
                    v.d[(x, y, 1)] = sd
                    v.d[(x, y, 2)] = ripple if abs(d - 8) < 0.5 or abs(d - 4.5) < 0.5 else water
    for z in range(2, 13):
        r = 2.4 if 3 < z < 11 else 3.2
        for x in range(10, 19):
            for y in range(10, 19):
                if math.hypot(x + .5 - c0, y + .5 - c0) <= r:
                    v.d[(x, y, z)] = sd if (x + y) % 2 and 3 < z < 11 else st
    for x in range(5, 24):  # upper bowl with water and a lip
        for y in range(5, 24):
            d = math.hypot(x + .5 - c0, y + .5 - c0)
            if d <= 7.5:
                v.d[(x, y, 13)] = st
                if d > 6.3:
                    v.d[(x, y, 14)] = cr
                else:
                    v.d[(x, y, 14)] = water
    for a in range(0, 360, 60):  # thin streams spilling over the lip
        x = int(c0 + 7.9 * math.cos(math.radians(a)))
        y = int(c0 + 7.9 * math.sin(math.radians(a)))
        for z in range(3, 13):
            v.d[(x, y, z)] = water if z % 3 else ripple
    for z in range(15, 19):  # finial and spout
        for x in (13, 14):
            for y in (13, 14):
                v.d[(x, y, z)] = st if z < 17 else cr
    for z in range(19, 23):
        v.d[(13, 13, z)] = ripple if z % 2 else C['white']
    return v


def string_lights_v2():
    """String lights: two posts with lantern caps and a drooping wire of chunky glowing bulbs."""
    v = Vox()
    for x in (0, 45):
        box(v, x, 6, 0, x + 2, 8, 32, C['wood'])
        box(v, x - 1, 5, 0, x + 3, 9, 2, C['wood_d'])
        box(v, x - 1, 5, 32, x + 3, 9, 34, C['wood_d'])
    cols = [X['bulb1'], X['bulb2'], X['bulb3'], X['bulb4']]
    for i in range(2, 46):
        t = (i - 1) / 45
        z = int(round(30 - 7 * math.sin(math.pi * t)))
        v.d[(i, 7, z)] = C['dark']
        if i % 4 == 0:
            c = cols[(i // 4) % 4]
            v.d[(i, 7, z - 1)] = C['grey']
            for (dx, dz) in ((0, -2), (1, -2), (0, -3), (1, -3)):
                v.d[(i + dx, 7, z + dz)] = c
            v.d[(i, 6, z - 2)] = c
            v.d[(i, 8, z - 2)] = c
    return v


def paper_lanterns_v2():
    """Paper lanterns: a wooden beam on two posts with three round ribbed lanterns and tassels."""
    v = Vox()
    for x in (3, 28):
        box(v, x, 10, 0, x + 2, 12, 34, C['wood'])
        box(v, x - 1, 9, 0, x + 3, 13, 2, C['wood_d'])
    box(v, 1, 10, 34, 32, 12, 36, C['wood_d'])
    for i, (x, c, c2) in enumerate(((8, X['lantern'], H('#e8785a')), (16, X['lantern2'], H('#f2b84a')), (24, H('#ff9ec4'), H('#f27aa8')))):
        top = 33
        drop = 4 + (i % 2) * 2
        for z in range(top - drop, top + 1):
            v.d[(x, 11, z)] = C['dark']
        cz = top - drop - 5
        for dx in range(-4, 5):
            for dy in range(-4, 5):
                for dz in range(-5, 6):
                    if (dx / 3.4) ** 2 + (dy / 3.4) ** 2 + (dz / 4.6) ** 2 <= 1:
                        v.d[(x + dx, 11 + dy, cz + dz)] = c2 if dz % 3 == 0 else c
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                v.d[(x + dx, 11 + dy, cz + 5)] = C['dark']
                v.d[(x + dx, 11 + dy, cz - 5)] = C['dark']
        for z in range(cz - 9, cz - 5):
            v.d[(x, 11, z)] = c2
    return v


def bunting_v2():
    """Bunting: posts with ball tops and a drooping rope of proper triangle flags."""
    v = Vox()
    for x in (0, 46):
        box(v, x, 6, 0, x + 2, 8, 30, C['wood'])
        ball(v, x + 1, 7, 31, 1.8, C['sun'])
    cols = [C['pink'], C['sky'], C['lemon'], C['mint'], C['coral']]
    for i in range(2, 46):
        t = (i - 1) / 45
        z = int(round(28 - 6 * math.sin(math.pi * t)))
        v.d[(i, 7, z)] = C['cream_d']
        k = (i - 2) % 7
        if k < 5:
            flag = cols[((i - 2) // 7) % len(cols)]
            depth = 7 - abs(k - 2) * 3
            for dz in range(1, max(1, depth) + 1):
                v.d[(i, 7, z - dz)] = flag
    return v


def flower_arch_v2():
    """Flower arch: a white wooden arch with a rounded top, wrapped in leafy climbing roses."""
    v = Vox()
    from lib import noise
    for x in (0, 1, 31, 32):
        for z in range(0, 26):
            v.d[(x, 7, z)] = C['white'] if x in (0, 32) else C['cream_d']
    for i in range(0, 41):
        a = math.pi * i / 40
        x = 16.5 - 16 * math.cos(a)
        z = 25 + 9 * math.sin(a)
        for dx in (0, 1):
            v.d[(int(round(x)) + dx - (1 if i > 20 else 0), 7, int(round(z)))] = C['white']
    leaves = [C['leaf'], C['leaf_d'], C['leaf_l']]
    roses = [C['rose'], C['pink'], C['white'], C['pink_d']]
    pts = [p for p in list(v.d)]
    for (x, y, z) in pts:
        for (dx, dy, dz) in ((0, -1, 0), (0, 1, 0), (1, -1, 1), (-1, 1, 0), (0, -2, 1), (0, 2, -1)):
            n = noise(x + dx, y + dy, z + dz, 2, 5)
            if n > 0.35 and z + dz >= 0 and (x + dx, y + dy, z + dz) not in v.d:
                q = (x + dx) * 7 + (z + dz) * 13 + (y + dy) * 3
                v.d[(x + dx, y + dy, z + dz)] = roses[q % 4] if q % 6 == 0 else leaves[int(n * 30) % 3]
    return v
