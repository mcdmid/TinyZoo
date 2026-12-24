"""More to build (Cam, 21 Dec: "Animal Crossing has a huge variety and I want to increase ours").

Signed off from concept sketches on 21 Dec:
  * a Paving slabs path style (one whole square concrete slab per tile),
  * three more food and three more drink buildings (a big building, a kiosk or van, a cart),
  * 20 more decor pieces, plus a tyre swing (the picnic blanket became a giant nest,
    as the Spring Blossom pack already sells one). Anything people would expect to use, they can: seats sit,
    swings swing, the see-saw tips, the bunny rocks and the slide slides (Cam, 21 Dec).

Voxels: 16 = 1 block = 5 studs, x right, y depth, z up from the ground, front facing -y.

A decor builder returns a Vox, or (Vox, meta). meta keys (all in this piece's voxel frame):
  seats  [(x, y, z, fx, fy)]  a seat whose top is at z, the sitter facing (fx, fy)
  move   (Vox, kind, axis, (x, y, z))  a separate moving part, how it moves
         ('Swing', 'Seesaw', 'Rock'), the axis it turns about ('x' or 'y') and the pivot
  slide  [(x, y, z), ...]  the ride down a slide, top first
  look   (x, y, z)  an eyepiece people can look through
  light  (x, y, z)  where a warm light glows
Seats listed under 'move_seats' ride on the moving part.
"""
import math
import random

from lib import Vox, hexc as H, drop_loose, settle
from buildings import (C, box, rbox, walls, disc_xz, icon, flowers, scallop, awning, gable_roof,
                       window, base_slab)

X = {k: H(v) for k, v in dict(
    bun='#f2b25c', bun_d='#d9943f', sesame='#fff4d6', patty='#8a5a3c', lettuce='#7ccf5c',
    cheese='#ffd04d', tomato='#ee5a5a', crust='#e8b46a', sauce='#e0503c', pep='#c8402f',
    corn='#fff1b8', corn_y='#ffe07a', lilac='#c9a8f2', lilac_d='#ad88e0', tea='#e8c39e',
    pearl='#4a3b45', berry='#ff7aa8', berry_d='#e85a8c', mango='#ffb84d', thatch='#e8c46a',
    thatch_d='#cfa64c', bamboo='#a8d67a', bamboo_d='#86bb5c', cocoa='#8a5a3c', cocoa_l='#b07a52',
    steam='#ffffff', snow='#f4f8ff', pine='#3f9a5a', pine_d='#2f7f48', pine_l='#58b56e',
    willow='#8fcf6a', willow_d='#6fb352', hedge='#5fae4e', hedge_d='#4d9640', hedge_l='#79c464',
    pot='#e0845a', pot_d='#c46c46', cactus='#5cae6a', cactus_d='#468f55', fern='#6cc05a',
    flame='#ff8a3d', flame_y='#ffd84d', glow='#fff3b0', rock='#b9b3aa', rock_d='#9a948c',
    rock_l='#d4cfc6', water='#7fd0f0', water_l='#bfeaff', shroom='#ee5a5a', spot='#ffffff',
    canvas1='#5bb5e8', canvas2='#ffffff', canvas3='#ff8fb1', rope='#d9b67a', sling='#f2a65a',
    sling_d='#e08c3e', slide='#ffcf4d', slide_d='#f0b030', frame='#6aa6e8', frame_d='#4f8ad0',
    seesaw='#ee6f6f', seesaw_d='#d85a5a', bunny='#ffd1dc', bunny_d='#f5b3c4', sand='#f2dca0',
    sand_d='#e2c785', bucket='#5b9bd5', tyre='#3d3842', barrow='#5cc2b8', barrow_d='#45a79e',
    hat='#e8c46a', coat='#6a8fd0', coat_d='#5577b8', patch='#ee6f6f', sack='#e8d3a8',
    soil='#8f6040', soil_d='#7a5236', carrot='#ff9a3d', pumpkin='#ff9f3d', pumpkin_d='#e8862a',
    bulb1='#ffe27a', bulb2='#ff9ec0', bulb3='#9fd8ff', bulb4='#b8f0a0',
    leaf='#6fbf62', concrete='#d8d6d0', concrete_d='#c4c2bb', concrete_l='#e6e4de',
).items()}


