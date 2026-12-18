"""Scenery round the zoo (Cam, 18 Dec: "look at the background, can we have a nicer solution?").

Two kinds of piece:
- Backdrop islands out at sea, built coarse and scaled up in Studio (SCALE studs per voxel step),
  so they read as soft distant landmarks: hilly green islands with cottages and a windmill, a
  tall mountain island with a snowy peak, and rocky sea stacks with a lighthouse.
- Farm pieces for the fields beside the zoo at normal scale (16 voxels = 5 studs): a fence run,
  a barn, a windmill and a scarecrow. (Crop rows stay simple blocks in the game: hundreds of
  detailed crop tiles would be too many triangles for phones.)

All original designs in the Tiny Zoo voxel style.
"""
import math
import random

import lib
from lib import Vox, hexc as H

C = {k: H(v) for k, v in dict(
    sand='#f6e2ac', sand_d='#ead08f', shallow='#9fdcf2', foam='#e8f7fb',
    grass='#7ccb5c', grass_l='#98dc72', grass_d='#63b24a', grass_dd='#4f9a40',
    rock='#b9b2a6', rock_d='#9a9388', rock_l='#d3cdc2', cliff='#c9a27a', cliff_d='#a8805c',
    snow='#ffffff', snow_d='#e3f0f8',
    trunk='#9a6542', leaf='#5fae4a', leaf_l='#7cc95f', leaf_d='#468f3a', pine='#3f8a4a', pine_d='#2f7040',
    blossom='#ffc2d6',
    cream='#fff4e0', cream_d='#f0e0c4', wall2='#ffe0c2', wall3='#e8f2ff',
    roof_r='#ef6b62', roof_b='#5b9bd5', roof_t='#45a79e', roof_y='#f2b632', roof_d='#c9514a',
    wood='#c98a52', wood_d='#a76d3e', wood_l='#dda46a', dark='#4a3b45', glass='#bfe6f7',
    white='#ffffff', red='#ef6b62',
    soil='#a8744a', soil_d='#8f6040', soil_l='#bf8c5e',
    wheat='#f1cf5c', wheat_d='#dcb340', wheat_l='#f8df85', stalk='#c9b24a',
    cabbage='#98dc72', cabbage_d='#6fbf62', cabbage_l='#c2ec9e',
    pumpkin='#f5913a', pumpkin_d='#e07a2a', vine='#5fae4a',
    tulip_r='#ef5b6a', tulip_y='#ffd84d', tulip_p='#ff9ec4', tulip_v='#b58aff', tulip_w='#ffffff',
    hay='#f2d27a', hay_d='#dcb558', sail='#fff4e0', straw='#e8c060', shirt='#5b9bd5', hat='#c98a52',
).items()}


# --------------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------------

def tree(v, x, y, z, r, rng, kind='round'):
    """A soft round tree (or a pine) standing on z."""
    if kind == 'pine':
        h = int(r * 2.6)
        for zz in range(z, z + 2):
            v.d[(x, y, zz)] = C['trunk']
        for k in range(h):
            rr = r * (1 - k / h) + 0.4
            for dx in range(-int(rr) - 1, int(rr) + 2):
                for dy in range(-int(rr) - 1, int(rr) + 2):
                    if math.hypot(dx, dy) <= rr:
                        v.d[(x + dx, y + dy, z + 2 + k)] = C['pine'] if (k + dx) % 3 else C['pine_d']
        return
    th = max(2, int(r * 0.8))
    for zz in range(z, z + th):
        v.d[(x, y, zz)] = C['trunk']
    cz = z + th + r * 0.7
    col = C['blossom'] if kind == 'blossom' else None
    for dx in range(-int(r) - 1, int(r) + 2):
        for dy in range(-int(r) - 1, int(r) + 2):
            for dz in range(-int(r) - 1, int(r) + 2):
                if math.sqrt(dx * dx + dy * dy + (dz * 1.15) ** 2) <= r:
                    c = col or (C['leaf_l'] if dz > r * 0.3 else (C['leaf_d'] if dz < -r * 0.3 else C['leaf']))
                    v.d[(x + dx, y + dy, int(cz) + dz)] = c


