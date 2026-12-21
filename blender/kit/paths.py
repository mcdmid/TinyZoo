"""Path tiles for free-build land (Cam, 18 Dec: "rework the paths other than brick, more aesthetic,
cosy hand-crafted village style"). Every tile is one 5-stud cell: 16 x 16 voxels, a slab from
z = 12 to the walking surface at z = 15 (level with the grass tiles), with little raised details.

Tiles are drawn so neighbours meet cleanly whichever way each is turned: anything that must line
up at an edge (grout, rims) is symmetric, everything else stays a voxel or two inside the cell.
"""
import math
import random

import lib
from lib import Vox, hexc as H

N = 16
Z0, TOP = 12, 15  # slab bottom and walking surface (same as the cobble and grass tiles)

GRASS = dict(g=H('#7ccb5c'), l=H('#98dc72'), d=H('#63b24a'), soil=H('#8f6040'))
DAISY = [H('#ffffff'), H('#fff2a8'), H('#ffb0cf'), H('#b9d4ff')]


def _slab(col):
    v = Vox()
    for x in range(N):
        for y in range(N):
            for z in range(Z0, TOP + 1):
                c = col(x, y, z)
                if c is not None:
                    v.d[(x, y, z)] = c
    return v


def _grass_top(x, y, seed):
    n = lib.noise(x, y, 0, 3.2, seed)
    return GRASS['l'] if n > 0.7 else (GRASS['d'] if n < 0.24 else GRASS['g'])


def _daisy(v, x, y, z, col):
    v.d[(x, y, z)] = H('#5fae4a')
    v.d[(x, y, z + 1)] = col
    v.d[(x, y, z + 2)] = H('#ffd84d') if col != DAISY[1] else H('#f2a93b')


def _tuft(v, x, y, z, col=None):
    col = col or GRASS['l']
    v.d[(x, y, z)] = col
    v.d[(x + 1, y, z)] = col
    v.d[(x, y, z + 1)] = col


# --------------------------------------------------------------------------------------------
# Dirt track (free): soft packed earth, darker trodden middle, pebbles and the odd grass tuft
# --------------------------------------------------------------------------------------------

def dirt(seed):
    r = random.Random(seed)
    earth = [H('#d7ab72'), H('#cc9e66'), H('#c39160'), H('#dbb67f')]
    trod = H('#b98a58')

    def col(x, y, z):
        if z < TOP:
            return H('#a8744a')
        # a soft worn band down the middle (both ways, so any turn lines up with its neighbours)
        cx, cy = abs(x - 7.5), abs(y - 7.5)
        worn = lib.noise(x * 1.3, y * 1.3, 3, 2.6, seed) > 0.62 and min(cx, cy) < 3.2
        if worn:
            return trod
        n = lib.noise(x, y, 0, 2.4, 77 + seed)
        return earth[0] if n > 0.7 else (earth[2] if n < 0.22 else (earth[3] if n > 0.55 else earth[1]))

    v = _slab(col)
    # flat pebbles, a two-tone pair or a single, pressed in at surface level + 1
    pebble = [H('#efe2c6'), H('#e6d4b0'), H('#d2bf9c'), H('#c9b490')]
    for _ in range(r.randint(2, 3)):
        x, y = r.randint(1, 13), r.randint(1, 13)
        c = r.choice(pebble)
        v.d[(x, y, TOP + 1)] = c
        if r.random() < 0.6:
            v.d[(x + 1, y, TOP + 1)] = c
        if r.random() < 0.3:
            v.d[(x, y + 1, TOP + 1)] = pebble[(pebble.index(c) + 1) % 4]
    # sometimes a tuft of grass pokes through near an edge
    if r.random() < 0.6:
        x, y = r.choice([(1, r.randint(2, 12)), (13, r.randint(2, 12)), (r.randint(2, 12), 1), (r.randint(2, 12), 13)])
        _tuft(v, x, y, TOP + 1)
    return v


# --------------------------------------------------------------------------------------------
# Stepping stones: grass with two or three soft round flat stones and a few daisies
# --------------------------------------------------------------------------------------------

STONE = [H('#e6dccb'), H('#ddd2bf'), H('#ebe2d2'), H('#e0d5c2')]
STONE_D = H('#aa9e8a')
STONE_L = H('#ede6d8')


def _blob(cx, cy, rx, ry, seed):
    """Cells of a soft irregular oval."""
    out = []
    for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            a = math.atan2(y - cy, x - cx)
            wob = 1 + 0.12 * math.sin(3 * a + seed) + 0.08 * math.cos(5 * a + seed * 2)
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= wob ** 2:
                out.append((x, y))
    return out


