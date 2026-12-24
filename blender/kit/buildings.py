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
from lib import Vox, hexc as H, noise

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
    """2 x 2 blocks: a wooden market stall with a scalloped awning and a giant hot dog on the roof."""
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
    box(v, W - 3, 18, 4, W - 2, 26, 12, C['dark'])  # flat on the wall
    for z in (6, 8, 10):
        box(v, W - 2, 19, z, W - 1, 25, z + 1, C['cream'])
    # awning: red and cream stripes, scalloped all along the front
    for y in range(4, D - 2):
        z = 24 - max(0, 8 - y) // 3
        for x in range(1, W - 1):
            v.d[(x, y, z)] = C['red'] if ((x - 1) // 4) % 2 == 0 else C['cream']
    scallop(v, 1, W - 1, 3, 23, C['red'], C['cream'], 4, 3)
    # a giant hot dog on the roof (21 Dec: the old pretzel board read as a sad face)
    for x in (9, 22):
        box(v, x, 14, 25, x + 1, 18, 27, C['wood_d'])
    for x in range(5, 27):
        end = 1 if x in (5, 26) else 0
        for y in range(10, 22):
            for z in range(27, 33):
                d = math.hypot(y + 0.5 - 16, (z + 0.5 - 32) / 0.9)
                if d < 6 - end and not (abs(y + 0.5 - 16) < 2.4 and z > 29):
                    v.d[(x, y, z)] = H_BUN if z > 28 else H_BUN_D
    for x in range(2, 30):
        rad = 2.0 if x in (2, 29) else 2.8
        for y in range(12, 20):
            for z in range(29, 37):
                if math.hypot(y + 0.5 - 16, z + 0.5 - 33) < rad:
                    v.d[(x, y, z)] = C['red_d'] if z < 33 else C['red']
    for x in range(4, 28):  # a wiggle of mustard along the top
        y = 15 + (0, 1, 1, 0, -1, -1)[x % 6]
        top = max(z for z in range(29, 38) if (x, y, z) in v.d)
        v.d[(x, y, top + 1)] = v.d[(x, y + 1, top + 1)] = C['sun']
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


H_BUN, H_BUN_D = H('#f0b868'), H('#d99a48')


def _canopy(v, a, b, z=19):
    """A 1 x 1 stall's striped canopy, stepped up to a flat top at z + 3, scallops all round."""
    def stripe(x, y, z_):
        return a if ((x + 1) // 3) % 2 == 0 else b
    rbox(v, -1, 0, z, 17, 17, z + 1, stripe, 1)
    rbox(v, 0, 1, z + 1, 16, 16, z + 2, stripe, 1)
    rbox(v, 2, 3, z + 2, 14, 14, z + 3, stripe, 1)
    for x in range(0, 16):
        if x % 3 == 0:
            for y in (0, 16):
                v.d[(x, y, z - 1)] = stripe(x, y, z)
    for y in range(1, 16):
        for x in (-1, 16):
            v.d[(x, y, z)] = a if (y // 3) % 2 == 0 else b
            if y % 3 == 1:
                v.d[(x, y, z - 1)] = v.d[(x, y, z)]


def ice_cream_cart_v2():
    """1 x 1 block (21 Dec, to match the new stalls): a pink cart on big wheels, a glass freezer
    of ice cream tubs under a mint canopy, and a giant two-scoop cone on the roof."""
    from zoo_more import ball, wheel_x, X  # zoo_more imports this module
    v = Vox()
    white, pink, pink_d = C['white'], C['pink'], C['pink_d']
    rbox(v, 1, 3, 2, 15, 15, 10, pink, 1)
    box(v, 1, 3, 2, 15, 15, 3, pink_d)
    box(v, 3, 2, 4, 13, 3, 9, white)  # front panel with a row of little lollies
    for x, c in ((4, X['berry']), (7, C['mint_d']), (10, X['mango'])):
        box(v, x, 1, 6, x + 2, 2, 8, c)
        v.d[(x, 1, 5)] = C['wood_l']
    for x in (0, 15):
        wheel_x(v, x, 9, 3, 3, hub=C['sun'])
    # counter, then a glass-fronted freezer with six tubs
    rbox(v, 0, 1, 10, 16, 16, 11, white, 1)
    box(v, 2, 5, 11, 14, 13, 12, C['sky'])
    flav = [X['berry'], C['cream'], C['choc'], C['mint'], X['mango'], X['lilac']]
    for i, c in enumerate(flav):
        x0, y0 = 2 + (i % 3) * 4, 5 + (i // 3) * 4
        box(v, x0, y0, 12, x0 + 4, y0 + 4, 13, C['grey'])
        box(v, x0 + 1, y0 + 1, 12, x0 + 3, y0 + 3, 14, c)
    for x in range(2, 14):
        for z in (12, 13):
            v.d[(x, 4, z)] = C['glass']
        v.d[(x, 4, 14)] = white
    for x in (1, 14):
        for y in (3, 14):
            box(v, x, y, 11, x + 1, y + 1, 19, white)
    _canopy(v, C['mint'], white)
    # the cone: waffle, narrow at the bottom, then two scoops with drips and a cherry
    for z in range(22, 32):
        rad = 1.4 + (z - 22) * 0.36
        for x in range(2, 14):
            for y in range(3, 15):
                if math.hypot(x + 0.5 - 8, y + 0.5 - 9) < rad:
                    v.d[(x, y, z)] = H_BUN_D if (x + z) % 3 == 0 or (x - z) % 3 == 0 else H_BUN
    ball(v, 8, 9, 34, 5.3, pink, 0.85)
    for x, y in ((4, 6), (8, 3), (12, 7), (11, 12), (5, 12)):
        box(v, x, y, 30, x + 1, y + 1, 32, pink)
    ball(v, 8, 9, 40, 4.4, C['cream'], 0.9)
    for (x, y, z), c in list(v.d.items()):  # sprinkles on the top scoop
        if c == C['cream'] and z > 39 and (x * 5 + y * 3 + z * 7) % 11 == 0:
            v.d[(x, y, z)] = (X['berry'], C['sky_d'], C['sun'])[(x + y) % 3]
    ball(v, 8, 9, 45, 1.6, C['red'])
    return v


def lemonade_cart_v2():
    """1 x 1 block (21 Dec, to match the new stalls): a wooden lemonade stand with crates of
    lemons, a big glass dispenser and a giant slice of lemon on the roof."""
    from zoo_more import X  # zoo_more imports this module
    v = Vox()
    white, sun, sun_d, wood, wood_d = C['white'], C['sun'], C['sun_d'], C['wood_l'], C['wood_d']
    rbox(v, 0, 1, 0, 16, 16, 1, C['stone'], 1)
    rbox(v, 1, 3, 1, 15, 15, 9, lambda x, y, z: sun if (x // 2) % 2 else white, 1)
    v.erase(3, 7, 2, 13, 13, 9)
    box(v, 3, 7, 1, 13, 13, 2, wood)
    # a crate of lemons on each side of the front
    for x in (1, 10):
        box(v, x, 0, 1, x + 5, 3, 4, C['wood'])
        box(v, x, 0, 2, x + 5, 1, 3, wood_d)
        for k in range(5):
            for y in range(3):
                if (k + y) % 2 == 0 or y == 1:
                    v.d[(x + k, y, 4)] = sun if (k + y) % 3 else X['mango']
        v.d[(x + 2, 1, 5)] = sun
        v.d[(x + 3, 1, 5)] = C['leaf']
    rbox(v, 0, 1, 9, 16, 16, 10, wood, 1)
    v.erase(3, 7, 9, 13, 13, 10)
    # on the counter: the dispenser, with slices floating in it, and three glasses
    box(v, 2, 3, 10, 7, 7, 11, C['grey'])
    box(v, 2, 3, 11, 7, 7, 16, C['lemon'])
    for x, z in ((3, 12), (5, 14)):
        v.d[(x, 3, z)] = sun_d
    box(v, 2, 3, 16, 7, 7, 17, C['glass'])
    box(v, 3, 4, 17, 6, 6, 18, C['leaf'])
    v.d[(4, 2, 11)] = C['grey_d']
    for x in (9, 11, 13):
        box(v, x, 4, 10, x + 1, 5, 12, C['lemon'])
        v.d[(x, 4, 12)] = white
        v.d[(x, 4, 13)] = C['rose']
    for x in (1, 14):
        for y in (2, 14):
            box(v, x, y, 10, x + 1, y + 1, 19, wood_d)
    _canopy(v, sun, white)
    # the slice: rind, white pith, juicy segments, on a short stand with a leaf
    box(v, 7, 7, 22, 9, 11, 24, wood_d)
    for x in range(-1, 17):
        for z in range(22, 42):
            dx, dz = x + 0.5 - 8, z + 0.5 - 32
            d = math.hypot(dx, dz)
            if d > 8.4:
                continue
            a = (math.degrees(math.atan2(dz, dx)) + 360) % 60
            gap = min(a, 60 - a) * math.pi / 180 * d < 0.55  # white lines between six segments
            c = sun if d > 7.3 else white if d > 6.2 or d < 1 or gap else C['lemon'] if (x + z) % 5 else sun
            for y in range(7, 11):
                v.d[(x, y, z)] = c if y in (7, 10) else sun if d > 7.3 else white
    leaf = ((9, 40), (10, 41), (11, 42), (12, 42), (13, 42), (10, 40), (11, 41), (12, 41), (11, 43), (12, 43))
    for k, (x, z) in enumerate(leaf):
        box(v, x, 8, z, x + 1, 10, z + 1, C['leaf'] if k % 3 else C['leaf_d'])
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


def cleaner_shed_v2():
    """1 x 1 block (third pass): a mint potting shed on a stone step: white corner posts, a
    stable door, a window with a flower box, a hanging broom sign and a bucket."""
    v = Vox()
    W = D = 16
    for x in range(0, W):
        for y in range(1, D):
            v.d[(x, y, 0)] = C['stone'] if (x + y) % 3 else C['stone_d']
    plank = lambda x, y, z: C['mint'] if z % 3 else C['mint_d']
    walls(v, 1, 4, W - 1, D - 1, 1, 15, plank, 0)
    for (x, y) in ((1, 4), (W - 2, 4), (1, D - 2), (W - 2, D - 2)):
        for z in range(1, 15):
            v.d[(x, y, z)] = C['white']
    for x in range(3, 8):  # stable door: two halves with a ledge
        for z in range(1, 12):
            v.d[(x, 3, z)] = C['white'] if x in (3, 7) or z in (6, 11) else C['wood_l']
    v.d[(6, 2, 6)] = C['sun']
    window(v, 10, 7, 3, 4, 3, C['white'])
    box(v, 9, 1, 5, 14, 3, 6, C['wood'])
    for x in range(9, 14):
        v.d[(x, 2, 6)] = (C['rose'], C['sun'], C['leaf'], C['pink'], C['white'])[x % 5]
    top = gable_roof(v, 1, W - 1, 4, D - 1, 15, C['coral'], C['coral_d'], C['white'], over=1)
    for x in range(6, 10):  # chimney
        for y in range(11, 13):
            for z in range(17, top + 3):
                v.d[(x + 3, y, z)] = C['stone_d'] if z % 2 else C['stone']
    # a broom leaning by the door (Cam's review, 21 Dec: the hanging sign crowded it)
    box(v, 0, 2, 1, 3, 3, 4, C['straw'])
    box(v, 0, 2, 4, 3, 3, 5, C['sun_d'])
    box(v, 1, 3, 5, 2, 4, 12, C['wood_d'])
    box(v, 12, 0, 1, 15, 2, 4, C['sky_d'])
    box(v, 12, 0, 4, 15, 2, 5, C['grey'])
    return v


def animal_house_v2():
    """2 x 2 blocks (third pass): the cosy barn with a warm shingle roof, a hayloft door with a
    heart, a weathervane and hay bales."""
    v = animal_house()
    W = D = 32
    for k, (x, y, z) in enumerate([k for k in v.d if k[2] >= 22]):
        c = v.d[(x, y, z)]
        if c in (C['dark'], C['grey_d']):
            v.d[(x, y, z)] = C['wood'] if (x + z) % 4 else C['wood_d']
    for x in range(W // 2 - 1, W // 2 + 1):
        for z in range(30, 38):
            v.d[(x, W // 2, z)] = C['dark']
    for x in range(W // 2 - 4, W // 2 + 4):
        v.d[(x, W // 2, 38)] = C['dark']
    for x in range(W // 2 + 1, W // 2 + 5):
        v.d[(x, W // 2, 39)] = C['sun']
    return v


def paw(v, cx, y, cz, col, s=1):
    for x in range(cx - 3 * s, cx + 4 * s):
        for z in range(cz - 3 * s, cz + 4 * s):
            if ((x - cx) / (2.6 * s)) ** 2 + ((z - cz + 0.5) / (2.1 * s)) ** 2 <= 1:
                v.d[(x, y, z)] = col
    for (dx, dz) in ((-3, 3), (-1, 4), (1, 4), (3, 3)):
        for ex in range(0, s + 1):
            for ez in range(0, s + 1):
                v.d[(cx + dx * s + ex - (s // 2), y, cz + dz * s + ez)] = col


def animal_house_v3():
    """2 x 2 blocks, the Leafy lodge Cam picked (21 Dec): a round jungle-lodge hut: plank walls on stilts-style log posts, a big leafy
    thatched cone roof with a paw-print flag, a hanging paw sign, a ramp to the door."""
    v = Vox()
    c = 16
    for x in range(0, 32):
        for y in range(0, 32):
            d = math.hypot(x + .5 - c, y + .5 - c - 1)
            if d <= 15.5:
                v.d[(x, y, 0)] = C['sage'] if (x + y) % 3 else C['sage_d']
    for x in range(0, 32):
        for y in range(0, 32):
            d = math.hypot(x + .5 - c, y + .5 - c - 1)
            if 10.2 < d <= 11.5:
                for z in range(1, 18):
                    v.d[(x, y, z)] = C['wood'] if int(math.degrees(math.atan2(y - c, x - c)) // 12) % 2 else C['wood_l']
    for a in range(0, 360, 45):  # log posts round the hut
        x = int(c + 11.6 * math.cos(math.radians(a))); y = int(c + 1 + 11.6 * math.sin(math.radians(a)))
        for z in range(1, 19):
            v.d[(x, y, z)] = C['wood_d']; v.d[(x + 1, y, z)] = C['wood_d']
    # leafy cone roof, layered fringe
    for z in range(17, 37):
        r = 15.5 * (1 - (z - 17) / 21)
        for x in range(0, 32):
            for y in range(0, 32):
                d = math.hypot(x + .5 - c, y + .5 - c - 1)
                if d <= r and d > r - 2.2:
                    n = noise(x, y, z, 2, 3)
                    layer = (z - 17) % 5
                    v.d[(x, y, z)] = C['leaf_l'] if layer == 0 else (C['leaf'] if n > 0.45 else C['leaf_d'])
    for a in range(0, 360, 10):  # ragged fringe
        if a % 20 == 0:
            x = int(c + 15.3 * math.cos(math.radians(a))); y = int(c + 1 + 15.3 * math.sin(math.radians(a)))
            v.d[(x, y, 16)] = C['leaf_d']
    for z in range(36, 44):
        v.d[(c, c + 1, z)] = C['wood_d']
    for x in range(c + 1, c + 6):
        for z in range(40, 44):
            v.d[(x, c + 1, z)] = C['coral'] if (x + z) % 5 else C['white']
    # door, windows
    y0 = 5
    for x in range(12, 20):
        for z in range(1, 14):
            if z < 10 or math.hypot(x + .5 - 16, z - 10) <= 4.2:
                v.d[(x, y0, z)] = C['wood_d'] if (x in (12, 19) or (z >= 10 and math.hypot(x + .5 - 16, z - 10) > 3.3)) else C['coral']
    v.d[(17, y0 - 1, 7)] = C['sun']
    for (wx, wy) in ((7, 8), (24, 8)):
        for x in range(wx - 2, wx + 2):
            for z in range(8, 13):
                v.d[(x, wy - 1, z)] = C['glass'] if 8 < z < 12 and wx - 2 < x < wx + 1 else C['wood_d']
    # paw-print signpost by the ramp
    for z in range(0, 14):
        v.d[(5, 2, z)] = C['wood_d']
    box(v, 1, 1, 8, 10, 2, 15, C['cream'])
    paw(v, 5, 0, 10, C['wood'], 1)
    for x in range(12, 20):  # little ramp
        for y in range(0, 5):
            v.d[(x, y, 1)] = C['wood_l'] if y % 2 else C['wood']
    rbox(v, 23, 0, 1, 29, 4, 5, C['straw'], 1)
    box(v, 23, 0, 3, 29, 4, 4, C['sun_d'])
    for k in [k for k in v.d if k[1] > 31]:  # keep the fringe inside the 2 x 2 footprint
        del v.d[k]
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


# The plane's main wheels' middle on the ground, in voxels: the game's pivot for it.
PLANE_PIVOT = (36, 30, 0)


def airplane():
    """Chunky toy airplane, second pass (Cam, 18 Dec: "fix the plane, its wings and propeller look
    wrong"). Nose at HIGH y (it becomes -Z in Roblox), wheels on z = 0, centred on x = 36.
    A rounded cream fuselage that tapers and lifts into the tail, a sky stripe and portholes,
    a big windscreen, long straight coral wings with rounded tips and white roundels, a proper
    tailplane and a round fin with a heart, a coral spinner with two sunny propeller blades
    standing upright in front of the nose, and two fat wheels on struts in little coral spats."""
    v = Vox()
    cx = 36
    TAIL, NOSE = 2, 50
    span = NOSE - TAIL

    def section(y):
        """(half-width, centre height) of the fuselage at y."""
        t = (y + 0.5 - TAIL) / span
        if t >= 0.6:
            r = 10.5 * math.sqrt(max(0.0, 1 - ((t - 0.6) / 0.42) ** 2))
            return r, 15.0
        t = max(0.0, t)
        r = 3.8 + 6.7 * (t / 0.6) ** 0.65
        return r, 15.0 + (1 - t / 0.6) * 5.5

    def body_col(x, y, z):
        r, zc = section(y)
        if r < 1:
            return None
        dx, dz = (x + 0.5 - cx) / r, (z + 0.5 - zc) / (r * 1.02)
        if abs(dx) ** 2.3 + abs(dz) ** 2.3 > 1.0:
            return None
        t = (y + 0.5 - TAIL) / span
        if t > 0.93:
            return C['coral']  # rosy nose ring behind the spinner
        if 0.6 < t < 0.8 and dz > 0.28 and abs(dx) < 0.78:  # windscreen
            edge = t < 0.62 or t > 0.78 or dz < 0.36 or abs(dx) > 0.7
            shine = abs(dx * 2.2 + (t - 0.7) * 14) < 0.35
            return C['sky_d'] if edge else (C['white'] if shine else C['glass_d'])
        for pt in (0.3, 0.42, 0.54):  # portholes along both sides
            py = TAIL + pt * span
            if abs(dx) > 0.72:
                d = math.hypot(y + 0.5 - py, z + 0.5 - (zc + 2))
                if d <= 1.7:
                    return C['glass_d']
                if d <= 2.5:
                    return C['white']
        if -0.32 <= dz <= -0.12:
            return C['sky']  # cheerful stripe
        return C['cream'] if dz > -0.5 else C['cream_d']

    v.box(cx - 12, TAIL - 1, 3, cx + 13, NOSE + 1, 28, body_col)
    # door on the left (low x) side, behind the wing: rounded coral outline
    for y in range(13, 19):
        for z in range(10, 20):
            r, zc = section(y)
            x = next((xx for xx in range(cx - 12, cx) if (xx, y, z) in v.d), None)
            if x is None:
                continue
            edge = y in (13, 18) or z in (10, 19)
            if (y in (13, 18) and z == 19):
                continue
            v.d[(x, y, z)] = C['coral_d'] if edge else C['coral']
    # spinner and propeller (two blades standing upright, a little twist at the tips)
    for y in range(NOSE, NOSE + 6):
        rr = 4.2 * (1 - (y - NOSE) / 6.5) ** 0.7
        for x in range(cx - 5, cx + 6):
            for z in range(10, 21):
                if math.hypot(x + 0.5 - cx - 0.5, z + 0.5 - 15.5) <= rr:
                    v.d[(x, y, z)] = C['coral_d'] if y == NOSE + 5 else C['coral']
    for z in range(3, 29):
        off = z - 15.5
        if abs(off) < 3:
            continue
        w = 2 if abs(off) < 10 else 1
        tip = abs(off) > 10
        for x in range(cx - w + 1, cx + w + 1):
            v.d[(x, NOSE + 3, z)] = C['white'] if tip else C['sun']
            if not tip:
                v.d[(x + (1 if off > 0 else -1), NOSE + 3, z)] = C['sun_d']
    # long straight wings through the body: rounded tips, white roundels, darker trailing edge
    WY0, WY1 = 24, 36
    for x in range(cx - 37, cx + 38):
        out = abs(x + 0.5 - cx - 0.5)
        lift = int(out / 14)  # a gentle dihedral
        tip = max(0.0, out - 31)
        for y in range(WY0, WY1):
            ry = (y + 0.5 - (WY0 + WY1) / 2) / ((WY1 - WY0) / 2)
            if tip and (tip / 6) ** 2 + ry ** 2 > 1:
                continue
            z0 = 9 + lift
            roundel = math.hypot(out - 25, y + 0.5 - 30) <= 3.3
            ring = math.hypot(out - 25, y + 0.5 - 30) <= 4.4
            for z in range(z0, z0 + 3):
                if y == WY0:
                    c = C['coral_d']
                elif z == z0 + 2 and roundel:
                    c = C['sky'] if math.hypot(out - 25, y + 0.5 - 30) <= 1.6 else C['white']
                elif z == z0 + 2 and ring:
                    c = C['white']
                else:
                    c = C['coral'] if z == z0 + 2 else C['coral_d']
                v.d[(x, y, z)] = c
    # tailplane and a round fin with a heart on each side
    r_t, zc_t = section(TAIL + 4)
    for x in range(cx - 15, cx + 16):
        out = abs(x + 0.5 - cx - 0.5)
        for y in range(TAIL - 1, TAIL + 9):
            ry = (y + 0.5 - (TAIL + 4)) / 5
            if out > 10 and ((out - 10) / 5.5) ** 2 + ry ** 2 > 1:
                continue
            for z in range(int(zc_t) - 1, int(zc_t) + 1):
                v.d[(x, y, z)] = C['coral_d'] if y == TAIL - 1 or z < int(zc_t) else C['coral']
    fin_base = int(zc_t) + 2
    for x in range(cx - 1, cx + 2):
        for y in range(TAIL - 1, TAIL + 13):
            for z in range(fin_base, fin_base + 14):
                h = z - fin_base
                # a rounded fin that leans back: front edge slopes, top is a half circle
                if y - TAIL > 12 - h * 0.6:
                    continue
                if h > 8 and math.hypot(y + 0.5 - (TAIL + 4), h - 8) > 5.8:
                    continue
                v.d[(x, y, z)] = C['coral']
    heart = ['.##.##.', '#######', '#######', '.#####.', '..###..', '...#...']
    for i, row in enumerate(heart):
        for j, ch in enumerate(row):
            if ch == '#':
                for x in (cx - 2, cx + 2):
                    v.d[(x, TAIL + 1 + j, fin_base + 11 - i)] = C['white']
    # main wheels on struts in little coral spats, and a tail wheel
    def wheel(xc, yc, r):
        for x in range(xc - 1, xc + 2):
            for y in range(yc - r - 1, yc + r + 2):
                for z in range(0, 2 * r + 1):
                    d = math.hypot(y + 0.5 - yc - 0.5, z + 0.5 - r - 0.5)
                    if d <= r + 0.4:
                        hub = d <= r * 0.42 and x != xc
                        v.d[(x, y, z)] = C['hub'] if hub else C['tyre']
    for side in (-1, 1):
        wx = cx + side * 12
        wheel(wx, 30, 4)
        for z in range(5, 10):  # strut
            v.d[(wx, 30, z)] = C['grey']
            v.d[(wx, 31, z)] = C['grey_d']
        for x in range(wx - 2, wx + 3):  # spat over the top of the wheel
            for y in range(25, 36):
                for z in range(6, 10):
                    if math.hypot(y + 0.5 - 30.5, (z - 5.5) * 1.4) <= 5.6 and not (abs(x - wx) <= 1 and z < 8 and abs(y - 30) < 4):
                        v.d[(x, y, z)] = C['coral']
    wheel(cx, TAIL + 3, 2)
    for z in range(4, int(zc_t) - 2):
        for x in (cx, cx + 1):
            v.d[(x, TAIL + 3, z)] = C['grey'] if x == cx else C['grey_d']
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
    ('Bld_IceCream', ice_cream_cart_v2, 'box'),
    ('Bld_Lemonade', lemonade_cart_v2, 'box'),
    ('Bld_CleanerShed', cleaner_shed_v2, 'box'),
    ('Bld_AnimalHouse', animal_house_v3, 'box'),
    ('Bld_Airplane', airplane, 'box'),
]
