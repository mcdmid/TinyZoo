"""Zoo decoration ideas (Cam, 16 Dec: "significantly more decoration suggestions").

Voxel concepts in the cosy building style (16 voxels = 1 block = 5 studs, z up, front -y).
Rendered as a labelled sheet by blender/render_decor_ideas.py. Once Cam picks favourites
they can join Config.ZooDecor (same builders, exported like the buildings).
"""
import math
from lib import Vox, hexc as H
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
    return v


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
        ball(v, x, 5, 3, 2.2, C['leaf'])
        v.d[(x, 3, 5)] = (C['flower_p'], C['flower_y'], C['flower_b'])[x % 3]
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