def stepping(seed):
    r = random.Random(seed)
    v = _slab(lambda x, y, z: _grass_top(x, y, seed) if z == TOP else (GRASS['g'] if z == TOP - 1 else GRASS['soil']))
    layouts = [
        [(4.8, 4.8, 4.4, 3.9), (11.2, 11.2, 4.3, 3.9)],
        [(4.8, 11.2, 4.2, 3.9), (11.2, 4.8, 4.4, 4.0)],
        [(7.6, 4.3, 4.8, 3.6), (8.3, 11.7, 4.5, 3.5)],
    ]
    stones = layouts[seed % len(layouts)]
    taken = set()
    for i, (cx, cy, rx, ry) in enumerate(stones):
        cells = [(x, y) for x, y in _blob(cx, cy, rx, ry, seed + i) if 0 <= x < N and 0 <= y < N]
        base = STONE[(seed + i) % len(STONE)]
        cs = set(cells)
        for x, y in cells:
            edge = any((x + dx, y + dy) not in cs for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            # lit from the top-left: a pale lip on that side, a shadowed rim on the other
            if edge and (x - cx) - (y - cy) > 0:
                c = STONE_D  # shadowed rim on the bottom-right
            else:
                c = base if lib.noise(x, y, i, 2.2, seed) > 0.25 else STONE[(seed + i + 1) % len(STONE)]
            v.d[(x, y, TOP + 1)] = c
            v.d[(x, y, TOP)] = STONE_D
            taken.add((x, y))
        # a speck or two of moss on a stone
        if r.random() < 0.5:
            x, y = r.choice(cells)
            v.d[(x, y, TOP + 1)] = H('#9cc96a')
    free = [(x, y) for x in range(1, N - 1) for y in range(1, N - 1)
            if all((x + dx, y + dy) not in taken for dx in (-1, 0, 1) for dy in (-1, 0, 1))]
    r.shuffle(free)
    for x, y in free[:2]:
        _daisy(v, x, y, TOP + 1, r.choice(DAISY))
    for x, y in free[2:4]:
        _tuft(v, min(x, 13), y, TOP + 1)
    return v


# --------------------------------------------------------------------------------------------
# Stone slabs: pale crazy paving, warm cream flagstones in a mossy grout frame
# --------------------------------------------------------------------------------------------

def stone(seed):
    """Random-bond flagstones: two rows of square-cut slabs (axis-aligned, so the edges stay crisp),
    each raised a voxel with a pale top-left lip, in a grout frame with a little moss."""
    r = random.Random(seed)
    grout, moss = H('#b5ab97'), H('#8fbf63')
    tones = [H('#efe7da'), H('#e6dccb'), H('#ddd2bd'), H('#f4eee2'), H('#e8ddc6')]
    splits = [(6, 9), (9, 5), (5, 10), (10, 7)]
    rows = [(1, 7), (8, 15)] if seed % 2 else [(1, 8), (9, 15)]
    rects = []
    for ri, (y0, y1) in enumerate(rows):
        cut = splits[(seed + ri) % len(splits)][ri % 2]
        rects += [(1, y0, cut, y1), (cut + 1, y0, 15, y1)]
        if (seed + ri) % 3 == 0:  # sometimes a third, small slab
            x0, y0_, x1, y1_ = rects.pop()
            mid = (x0 + x1) // 2
            rects += [(x0, y0_, mid, y1_), (mid + 1, y0_, x1, y1_)]
    v = Vox()
    for x in range(N):
        for y in range(N):
            for z in range(Z0, TOP + 1):
                v.d[(x, y, z)] = grout
            if r.random() < 0.06 and (x in (0, N - 1) or y in (0, N - 1)):
                v.d[(x, y, TOP)] = moss
    for i, (x0, y0, x1, y1) in enumerate(rects):
        base = tones[(seed * 3 + i) % len(tones)]
        for x in range(x0, x1):
            for y in range(y0, y1):
                lit = x == x0 or y == y1 - 1
                shade = x == x1 - 1 or y == y0
                c = H('#faf6ee') if lit and not shade else (H('#d3c7b0') if shade and not lit else base)
                v.d[(x, y, TOP)] = H('#cfc3ab')
                v.d[(x, y, TOP + 1)] = c
        # a chip or a speck of lichen on some slabs
        if r.random() < 0.4 and x1 - x0 > 3 and y1 - y0 > 3:
            v.d[(r.randint(x0 + 1, x1 - 2), r.randint(y0 + 1, y1 - 2), TOP + 1)] = H('#e2d6bf')
    return v


# --------------------------------------------------------------------------------------------
# Wooden boardwalk: chunky warm planks across the path, gaps between, nail heads at the ends
# --------------------------------------------------------------------------------------------

def boardwalk(seed):
    r = random.Random(seed)
    woods = [H('#c98f58'), H('#b97f4b'), H('#d49c63'), H('#c58a52')]
    gap, nail, grain = H('#6b4a2e'), H('#7b6a5c'), H('#a8703f')
    v = Vox()
    # planks run along x, 4 voxels wide in y with a 1-voxel gap; a rail beam either side below
    for x in range(N):
        for y in range(N):
            for z in range(Z0, TOP):
                v.d[(x, y, z)] = gap if z == TOP - 1 else H('#8a5a33')
    for p in range(4):
        y0 = p * 4
        col = woods[(p + seed) % len(woods)]
        for x in range(N):
            for y in range(y0, y0 + 3):
                c = col
                if (x + p * 5 + seed) % 7 == 0 and y == y0 + 1:
                    c = grain
                if x in (0, N - 1):
                    c = H('#a8703f')
                v.d[(x, y, TOP)] = c
            v.d[(x, y0 + 3, TOP)] = gap
        for x in (1, N - 2):
            v.d[(x, y0 + 1, TOP)] = nail
        # one plank in a while is a little worn or a different board
        if r.random() < 0.3:
            for x in range(r.randint(3, 6), r.randint(9, 12)):
                v.d[(x, y0 + r.randint(0, 2), TOP)] = woods[(p + seed + 2) % len(woods)]
    return v


# --------------------------------------------------------------------------------------------
# Terracotta tiles: sunny clay squares in cream grout, a tiny blue-and-white star where four meet
# --------------------------------------------------------------------------------------------

def terracotta(seed):
    r = random.Random(seed)
    clay = [H('#e9855a'), H('#df7a50'), H('#f0956a'), H('#d9714a')]
    grout = H('#f3e6cf')
    v = Vox()
    for x in range(N):
        for y in range(N):
            for z in range(Z0, TOP):
                v.d[(x, y, z)] = grout
    # 2 x 2 tiles of 8 voxels, grout half a voxel each side = 1 voxel on tile edges at 0 and 8
    for tx in range(2):
        for ty in range(2):
            base = clay[(tx * 2 + ty + seed) % len(clay)]
            for x in range(tx * 8 + 1, tx * 8 + 8):
                for y in range(ty * 8 + 1, ty * 8 + 8):
                    edge_l = x == tx * 8 + 1 or y == ty * 8 + 1
                    edge_d = x == tx * 8 + 7 or y == ty * 8 + 7
                    c = H('#f6a37a') if edge_l and not edge_d else (H('#c9663f') if edge_d and not edge_l else base)
                    if lib.noise(x, y, tx + ty * 2, 1.6, seed) > 0.82:
                        c = H('#f2a074')
                    v.d[(x, y, TOP)] = c
            for x in range(tx * 8, tx * 8 + 8):
                v.d[(x, ty * 8, TOP)] = grout
            for y in range(ty * 8, ty * 8 + 8):
                v.d[(tx * 8, y, TOP)] = grout
    # little glazed star where the four tiles meet (the middle of the cell), on some tiles
    if seed % 2 == 0:
        blue, white = H('#5b9bd5'), H('#ffffff')
        for dx, dy in ((0, 0), (-1, 0), (0, -1), (-1, -1)):
            v.d[(8 + dx, 8 + dy, TOP)] = white
        for dx, dy in ((-2, -1), (-2, 0), (1, -1), (1, 0), (-1, -2), (0, -2), (-1, 1), (0, 1)):
            v.d[(8 + dx, 8 + dy, TOP)] = blue
    return v


# name -> (builder, number of variants)
STYLES = [
    ('Dirt', dirt, 3),
    ('Stepping', stepping, 3),
    ('Stone', stone, 3),
    ('Boardwalk', boardwalk, 2),
    ('Terracotta', terracotta, 2),
]

# Paving slabs (Cam, 21 Dec): one whole square concrete slab per tile (blender/kit/zoo_more.py).
from zoo_more import paving as _paving  # noqa: E402
STYLES.append(('Paving', _paving, 3))