def ball(v, cx, cy, cz, r, col, sz=1.0):
    ri = int(math.ceil(r)) + 1
    for x in range(int(cx) - ri, int(cx) + ri + 1):
        for y in range(int(cy) - ri, int(cy) + ri + 1):
            for z in range(int(cz - r * sz) - 1, int(cz + r * sz) + 2):
                dx, dy, dz = x + 0.5 - cx, y + 0.5 - cy, (z + 0.5 - cz) / sz
                if dx * dx + dy * dy + dz * dz <= r * r and z >= 0:
                    v.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def cyl(v, cx, cy, z0, z1, r, col):
    ri = int(math.ceil(r)) + 1
    for x in range(int(cx) - ri, int(cx) + ri + 1):
        for y in range(int(cy) - ri, int(cy) + ri + 1):
            if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                for z in range(z0, z1):
                    v.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def ring(v, cx, cy, z0, z1, r_out, r_in, col):
    ri = int(math.ceil(r_out)) + 1
    for x in range(int(cx) - ri, int(cx) + ri + 1):
        for y in range(int(cy) - ri, int(cy) + ri + 1):
            d2 = (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2
            if r_in * r_in <= d2 <= r_out * r_out:
                for z in range(z0, z1):
                    v.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def line(v, a, b, col, thick=1):
    """a chunky line of voxels from a to b (x, y, z), thick x thick"""
    n = int(max(abs(b[i] - a[i]) for i in range(3))) + 1
    for k in range(n + 1):
        t = k / max(1, n)
        p = [a[i] + (b[i] - a[i]) * t for i in range(3)]
        for dx in range(thick):
            for dy in range(thick):
                v.d[(int(round(p[0])) + dx, int(round(p[1])) + dy, int(round(p[2])))] = col


def wheel_y(v, x0, y, cz, r, col=C['tyre'], hub=C['hub']):
    """a wheel standing in the x-z plane at depth y (seen from the front)"""
    for x in range(x0 - r, x0 + r + 1):
        for z in range(cz - r, cz + r + 1):
            d = math.hypot(x - x0, z - cz)
            if d <= r + 0.3 and z >= 0:
                v.d[(x, y, z)] = hub if d < r * 0.45 else col


def wheel_x(v, x, cy, cz, r, col=C['tyre'], hub=C['hub']):
    """a wheel standing in the y-z plane at x (seen from the side)"""
    for y in range(cy - r, cy + r + 1):
        for z in range(cz - r, cz + r + 1):
            d = math.hypot(y - cy, z - cz)
            if d <= r + 0.3 and z >= 0:
                v.d[(x, y, z)] = hub if d < r * 0.45 else col


def stripes(a, b, n=4, axis=0):
    return lambda x, y, z: a if ((x, y, z)[axis] // n) % 2 == 0 else b


# ============================================================================== path

N, Z0, TOP = 16, 12, 15


def paving(seed):
    """One whole square concrete slab per tile: the slab top a voxel proud of the path, its outer
    ring bevelled down to the grout line so neighbouring slabs show a neat seam."""
    r = random.Random(seed)
    v = Vox()
    tones = [X['concrete'], H('#d3d1ca'), H('#dcdad4')]
    base = tones[seed % len(tones)]
    for x in range(N):
        for y in range(N):
            for z in range(Z0, TOP):
                v.d[(x, y, z)] = X['concrete_d']
            edge = x in (0, N - 1) or y in (0, N - 1)
            v.d[(x, y, TOP)] = X['concrete_d'] if edge else base
            if not edge:
                lit = x == 1 or y == N - 2
                shade = x == N - 2 or y == 1
                c = X['concrete_l'] if lit and not shade else (H('#c9c7c0') if shade and not lit else base)
                if r.random() < 0.05:
                    c = H('#cfcdc6')  # a speck of aggregate
                v.d[(x, y, TOP + 1)] = c
    return v


# ============================================================================== buildings

def burger_shack():
    """2 x 2 blocks: a little red-roofed diner hut with a serving hatch and a giant burger on top."""
    v = Vox()
    W = D = 32
    base_slab(v, W, D)
    wall = lambda x, y, z: X['tomato'] if 12 <= z <= 13 else C['cream']
    walls(v, 3, 9, W - 3, D - 3, 1, 21, wall, 1)
    # serving hatch with a counter and stools
    v.erase(8, 9, 8, W - 8, 10, 15)
    box(v, 7, 6, 7, W - 7, 10, 8, C['wood'])
    for x in (10, 16, 22):
        cyl(v, x + 0.5, 4.5, 1, 5, 0.8, C['grey'])
        cyl(v, x + 0.5, 4.5, 5, 6, 1.6, X['tomato'])
    awning(v, 6, W - 6, 9, 18, 4, X['tomato'], C['cream'])
    # menu board beside the hatch
    box(v, 3, 8, 3, 6, 9, 11, C['dark'])
    for z in (5, 7, 9):
        box(v, 3, 7, z, 6, 8, z + 1, C['cream'])
    # flat roof with a red trim
    rbox(v, 2, 8, 21, W - 2, D - 2, 23, C['cream_d'], 2)
    for x in range(2, W - 2):
        v.d[(x, 8, 22)] = X['tomato']
    # the giant burger
    cx, cy = 16, 20
    for z, r, col in ((23, 9, X['bun_d']), (24, 9.5, X['bun']), (25, 10, X['patty']), (26, 10, X['patty']),
                      (27, 10.6, X['cheese']), (28, 10.4, X['lettuce']), (29, 9.6, X['tomato'])):
        cyl(v, cx, cy, z, z + 1, r, col)
    for z in range(30, 37):
        r = 10 * math.sqrt(max(0.0, 1 - ((z - 29.5) / 7.5) ** 2))
        cyl(v, cx, cy, z, z + 1, r, X['bun'])
    for (dx, dy, dz) in ((-4, -6, 33), (2, -7, 32), (6, -4, 33), (-1, -4, 35), (-7, -1, 32), (4, 1, 35)):
        v.d[(cx + dx, cy + dy, dz)] = X['sesame']
    flowers(v, 22, 28, 4, 1, seed=2)
    return v


def pizza_van():
    """2 x 1 blocks: a retro two-tone pizza truck (redone 21 Dec, "looks too cheap"). A real
    kitchen inside the hatch with a glowing brick oven, a scalloped awning, a proper cab, and a
    whole pizza with a slice sliding out as the roof sign."""
    v = Vox()
    chrome, trim, brick, brick_d = H('#dfe5ea'), C['sun_d'], H('#d9805f'), H('#bf6a4c')
    up, low, low_d = C['cream'], C['red'], C['red_d']

    def paint(x, y, z):
        return low_d if z < 5 else low if z < 9 else trim if z == 9 else up

    # chassis, then the kitchen box with a rounded, overhanging roof
    box(v, 2, 5, 2, 30, 14, 4, C['dark'])
    rbox(v, 0, 4, 3, 23, 15, 19, paint, 1)
    rbox(v, 0, 3, 19, 23, 16, 20, low, 1)
    rbox(v, 1, 4, 20, 22, 15, 21, low, 1)
    # the cab: a bonnet with a sloping windscreen above it
    rbox(v, 23, 4, 3, 32, 15, 10, paint, 1)
    for z in range(10, 17):
        front = 31 - (z - 9) // 2
        for x in range(22, front):
            for y in range(5, 14):
                v.d[(x, y, z)] = up
        if z < 16:
            for y in range(6, 13):  # windscreen, with a lighter glint
                v.d[(front - 1, y, z)] = C['glass'] if y + z in (21, 22) else C['sky']
            for x in range(24, front - 2):  # side windows
                for y in (5, 13):
                    v.d[(x, y, z)] = C['glass'] if x + z == 37 else C['sky']
    rbox(v, 22, 4, 17, 29, 15, 18, low, 1)
    # cab door line, handle, mirrors, lights, grille and bumpers
    for y in (4, 14):
        for z in range(4, 9):
            v.d[(23, y, z)] = low_d
        box(v, 25, y, 7, 27, y + 1, 8, chrome)
    box(v, 28, 3, 10, 29, 5, 12, chrome)
    box(v, 28, 14, 10, 29, 16, 12, chrome)
    for y in (5, 12):
        box(v, 32, y, 6, 33, y + 2, 8, X['flame_y'])
    for z in (5, 7):
        box(v, 32, 8, z, 33, 11, z + 1, chrome)
    box(v, 31, 4, 3, 33, 15, 4, chrome)
    box(v, -1, 4, 3, 0, 15, 4, chrome)
    for y in (5, 13):
        v.d[(-1, y, 7)] = v.d[(-1, y, 8)] = X['flame']
    # wheels tucked in arches, white hubs
    for wx in (5, 26):
        for y0, y1 in ((3, 5), (14, 16)):
            for x in range(wx - 4, wx + 5):
                for z in range(0, 8):
                    d = math.hypot(x - wx, z - 3)
                    for y in range(y0, y1):
                        outer = y == (3 if y0 == 3 else 15)
                        if d <= 3.3:
                            v.d[(x, y, z)] = (chrome if d < 1.1 else C['white'] if d < 1.9 else C['tyre']) if outer else C['tyre']
                        elif d <= 4.3 and not outer and z > 2:
                            v.d[(x, y, z)] = low_d
    # the kitchen: hollow behind the hatch
    v.erase(3, 4, 10, 20, 12, 18)
    box(v, 3, 11, 10, 20, 12, 18, H('#ffe3b8'))
    box(v, 3, 5, 17, 20, 11, 18, C['cream_d'])
    for x in range(12, 20):  # brick oven with a fire in its mouth
        for z in range(10, 18):
            if math.hypot(x + 0.5 - 16, z + 0.5 - 12.5) < 4.3 or z < 12:
                for y in range(8, 11):
                    v.d[(x, y, z)] = brick if (x + (z % 2) * 2) % 4 else brick_d
    for x in range(14, 18):
        for z in range(11, 14):
            if not (z == 13 and x in (14, 17)):
                v.d[(x, 8, z)] = X['flame_y'] if z == 11 else X['flame'] if z == 12 else C['dark']
    box(v, 4, 9, 14, 11, 11, 15, C['wood'])  # shelf of jars, and a stack of pizza boxes
    for x, c in ((4, X['sauce']), (6, C['leaf']), (8, X['cheese']), (10, X['sauce'])):
        box(v, x, 9, 15, x + 1, 10, 17, c)
    for z in range(10, 13):
        box(v, 4, 7, z, 9, 11, z + 1, C['white'] if z % 2 else X['crust'])
    # hatch frame and a deep wooden counter on brackets, with a fresh pizza and a menu
    box(v, 2, 3, 10, 3, 4, 18, trim)
    box(v, 20, 3, 10, 21, 4, 18, trim)
    box(v, 2, 0, 9, 21, 5, 10, C['wood_l'])
    box(v, 2, 0, 9, 21, 1, 10, C['wood'])
    for x in (10, 18):
        box(v, x, 2, 7, x + 1, 4, 9, C['wood_d'])
    for x in range(8, 14):
        for y in range(0, 5):
            d = math.hypot(x + 0.5 - 11, y + 0.5 - 2.5)
            if d < 2.9:
                v.d[(x, y, 10)] = X['crust'] if d > 2.0 else (X['pep'] if (x, y) in ((10, 2), (12, 3)) else X['cheese'])
    # striped awning: slopes out, scalloped edge
    for x in range(1, 22):
        c = low if ((x - 1) // 3) % 2 == 0 else C['white']
        for y, z in ((3, 19), (2, 19), (1, 18), (0, 18)):
            v.d[(x, y, z)] = c
        if (x - 1) % 3 == 1:
            v.d[(x, 0, 17)] = c
    # the back: a window with a gold sill, so it looks good from behind too
    box(v, 5, 15, 12, 17, 16, 13, trim)
    for x in range(6, 16):
        for z in range(13, 17):
            v.d[(x, 14, z)] = C['glass'] if x + z in (22, 23) else C['sky']
    # chimney for the oven
    box(v, 18, 11, 21, 20, 13, 25, C['grey'])
    box(v, 17, 10, 25, 21, 14, 26, C['grey_d'])
    # roof sign: a whole pizza, one slice sliding out, on two posts
    cx, cz, r = 9, 30, 7.6
    for x in (5, 12):
        box(v, x, 8, 21, x + 1, 9, 25, C['wood_d'])
    peps = ((5, 33), (5, 27), (10, 25), (13, 29), (9, 30))
    for x in range(-2, 24):
        for z in range(20, 44):
            for slid in (0, 1):  # the slice points up and to the right, moved out two voxels
                px, pz = (x - 2 * slid) + 0.5 - cx, (z - 2 * slid) + 0.5 - cz
                d, a = math.hypot(px, pz), math.degrees(math.atan2(pz, px))
                if d > r or (20 <= a <= 70) != bool(slid):
                    continue
                crusty = d > r - 1.7
                top = X['crust'] if crusty else X['sauce'] if d > r - 2.5 else X['cheese']
                for y in range(6 if crusty else 7, 10):
                    v.d[(x, y, z)] = top if y < 9 else X['crust']
                near = math.hypot(px - 3.4, pz - 3.4) < 1.3 if slid else any(
                    math.hypot(x + 0.5 - a_, z + 0.5 - b_) < 1.5 for a_, b_ in peps)
                if near and not crusty:
                    v.d[(x, 6, z)] = X['pep']
    for x, z in ((7, 28), (6, 30), (9, 34), (12, 27)):  # basil
        v.d[(x, 6, z)] = C['leaf']
    return v


def popcorn_cart():
    """1 x 1 block: a red-and-white striped cart with a glass box full of popcorn."""
    v = Vox()
    W = D = 16
    rbox(v, 1, 4, 3, W - 1, D - 3, 10, X['tomato'], 1)
    box(v, 1, 4, 10, W - 1, D - 3, 11, C['white'])
    for x in range(2, W - 2, 3):
        box(v, x, 3, 4, x + 1, 4, 9, C['white'])
    for x in (0, W - 2):
        wheel_x(v, x, 8, 3, 3)
        wheel_x(v, x + 1, 8, 3, 3)
    box(v, 3, D - 3, 8, W - 3, D - 2, 9, C['wood_d'])
    # glass box with popcorn
    for x in range(3, 13):
        for y in range(5, 12):
            for z in range(11, 19):
                edge = x in (3, 12) or y in (5, 11) or z == 18
                heap = 15 + ((x * 5 + y * 3) % 3 == 0)
                if z < heap:
                    v.d[(x, y, z)] = (X['corn'], X['corn_y'], C['white'])[(x * 2 + y + z * 3) % 5 % 3]
                elif edge:
                    v.d[(x, y, z)] = C['glass']
    # striped roof on four posts
    for x in (2, 13):
        for y in (4, 12):
            box(v, x, y, 11, x + 1, y + 1, 20, C['white'])
    for x in range(1, 15):
        for y in range(3, 14):
            v.d[(x, y, 20)] = X['tomato'] if (x // 2) % 2 else C['white']
    for x in range(4, 12):
        v.d[(x, 3, 21)] = X['tomato']
    box(v, 6, 7, 21, 10, 10, 23, X['tomato'])
    box(v, 6, 7, 23, 10, 10, 25, X['corn'])
    return v


def smoothie_hut():
    """2 x 2 blocks: a bamboo beach hut with a straw roof and a giant berry smoothie on top."""
    v = Vox()
    W = D = 32
    base_slab(v, W, D, C['stone'], C['stone_d'])
    bam = lambda x, y, z: X['bamboo_d'] if z % 5 == 0 else (X['bamboo'] if (x + y) % 3 else X['bamboo_d'])
    walls(v, 4, 10, W - 4, D - 4, 1, 18, bam, 1)
    v.erase(8, 10, 8, W - 8, 11, 15)
    box(v, 7, 7, 7, W - 7, 11, 8, X['thatch_d'])
    # fruit on the counter
    for x, c in ((9, X['berry']), (12, X['mango']), (15, X['lettuce']), (18, X['berry']), (21, X['mango'])):
        box(v, x, 8, 8, x + 2, 10, 10, c)
    # straw roof: a low pyramid with a fringe
    for k in range(9):
        x0, x1, y0, y1 = 1 + k, W - 1 - k, 7 + k, D - 1 - k
        if x0 >= x1 or y0 >= y1:
            break
        for x in range(x0, x1):
            for y in range(y0, y1):
                v.d[(x, y, 18 + k)] = X['thatch'] if (x + y + k) % 4 else X['thatch_d']
    for x in range(1, W - 1):
        if x % 2:
            v.d[(x, 7, 17)] = X['thatch_d']
    # the giant smoothie cup on top
    cx, cy = 16, 18
    for z in range(26, 38):
        r = 4.2 + (z - 26) * 0.12
        cyl(v, cx, cy, z, z + 1, r, X['berry'] if z < 36 else C['white'])
    cyl(v, cx, cy, 38, 39, 5.6, C['white'])
    for t in range(0, 9):
        v.d[(cx + 2 + t // 3, cy, 39 + t)] = X['tomato']
    ball(v, cx - 4, cy - 4, 37, 2.2, X['mango'])
    flowers(v, 5, 11, 5, 1, seed=3)
    return v


def cocoa_kiosk():
    """2 x 1 blocks: a little wooden kiosk with a red roof and a steaming giant mug."""
    v = Vox()
    W, D = 32, 16
    plank = lambda x, y, z: C['plank'] if (z // 2) % 2 else C['wood_l']
    walls(v, 2, 4, W - 2, D - 1, 1, 17, plank, 1)
    v.erase(6, 4, 7, W - 6, 5, 14)
    box(v, 5, 1, 6, W - 5, 5, 7, C['wood_d'])
    for x in (8, 13, 18, 23):
        box(v, x, 2, 7, x + 2, 4, 10, C['white'])
        box(v, x, 2, 9, x + 2, 4, 10, X['cocoa'])
    gable_roof(v, 2, W - 2, 4, D - 1, 17, X['tomato'], H('#d85a5a'), C['cream'])
    # snow on the roof ridge, for the cosy winter look
    for x in range(0, W):
        v.d[(x, 9, 23)] = X['snow']
        v.d[(x, 10, 23)] = X['snow']
    # the mug sign
    cx = 16
    box(v, cx - 1, 8, 23, cx + 1, 10, 26, C['wood_d'])
    for x in range(cx - 5, cx + 4):
        for z in range(26, 35):
            v.d[(x, 8, z)] = C['teal'] if z > 26 else C['teal_d']
    for x in range(cx - 4, cx + 3):
        v.d[(x, 7, 34)] = X['cocoa_l']
    for z in range(28, 33):
        v.d[(cx + 5, 8, z)] = C['teal']
    v.d[(cx + 4, 8, 28)] = C['teal']
    v.d[(cx + 4, 8, 32)] = C['teal']
    for x, z0 in ((cx - 3, 36), (cx, 37), (cx + 2, 36)):
        for k in range(4):
            v.d[(x + (k % 2), 8, z0 + k)] = X['steam']
    return v


def bubble_tea_stand():
    """1 x 1 block: a pastel bubble tea stand (Cam, 21 Dec: "remove wheels and have it as a
    stand"). A panelled counter under a striped, scalloped canopy, drinks and a tea urn on the
    worktop, syrups on the back shelf, and a giant cup of bubble tea on the roof."""
    v = Vox()
    lil, lil_d, white, wood = X['lilac'], X['lilac_d'], C['white'], C['wood_l']
    # stone step and a U-shaped counter you can see into
    rbox(v, 0, 1, 0, 16, 16, 1, C['stone'], 1)
    rbox(v, 1, 3, 1, 15, 15, 9, lil, 1)
    v.erase(3, 7, 2, 13, 13, 9)
    box(v, 3, 7, 1, 13, 13, 2, wood)
    box(v, 2, 2, 2, 14, 3, 8, lil_d)  # front panel with a row of pearls
    box(v, 3, 2, 3, 13, 3, 7, white)
    for x in (4, 7, 10):
        box(v, x, 2, 4, x + 2, 3, 6, X['pearl'])
    # white worktop with a wooden lip
    rbox(v, 0, 1, 9, 16, 16, 10, white, 1)
    v.erase(3, 7, 9, 13, 13, 10)
    box(v, 1, 1, 9, 15, 2, 10, wood)
    # corner posts
    for x in (1, 14):
        for y in (3, 14):
            box(v, x, y, 10, x + 1, y + 1, 20, white)
    # back shelf of syrups
    box(v, 2, 13, 13, 14, 15, 14, wood)
    for x, c in ((3, X['berry']), (5, X['mango']), (7, C['leaf_l']), (9, X['berry']), (11, C['sky_d'])):
        box(v, x, 13, 14, x + 1, 14, 16, c)
        v.d[(x, 13, 16)] = white
    box(v, 2, 14, 10, 14, 15, 13, lil)
    # on the worktop: three drinks ready to go and a tea urn
    for x, c in ((3, X['tea']), (6, X['berry']), (9, X['mango'])):
        box(v, x, 3, 10, x + 2, 5, 11, X['pearl'])
        box(v, x, 3, 11, x + 2, 5, 13, c)
        box(v, x, 3, 13, x + 2, 5, 14, white)
        v.d[(x + 1, 4, 14)] = v.d[(x + 1, 4, 15)] = lil_d
    box(v, 12, 3, 10, 14, 6, 14, C['grey'])
    box(v, 12, 3, 14, 14, 6, 15, C['grey_d'])
    v.d[(12, 2, 11)] = C['sun_d']
    # striped canopy, stepped up to a flat top, scallops all round
    def stripe(x, y, z):
        return lil if ((x + 1) // 3) % 2 == 0 else white
    rbox(v, -1, 0, 19, 17, 17, 20, stripe, 1)
    rbox(v, 0, 1, 20, 16, 16, 21, stripe, 1)
    rbox(v, 2, 3, 21, 14, 14, 22, stripe, 1)
    for x in range(0, 16):
        if x % 3 == 0:
            for y in (0, 16):
                v.d[(x, y, 18)] = stripe(x, y, 18)
    for y in range(1, 16):
        for x in (-1, 16):
            v.d[(x, y, 19)] = lil if (y // 3) % 2 == 0 else white
            if y % 3 == 1:
                v.d[(x, y, 18)] = v.d[(x, y, 19)]
    # the big cup: pearls at the bottom, strawberry milk tea fading to foam, dome lid and a straw
    cx, cy = 8, 9
    tea_l = H('#ffd3df')
    for z in range(22, 34):
        g = 0 if z < 25 else 1  # flares out towards the lid
        rbox(v, 4 - g, 5 - g, z, 12 + g, 13 + g, z + 1, C['pink'] if z < 29 else tea_l if z < 32 else C['white'], 2)
    for (x, y, z), c in list(v.d.items()):  # neat rows of small pearls round the bottom
        if z in (22, 24, 26) and c == C['pink'] and (x + y + z // 2) % 2 == 0:
            v.d[(x, y, z)] = X['pearl']
    rbox(v, 2, 3, 34, 14, 15, 35, white, 2)
    cyl(v, cx, cy, 35, 37, 4.4, C['glass'])
    cyl(v, cx, cy, 37, 38, 3.0, C['glass'])
    for z in range(38, 43):
        x = 8 + (z - 38) // 2
        box(v, x, 8, z, x + 2, 10, z + 1, X['berry'] if z % 2 else X['berry_d'])

    return v


# name, builder, footprint (blocks W, D)
BUILDINGS = [
    ('Bld_BurgerShack', burger_shack, (2, 2)),
    ('Bld_PizzaVan', pizza_van, (2, 1)),
    ('Bld_PopcornCart', popcorn_cart, (1, 1)),
    ('Bld_SmoothieHut', smoothie_hut, (2, 2)),
    ('Bld_CocoaKiosk', cocoa_kiosk, (2, 1)),
    ('Bld_BubbleTea', bubble_tea_stand, (1, 1)),
]


# ============================================================================== decor: nature

def pine_tree():
    v = Vox()
    cyl(v, 12, 12, 0, 10, 1.8, C['wood_d'])
    for z in range(6, 46):
        tier = 0 if z < 20 else (1 if z < 33 else 2)
        z0 = (6, 20, 33)[tier]
        span = (14, 13, 13)[tier]
        r = (11.5, 9.0, 6.5)[tier] * (1 - (z - z0) / (span + 2)) + 0.6
        cyl(v, 12, 12, z, z + 1, r, lambda x, y, zz: X['pine_l'] if (x + y + zz) % 5 == 0 else (X['pine'] if (x * 3 + y) % 4 else X['pine_d']))
    v.d[(12, 12, 46)] = X['pine_l']
    return v


def weeping_willow():
    v = Vox()
    cyl(v, 16, 16, 0, 22, 2.4, C['wood'])
    ball(v, 16, 16, 27, 12, lambda x, y, z: X['willow'] if (x + z) % 3 else X['willow_d'], 0.55)
    r = random.Random(7)
    for k in range(72):
        a = math.radians(k * 5 + r.uniform(-3, 3))
        rr = r.uniform(9.5, 12.5)
        x, y = int(16 + math.cos(a) * rr), int(16 + math.sin(a) * rr)
        bottom = r.randint(5, 13)
        for z in range(bottom, 26):
            v.d[(x, y, z)] = X['willow'] if (z + k) % 4 else X['willow_d']
    return v


def box_hedge():
    v = Vox()
    for x in range(16):
        for y in range(16):
            for z in range(0, 12):
                c = X['hedge'] if (x * 7 + y * 3 + z * 5) % 6 else X['hedge_d']
                if z == 11:
                    c = X['hedge_l'] if (x + y) % 4 else X['hedge']
                v.d[(x, y, z)] = c
    # soft corners
    for x, y in ((0, 0), (15, 0), (0, 15), (15, 15)):
        v.d.pop((x, y, 11), None)
    return v


def cactus_pots():
    v = Vox()
    for (cx, cy, h) in ((6, 9, 6), (16, 7, 8), (26, 10, 5)):
        for z in range(0, h):
            cyl(v, cx, cy, z, z + 1, 3.0 + z * 0.15, X['pot'] if z < h - 1 else X['pot_d'])
    cac = lambda x, y, z: X['cactus'] if (x + z) % 3 else X['cactus_d']
    cyl(v, 6, 9, 6, 16, 1.6, cac)
    cyl(v, 16, 7, 8, 28, 2.2, cac)
    cyl(v, 13, 7, 15, 22, 1.2, cac); box(v, 13, 6, 15, 15, 8, 16, X['cactus'])
    cyl(v, 19.5, 7, 18, 25, 1.2, cac); box(v, 17, 6, 18, 20, 8, 19, X['cactus'])
    ball(v, 26, 10, 8, 3.2, cac)
    for (x, y, z, c) in ((16, 7, 28, X['berry']), (26, 10, 11, H('#fff07a')), (6, 9, 16, X['berry'])):
        v.d[(x, y, z)] = c
    return v


def fern_stump():
    v = Vox()
    cyl(v, 16, 16, 0, 8, 5.2, lambda x, y, z: C['wood_d'] if (x + y) % 4 else C['wood'])
    ring(v, 16, 16, 8, 9, 5.2, 0, lambda x, y, z: C['wood_l'] if int(math.hypot(x + 0.5 - 16, y + 0.5 - 16)) % 2 else C['plank'])
    for (x, y) in ((12, 19), (13, 20)):
        v.d[(x, y, 9)] = X['leaf']
    for k in range(7):
        a = math.radians(k * 51 + 15)
        at = lambda t, z: (16 + math.cos(a) * t, 16 + math.sin(a) * t, z)
        for (t0, z0), (t1, z1) in (((6, 0), (7, 5)), ((7, 5), (9, 6)), ((9, 6), (11, 3))):
            line(v, at(t0, z0), at(t1, z1), X['fern'] if k % 2 else X['cactus'], 2)
    return v, {'seats': [(16, 16, 9, 0, -1)]}


# ============================================================================== decor: lights and water

def tiki_torches():
    v = Vox()
    for x in (3, 25):
        for z in range(0, 26):
            box(v, x, 7, z, x + 2, 9, z + 1, C['wood'] if (z // 4) % 2 else C['wood_d'])
        box(v, x - 1, 6, 26, x + 3, 10, 28, C['wood_d'])
        for z, r, c in ((28, 1.8, X['flame']), (29, 1.6, X['flame']), (30, 1.3, X['flame_y']), (31, 1.0, X['flame_y']), (32, 0.6, X['glow'])):
            cyl(v, x + 1, 8, z, z + 1, r, c)
    return v, {'light': (15, 8, 30)}


def stone_lantern():
    """A garden lantern in warm red stone (Cam, 21 Dec)."""
    v = Vox()
    red, red_d, red_l = H('#c4594a'), H('#a3443a'), H('#e07f6a')
    st = lambda x, y, z: red if (x + y + z) % 4 else red_d
    rbox(v, 4, 4, 0, 16, 16, 4, st, 2)
    rbox(v, 7, 7, 4, 13, 13, 12, st, 1)
    rbox(v, 4, 4, 12, 16, 16, 14, st, 2)
    rbox(v, 5, 5, 14, 15, 15, 20, st, 1)
    box(v, 7, 4, 15, 13, 16, 19, X['glow'])
    box(v, 4, 7, 15, 16, 13, 19, X['glow'])
    for k in range(5):
        rbox(v, 2 + k, 2 + k, 20 + k, 18 - k, 18 - k, 21 + k, red_l if k == 0 else st, 1)
    v.d[(10, 10, 25)] = red_l
    return v, {'light': (10, 10, 17)}


def rock_waterfall():
    v = Vox()
    r = random.Random(3)
    for (cx, cy, cz, rad) in ((16, 22, 8, 10), (9, 20, 6, 7), (24, 21, 7, 7), (16, 22, 18, 7), (12, 24, 24, 5)):
        ball(v, cx, cy, cz, rad, lambda x, y, z: X['rock_l'] if z > cz + rad * 0.5 else (X['rock'] if (x + y + z) % 3 else X['rock_d']), 0.9)
    # pool in front
    for x in range(4, 30):
        for y in range(2, 14):
            d = math.hypot((x - 16) / 13.0, (y - 8) / 6.5)
            if d <= 1:
                v.d[(x, y, 0)] = X['rock_d']
                v.d[(x, y, 1)] = X['rock'] if d > 0.85 else (X['water'] if (x + y) % 5 else X['water_l'])
    # the falling water down the front of the rocks
    rocks, last = {k for k in v.d if k[2] > 1}, {}
    for z in range(2, 26):
        for x in range(13, 19):
            face = [yy for yy in range(0, 32) if (x, yy, z) in rocks]
            y = min(face) - 1 if face else last.get(x, 14)
            y = max(11, min(y, last.get(x, 99) + 3))
            for yy in range(min(y, last.get(x, y)), max(y, last.get(x, y))):
                v.d[(x, yy, z)] = X['water']
            last[x] = y
            v.d[(x, y, z)] = X['water_l'] if (x + z) % 3 == 0 else X['water']
    for x in range(12, 20):
        v.d[(x, 11, 2)] = X['spot']
    for _ in range(10):
        v.d[(r.randint(5, 28), r.randint(18, 30), r.randint(1, 4))] = X['fern']
    return drop_loose(v)


def mushroom_lamp():
    v = Vox()
    cyl(v, 10, 10, 0, 14, 2.2, C['cream'])
    cyl(v, 10, 10, 0, 1, 3.2, C['cream_d'])
    for z in range(14, 22):
        r = 8.5 * math.sqrt(max(0.0, 1 - ((z - 13.5) / 8.5) ** 2)) + 0.6
        cyl(v, 10, 10, z, z + 1, r, X['shroom'])
    cyl(v, 10, 10, 14, 15, 7.4, X['glow'])
    spots = [(math.radians(a), math.radians(e)) for a, e in ((20, 30), (90, 25), (160, 32), (230, 28), (300, 30), (55, 62), (200, 62), (270, 60), (130, 60))]
    for (x, y, z), c in list(v.d.items()):
        if c != X['shroom']:
            continue
        dx, dy, dz = x + 0.5 - 10, y + 0.5 - 10, z + 0.5 - 13.5
        n = math.sqrt(dx * dx + dy * dy + dz * dz)
        for a, e in spots:
            if (dx * math.cos(a) * math.cos(e) + dy * math.sin(a) * math.cos(e) + dz * math.sin(e)) / n > 0.972:
                v.d[(x, y, z)] = X['spot']
    return v, {'light': (10, 10, 12)}


# ============================================================================== decor: seats

def swing_seat():
    """A garden swing (redone 21 Dec: "do a much better design pass ... check where the ropes are
    connecting"). A braced A-frame under a striped canopy; a slatted bench with cushions hangs
    from four ropes, each running from an iron ring under the beam to an eyelet on an arm."""
    v = Vox()
    wood, wood_l, wood_d, iron = C['wood'], C['wood_l'], C['wood_d'], C['grey_d']
    W = 42
    for x in (1, W - 4):
        for s in (-1, 1):
            for z in range(0, 38):  # splayed legs, 3 x 2, standing on feet
                y = 15 + s * (12 - z * 10 / 37)
                box(v, x, int(round(y)), z, x + 3, int(round(y)) + 2, z + 1, wood)
            y = 15 + s * 12
            box(v, x - 1, y - 1, 0, x + 4, y + 3, 2, wood_d)
        box(v, x + 1, 6, 12, x + 2, 26, 14, wood_d)  # brace between the legs
    box(v, 0, 13, 36, W, 18, 39, wood)
    for x in (0, W - 1):
        box(v, x, 13, 36, x + 1, 18, 39, wood_d)
    # canopy: two sloping sides, striped, with a scalloped edge
    def cloth(x, y, z):
        return C['teal'] if ((x + 1) // 4) % 2 == 0 else C['white']
    for y in range(3, 28):
        z = 43 - abs(y - 15) // 3
        for x in range(-1, W + 1):
            v.d[(x, y, z)] = cloth(x, y, z)
        for x in (3, W - 4):
            if 10 <= y <= 20:
                box(v, x, y, 39, x + 1, y + 1, z, wood)
    for x in range(-1, W + 1):
        for y in (3, 27):
            v.d[(x, y, 38)] = cloth(x, y, 38)
            if (x + 1) % 4 in (1, 2):
                v.d[(x, y, 37)] = cloth(x, y, 37)
    # --- the part that swings
    m = Vox()
    ax = (7, 33)  # the two arms are x .. x + 2; the ropes run down their middles
    # base frame with slats, and a slatted back leaning on a top rail
    box(m, 7, 8, 11, 36, 10, 13, wood)
    box(m, 7, 21, 11, 36, 23, 13, wood)
    for y in range(10, 21):
        if y % 3:
            box(m, 9, y, 12, 34, y + 1, 13, wood_l)
    for x in range(9, 34):
        if x % 4 != 1:
            box(m, x, 22, 13, x + 1, 23, 24, wood_l)
    box(m, 9, 21, 24, 34, 23, 26, wood)
    box(m, 13, 21, 26, 30, 23, 27, wood)
    for x in ax:
        box(m, x, 8, 11, x + 3, 23, 13, wood)
        for y in (8, 21):
            box(m, x, y, 13, x + 3, y + 2, 19, wood)
        box(m, x, 7, 19, x + 3, 24, 20, wood_l)
        for y in (9, 21):
            box(m, x + 1, y, 20, x + 2, y + 1, 21, iron)  # eyelet
    # ropes: eyelet to ring, never a gap between steps
    for x in ax:
        for y0 in (9, 21):
            prev = y0
            for z in range(21, 34):
                y = int(round(y0 + (15 - y0) * (z - 20) / 14))
                for yy in range(min(prev, y), max(prev, y) + 1):
                    m.d[(x + 1, yy, z)] = X['rope'] if z % 3 else C['wood_l']
                prev = y
        box(m, x, 14, 34, x + 3, 17, 35, iron)
        box(m, x + 1, 15, 35, x + 2, 16, 36, iron)
    # a fat seat cushion with piping, a back cushion and two pillows
    rbox(m, 10, 8, 13, 33, 20, 15, C['teal'], 1)
    for x in range(11, 32):
        m.d[(x, 8, 15 - 1)] = C['white']
    box(m, 10, 19, 15, 33, 21, 23, C['teal'])
    for x in (17, 25):
        box(m, x, 19, 16, x + 1, 20, 22, C['teal_d'])
    for x, c, d in ((10, C['sun'], C['sun_d']), (27, X['berry'], X['berry_d'])):
        rbox(m, x, 16, 15, x + 6, 19, 21, c, 1)
        box(m, x + 2, 15, 17, x + 4, 16, 19, d)
    return v, {'move': (m, 'Swing', 'x', (21, 15, 36)),
               'move_seats': [(17, 12, 15, 0, -1), (26, 12, 15, 0, -1)]}


def deckchairs():
    v = Vox()
    for x0, col in ((2, X['canvas1']), (22, X['canvas3'])):
        for k in range(14):
            y = 4 + k
            z = 3 + int(k * 0.95) if k > 5 else 6 - k // 3
            for x in range(x0, x0 + 12):
                v.d[(x, y, z)] = col if (x - x0) // 3 % 2 == 0 else X['canvas2']
        for x in (x0, x0 + 11):
            line(v, (x, 3, 0), (x, 18, 16), C['wood'], 1)
            line(v, (x, 10, 0), (x, 6, 7), C['wood'], 1)
    box(v, 15, 6, 0, 19, 10, 6, C['wood_l'])  # a little side table
    box(v, 16, 7, 6, 18, 9, 8, X['berry'])
    return v, {'seats': [(8, 8, 6, 0, -1), (28, 8, 6, 0, -1)]}


def giant_nest():
    """A giant bird's nest to climb into (replaced the hammock, Cam, 21 Dec). Woven twigs on a
    ring of logs, open at the front, with three big eggs and a chick hatching out of one."""
    v = Vox()
    twigs = [C['wood'], C['wood_d'], C['wood_l'], H('#b98a5a'), C['wood']]
    cx = cy = 17
    for x in range(0, 35):
        for y in range(0, 35):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d, a = math.hypot(dx, dy), math.degrees(math.atan2(dy, dx))
            front = abs(a + 90) < 38  # a dip to step in through
            for z in range(0, 12):
                out = 12.5 + 3.2 * math.sin(math.pi * min(1, (z + 1) / 11))
                rim = 5 if front else 12 if abs(a - 90) < 60 else 10
                if d <= out and z < 4:
                    v.d[(x, y, z)] = twigs[(int((a + 180) / 9) + z * 2) % 5]
                elif 11.2 <= d <= out and z < rim:
                    v.d[(x, y, z)] = twigs[(int((a + 180) / 9 + z * 0.8) + z) % 5]
                elif d < 11.2 and z == 4:
                    v.d[(x, y, z)] = C['straw'] if (x * 5 + y * 3) % 7 else X['thatch_d']
    # loose twigs poking out, and a few leaves woven in
    for a, z in ((10, 6), (55, 9), (120, 8), (165, 5), (205, 7), (330, 7)):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        line(v, (cx + c * 13, cy + s * 13, z), (cx + c * 17.5, cy + s * 17.5, z + 2), C['wood_d'], 2)
    for a, z in ((25, 9), (100, 11), (150, 9), (190, 9), (350, 9)):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        box(v, int(cx + c * 14), int(cy + s * 14), z, int(cx + c * 14) + 3, int(cy + s * 14) + 2, z + 1, X['leaf'])
    # speckled eggs along the back
    for ex, ey, c, spot in ((10, 21, C['sky'], C['sky_d']), (25, 21, C['pink'], C['pink_d'])):
        ball(v, ex, ey, 10, 4.3, lambda x, y, z: spot if (x * 7 + y * 5 + z * 3) % 13 == 0 else c, 1.35)
    # the middle one has hatched: a jagged shell with a chick peeping out
    ball(v, 17.5, 24, 10, 4.6, C['cream'], 1.3)
    for (x, y, z) in list(v.d):
        if abs(x - 17) < 6 and abs(y - 24) < 6 and v.d[(x, y, z)] == C['cream'] and z > 10 + (x % 2):
            del v.d[(x, y, z)]
    ball(v, 17.5, 24, 14, 3.6, C['sun'])
    for x in (15, 19):
        v.d[(x, 20, 15)] = C['dark']
        if (x, 21, 15) not in v.d:
            v.d[(x, 21, 15)] = C['sun']
    box(v, 17, 19, 14, 18, 21, 15, X['flame'])
    box(v, 17, 23, 18, 18, 24, 20, C['sun_d'])
    return settle(v), {'seats': [(12, 12, 5, 0, -1), (22, 12, 5, 0, -1)]}


# ============================================================================== decor: play

def slide():
    """A playground slide: climb the ladder, whoosh down the yellow chute."""
    v = Vox()
    fr = lambda x, y, z: X['frame'] if (z // 3) % 2 else X['frame_d']
    for x in (1, 9):
        for y in (6, 16):
            box(v, x, y, 0, x + 2, y + 2, 45, fr)
    for z in range(3, 26, 4):
        box(v, 1, 6, z, 11, 8, z + 1, C['wood_l'])  # ladder rungs on the front
    box(v, 1, 6, 24, 11, 18, 26, C['wood'])  # platform
    for y in (6, 16):
        box(v, 1, y, 26, 11, y + 2, 30, X['frame'])  # side rails
    # a peaked roof, high enough to stand under (Cam, 21 Dec: "raise the ceiling of this")
    for k in range(0, 5):
        box(v, -1, 4 + k * 2, 45 + k, 13, 20 - k * 2, 46 + k, X['seesaw'] if k % 2 == 0 else X['seesaw_d'])
    for k in range(0, 32):
        z = int(24 - k * 0.72)
        x = 11 + k
        for y in range(8, 16):
            v.d[(x, y, max(z, 1))] = X['slide'] if 9 <= y <= 14 else X['slide_d']
            if y in (8, 15):
                v.d[(x, y, max(z, 1) + 1)] = X['slide_d']
        if k % 8 == 4 and z > 4:
            box(v, x, 11, 0, x + 1, 13, z, X['frame_d'])
    for x in range(42, 47):
        for y in range(8, 16):
            v.d[(x, y, 1)] = X['slide']
    return v, {'slide': [(6, 7, 3), (6, 12, 27), (12, 12, 26), (42, 12, 3), (47, 12, 2), (54, 12, 0)]}


def see_saw():
    v = Vox()
    for z in range(0, 9):
        w = int(5 - z * 0.45)
        box(v, 20 - w, 10, z, 20 + w + 1, 15, z + 1, X['frame'] if z < 7 else X['frame_d'])
    m = Vox()
    box(m, 0, 10, 9, 41, 15, 11, X['seesaw'])
    for x in range(0, 41, 4):
        box(m, x, 10, 9, x + 1, 15, 10, X['seesaw_d'])
    for x in (8, 32):
        box(m, x, 11, 11, x + 1, 14, 16, C['grey'])
        box(m, x, 9, 15, x + 1, 16, 16, C['grey_d'])
    for x in (2, 35):
        box(m, x, 10, 11, x + 4, 15, 12, C['teal'])
    return v, {'move': (m, 'Seesaw', 'y', (20, 12, 9)),
               'move_seats': [(4, 12, 12, 1, 0), (37, 12, 12, -1, 0)]}


def bunny_rider():
    """A bouncy spring rider shaped like a pink bunny."""
    v = Vox()
    cyl(v, 10, 12, 0, 1, 6, C['grey'])
    m = Vox()
    for z in range(1, 9):
        ring(m, 10, 12, z, z + 1, 2.6, 1.2, C['grey_d'] if z % 2 else C['grey'])
    ball(m, 10, 13, 13, 6.2, lambda x, y, z: X['bunny'] if (x + y + z) % 4 else X['bunny_d'], 0.75)
    ball(m, 10, 6, 17, 4.4, X['bunny'])
    for x in (8, 12):
        box(m, x, 6, 20, x + 1, 8, 28, X['bunny'])
        box(m, x, 6, 21, x + 1, 7, 27, X['berry'])
    for x in (8, 12):
        m.d[(x, 2, 18)] = C['dark']
    m.d[(10, 1, 16)] = X['berry']
    ball(m, 10, 19, 14, 2.0, C['white'])
    box(m, 3, 10, 18, 18, 11, 19, C['grey_d'])  # handlebar
    box(m, 6, 12, 18, 15, 17, 19, X['bunny_d'])
    return v, {'move': (m, 'Rock', 'x', (10, 12, 1)), 'move_seats': [(10, 14, 19, 0, -1)]}


def sandpit():
    v = Vox()
    for x in range(0, 34):
        for y in range(0, 26):
            edge = x in (0, 1, 32, 33) or y in (0, 1, 24, 25)
            top = 4 if edge else 3
            for z in range(0, top):
                v.d[(x, y, z)] = (C['wood_l'] if z == top - 1 else C['wood']) if edge else (X['sand'] if (x * 3 + y) % 7 else X['sand_d'])
    # a sandcastle, a bucket and a spade
    for z, r in ((3, 3.6), (4, 3.4), (5, 3.2), (6, 2.0), (7, 1.8)):
        cyl(v, 24, 16, z, z + 1, r, X['sand_d'] if z < 6 else X['sand'])
    v.d[(24, 16, 8)] = X['seesaw']
    for z in range(3, 7):
        ring(v, 9, 17, z, z + 1, 2.4 + (z - 3) * 0.2, 1.2, X['bucket'])
    box(v, 26, 6, 3, 28, 13, 4, X['seesaw'])
    box(v, 25, 4, 3, 29, 6, 4, C['grey'])
    return v, {'seats': [(12, 9, 3, 0, -1), (20, 9, 3, 0, -1)]}


def tyre_swing():
    v = Vox()
    for x in (0, 26):
        line(v, (x, 6, 0), (x, 12, 38), C['wood_d'], 2)
        line(v, (x, 18, 0), (x, 12, 38), C['wood_d'], 2)
    box(v, 0, 11, 38, 28, 15, 41, C['wood'])
    m = Vox()
    ring(m, 14, 13, 8, 12, 6.4, 3.0, X['tyre'])
    for a in (90, 210, 330):
        ax = 14 + math.cos(math.radians(a)) * 5
        ay = 13 + math.sin(math.radians(a)) * 5
        line(m, (ax, ay, 11), (14, 13, 21), X['rope'], 2)  # tied round the tyre
    box(m, 14, 13, 21, 16, 15, 36, X['rope'])
    box(m, 13, 12, 20, 17, 16, 22, C['wood_l'])  # the knot
    box(m, 13, 12, 36, 17, 16, 38, C['grey_d'])  # iron ring under the beam
    return v, {'move': (m, 'Swing', 'x', (14, 13, 39)), 'move_seats': [(14, 16, 12, 0, -1)]}


def telescope():
    """A blue and gold telescope on a wooden tripod, pointing up at the sky (front = -y)."""
    v = Vox()
    for a in (90, 210, 330):
        line(v, (12 + math.cos(math.radians(a)) * 7, 14 + math.sin(math.radians(a)) * 7, 0), (12, 14, 15), C['wood_d'], 2)
    cyl(v, 13, 15, 14, 21, 1.8, C['sun_d'])
    # the tube: a slim eyepiece, then two wider sections with gold bands and a glass end
    ca, sa = math.cos(math.radians(28)), math.sin(math.radians(28))
    for x in range(8, 18):
        for y in range(-4, 30):
            for z in range(10, 40):
                dy, dz = y + 0.5 - 15, z + 0.5 - 22
                t = -dy * ca + dz * sa  # along the tube, forwards
                off = math.hypot(x + 0.5 - 13, dy * sa + dz * ca)
                if not -13 <= t <= 17:
                    continue
                rad = 1.3 if t < -8 else (2.1 if t < 4 else 3.1)
                band = -8 <= t < -6.5 or 4 <= t < 5.8 or t > 15.2
                if off <= rad + (0.5 if band else 0):
                    glass = t > 15.2 and off < 2.2
                    v.d[(x, y, z)] = C['glass'] if glass else C['sun'] if band else C['dark'] if t < -11.5 else X['frame_d']
    return v, {'look': (13, 26, 16)}


# ============================================================================== decor: garden

def flower_barrow():
    v = Vox()
    for z in range(5, 13):
        inset = (12 - z) // 2
        for x in range(3 + inset, 25 - inset):
            for y in range(6 + inset // 2, 20 - inset // 2):
                if z == 5 or x in (3 + inset, 24 - inset) or y in (6 + inset // 2, 19 - inset // 2):
                    v.d[(x, y, z)] = X['barrow'] if z < 11 else X['barrow_d']
    for x in range(5, 23):
        for y in range(8, 18):
            v.d[(x, y, 11)] = X['soil']
    cols = [C['flower_p'], C['flower_y'], C['flower_w'], C['flower_b'], X['berry']]
    r = random.Random(5)
    for _ in range(36):
        x, y = r.randint(5, 22), r.randint(8, 17)
        z = 12 + r.randint(0, 3)
        v.d[(x, y, z)] = cols[r.randrange(len(cols))] if r.random() < 0.6 else X['leaf']
        v.d[(x, y, z - 1)] = X['leaf']
    # the wheel turns the way the barrow is pushed, on an axle held by two arms
    for y in (12, 13):
        wheel_y(v, 0, y, 4, 4)
    for y in (10, 15):
        line(v, (0, y, 4), (8, y, 6), C['wood_d'], 1)
        line(v, (0, y, 5), (8, y, 7), C['wood_d'], 1)
    box(v, 0, 10, 4, 1, 16, 5, C['grey_d'])
    for y in (8, 17):
        line(v, (22, y, 8), (34, y, 11), C['wood_d'], 2)
        line(v, (19, y, 5), (21, y, 0), C['wood_d'], 2)
    return settle(v)


def scarecrow():
    v = Vox()
    box(v, 11, 11, 0, 13, 13, 30, C['wood_d'])
    box(v, 0, 11, 20, 24, 13, 22, C['wood_d'])
    coat = lambda x, y, z: X['coat'] if (x + z) % 5 else X['coat_d']
    rbox(v, 7, 9, 12, 17, 15, 24, coat, 1)
    for x in (1, 19):
        box(v, x, 10, 19, x + 5, 14, 23, coat)
        box(v, x - 1 if x == 1 else x + 5, 11, 19, x if x == 1 else x + 6, 13, 22, X['hat'])
    box(v, 9, 8, 16, 12, 9, 19, X['patch'])
    box(v, 13, 8, 13, 16, 9, 15, X['hat'])
    ball(v, 12, 12, 28, 4.5, X['sack'])
    for x in (10, 14):
        v.d[(x, 7, 29)] = C['dark']
    for x, z in ((10, 27), (11, 26), (12, 26), (13, 26), (14, 27)):  # a smile
        v.d[(x, 7, z)] = X['patch']
    cyl(v, 12, 12, 32, 33, 7.5, X['hat'])
    cyl(v, 12, 12, 33, 37, 4.2, X['hat'])
    cyl(v, 12, 12, 33, 34, 4.4, X['patch'])
    for (x, z) in ((7, 11), (9, 10), (15, 10), (17, 11)):
        box(v, x, 11, z, x + 1, 13, z + 2, X['hat'])
    return v


def veggie_patch():
    v = Vox()
    for x in range(0, 34):
        for y in range(0, 18):
            edge = x in (0, 1, 32, 33) or y in (0, 1, 16, 17)
            for z in range(0, 6 if edge else 5):
                v.d[(x, y, z)] = (C['wood_l'] if z == 5 else C['wood']) if edge else (X['soil'] if (x + y) % 3 else X['soil_d'])
    for x in range(4, 16, 3):
        for y in (5, 9, 13):
            v.d[(x, y, 5)] = X['carrot']
            for dz in (6, 7):
                v.d[(x, y, dz)] = X['leaf']
            v.d[(x + 1, y, 7)] = X['lettuce']
    for (cx, cy, r) in ((22, 6, 3.2), (27, 11, 3.6), (21, 12, 2.6)):
        ball(v, cx, cy, 5 + r * 0.8, r, lambda x, y, z: X['pumpkin'] if x % 2 else X['pumpkin_d'], 0.8)
        v.d[(int(cx), int(cy), int(5 + r * 1.6) + 1)] = X['leaf']
    return settle(v)


# ============================================================================== strung decor
# Bunting and string lights with a post at each end that the player picks (Cam, 21 Dec). The game
# strings short pieces between the posts (src/shared/Strung.luau). A piece's top row is the line.

def bunting_post():
    v = Vox()
    box(v, 2, 2, 0, 4, 4, 30, C['wood'])
    box(v, 1, 1, 0, 5, 5, 2, C['wood_d'])
    ball(v, 3, 3, 31, 1.8, C['sun'])
    return v


def bunting_flag(col):
    v = Vox()
    for x in range(7):
        v.d[(x, 0, 5)] = X['rope']
    for k in range(5):
        for dz in range(1, 6 - abs(k - 2) * 2):  # a stepped triangle
            v.d[(k + 1, 0, 5 - dz)] = col
    return v


def lights_post():
    v = Vox()
    box(v, 1, 1, 0, 3, 3, 32, C['wood'])
    box(v, 0, 0, 0, 4, 4, 2, C['wood_d'])
    box(v, 0, 0, 32, 4, 4, 34, C['wood_d'])
    return v


def lights_bulb(col):
    v = Vox()
    for x in range(5):
        v.d[(x, 1, 5)] = C['dark']
    v.d[(2, 1, 4)] = C['grey']
    for x in range(1, 4):
        for y in range(3):
            for z in range(1, 4):
                if (x != 2) + (y != 1) + (z != 2) < 3:
                    v.d[(x, y, z)] = col
    v.d[(2, 1, 0)] = col
    return v


# title -> post, the pieces in order, line height and most droop (voxels)
STRUNG = {
    'Bunting': (bunting_post, [lambda c=c: bunting_flag(c) for c in (C['pink'], C['sky'], C['sun'], C['leaf_l'], C['coral'])], 28.5, 5),
    'String lights': (lights_post, [lambda c=c: lights_bulb(c) for c in (X['bulb1'], X['bulb2'], X['bulb3'], X['bulb4'])], 30.5, 6),
}


# title, builder, price (coins), group
DECOR = [
    ('Pine tree', pine_tree, 40, 'Nature'),
    ('Weeping willow', weeping_willow, 70, 'Nature'),
    ('Box hedge', box_hedge, 10, 'Nature'),
    ('Cactus pots', cactus_pots, 30, 'Nature'),
    ('Fern stump', fern_stump, 25, 'Nature'),
    ('Tiki torches', tiki_torches, 45, 'Water & lights'),
    ('Stone lantern', stone_lantern, 60, 'Water & lights'),
    ('Rock waterfall', rock_waterfall, 180, 'Water & lights'),
    ('Mushroom lamp', mushroom_lamp, 50, 'Water & lights'),
    ('Swing seat', swing_seat, 120, 'Seats'),
    ('Deckchairs', deckchairs, 40, 'Seats'),
    ('Giant nest', giant_nest, 90, 'Seats'),
    ('Slide', slide, 150, 'Play'),
    ('See-saw', see_saw, 80, 'Play'),
    ('Bunny rider', bunny_rider, 60, 'Play'),
    ('Sandpit', sandpit, 70, 'Play'),
    ('Tyre swing', tyre_swing, 90, 'Play'),
    ('Telescope', telescope, 90, 'Play'),
    ('Flower wheelbarrow', flower_barrow, 45, 'Garden'),
    ('Scarecrow', scarecrow, 35, 'Garden'),
    ('Veggie patch', veggie_patch, 40, 'Garden'),
]

ICONS = {
    'Pine tree': '🌲', 'Weeping willow': '🌳', 'Box hedge': '🟩', 'Cactus pots': '🌵', 'Fern stump': '🪵',
    'Tiki torches': '🔥', 'Stone lantern': '🏮', 'Rock waterfall': '💦', 'Mushroom lamp': '🍄',
    'Swing seat': '🪑', 'Deckchairs': '🏖', 'Giant nest': '🪺', 'Slide': '🛝', 'See-saw': '⚖',
    'Bunny rider': '🐰', 'Sandpit': '🪣', 'Tyre swing': '🛞', 'Telescope': '🔭', 'Flower wheelbarrow': '🌼',
    'Scarecrow': '🌾', 'Veggie patch': '🥕',
}
