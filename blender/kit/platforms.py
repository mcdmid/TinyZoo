"""Themed climb platforms, one per enclosure zone (Cam, 18 Dec: "the platform the monkey stands on
is awesome, have one per enclosure, styled for it").

Each platform is a 2x2-block piece (32x32 voxels) with its deck at 2 blocks (32 voxels) so an
animal can stand on top, and nothing taller than the 3-block build limit (48 voxels).
platform(key) returns a Vox with z = 0 at the enclosure floor.
"""
import random

from lib import Vox, hexc as H, noise
import pens20 as Z

C = Z.C
W = 32          # footprint
DECK = 30       # deck underside; deck top at 32
LIMIT = 48


def pick(cols, x, y, z, seed=1, sc=3):
    return Z.pick(cols, noise(x, y, z, sc, seed))


# ------------------------------------------------------------------ parts

def posts(v, kind, cols, inset=1, size=3, h=DECK):
    spots = [(inset, inset), (W - inset - size, inset), (inset, W - inset - size), (W - inset - size, W - inset - size)]
    for i, (px, py) in enumerate(spots):
        if kind == 'square':
            v.box(px, py, 0, px + size, py + size, h, lambda a, b, c: cols[1] if c % 6 == 0 else cols[0])
        elif kind == 'log':
            v.box(px, py, 0, px + size, py + size, h, lambda a, b, c, i=i: pick(cols, a, b, c, i, 2))
            v.box(px - 1, py - 1, 0, px + size + 1, py + size + 1, 3, cols[1])  # root flare
        elif kind == 'bamboo':
            v.box(px, py, 0, px + size, py + size, h, lambda a, b, c: cols[1] if c % 7 == 0 else cols[0])
        elif kind == 'stone':
            v.box(px - 1, py - 1, 0, px + size + 1, py + size + 1, h, lambda a, b, c, i=i: pick(cols, a, b, c, 5 + i, 2))
        elif kind == 'bone':
            v.box(px, py, 2, px + size, py + size, h - 2, cols[0])
            v.box(px - 1, py - 1, 0, px + size + 1, py + size + 1, 3, cols[1])
            v.box(px - 1, py - 1, h - 3, px + size + 1, py + size + 1, h, cols[1])
        elif kind == 'stilt':
            v.box(px, py, 0, px + size, py + size, h, lambda a, b, c: cols[1] if c < 6 else cols[0])
        elif kind == 'basalt':
            v.box(px - 1, py - 1, 0, px + size + 1, py + size + 1, h,
                  lambda a, b, c, i=i: cols[2] if noise(a, b, c, 2, i) > 0.78 else cols[c // 5 % 2])


def mound(v, cols, top=None, seed=1, h=DECK):
    """A solid rock outcrop instead of posts, rough and a little narrower at the top."""
    for z in range(0, h):
        shrink = int(z * 3 / h)
        for x in range(shrink, W - shrink):
            for y in range(shrink, W - shrink):
                edge = min(x - shrink, y - shrink, W - 1 - shrink - x, W - 1 - shrink - y)
                if edge == 0 and noise(x, y, z, 3, seed) < 0.3:
                    continue
                v.d[(x, y, z)] = top if (top and z >= h - 2) else pick(cols, x, y, z, seed, 3)


def deck(v, kind, cols, z0=DECK, thick=2):
    for x in range(W):
        for y in range(W):
            for z in range(z0, z0 + thick):
                if kind == 'planks':
                    c = cols[1] if x % 5 == 0 else cols[0]
                    if z == z0:
                        c = cols[1]
                elif kind == 'bamboo':
                    c = cols[1] if x % 3 == 0 else cols[0]
                else:
                    c = pick(cols, x, y, z, 3, 3)
                v.d[(x, y, z)] = c


def ladder(v, cols, x0=12, kind='wood'):
    """On the open front edge (y = 0, 1), from the floor to the deck, inside the 2x2 footprint."""
    for z in range(0, DECK + 2):
        if kind == 'vine':
            v.set(x0 + 3, 0, z, cols[0])
            if z % 4 == 0:
                v.box(x0 + 1, 0, z, x0 + 6, 1, z + 1, cols[1])
            continue
        v.set(x0, 0, z, cols[0])
        v.set(x0 + 6, 0, z, cols[0])
        if z % 4 == 2:
            v.box(x0 + 1, 0, z, x0 + 6, 1, z + 1, cols[1])


def steps(v, cols, seed=2, tread=None):
    """Chunky stairs up the front face: four treads rising left to right, lighter tops. Carved
    into a rock, or built under the deck's front edge, so they stay inside the 2x2 footprint."""
    tread = tread or cols[2]
    for k in range(4):
        x0, z1 = 2 + k * 7, (k + 1) * 8
        for x in range(x0, x0 + 7):
            for y in range(0, 7):
                for z in range(z1, DECK):
                    v.d.pop((x, y, z), None)
        v.box(x0, 0, 0, x0 + 7, 7, z1 - 1, lambda a, b, c: pick(cols, a, b, c, seed, 2))
        v.box(x0, 0, z1 - 1, x0 + 7, 7, z1, tread)


def rail(v, kind, cols, h=5, front=False):
    z0 = DECK + 2
    sides = [(lambda t: (t, W - 1)), (lambda t: (0, t)), (lambda t: (W - 1, t))]
    if front:
        sides.append(lambda t: (t, 0) if not 9 <= t <= 22 else None)
    for f in sides:
        for t in range(W):
            p = f(t)
            if p is None:
                continue
            x, y = p
            if kind == 'picket':
                if t % 3 == 0:
                    for z in range(z0, z0 + h):
                        v.set(x, y, z, cols[0])
                    v.set(x, y, z0 + h, cols[1])
                v.set(x, y, z0 + 2, cols[0])
            elif kind == 'rail':
                if t % 8 == 0 or t == W - 1:
                    for z in range(z0, z0 + h + 1):
                        v.set(x, y, z, cols[1])
                v.set(x, y, z0 + h, cols[0])
                v.set(x, y, z0 + h - 3, cols[0])
            elif kind == 'rope':
                if t % 10 == 0 or t == W - 1:
                    for z in range(z0, z0 + h + 1):
                        v.set(x, y, z, cols[1])
                sag = 1 if 3 < t % 10 < 7 else 0
                v.set(x, y, z0 + h - sag, cols[0])
            elif kind == 'wall':
                for z in range(z0, z0 + h - (1 if (t // 4) % 2 else 0)):
                    v.set(x, y, z, pick(cols, x, y, z, 7, 2))
            elif kind == 'puffs':
                for z in range(z0, z0 + h):
                    if noise(x, y, z, 2.5, 4) > 0.3:
                        v.set(x, y, z, cols[0] if z < z0 + h - 1 else cols[1])
            elif kind == 'stripes':
                if t % 4 == 0:
                    for z in range(z0, z0 + h):
                        v.set(x, y, z, cols[1])
                v.set(x, y, z0 + h - 1, cols[0] if (t // 4) % 2 else cols[2])


def canopy(v, cols, cx=16, cy=20, z=42, r=(10, 8, 5), seed=3, post=None):
    if post:
        v.box(cx - 1, W - 4, DECK + 2, cx + 1, W - 2, z, post)
    Z.blob(v, cx, cy, z, r[0], r[1], r[2], cols, seed)
    for k in list(v.d):
        if k[2] >= LIMIT:
            del v.d[k]


def gable(v, cols, trim, z0=40, over=1, posts_col=None, y0=16, walls=None):
    """Small two-slope roof over the back half of the deck (the front stays open for the animal)."""
    if posts_col:
        for px, py in ((1, y0), (W - 3, y0), (1, W - 3), (W - 3, W - 3)):
            v.box(px, py, DECK + 2, px + 2, py + 2, z0, posts_col)
    if walls:
        v.box(1, W - 3, DECK + 2, W - 1, W - 1, z0, walls)
    half = W // 2
    for x in range(-over, W + over):
        d = abs(x - half + 0.5)
        zt = z0 + int((half - d) * 0.45)
        for y in range(y0 - over, W + over):
            v.set(x, y, min(zt, LIMIT - 1), cols[0] if (y // 3) % 2 else cols[1])
        v.set(x, y0 - over, min(zt, LIMIT - 1), trim)
        v.set(x, W + over - 1, min(zt, LIMIT - 1), trim)


def cone_roof(v, cols, z0=40, pole=None, cx=22, cy=22, k=1.3):
    if pole:
        v.box(cx - 1, cy - 1, DECK + 2, cx + 1, cy + 1, z0, pole)
    z1 = min(LIMIT, z0 + 5)
    for z in range(z0, z1):
        r = int((z1 - z) * k) + 2
        for x in range(cx - r, cx + r):
            for y in range(cy - r, cy + r):
                if (x - cx + 0.5) ** 2 + (y - cy + 0.5) ** 2 <= r * r:
                    v.set(x, y, z, cols[(x + z) % len(cols)] if z > z0 else cols[-1])


def parasol(v, cols, cx=8, cy=24, r=8, z=44, pole=None):
    v.box(cx, cy, DECK + 2, cx + 1, cy + 1, z + 1, pole or H('#f6efe0'))  # up into the raised middle
    for x in range(cx - r, cx + r + 1):
        for y in range(cy - r, cy + r + 1):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d <= r:
                import math
                seg = int((math.atan2(y - cy, x - cx) + 3.1416) / (6.2832 / 8))
                if d < r * 0.5:
                    v.set(x, y, z + 1, cols[seg % len(cols)])
                if d >= r * 0.5 - 1.5:  # the rim runs in under the middle, so they join
                    v.set(x, y, z, cols[seg % len(cols)])


def lantern(v, x, y, z, glow, frame=H('#3a2a24')):
    v.box(x, y, z, x + 3, y + 3, z + 3, glow)
    v.box(x, y, z + 3, x + 3, y + 3, z + 4, frame)
    v.set(x + 1, y + 1, z + 4, frame)


def flower_box(v, x, y, z, cols, n=6, wood=H('#c98a5a')):
    v.box(x, y, z, x + n, y + 2, z + 2, wood)
    for i in range(n):
        v.set(x + i, y + (i % 2), z + 2, H('#4e9a3d'))
        if i % 2 == 0:
            v.set(x + i, y + (i % 2), z + 3, cols[(i // 2) % len(cols)])


def clip(v):
    for k in list(v.d):
        if k[2] >= LIMIT:
            del v.d[k]
    return v


# ------------------------------------------------------------------ the 20 platforms

def garden():
    v = Vox()
    posts(v, 'square', C('#fbfbf4', '#e8e2d4'))
    deck(v, 'planks', C('#e8c79a', '#c9a26a'))
    ladder(v, C('#fbfbf4', '#e8c79a'))
    rail(v, 'picket', C('#fbfbf4', '#ff9ec4'))
    flower_box(v, 3, W - 4, DECK + 2, C('#ff9ec4', '#ffd84d', '#8fb8ff'), 10)
    flower_box(v, 19, W - 4, DECK + 2, C('#ffffff', '#ff9ec4'), 10)
    parasol(v, C('#ff9ec4', '#ffffff'), cx=24, cy=22, r=7, z=44)
    Z.flowers(v, 6, 6, 6, seed=2, r=4, z=0)
    return v


def farm():
    v = Vox()
    posts(v, 'square', C('#c0503e', '#9a3a2e'))
    deck(v, 'planks', C('#c9905a', '#a8744a'))
    ladder(v, C('#a8744a', '#c9905a'))
    gable(v, C('#d45a48', '#b84636'), H('#fbfbf4'), z0=42, posts_col=H('#c0503e'), walls=H('#c0503e'))
    # hay bale and hay spilling over the deck
    v.box(19, 20, DECK + 2, 29, 28, DECK + 7, lambda a, b, c: H('#e8c060') if (a + c) % 3 else H('#d8a840'))
    for x in range(3, 14):
        v.set(x, 12 + x % 3, DECK + 2, H('#e8c060'))
    return v


def pond():
    v = Vox()
    posts(v, 'stone', C('#b5b0a6', '#9a958c', '#86b84e'))
    deck(v, 'planks', C('#b5794a', '#8f5a35'))
    ladder(v, C('#8f5a35', '#b5794a'))
    rail(v, 'rope', C('#e6d2a8', '#8f5a35'))
    # big lily-pad parasol
    v.box(22, 23, DECK + 2, 23, 24, 45, H('#6a9a4a'))
    for x in range(12, 33):
        for y in range(13, 34):
            d = ((x - 22) ** 2 + (y - 23) ** 2) ** 0.5
            if d <= 10 and not (x > 22 and abs(y - 23) < (x - 22) * 0.35):
                for zz in ((45,) if d < 3.5 else (44, 45) if d < 5 else (44,)):
                    v.set(x, y, zz, H('#6cc65a') if d < 8 else H('#4f9f4a'))
    v.box(20, 21, 46, 24, 25, 47, H('#ff9ec4'))
    Z.reeds  # (reeds draw at TOP; tufts here instead)
    for x, y in ((5, 4), (24, 4), (28, 10)):
        Z.tuft(v, x, y, H('#6a9a4a'), 6, z=0)
    return v


def woodland():
    v = Vox()
    posts(v, 'log', C('#7a4b31', '#5a3a28', '#9a6542'), size=4)
    deck(v, 'planks', C('#9a6542', '#7a4b31'))
    ladder(v, C('#7a4b31', '#9a6542'))
    rail(v, 'rail', C('#9a6542', '#7a4b31'))
    canopy(v, C('#e0703a', '#d4572e', '#f0a040'), cy=26, z=43, r=(10, 6, 4), post=H('#7a4b31'))
    for x, y in ((6, 4), (26, 10)):
        v.box(x, y, 0, x + 2, y + 2, 4, H('#f0e8d8'))
        v.box(x - 1, y - 1, 4, x + 3, y + 3, 6, H('#e0503a'))
        v.set(x, y - 1, 5, H('#ffffff'))
    return v


def mountain():
    v = Vox()
    mound(v, C('#a7a59d', '#8e8c85', '#bdbbb3'), top=H('#f6f9fc'), seed=4, h=DECK + 2)
    steps(v, C('#a7a59d', '#8e8c85', '#bdbbb3'), seed=4)
    for x in range(W):  # snowy front edge of each step
        pass
    # little pine and a flag
    for z in range(DECK + 2, LIMIT - 1):  # little cone pine: each layer narrower, so nothing overhangs
        r = max(0, (LIMIT - 1 - z) // 3)
        v.box(25 - r, 25 - r, z, 26 + r, 26 + r, z + 1, H('#3e7a4a') if (z % 3) else H('#4f8f5a'))
    v.set(25, 25, LIMIT - 1, H('#ffffff'))
    v.box(5, 26, DECK + 2, 6, 27, 46, H('#6b4a32'))
    v.box(6, 26, 41, 12, 27, 46, lambda a, b, c: H('#ef6b62') if (a + c) % 2 else H('#ffffff'))
    return v


def savanna():
    v = Vox()
    posts(v, 'log', C('#b5794a', '#9a6542', '#c9905a'))
    deck(v, 'planks', C('#e0c070', '#c9a24a'))
    ladder(v, C('#9a6542', '#c9905a'))
    rail(v, 'rope', C('#e8c060', '#9a6542'))
    cone_roof(v, [H('#e8c060'), H('#d8b050'), H('#c9a24a')], z0=40, pole=H('#9a6542'), k=2.4)
    for x, y in ((6, 4), (24, 5)):
        Z.tuft(v, x, y, H('#d8b050'), 5, z=0)
    return v


def jungle():
    v = Vox()
    posts(v, 'log', C('#7a5236', '#6b4a32', '#8d6444'))
    deck(v, 'planks', C('#b5794a', '#8f5a35'))
    ladder(v, C('#3e8540', '#66b85a'), kind='vine')
    rail(v, 'rope', C('#66b85a', '#7a5236'))
    canopy(v, C('#3e8540', '#4f9f4a', '#66b85a'), cy=27, z=43, r=(13, 6, 4), post=H('#7a5236'))
    for x, z in ((1, 20), (30, 14), (1, 8)):  # vines down the posts
        for zz in range(z, DECK):
            v.set(x, 0, zz, H('#4f9f4a'))
    v.box(26, 4, DECK + 2, 29, 7, DECK + 5, H('#ffd84d'))  # bananas
    return v


def desert():
    v = Vox()
    mound(v, C('#e8b878', '#d8a060', '#f0c890'), seed=8, h=DECK)
    deck(v, 'slab', C('#d87a4a', '#c8603a', '#e8a070'))
    steps(v, C('#e8b878', '#d8a060', '#f0c890'), seed=8)
    for px in (2, W - 3):
        v.box(px, W - 3, DECK + 2, px + 1, W - 2, 46, H('#9a6542'))
        v.box(px, 16, DECK + 2, px + 1, 17, 41, H('#9a6542'))
    for x in range(2, W - 2):  # striped awning sloping down to the front poles
        for y in range(16, W - 2):
            v.set(x, y, 41 + (y - 16) * 5 // 14, H('#ff9ec4') if (x // 3) % 2 else H('#fff4e4'))
    v.box(26, 4, DECK + 2, 29, 7, DECK + 8, H('#5fa850'))
    v.set(27, 5, DECK + 8, H('#ff9ec4'))
    return v


def bamboo_forest():
    v = Vox()
    posts(v, 'bamboo', C('#a8d06a', '#7ab04a'))
    deck(v, 'bamboo', C('#c9c0a8', '#a89a78'))
    ladder(v, C('#7ab04a', '#a8d06a'))
    rail(v, 'rail', C('#c0503e', '#9a3a2e'))
    # little pagoda roof with up-turned corners
    # red moon-gate pavilion over the back half
    for px, py in ((2, 17), (W - 4, 17), (2, W - 4), (W - 4, W - 4)):
        v.box(px, py, DECK + 2, px + 2, py + 2, 41, H('#c0503e'))
    for k in range(4):
        z = 41 + k
        v.box(-1 + k * 3, 15 + k, z, W + 1 - k * 3, W + 1 - k, z + 1, H('#3e8540') if k < 3 else H('#ffd84d'))
    for cx, cy in ((-1, 15), (W, 15), (-1, W), (W, W)):
        v.set(cx, cy, 42, H('#3e8540'))
    lantern(v, 15, 16, 36, H('#ff7a5a'))
    return v


def outback():
    v = Vox()
    mound(v, C('#c8603a', '#a84e2e', '#d87a4a'), seed=10, h=DECK + 2)
    steps(v, C('#c8603a', '#a84e2e', '#d87a4a'), seed=10)
    # gum tree on the rock
    v.box(26, 26, DECK + 2, 28, 28, 40, H('#e8dcc8'))
    Z.blob(v, 26, 26, 42, 6, 5, 4, C('#8a9a4a', '#7a8a3a', '#a0b060'), 10)
    Z.tuft(v, 6, 24, H('#8a9a4a'), 5, z=DECK + 2)
    return clip(v)


def arctic():
    v = Vox()
    ice = C('#e3f6fd', '#bfe6f7', '#ffffff')
    posts(v, 'stone', ice)
    deck(v, 'slab', C('#ffffff', '#f6f9fc', '#e3f6fd'), thick=3)
    steps(v, ice, seed=11)
    rail(v, 'wall', C('#bfe6f7', '#94cde9', '#e3f6fd'), h=4)
    for x in range(0, W, 3):  # icicles
        for k in range(1 + (x * 7) % 4):
            v.set(x, 0, DECK - 1 - k, H('#bfe6f7'))
    # mini igloo at the back
    for x in range(12, 28):
        for y in range(16, 32):
            for z in range(DECK + 3, LIMIT):
                d = ((x - 19.5) / 8) ** 2 + ((y - 31) / 14) ** 2 + ((z - DECK - 3) / 11) ** 2
                if d <= 1:
                    door = 17 <= x <= 22 and z < DECK + 9
                    v.set(x, y, z, H('#5a7a9a') if door else (H('#ffffff') if (z + x // 4) % 3 else H('#dde9f4')))
    return v


def seashore():
    v = Vox()
    posts(v, 'square', C('#fbfbf4', '#5a8ab0'))
    deck(v, 'planks', C('#e0d0b0', '#c8b8a0'))
    ladder(v, C('#fbfbf4', '#e0d0b0'))
    rail(v, 'stripes', C('#5a8ab0', '#fbfbf4', '#ef6b62'))
    gable(v, C('#ef6b62', '#fbfbf4'), H('#5a8ab0'), z0=42, posts_col=H('#fbfbf4'), walls=H('#8fd0e8'))
    # lifebuoy on the front
    for x in range(-3, 4):
        for z in range(-3, 4):
            if 4 <= x * x + z * z <= 10:
                v.set(26 + x, 0, 24 + z, H('#ef6b62') if (x * z) >= 0 else H('#ffffff'))
    return v


def coral_reef():
    v = Vox()
    for i, (px, py) in enumerate(((2, 2), (26, 2), (2, 26), (26, 26))):
        col = C('#ff7a8a', '#ff9ec4', '#c060ff', '#ffb03a')[i]
        v.box(px, py, 0, px + 4, py + 4, DECK, col)
        for k in range(3 if i else 0):  # little branches (the stairs replace the first post)
            z = 8 + k * 7
            dx = -2 if px < 16 else 4
            v.box(px + dx, py + 1, z, px + dx + 2, py + 3, z + 5, col)
    deck(v, 'slab', C('#f2d58f', '#e3c072', '#f8e5b0'))
    steps(v, C('#f2d58f', '#e3c072', '#f8e5b0'), seed=13)
    for i, (x, y) in enumerate(((4, 26), (10, 28), (26, 24))):
        Z.coral(v, x, y, C('#ff7a8a', '#c060ff', '#60d0c0')[i], 8, i, z=DECK + 2)
    for i in range(4):
        v.box(14 + i * 3, 4 + (i % 2) * 3, DECK + 2, 16 + i * 3, 6 + (i % 2) * 3, DECK + 3, C('#ffb0cf', '#fbe9df', '#ffd0a0')[i % 3])
    return v


def swamp():
    v = Vox()
    posts(v, 'stilt', C('#6b4a32', '#4f9f4a'))
    deck(v, 'planks', lambda: None) if False else deck(v, 'planks', C('#7a7a48', '#5a5a30'))
    ladder(v, C('#5a3e28', '#7a5a3a'))
    rail(v, 'rope', C('#a89a68', '#5a3e28'))
    gable(v, C('#a89a58', '#8a7a48'), H('#6a6a3a'), z0=42, posts_col=H('#5a3e28'), walls=H('#6b4a32'))
    lantern(v, 2, 1, DECK + 2, H('#fff27a'))
    for x, y in ((6, 4), (22, 4), (28, 12)):
        Z.tuft(v, x, y, H('#6a9a4a'), 7, z=0)
    for x in range(4, 28, 5):  # moss hanging off the deck
        for k in range(2 + x % 3):
            v.set(x, 0, DECK - 1 - k, H('#4f9f4a'))
    return v


def night_house():
    v = Vox()
    posts(v, 'log', C('#4a3a2e', '#3a2e24', '#5a4a3a'))
    deck(v, 'planks', C('#5a4a3a', '#4a3a2e'))
    ladder(v, C('#4a3a2e', '#5a4a3a'))
    rail(v, 'rail', C('#5a4a3a', '#3a2e24'))
    # string of glowing lights on two poles and a crescent moon sign
    for px in (1, W - 2):
        v.box(px, W - 2, DECK + 2, px + 1, W - 1, 46, H('#3a2e24'))
    for x in range(1, W - 1):
        z = 45 - (1 if 6 < x < 26 else 0) - (1 if 11 < x < 21 else 0)
        v.set(x, W - 2, z, H('#3a2e24'))
        if x % 4 == 2:
            v.set(x, W - 2, z - 1, C('#fff27a', '#7ae0ff', '#c88aff')[(x // 4) % 3])
    for x in range(-3, 4):
        for z in range(-4, 5):
            if 9 <= x * x + z * z <= 16 and x <= 1:
                v.set(9 + x, 0, 22 + z, H('#fff27a'))
    for z in range(26, DECK):  # the moon hangs from the deck on a cord
        v.set(9, 0, z, H('#3a2e24'))
    for i in range(3):
        Z.glowshroom(v, 5 + i * 9, 3, C('#7ae0ff', '#c88aff', '#8affc0')[i], z=0)
    return v


def dino_valley():
    v = Vox()
    posts(v, 'bone', C('#fff4e4', '#f0e4d0'))
    deck(v, 'slab', C('#a89880', '#c8b8a0', '#8a7a68'), thick=3)
    steps(v, C('#a89880', '#c8b8a0', '#8a7a68'), seed=16)
    Z.fern(v, 24, 24) if False else None
    for cx, cy in ((26, 8), (5, 9)):  # fern fronds on the deck
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1)):
            for k in range(1, 6):
                v.set(cx + dx * k, cy + dy * k, DECK + 3 + k // 2 - (k * k) // 12, H('#5a8a3a') if k % 2 else H('#7aaa4a'))
        v.box(cx, cy, DECK + 3, cx + 1, cy + 1, DECK + 6, H('#4a6a3a'))
    # bone arch over the deck
    for x in range(4, 28):
        d = abs(x - 15.5)
        z = DECK + 3 + int((12.5 - d) * 0.7) if d < 12.5 else DECK + 3
        v.box(x, 26, min(z, LIMIT - 2), x + 1, 29, min(z, LIMIT - 2) + 2, H('#fff4e4'))
    for x in (4, 27):
        v.box(x - 1, 25, DECK + 2, x + 2, 30, DECK + 6, H('#f0e4d0'))
    return clip(v)


def ice_age():
    v = Vox()
    posts(v, 'stone', C('#8a9a7a', '#a7a59d', '#94a8b8'))
    deck(v, 'slab', C('#dde9f4', '#c8d8e8', '#f6f9fc'), thick=3)
    ladder(v, C('#8aa0b0', '#b0c8d8'))
    # two curved tusks framing the deck
    for side in (0, 1):
        x0 = 4 if side == 0 else 27
        for k in range(16):
            z = DECK + 3 + k
            y = 26 - int((k / 15) ** 2 * 18)
            v.box(x0, y, z, x0 + 2, y + 2, z + 1, H('#fff4e4'))
    # fur rug and a snowy rock
    v.box(8, 2, DECK + 3, 24, 16, DECK + 4, lambda a, b, c: H('#a87a52') if (a + b) % 5 else H('#8a5e3e'))
    Z.blob(v, 16, 26, DECK + 5, 4, 3, 3, C('#a7a59d', '#8e8c85', '#ffffff'), 17)
    return clip(v)


def fairy_glade():
    v = Vox()
    # one fat stem, a spotted cap for the deck
    v.box(11, 11, 0, 21, 21, DECK, lambda a, b, c: H('#f6efe0') if (c // 6) % 2 else H('#ece0cc'))
    v.box(9, 9, 0, 23, 23, 3, H('#ece0cc'))
    for x in range(-1, W + 1):
        for y in range(-1, W + 1):
            d = ((x - 15.5) ** 2 + (y - 15.5) ** 2) ** 0.5
            if d <= 17:
                for z in range(DECK - 3 + int(d / 6), DECK + 2):
                    spot = noise(x, y, 0, 2.2, 18) > 0.72
                    v.set(x, y, z, H('#ffffff') if spot and z == DECK + 1 else H('#ef5b4f'))
    # little gills under the cap
    for x in range(2, 30, 2):
        v.set(x, 15, DECK - 4 + int(abs(x - 15.5) / 6), H('#f0c8c0'))
    # spiral steps round the stem
    for k in range(7):
        z = 3 + k * 4
        for dx, dy in ((-3, 3), (0, -3), (3, 0), (0, 3), (-3, 0), (3, 3), (0, -3)):
            pass
        px, py = [(6, 14), (8, 6), (15, 6), (21, 8), (21, 14), (18, 21), (12, 21)][k]
        v.box(px, py, z, px + 5, py + 5, z + 1, H('#c88aff') if k % 2 else H('#ff9ec4'))
    Z.glowshroom(v, 6, 24, H('#c88aff'), z=DECK + 2)
    Z.glowshroom(v, 25, 22, H('#7ae0ff'), z=DECK + 2)
    Z.flowers(v, 16, 22, 6, C('#ff9ec4', '#c88aff', '#fff27a'), 7, r=4, z=DECK + 2)
    return v


def volcano():
    v = Vox()
    posts(v, 'basalt', C('#3a3238', '#2a2428', '#ff7a3a'))
    deck(v, 'slab', C('#4a4048', '#3a3238', '#5a5058'), thick=3)
    steps(v, C('#3a3238', '#2a2428', '#4a4048'), seed=19)
    for x in range(W):  # glowing crack along the deck edge
        if noise(x, 0, 0, 3, 19) > 0.5:
            v.set(x, 0, DECK + 1, H('#ff7a3a'))
    for i, (x, y) in enumerate(((4, 24), (8, 27), (26, 26), (25, 8))):
        Z.crystal(v, x, y, C('#ff7a3a', '#ffb03a'), 6 + i * 2, z=DECK + 3)
    return v


def sky_islands():
    v = Vox()
    for x in range(-2, W + 2):  # a puffy cloud as the base
        for y in range(-2, W + 2):
            for z in range(4, DECK + 2):
                d = ((x - 15.5) / 18) ** 2 + ((y - 15.5) / 18) ** 2 + ((z - 18) / 16) ** 2
                if d < 0.9 + 0.25 * noise(x, y, z, 4, 20) and not (z > DECK - 2 and d > 0.75):
                    v.set(x, y, z, H('#ffffff') if z > 14 else H('#eef4ff'))
    deck(v, 'slab', C('#a8e890', '#98dc72', '#c0f0a8'))
    rail(v, 'rail', C('#ffd84d', '#ffe880'))
    # rainbow arch over the back
    cols = [H(c) for c in ('#ff7a8a', '#ffb03a', '#fff27a', '#8affc0', '#8fb8ff')]
    for x in range(-13, 14):
        for z in range(0, 14):
            i = int(13.5 - (x * x + z * z) ** 0.5)  # solid bands, standing on the deck
            if (x * x + z * z) ** 0.5 <= 13.5 and i < 5 and DECK + 2 + z < LIMIT:
                v.box(16 + x, 27, DECK + 2 + z, 17 + x, 30, DECK + 3 + z, cols[i])
    Z.crystal(v, 6, 8, C('#fff27a', '#ffd84d'), 7, z=DECK + 2)
    return clip(v)


PLATFORMS = [
    ('Garden', 'Flower deck', garden),
    ('Farm', 'Hayloft', farm),
    ('Pond', 'Lily-pad lookout', pond),
    ('Woodland', 'Autumn tree perch', woodland),
    ('Mountain', 'Snowy summit', mountain),
    ('Savanna', 'Thatched lookout', savanna),
    ('Jungle', 'Treehouse', jungle),
    ('Desert', 'Sandstone shade', desert),
    ('BambooForest', 'Pagoda deck', bamboo_forest),
    ('Outback', 'Red rock & gum tree', outback),
    ('Arctic', 'Ice shelf & igloo', arctic),
    ('Seashore', 'Lifeguard hut', seashore),
    ('CoralReef', 'Coral perch', coral_reef),
    ('Swamp', 'Stilt shack', swamp),
    ('NightHouse', 'Moonlight lookout', night_house),
    ('DinoValley', 'Bone arch deck', dino_valley),
    ('IceAge', 'Tusk lookout', ice_age),
    ('FairyGlade', 'Toadstool top', fairy_glade),
    ('Volcano', 'Basalt crystal perch', volcano),
    ('SkyIslands', 'Rainbow cloud', sky_islands),
]


def platform(key):
    for k, _, fn in PLATFORMS:
        if k == key:
            return fn()
    raise KeyError(key)


# ------------------------------------------------------------------ head-room (Cam, 18 Dec)
# "Make sure the animals can actually fit under the umbrella/roof, so it doesn't cut through them."
# Every animal that lives in a zone must fit standing anywhere on the deck. If a design has
# anything hanging over the deck lower than the zone's tallest animal, the posts are shortened
# (the deck drops, at most to 3/4 of a block) and the roof supports are stretched until it clears.

STAND = DECK + 2       # animals stand here (top of the deck)
RAILS = STAND + 7      # rails and low props stop below this; anything higher over the deck is a roof


def zone_tallest(zi):
    import kit
    import zoo200
    best = 0
    for (_, _, spec) in zoo200.ZONES[zi][1]:
        sp = dict(spec)
        sp['aquatic'] = False
        zs = [k[2] for k in kit.make(sp).d]
        best = max(best, max(zs) - min(zs) + 1)
    return best


def overhang(v, stand=STAND, rails=None):
    """Lowest voxel over the deck that has open air under it (a roof, canopy or umbrella)."""
    rails = rails if rails is not None else stand + 7
    cols = {}
    for (x, y, z) in v.d:
        if 0 <= x < W and 0 <= y < W and z >= stand:
            cols.setdefault((x, y), []).append(z)
    found = []
    for (x, y), zs in cols.items():
        zs = sorted(zs)
        for z in zs:
            if z >= rails and (x, y, z - 1) not in v.d and any(z2 not in zs for z2 in range(stand, z)):
                found.append(z)
                break
    # a roof covers a real patch of deck; a few stray columns (coral twigs, a doorway lintel) don't count
    if len(found) < 16:
        return None
    return sorted(found)[4]


def cut(v, z0, n):
    out = Vox()
    for (x, y, z), c in v.d.items():
        if z < z0:
            out.d[(x, y, z)] = c
        elif z >= z0 + n:
            out.d[(x, y, z - n)] = c
    return out


def stretch(v, z0, n):
    """Repeat layer z0 n more times (poles and posts get longer), lifting everything above."""
    out = Vox()
    for (x, y, z), c in v.d.items():
        if z < z0:
            out.d[(x, y, z)] = c
        elif z == z0:
            for k in range(n + 1):
                out.d[(x, y, z + k)] = c
        else:
            out.d[(x, y, z + n)] = c
    return out


def fitted(key, zi, tallest=None):
    """The platform for zone key, re-proportioned so the zone's tallest animal fits under any roof.
    Returns (vox, stand_z, tallest)."""
    v = platform(key)
    h = tallest or zone_tallest(zi)
    roof = overhang(v)
    if roof is None or roof >= STAND + h:
        return inside(v), STAND, h
    lift = STAND + h - roof
    top = max(k[2] for k in v.d) + 1
    drop = 0
    while top - drop + lift > LIMIT and drop < 20:
        drop += 4
    v = cut(v, 8, drop)
    v = stretch(v, roof - drop - 1, lift)
    return inside(v), STAND - drop, h


def inside(v):
    """Only what fits the 2x2 footprint (little floor tufts outside it are dropped)."""
    out = Vox()
    out.d = {k: c for k, c in v.d.items() if 0 <= k[0] < W and 0 <= k[1] < W and 0 <= k[2] < LIMIT}
    return out
