"""Tiny Zoo buildings, cosy Animal Crossing style (Cam, 16 Dec): ticket office, toilets,
snack stall, ice cream cart, lemonade cart, cleaner's shed, Animal House and the car-park cars.

Voxels: 16 = 1 block = 5 studs. x right, y depth, z up from the ground (z = 0).
Every building's FRONT faces -y (it becomes +Z in Roblox; the game turns them as needed).
Each design fills its footprint: W x D blocks (W*16 x D*16 voxels) from (0, 0).

Style: soft pastel walls, chunky warm wood frames, thick rounded roofs with a cream trim and a
scalloped edge, round signs with a simple icon, flower boxes, everything a little chipped and
rounded so it reads as a toy.
"""
import math
from lib import Vox, hexc as H

C = {k: H(v) for k, v in dict(
    cream='#fff4e0', cream_d='#f0e0c4', white='#ffffff',
    wood='#c98a52', wood_d='#a76d3e', wood_l='#dda46a', plank='#e2b27a',
    mint='#a8e0c8', mint_d='#86cbb0', teal='#5cc2b8', teal_d='#45a79e',
    coral='#ff9a7a', coral_d='#e97c5e', peach='#ffc9a3',
    pink='#ffb3c7', pink_d='#f08fa9', rose='#f26d8c',
    sky='#9fd0f5', sky_d='#7ab6e6', glass='#d5f0fb', glass_d='#a9dcf2',
    sun='#ffd75e', sun_d='#f1b93c', lemon='#fff07a',
    leaf='#6fbf62', leaf_d='#559e4b', leaf_l='#8fd27a',
    sage='#9cc98e', sage_d='#7fb071',
    stone='#e3d8c6', stone_d='#cdbfa8',
    dark='#4a3b45', grey='#9aa3ad', grey_d='#7d8690', tyre='#3d3842', hub='#e8e3da',
    red='#ee6f6f', red_d='#d85a5a', choc='#8a5a3c', straw='#f2cf6b',
    flower_p='#ff8fb1', flower_y='#ffe066', flower_w='#ffffff', flower_b='#9cc4ff',
).items()}


# ------------------------------------------------------------------ helpers

def box(v, x0, y0, z0, x1, y1, z1, c):
    v.box(x0, y0, z0, x1, y1, z1, c)


def rbox(v, x0, y0, z0, x1, y1, z1, c, r=1):
    """box with its vertical edges rounded off by r voxels"""
    for x in range(x0, x1):
        for y in range(y0, y1):
            dx = min(x - x0, x1 - 1 - x)
            dy = min(y - y0, y1 - 1 - y)
            if dx < r and dy < r and (r - dx) + (r - dy) > r:
                continue
            for z in range(z0, z1):
                v.d[(x, y, z)] = c(x, y, z) if callable(c) else c


def walls(v, x0, y0, x1, y1, z0, z1, c, r=1):
    """hollow walls (1 voxel thick) with rounded corners"""
    rbox(v, x0, y0, z0, x1, y1, z1, c, r)
    v.erase(x0 + 1, y0 + 1, z0 + 1, x1 - 1, y1 - 1, z1)


def disc_xz(v, cx, y, cz, r, c, ring=None):
    """a round sign facing -y (in the x-z plane at depth y)"""
    for x in range(cx - r, cx + r + 1):
        for z in range(cz - r, cz + r + 1):
            d = math.hypot(x - cx, z - cz)
            if d <= r + 0.3:
                v.d[(x, y, z)] = ring if (ring and d > r - 1.1) else c


def icon(v, rows, x0, y, z0, palette):
    """pixel icon: rows top to bottom, each char a palette key ('.' = none), drawn facing -y"""
    for r, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                v.d[(x0 + i, y, z0 + len(rows) - 1 - r)] = palette[ch]