def cottage(v, x, y, z, w, d, wall, roof, rng, face=0):
    """A little house: pastel walls, a door and windows, a gable roof with an overhang."""
    h = 5
    for xx in range(x, x + w):
        for yy in range(y, y + d):
            for zz in range(z, z + h):
                v.d[(xx, yy, zz)] = wall
    # door and windows on the front (low y) and back
    mid = x + w // 2
    v.d[(mid, y - 0, z)] = C['wood_d']
    v.d[(mid, y - 0, z + 1)] = C['wood_d']
    for wx in (x + 1, x + w - 2):
        if wx != mid:
            v.d[(wx, y, z + 2)] = C['glass']
            v.d[(wx, y + d - 1, z + 2)] = C['glass']
    # gable roof along x, one voxel overhang
    for k in range(d // 2 + 2):
        for xx in range(x - 1, x + w + 1):
            for yy in (y - 1 + k, y + d - k):
                v.d[(xx, yy, z + h + k)] = roof if (xx + k) % 4 else C['roof_d']
        if y - 1 + k >= y + d - k:
            break
    # chimney
    cx = x + w - 2
    for zz in range(z + h, z + h + d // 2 + 3):
        v.d[(cx, y + d // 2, zz)] = C['rock']
    return v


def windmill(v, x, y, z, s=1.0, sails=True):
    """Round white tower, a cap roof and four sails facing -y."""
    h = int(16 * s)
    for k in range(h):
        r = (4.2 - k * 1.2 / h) * s
        for dx in range(-6, 7):
            for dy in range(-6, 7):
                if math.hypot(dx, dy) <= r:
                    c = C['cream'] if k % 5 else C['cream_d']
                    v.d[(x + dx, y + dy, z + k)] = c
    v.d[(x, y - int(4 * s), z)] = C['wood_d']
    v.d[(x, y - int(4 * s), z + 1)] = C['wood_d']
    v.d[(x, y - int(4 * s) + 1, z + int(8 * s))] = C['glass']
    for k in range(int(4 * s)):
        r = (3.6 - k) * s
        for dx in range(-5, 6):
            for dy in range(-5, 6):
                if math.hypot(dx, dy) <= r:
                    v.d[(x + dx, y + dy, z + h + k)] = C['roof_r']
    if sails:
        hub = (x, y - int(4 * s), z + h - 1)
        L = int(11 * s)
        for ang in (0.35, 0.35 + math.pi / 2, 0.35 + math.pi, 0.35 + 3 * math.pi / 2):
            for t in range(1, L):
                px, pz = hub[0] + math.cos(ang) * t, hub[2] + math.sin(ang) * t
                v.d[(int(round(px)), hub[1], int(round(pz)))] = C['wood_d']
                if t > 2:
                    for w in (1, 2):
                        qx = px - math.sin(ang) * w
                        qz = pz + math.cos(ang) * w
                        v.d[(int(round(qx)), hub[1], int(round(qz)))] = C['sail'] if (t + w) % 3 else C['cream_d']
        v.d[(hub[0], hub[1] - 1, hub[2])] = C['dark']


def lighthouse(v, x, y, z, h=20):
    for k in range(h):
        r = 3.2 - k * 0.9 / h
        for dx in range(-4, 5):
            for dy in range(-4, 5):
                if math.hypot(dx, dy) <= r:
                    v.d[(x + dx, y + dy, z + k)] = C['red'] if (k // 4) % 2 else C['white']
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            for k in range(3):
                edge = abs(dx) == 2 or abs(dy) == 2
                v.d[(x + dx, y + dy, z + h + k)] = C['dark'] if (edge and abs(dx) == abs(dy)) else (C['tulip_y'] if not edge or k == 1 else C['dark'])
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            if abs(dx) + abs(dy) <= 3:
                v.d[(x + dx, y + dy, z + h + 3)] = C['red']
    v.d[(x, y, z + h + 4)] = C['red']


# --------------------------------------------------------------------------------------------
# Backdrop islands (coarse; scaled up in Studio)
# --------------------------------------------------------------------------------------------

def _island(R, seed, height, hills, beach=3.0, shallow=6, snowline=None, cliffs=False, step=1):
    """Heightmap island. Returns (vox, heights) with heights[(x, y)] = top z, centre (R+s, R+s)."""
    rng = random.Random(seed)
    v = Vox()
    S = R + shallow + 2
    heights = {}
    phase = [rng.uniform(0, 6.28) for _ in range(4)]
    for x in range(2 * S):
        for y in range(2 * S):
            dx, dy = x + 0.5 - S, y + 0.5 - S
            a = math.atan2(dy, dx)
            edge = R * (1 + 0.12 * math.sin(2 * a + phase[0]) + 0.08 * math.sin(3 * a + phase[1]) + 0.05 * math.sin(5 * a + phase[2]))
            d = math.hypot(dx, dy)
            if d > edge + shallow:
                continue
            if d > edge:
                v.d[(x, y, 0)] = C['foam'] if d < edge + 1.2 else C['shallow']
                continue
            inland = (edge - d) / max(1.0, edge)  # 0 at the shore, 1 in the middle
            if edge - d < beach:
                top = 1
                for z in range(0, top + 1):
                    v.d[(x, y, z)] = C['sand_d'] if z < top else C['sand']
                heights[(x, y)] = top
                continue
            n = lib.noise(x, y, 0, 9.0, seed)
            top = 2 + int(height * min(1.0, inland * 1.6) ** 1.25 + hills * (n - 0.4) * min(1.0, inland * 3))
            top = max(2, top // step * step)
            heights[(x, y)] = top
            steep = cliffs and edge - d < beach + 3
            for z in range(0, top + 1):
                if z == top:
                    if snowline and z >= snowline:
                        c = C['snow'] if lib.noise(x, y, 2, 5.0, seed) > 0.3 else C['snow_d']
                    elif snowline and z >= snowline - 4:
                        c = C['rock_l'] if lib.noise(x, y, 3, 4.0, seed) > 0.4 else C['rock']
                    else:
                        g = lib.noise(x, y, 1, 4.0, seed + 5)
                        c = C['grass_l'] if g > 0.66 else (C['grass_d'] if g < 0.28 else C['grass'])
                elif snowline and z >= snowline:
                    c = C['snow_d']
                elif snowline and z >= snowline - 4:
                    c = C['rock']
                elif z >= top - 1 and not steep:
                    c = C['grass_d'] if not (snowline and z >= snowline - 4) else C['rock']
                else:
                    c = (C['cliff'] if lib.noise(x, y, z, 3.0, seed + 9) > 0.45 else C['cliff_d']) if (steep or z <= 3) else C['rock_d']
                v.d[(x, y, z)] = c
    return v, heights, S


def _spots(heights, S, rng, n, min_top=0, max_top=999, gap=6, avoid=()):
    pts = []
    keys = [k for k, h in heights.items() if min_top <= h <= max_top]
    rng.shuffle(keys)
    for k in keys:
        if all(math.hypot(k[0] - p[0], k[1] - p[1]) >= gap for p in pts + list(avoid)):
            pts.append(k)
            if len(pts) >= n:
                break
    return pts


def island_village(seed=11):
    """Rolling green island with a cluster of cottages, a windmill and round trees."""
    rng = random.Random(seed)
    v, hts, S = _island(34, seed, height=9, hills=6)
    houses = _spots(hts, S, rng, 5, 4, 9, gap=10)
    walls = [C['cream'], C['wall2'], C['wall3'], C['cream']]
    roofs = [C['roof_r'], C['roof_b'], C['roof_t'], C['roof_y']]
    for i, (x, y) in enumerate(houses[:4]):
        cottage(v, x - 3, y - 2, hts[(x, y)] + 1, 7, 5, walls[i % 4], roofs[i % 4], rng)
    if len(houses) > 4:
        x, y = houses[4]
        windmill(v, x, y, hts[(x, y)] + 1)
    for x, y in _spots(hts, S, rng, 16, 3, 99, gap=5, avoid=houses):
        tree(v, x, y, hts[(x, y)] + 1, rng.choice((2.6, 3.0, 3.4)), rng, 'blossom' if rng.random() < 0.2 else 'round')
    return v


def island_hills(seed=23):
    """A wooded green island with a little lighthouse on its shore."""
    rng = random.Random(seed)
    v, hts, S = _island(30, seed, height=11, hills=7, cliffs=True)
    trees = _spots(hts, S, rng, 22, 4, 99, gap=4)
    for x, y in trees:
        tree(v, x, y, hts[(x, y)] + 1, rng.choice((2.4, 2.8, 3.2, 3.6)), rng, 'pine' if rng.random() < 0.3 else 'round')
    shore = [k for k, h in hts.items() if h == 1]
    if shore:
        x, y = max(shore, key=lambda k: k[0] - k[1])
        lighthouse(v, x, y, 2, 16)
    return v


def island_mountain(seed=37):
    """A tall mountain island with a snowy peak, pine woods on its slopes and a waterfall."""
    rng = random.Random(seed)
    v, hts, S = _island(36, seed, height=40, hills=3, snowline=30, cliffs=True, step=2)
    for x, y in _spots(hts, S, rng, 18, 3, 24, gap=5):
        tree(v, x, y, hts[(x, y)] + 1, rng.choice((2.0, 2.4, 2.8)), rng, 'pine' if hts[(x, y)] > 10 or rng.random() < 0.6 else 'round')
    # a waterfall down the front (-y) face
    col = S
    ys = sorted(y for (x, y) in hts if x == col)
    if ys:
        for y in range(ys[0], ys[0] + 14):
            if (col, y) in hts:
                for x in (col - 1, col, col + 1):
                    if (x, y) in hts:
                        top = hts[(x, y)]
                        v.d[(x, y, top)] = C['foam'] if (y + x) % 2 else C['shallow']
    return v


def sea_stacks(seed=51):
    """Three rocky stacks in a shallow ring, tufts of grass and a nest of white birds' perches."""
    rng = random.Random(seed)
    v = Vox()
    S = 22
    for x in range(2 * S):
        for y in range(2 * S):
            if math.hypot(x + 0.5 - S, y + 0.5 - S) <= S - 1:
                v.d[(x, y, 0)] = C['shallow']
    for cx, cy, r, h in ((S - 6, S - 2, 6.5, 22), (S + 7, S + 3, 5.0, 15), (S + 1, S + 10, 3.6, 9)):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            for y in range(int(cy - r) - 1, int(cy + r) + 2):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if d > r:
                    continue
                top = int(h * (1 - (d / r) ** 4) + lib.noise(x, y, 0, 3, seed) * 3)
                for z in range(0, max(1, top) + 1):
                    c = C['grass'] if z == top and d < r * 0.7 else ((C['rock'] if (z // 3 + x) % 2 else C['rock_d']) if z > 1 else C['foam'])
                    v.d[(x, y, z)] = c
    return v


# --------------------------------------------------------------------------------------------
# Farm pieces (normal scale).
# --------------------------------------------------------------------------------------------

T = 32  # fence run length in voxels (10 studs)


def fence_run():
    """A 10-stud run of low farm fence: two posts and two rails, along x."""
    v = Vox()
    for x in range(T):
        for z in (4, 8):
            v.d[(x, 0, z)] = C['wood_l']
            v.d[(x, 1, z)] = C['wood']
    for x in (0, 1, 16, 17):
        for z in range(0, 11):
            v.d[(x, 0, z)] = C['wood_d']
            v.d[(x, 1, z)] = C['wood_d']
    return v


def scarecrow():
    v = Vox()
    for z in range(0, 16):
        v.d[(6, 6, z)] = C['wood_d']
    for x in range(1, 12):
        v.d[(x, 6, 12)] = C['wood_d']
    for x in range(3, 10):  # shirt
        for z in range(8, 14):
            if not (x in (3, 9) and z < 11):
                v.d[(x, 5, z)] = C['shirt']
                v.d[(x, 6, z)] = C['shirt']
                v.d[(x, 7, z)] = C['shirt']
    for x in (1, 2, 10, 11):
        v.d[(x, 6, 12)] = C['straw']
        v.d[(x, 6, 11)] = C['straw']
    for x in range(4, 9):  # head
        for y in range(4, 9):
            for z in range(14, 19):
                v.d[(x, y, z)] = C['hay']
    v.d[(5, 3, 16)] = C['dark']
    v.d[(7, 3, 16)] = C['dark']
    for x in range(2, 11):  # hat brim + crown
        for y in range(2, 11):
            v.d[(x, y, 19)] = C['hat']
    for x in range(4, 9):
        for y in range(4, 9):
            for z in range(20, 23):
                v.d[(x, y, z)] = C['hat'] if z < 22 else C['wood_d']
    return v


def barn():
    """A red barn with a white-trimmed door, a hay loft and a little silo beside it."""
    v = Vox()
    W, D, Hh = 40, 30, 22
    red, red_d, trim = C['roof_r'], C['roof_d'], C['white']
    for x in range(W):
        for y in range(D):
            for z in range(0, Hh):
                v.d[(x, y, z)] = red if (x + z) % 9 else red_d
    # gambrel roof along y
    for z in range(Hh, Hh + 14):
        k = z - Hh
        inset = k if k < 7 else 7 + (k - 7) * 2
        for x in range(-1 + inset, W + 1 - inset):
            for y in range(-1, D + 1):
                v.d[(x, y, z)] = C['dark'] if (y + k) % 5 else C['rock_d']
    # front: big door with an X brace, loft door
    for x in range(12, 28):
        for z in range(0, 14):
            edge = x in (12, 27) or z == 13
            diag = abs((x - 12) - z * 15 / 13) < 1.2 or abs((27 - x) - z * 15 / 13) < 1.2
            v.d[(x, -1, z)] = trim if edge or diag else red_d
    for x in range(16, 24):
        for z in range(16, 22):
            v.d[(x, -1, z)] = trim if x in (16, 23) or z in (16, 21) else C['hay']
    # silo
    for z in range(0, 34):
        for dx in range(-7, 8):
            for dy in range(-7, 8):
                if math.hypot(dx, dy) <= 6.5:
                    v.d[(W + 8 + dx, D // 2 + dy, z)] = C['rock_l'] if z % 6 else C['rock']
    for k in range(6):
        for dx in range(-7, 8):
            for dy in range(-7, 8):
                if math.hypot(dx, dy) <= 6.5 - k:
                    v.d[(W + 8 + dx, D // 2 + dy, 34 + k)] = C['roof_b']
    return v


def field_windmill():
    v = Vox()
    windmill(v, 12, 12, 0, s=2.2)
    return v


# name, builder, kind, scale (studs per voxel = 5/16 * scale)
BACKDROP = [
    ('Bk_IslandVillage', island_village, 10),
    ('Bk_IslandHills', island_hills, 10),
    ('Bk_IslandMountain', island_mountain, 14),
    ('Bk_SeaStacks', sea_stacks, 8),
]
FARM = [
    ('Farm_Fence', fence_run),
    ('Farm_Scarecrow', scarecrow),
    ('Farm_Barn', barn),
    ('Farm_Windmill', field_windmill),
]