def flowers(v, x0, x1, y, z, seed=0):
    """a little flower box: wood trough with leaves and flowers on top"""
    box(v, x0, y - 2, z, x1, y + 1, z + 2, C['wood_d'])
    cols = [C['flower_p'], C['flower_y'], C['flower_w'], C['flower_b']]
    for x in range(x0, x1):
        for yy in (y - 2, y - 1, y):
            v.d[(x, yy, z + 2)] = C['leaf'] if (x + yy + seed) % 3 else C['leaf_d']
        if (x + seed) % 3 == 0:
            v.d[(x, y - 1, z + 3)] = cols[(x // 3 + seed) % 4]


def scallop(v, x0, x1, y, z_top, c1, c2, stripe=4, depth=3):
    """an awning edge hanging at depth y: stripes, with a round scallop under each stripe"""
    for x in range(x0, x1):
        i = (x - x0) // stripe
        c = c1 if i % 2 == 0 else c2
        k = (x - x0) % stripe
        mid = (stripe - 1) / 2
        hang = depth - (1 if abs(k - mid) > stripe / 2 - 1 else 0)
        for z in range(z_top - hang, z_top + 1):
            v.d[(x, y, z)] = c


def awning(v, x0, x1, y_wall, z_top, out, c1, c2, stripe=4):
    """striped awning sloping down and out (towards -y) from the wall, with a scalloped lip"""
    for k in range(out):
        z = z_top - k // 2
        for x in range(x0, x1):
            i = (x - x0) // stripe
            v.d[(x, y_wall - 1 - k, z)] = c1 if i % 2 == 0 else c2
    scallop(v, x0, x1, y_wall - out, z_top - (out - 1) // 2 - 1, c1, c2, stripe, 2)


def gable_roof(v, x0, x1, y0, y1, z0, c, c2, trim, over=2):
    """pitched roof, ridge along x, stepped in y, with overhang and a cream trim on the front edge"""
    depth = y1 - y0 + 2 * over
    steps = depth // 2
    for k in range(steps + 1):
        ya, yb = y0 - over + k, y1 + over - k
        if ya >= yb:
            break
        for x in range(x0 - over, x1 + over):
            for y in range(ya, yb):
                v.d[(x, y, z0 + k)] = c if (x + k) % 5 else c2
        # trim along the eaves (bottom layer only)
        if k == 0:
            for x in range(x0 - over, x1 + over):
                v.d[(x, ya, z0)] = trim
                v.d[(x, yb - 1, z0)] = trim
    return z0 + steps


def loaf_roof(v, x0, x1, y0, y1, z0, c, c2, trim, over=2, height=8):
    """rounded 'bread loaf' roof: a quarter-circle profile front to back"""
    cy = (y0 + y1) / 2
    half = (y1 - y0) / 2 + over
    for y in range(y0 - over, y1 + over):
        t = (y + 0.5 - cy) / half
        h = int(round(height * math.sqrt(max(0.0, 1 - t * t)))) + 1
        for x in range(x0 - over, x1 + over):
            for z in range(z0, z0 + h):
                v.d[(x, y, z)] = trim if z == z0 else (c if (x // 4 + z) % 2 else c2)
    return z0 + height + 1


def window(v, x0, z0, w, h, y, frame, glass=C['glass'], shine=C['white']):
    """window set into a wall at depth y (front wall), frame round it"""
    for x in range(x0 - 1, x0 + w + 1):
        for z in range(z0 - 1, z0 + h + 1):
            edge = x in (x0 - 1, x0 + w) or z in (z0 - 1, z0 + h)
            v.d[(x, y, z)] = frame if edge else glass
    v.d[(x0 + 1, y, z0 + h - 2)] = shine
    v.d[(x0 + 2, y, z0 + h - 2)] = shine
    v.d[(x0 + 1, y, z0 + h - 3)] = shine


def round_window(v, cx, cz, r, y, frame):
    disc_xz(v, cx, y, cz, r, C['glass'], frame)
    v.d[(cx - 1, y, cz + 1)] = C['white']


def door(v, x0, w, h, y, c, knob=C['sun']):
    for x in range(x0, x0 + w):
        for z in range(1, h):
            top = z >= h - 2 and x in (x0, x0 + w - 1)
            if not top:
                v.d[(x, y, z)] = c
    v.d[(x0 + w - 2, y - 1, h // 2)] = knob


def lantern(v, x, y, z):
    box(v, x, y, z, x + 2, y + 2, z + 1, C['dark'])
    box(v, x, y, z + 1, x + 2, y + 2, z + 4, C['sun'])
    box(v, x, y, z + 4, x + 2, y + 2, z + 5, C['dark'])


def base_slab(v, W, D, c=C['stone'], c2=C['stone_d']):
    """a low paved step under a building, fills the footprint"""
    rbox(v, 0, 0, 0, W, D, 1, lambda x, y, z: c if (x // 4 + y // 4) % 2 else c2, 2)


# ------------------------------------------------------------------ icons

ICON_TICKET = [
    '..yyyyyyyyyy..',
    '.yyyyyyyyyyyy.',
    'yyccccccccccyy',
    '.ycccrrcccccy.',
    '.yccrrrrccccy.',
    'yyccrrrrcccyyy',
    '.ycccrrccccccy',
    '.yyyyyyyyyyyy.',
    '..yyyyyyyyyy..',
]
ICON_PRETZEL = [
    '.bbb..bbb.',
    'b...bb...b',
    'b...bb...b',
    '.b.b..b.b.',
    '..b....b..',
    '.b.bbbb.b.',
    '.bb....bb.',
]
ICON_CONE = [
    '..ppp..',
    '.ppppp.',
    'pppwppp',
    '.ttttt.',
    '..ttt..',
    '..ttt..',
    '...t...',
]
ICON_LEMON = [
    '..yyy..',
    '.yywyy.',
    'yywwwyy',
    'ywwwwwy',
    'yywwwyy',
    '.yywyy.',
    '..yyy..',
]
ICON_HEART = [
    '.rr.rr.',
    'rrrrrrr',
    'rrrrrrr',
    '.rrrrr.',
    '..rrr..',
    '...r...',
]
ICON_BROOM = [
    '....w',
    '...w.',
    '..w..',
    '.yy..',
    'yyyy.',
    'yyyy.',
]
ICON_MAN = ['.d.', 'ddd', '.d.', 'd.d']
ICON_LADY = ['.d.', 'ddd', 'ddd', 'd.d']


# ------------------------------------------------------------------ buildings

def ticket_office():
    """32 x 22 voxels (10 x 7 studs). The window faces -y (towards the car park)."""
    v = Vox()
    W, D = 32, 22
    wall = lambda x, y, z: C['mint'] if (x + z) % 7 else C['mint_d']
    # wooden plinth, mint walls, chunky corner posts
    rbox(v, 0, 0, 0, W, D, 3, C['wood_d'], 2)
    walls(v, 1, 1, W - 1, D - 1, 3, 24, wall, 2)
    for x, y in ((1, 1), (W - 3, 1), (1, D - 3), (W - 3, D - 3)):
        box(v, x, y, 3, x + 2, y + 2, 25, C['wood'])
    # big service window with a wooden counter and a flower box underneath
    v.erase(5, 1, 11, W - 5, 2, 21)
    box(v, 5, 3, 11, W - 5, 4, 21, C['glass'])
    for x in range(6, W - 6, 6):
        box(v, x, 3, 11, x + 1, 4, 21, C['cream'])
    box(v, 4, -1, 10, W - 4, 3, 11, C['plank'])
    flowers(v, 6, W - 6, 0, 6, seed=2)
    # cream window frame
    for x in range(4, W - 4):
        v.d[(x, 1, 21)] = C['cream']
    for z in range(10, 22):
        v.d[(4, 1, z)] = C['cream']
        v.d[(W - 5, 1, z)] = C['cream']
    # side door with a round window
    for y in range(7, 15):
        for z in range(3, 19):
            v.d[(W - 1, y, z)] = C['coral_d'] if y in (7, 14) else C['coral']
    v.d[(W, 12, 10)] = C['sun']
    # striped awning over the window
    awning(v, 3, W - 3, 1, 26, 6, C['coral'], C['cream'])
    # loaf roof with a cream trim
    top = loaf_roof(v, 0, W, 0, D, 25, C['coral'], C['coral_d'], C['cream'], over=2, height=7)
    # round sign on the roof with a ticket
    cx = W // 2
    box(v, cx - 1, 10, top - 1, cx + 1, 12, top + 3, C['wood_d'])
    disc_xz(v, cx, 10, top + 10, 9, C['cream'], C['wood'])
    icon(v, ICON_TICKET, cx - 7, 9, top + 6, {'y': C['sun'], 'c': C['cream'], 'r': C['coral']})
    lantern(v, -1, 4, 16)
    return v


def toilets():
    """2 x 2 blocks: a little cottage with two doors (blue and pink)."""
    v = Vox()
    W = D = 32
    base_slab(v, W, D)
    wall = lambda x, y, z: C['cream'] if (z // 3) % 2 else C['cream_d']
    walls(v, 2, 6, W - 2, D - 2, 1, 24, wall, 2)
    box(v, 3, 7, 1, W - 3, D - 3, 2, C['stone'])
    # timber frame
    for x in (2, W // 2 - 1, W - 3):
        box(v, x, 5, 1, x + 1, 6, 24, C['wood'])
    box(v, 2, 5, 23, W - 2, 6, 24, C['wood'])
    # doors with round plaques
    for x0, col, col_d, fig in ((5, C['sky'], C['sky_d'], ICON_MAN), (W - 13, C['pink'], C['pink_d'], ICON_LADY)):
        for x in range(x0, x0 + 8):
            for z in range(2, 17):
                if z >= 15 and x in (x0, x0 + 7):
                    continue
                v.d[(x, 5, z)] = col_d if x in (x0, x0 + 7) else col
        v.d[(x0 + 6, 4, 9)] = C['sun']
        disc_xz(v, x0 + 4, 4, 13, 2, C['white'], col_d)
        icon(v, fig, x0 + 3, 3, 11, {'d': C['dark']})
    # little round window up top
    round_window(v, W // 2, 19, 2, 5, C['wood'])
    # teal pitched roof
    top = gable_roof(v, 2, W - 2, 6, D - 2, 24, C['teal'], C['teal_d'], C['cream'], over=3)
    # chimney
    box(v, W - 8, 20, 24, W - 5, 23, top + 3, C['coral_d'])
    # hedges with flowers either side
    for x0 in (0, W - 4):
        rbox(v, x0, 0, 1, x0 + 4, 5, 5, C['leaf'], 1)
        v.d[(x0 + 1, 1, 5)] = C['flower_p']
        v.d[(x0 + 2, 3, 5)] = C['flower_w']
    # sign board over the doors
    box(v, W // 2 - 6, 4, 20, W // 2 + 6, 5, 23, C['white'])
    icon(v, ['d.d.d.ddd', 'd.d.d.d..', 'ddddd.ddd'], W // 2 - 4, 3, 20, {'d': C['teal_d']})
    return v


def snack_stall():
    """2 x 2 blocks: a wooden market stall with a scalloped awning and a pretzel sign."""
    v = Vox()
    W = D = 32
    base_slab(v, W, D)
    plank = lambda x, y, z: C['plank'] if (z // 2) % 2 else C['wood_l']
    # counter box at the front, back wall
    rbox(v, 3, 6, 1, W - 3, 13, 11, plank, 1)
    box(v, 2, 5, 11, W - 2, 14, 12, C['wood'])
    walls(v, 3, 13, W - 3, D - 3, 1, 22, C['peach'], 2)
    # posts
    for x in (3, W - 4):
        for y in (6, D - 4):
            box(v, x, y, 1, x + 1, y + 1, 24, C['wood_d'])
    # treats on the counter
    for x, c, h in ((7, C['straw'], 2), (11, C['pink'], 3), (16, C['choc'], 2), (21, C['mint'], 3), (25, C['straw'], 2)):
        box(v, x, 8, 12, x + 2, 10, 12 + h, c)
    # menu board on the side
    box(v, W - 2, 18, 4, W - 1, 26, 12, C['dark'])
    for z in (6, 8, 10):
        box(v, W - 1, 19, z, W, 25, z + 1, C['cream'])
    # awning: red and cream stripes, scalloped all along the front
    for y in range(4, D - 2):
        z = 24 - max(0, 8 - y) // 3
        for x in range(1, W - 1):
            v.d[(x, y, z)] = C['red'] if ((x - 1) // 4) % 2 == 0 else C['cream']
    scallop(v, 1, W - 1, 3, 23, C['red'], C['cream'], 4, 3)
    # roof sign: a big pretzel on a round board
    cx = W // 2
    box(v, cx - 1, 16, 25, cx + 1, 18, 28, C['wood_d'])
    disc_xz(v, cx, 16, 35, 8, C['cream'], C['wood'])
    icon(v, ICON_PRETZEL, cx - 5, 15, 31, {'b': C['wood']})
    flowers(v, 4, 12, 4, 1, seed=1)
    return v


def ice_cream_cart():
    """1 x 1 block: a pink cart on two wheels with a striped parasol and a giant cone."""
    v = Vox()
    W = D = 16
    rbox(v, 1, 4, 3, W - 1, D - 3, 10, C['pink'], 1)
    box(v, 1, 4, 10, W - 1, D - 3, 11, C['white'])
    box(v, 2, 3, 5, W - 2, 4, 9, C['pink_d'])
    for x in (2, 5, 8, 11):
        v.d[(x + 1, 3, 7)] = C['white']
    # wheels (round-ish)
    for x in (0, W - 2):
        for y, z in ((7, 1), (8, 1), (6, 2), (9, 2), (6, 3), (9, 3), (7, 4), (8, 4), (7, 2), (8, 2), (7, 3), (8, 3)):
            v.d[(x, y, z)] = C['tyre'] if (y, z) not in ((7, 2), (8, 2), (7, 3), (8, 3)) else C['hub']
            v.d[(x + 1, y, z)] = C['tyre']
    # handle
    box(v, 3, D - 3, 8, W - 3, D - 2, 9, C['wood_d'])
    # parasol
    box(v, 7, 9, 11, 9, 11, 22, C['white'])
    for y in range(2, 17):
        for x in range(0, 16):
            d = math.hypot(x - 7.5, y - 9.5)
            if d < 8.3:
                z = 22 - int(d // 3)
                v.d[(x, y, z)] = C['mint'] if int(math.degrees(math.atan2(y - 9.5, x - 7.5)) // 45) % 2 else C['white']
    v.d[(7, 9, 23)] = C['pink']; v.d[(8, 10, 23)] = C['pink']
    # giant cone on the counter
    icon(v, ICON_CONE, 5, 4, 11, {'p': C['pink'], 'w': C['white'], 't': C['straw']})
    icon(v, ICON_CONE, 5, 5, 11, {'p': C['pink'], 'w': C['white'], 't': C['straw']})
    return v


def lemonade_cart():
    """1 x 1 block: a yellow cart with a lemon-slice parasol and a jug of lemonade."""
    v = Vox()
    W = D = 16
    rbox(v, 1, 4, 3, W - 1, D - 3, 10, C['sun'], 1)
    box(v, 1, 4, 10, W - 1, D - 3, 11, C['white'])
    box(v, 2, 3, 5, W - 2, 4, 9, C['sun_d'])
    icon(v, ICON_LEMON, 4, 2, 3, {'y': C['sun_d'], 'w': C['lemon']})
    for x in (0, W - 2):
        for y, z in ((7, 1), (8, 1), (6, 2), (9, 2), (6, 3), (9, 3), (7, 4), (8, 4), (7, 2), (8, 2), (7, 3), (8, 3)):
            v.d[(x, y, z)] = C['tyre'] if (y, z) not in ((7, 2), (8, 2), (7, 3), (8, 3)) else C['hub']
            v.d[(x + 1, y, z)] = C['tyre']
    box(v, 3, D - 3, 8, W - 3, D - 2, 9, C['wood_d'])
    # jug and cups
    box(v, 3, 6, 11, 6, 9, 16, C['glass'])
    box(v, 3, 6, 11, 6, 9, 14, C['lemon'])
    box(v, 6, 7, 14, 7, 8, 15, C['glass_d'])
    for x in (9, 12):
        box(v, x, 6, 11, x + 2, 8, 13, C['white'])
    # parasol: lemon slice
    box(v, 7, 10, 11, 9, 12, 22, C['white'])
    for y in range(2, 17):
        for x in range(0, 16):
            d = math.hypot(x - 7.5, y - 9.5)
            if d < 8.3:
                z = 22 - int(d // 3)
                rind = d > 7.2
                seg = int(math.degrees(math.atan2(y - 9.5, x - 7.5)) // 60) % 2
                v.d[(x, y, z)] = C['sun_d'] if rind else (C['lemon'] if seg else C['white'])
    return v


def cleaner_shed():
    """1 x 1 block: a sage garden shed with a round window, a broom and a bucket."""
    v = Vox()
    W = D = 16
    plank = lambda x, y, z: C['sage'] if x % 3 else C['sage_d']
    walls(v, 1, 4, W - 1, D - 1, 0, 15, plank, 1)
    door(v, 4, 6, 13, 4, C['cream'])
    round_window(v, 12, 10, 1, 4, C['wood'])
    top = gable_roof(v, 1, W - 1, 4, D - 1, 15, C['wood'], C['wood_d'], C['cream'], over=1)
    # broom leaning by the door and a bucket
    for z in range(1, 13):
        v.d[(1 + z // 6, 2, z)] = C['wood_l']
    box(v, 0, 1, 0, 3, 3, 3, C['straw'])
    box(v, 11, 1, 0, 14, 3, 3, C['sky_d'])
    box(v, 11, 1, 3, 14, 3, 4, C['grey'])
    # little sign with a broom
    box(v, 5, 3, top - 3, 11, 4, top + 2, C['white'])
    icon(v, ICON_BROOM, 6, 2, top - 3, {'w': C['wood'], 'y': C['straw']})
    return v


def animal_house():
    """2 x 2 blocks: a cosy little barn with a heart window and hay."""
    v = Vox()
    W = D = 32
    base_slab(v, W, D, C['straw'], C['sun_d'])
    plank = lambda x, y, z: C['red'] if x % 4 else C['red_d']
    walls(v, 2, 6, W - 2, D - 2, 1, 22, plank, 2)
    # white trim and big doors
    for x in range(8, W - 8):
        for z in range(1, 16):
            cross = abs((x - 8) - (z - 1)) <= 0 or abs((W - 9 - x) - (z - 1)) <= 0
            v.d[(x, 5, z)] = C['white'] if (x in (8, W // 2 - 1, W // 2, W - 9) or z in (1, 15) or cross) else C['wood']
    disc_xz(v, W // 2, 5, 19, 3, C['cream'], C['white'])
    icon(v, ICON_HEART, W // 2 - 3, 4, 17, {'r': C['rose']})
    top = gable_roof(v, 2, W - 2, 6, D - 2, 22, C['dark'], C['grey_d'], C['white'], over=2)
    # hay bales
    for x0 in (0, W - 6):
        rbox(v, x0, 0, 1, x0 + 6, 4, 5, C['straw'], 1)
        box(v, x0, 0, 3, x0 + 6, 4, 4, C['sun_d'])
    return v


def car(body, body_d, roof=None):
    """bubbly toy car, 16 wide x 30 long, facing +y (front at high y)"""
    v = Vox()
    roof = roof or C['cream']
    glass, glass_d = C['glass'], C['glass_d']
    # body: rounded box
    rbox(v, 1, 0, 2, 15, 30, 9, lambda x, y, z: body_d if z < 4 else body, 3)
    # cabin, a bit narrower, rounded
    rbox(v, 2, 7, 9, 14, 22, 15, body, 3)
    rbox(v, 2, 8, 10, 14, 21, 14, glass, 2)
    for z in range(10, 14):
        v.d[(2, 14, z)] = body; v.d[(13, 14, z)] = body  # door pillar
    rbox(v, 3, 8, 15, 13, 21, 16, roof, 2)  # cream roof cap
    # round headlights and smile grille at the front, tail lights at the back
    for x in (3, 11):
        box(v, x, 29, 5, x + 2, 30, 7, C['lemon'])
    box(v, 6, 29, 4, 10, 30, 5, C['dark'])
    for x in (3, 11):
        box(v, x, 0, 5, x + 2, 1, 7, C['red'])
    # bumpers
    box(v, 2, 29, 2, 14, 31, 3, C['hub'])
    box(v, 2, -1, 2, 14, 1, 3, C['hub'])
    # big round wheels
    for yy in (4, 21):
        for xx in (0, 13):
            for dy in range(6):
                for dz in range(6):
                    if math.hypot(dy - 2.5, dz - 2.5) <= 3.0:
                        hub = math.hypot(dy - 2.5, dz - 2.5) <= 1.2
                        for dx in range(3):
                            v.d[(xx + dx, yy + dy, dz)] = C['hub'] if (hub and dx == (0 if xx == 0 else 2)) else C['tyre']
    return v


def airplane():
    """Chubby toy airplane (Cam, 16 Dec: much more squashed, cute and cosy). Nose at HIGH y
    (it becomes -Z in Roblox, like the old block plane), wheels on z = 0, centred on x = 32.
    A round cream bean of a body with a sky stripe, a big smiley windscreen, portholes,
    short rounded coral wings, a heart on the tail fin and a sunny two-blade propeller."""
    v = Vox()
    cx, cy, cz = 32, 24, 15
    a, b, c = 12.5, 22.0, 11.0
    glass, frame = C['glass'], C['white']
    ports = [(12, cz + 2), (18, cz + 2), (24, cz + 2)]

    def body_col(x, y, z):
        dx, dy, dz = (x + 0.5 - cx) / a, (y + 0.5 - cy) / b, (z + 0.5 - cz) / c
        # a squashed super-ellipsoid: fuller than a plain egg, so it reads chubby
        if abs(dx) ** 2.4 + abs(dy) ** 2.2 + abs(dz) ** 2.4 > 1.0:
            return None
        if 0.38 < dy < 0.74 and 0.14 < dz < 0.7 and abs(dx) < 0.72:  # windscreen on the front top
            edge = dy < 0.43 or dy > 0.69 or dz < 0.2 or abs(dx) > 0.64
            shine = abs((dx * 3) - (dz * 2) + 0.3) < 0.18
            return C['sky_d'] if edge else (frame if shine else C['glass_d'])
        if dy > 0.87:
            return C['coral']  # rosy nose cap
        for py, pz in ports:
            if abs(dx) > 0.7:
                r = math.hypot(y + 0.5 - py, z + 0.5 - pz)
                if r <= 2.0:
                    return C['glass_d']
                if r <= 2.9:
                    return C['sky_d']
        if -0.2 <= dz <= 0.02:
            return C['sky']  # stripe
        return C['cream'] if dz > -0.45 else C['cream_d']

    v.box(cx - 13, cy - 23, cz - 12, cx + 14, cy + 23, cz + 12, body_col)
    # door on the left (low x) side, a rounded coral outline with a porthole
    for y in range(4, 10):
        for z in range(cz - 6, cz + 4):
            top = z >= cz + 2 and (y in (4, 9))
            edge = y in (4, 9) or z in (cz - 6, cz + 3)
            for x in range(cx - 14, cx - 9):
                if (x, y, z) in v.d and (x - 1, y, z) not in v.d and not top:
                    v.d[(x, y, z)] = C['coral_d'] if edge else C['coral']
    # stubby rounded wings through the body, with a darker trailing edge
    rbox(v, 2, 22, cz - 3, 62, 35, cz + 1, lambda x, y, z: C['coral_d'] if y < 24 else C['coral'], 6)
    # little tail wings and a round fin with a heart on each side
    rbox(v, cx - 12, 1, cz + 3, cx + 13, 9, cz + 6, lambda x, y, z: C['coral_d'] if y < 3 else C['coral'], 4)
    for x in range(cx - 1, cx + 2):
        for y in range(0, 12):
            for z in range(cz + 4, cz + 20):
                if math.hypot(y - 5.5, max(0, z - (cz + 14))) <= 6.0 and y <= 10 - max(0, (z - cz - 6)) // 3 + 4:
                    v.d[(x, y, z)] = C['coral']
    heart = ['.##.##.', '#######', '#######', '.#####.', '..###..', '...#...']
    for i, row in enumerate(heart):
        for j, ch in enumerate(row):
            if ch == '#':
                for x in (cx - 2, cx + 2):
                    v.d[(x, 2 + j, cz + 16 - i)] = C['white']
    # propeller: dark nose button and two chunky sun-yellow blades
    for x in range(cx - 2, cx + 3):
        for z in range(cz - 2, cz + 3):
            for y in range(cy + 22, cy + 25):
                if math.hypot(x - cx, z - cz) <= 2.4:
                    v.d[(x, y, z)] = C['dark']
    for y in range(cy + 24, cy + 26):
        for z in range(cz - 10, cz + 11):
            w = 2 if abs(z - cz) > 7 else 1
            for x in range(cx - w, cx + w + 1):
                v.d[(x, y, z)] = C['sun'] if abs(z - cz) > 2 else C['dark']
    # chunky wheels in rounded "trousers" under the wings, and a tiny tail wheel
    def wheel(x0, y0, r):
        for x in range(x0, x0 + 3):
            for y in range(y0 - r, y0 + r + 1):
                for z in range(0, 2 * r + 1):
                    d = math.hypot(y - y0, z - r)
                    if d <= r + 0.3:
                        v.d[(x, y, z)] = C['hub'] if d <= r * 0.45 and x in (x0, x0 + 2) else C['tyre']
    for x0 in (cx - 11, cx + 9):
        wheel(x0, 28, 3)
        rbox(v, x0 - 1, 25, 5, x0 + 4, 32, cz - 2, C['coral'], 2)
    wheel(cx - 1, 6, 2)
    box(v, cx - 1, 5, 4, cx + 2, 8, cz - 4, C['grey'])
    return v


CAR_COLOURS = [
    ('Mint', '#8fdcc2', '#6fc6aa'),
    ('Coral', '#ff9e8c', '#ec8170'),
    ('Sunny', '#ffd66b', '#f2bd45'),
    ('Sky', '#9cc6ff', '#7eaaf0'),
    ('Lilac', '#cfb0f2', '#b694e0'),
]


# name -> (builder, footprint blocks W, D, collide)
BUILDINGS = [
    ('Bld_TicketOffice', ticket_office, 'box'),
    ('Bld_Toilets', toilets, 'box'),
    ('Bld_SnackStall', snack_stall, 'box'),
    ('Bld_IceCream', ice_cream_cart, 'box'),
    ('Bld_Lemonade', lemonade_cart, 'box'),
    ('Bld_CleanerShed', cleaner_shed, 'box'),
    ('Bld_AnimalHouse', animal_house, 'box'),
    ('Bld_Airplane', airplane, 'box'),
]
