"""Tiny Zoo sleeping dens: one cosy 1-block den per zone, where animals go to sleep.
Every den fits one 16 x 16 cell (z from 0 = floor top), with its doorway on the front (y = 0) side,
the same side a pen kit fence runs along before it is turned."""
import math
import random
import lib
from lib import Vox, hexc, noise
import pens20 as Z

H = hexc
N = 16
DARK = H('#2a1e1a')
DOORS = {}  # id(vox) -> its doorway (the last one carved), for blender/build_den_doors.py


def pick(cols, n):
    return Z.pick(cols, n)


def door(v, w=6, h=8, depth=6, dark=DARK, x0=None, frame=None):
    """Arched doorway on the front, carved `depth` voxels in, with a dark back so it reads as a hole."""
    x0 = (N - w) // 2 if x0 is None else x0
    DOORS[id(v)] = dict(x0=x0, w=w, h=h, depth=depth)
    for x in range(x0, x0 + w):
        top = h - (1 if x in (x0, x0 + w - 1) else 0)
        for z in range(0, top):
            for y in range(0, depth):
                v.d.pop((x, y, z), None)
            v.d[(x, depth, z)] = dark
    if frame:
        for x in range(x0 - 1, x0 + w + 1):
            top = h - (1 if x in (x0, x0 + w - 1) else 0)
            for y in range(0, 2):
                if (x, y, top) in v.d or x in (x0 - 1, x0 + w):
                    pass
            v.d[(x, 0, top if x0 <= x < x0 + w else h - 1)] = frame
        for z in range(0, h - 1):
            v.d[(x0 - 1, 0, z)] = frame
            v.d[(x0 + w, 0, z)] = frame


def dome(cols, seed, rz=12, rx=7.6, ry=7.6, colfn=None, hollow=False):
    v = Vox()
    cx, cy = 8, 8
    for x in range(N):
        for y in range(N):
            for z in range(0, rz + 1):
                d = ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2 + ((z + .5) / (rz + .5)) ** 2
                if d <= 1.0:
                    if hollow and d < 0.55:
                        continue
                    n = noise(x, y, z, 3, seed)
                    v.d[(x, y, z)] = colfn(x, y, z, n) if colfn else pick(cols, n)
    return v


def cylinder(cols, seed, r=7.3, h=10, colfn=None):
    v = Vox()
    for x in range(N):
        for y in range(N):
            if (x + .5 - 8) ** 2 + (y + .5 - 8) ** 2 <= r * r:
                for z in range(h):
                    n = noise(x, y, z, 3, seed)
                    v.d[(x, y, z)] = colfn(x, y, z, n) if colfn else pick(cols, n)
    return v


def cone(v, cols, z0, r=8.5, h=8, seed=0, tip=None, band=None):
    for k in range(h):
        rr = r * (1 - k / h)
        for x in range(-1, N + 1):
            for y in range(-1, N + 1):
                if (x + .5 - 8) ** 2 + (y + .5 - 8) ** 2 <= rr * rr:
                    c = pick(cols, noise(x, y, z0 + k, 3, seed))
                    if band and k == 0:
                        c = band
                    v.d[(x, y, z0 + k)] = c
    if tip:
        v.d[(7, 7, z0 + h)] = tip; v.d[(8, 8, z0 + h)] = tip; v.d[(7, 8, z0 + h + 1)] = tip


def house(wall, wall_d, roof, roof_d, trim, seed=0, plank=True, sign=None):
    """Kennel: plank box with a stepped gable roof (ridge front to back)."""
    v = Vox()
    for x in range(1, 15):
        for y in range(1, 15):
            for z in range(0, 9):
                if 1 < x < 14 and 1 < y < 14 and z > 0:
                    continue  # hollow inside, so the doorway looks deep
                c = wall_d if (plank and (x - 1) % 4 == 0) or z == 0 else wall
                v.d[(x, y, z)] = c
    for i in range(8):
        for y in range(0, 16):
            for x in range(i, 16 - i):
                c = roof_d if (i % 2) else roof
                if y in (0, 15):
                    c = trim
                v.d[(x, y, 9 + i)] = c
    # gable ends under the roof
    for i in range(1, 8):
        for x in range(i + 1, 15 - i):
            v.d[(x, 1, 8 + i)] = wall
            v.d[(x, 14, 8 + i)] = wall
    door(v, 6, 7, 2, x0=5)
    if sign:
        for x in range(6, 10):
            v.d[(x, 0, 10)] = sign
    return v


def log_den(bark, bark_d, end, ring, moss, seed=0):
    """Hollow log on its side, open end facing front."""
    v = Vox()
    r = 7.2
    for x in range(N):
        for z in range(N):
            d2 = (x + .5 - 8) ** 2 + (z + .5 - 7.2) ** 2
            if d2 <= r * r and z >= 0:
                for y in range(1, 16):
                    inner = d2 < (r - 2.2) ** 2
                    if inner and y < 13:
                        continue
                    if y == 1 or y == 15:
                        c = ring if int(d2 ** 0.5) % 2 else end
                    else:
                        c = bark_d if (x + y) % 5 == 0 else bark
                    if z >= 12 and noise(x, y, z, 3, seed) > 0.45:
                        c = moss
                    v.d[(x, y, z)] = c
                if d2 < (r - 2.2) ** 2:
                    v.d[(x, 13, z)] = DARK
    # a round opening: centre 8, 7.2 up, radius r - 2.2
    DOORS[id(v)] = dict(x0=8 - (r - 2.2), w=2 * (r - 2.2), h=7.2 + (r - 2.2), depth=12, round=True, cz=7.2, r=r - 2.2, front=1)
    return v


def stump_den(bark, bark_d, top, ring, seed=0, h=12, extra=None):
    v = cylinder([bark, bark_d, bark], seed, r=7.4, h=h,
                 colfn=lambda x, y, z, n: bark_d if (x + y + z // 3) % 5 == 0 else bark)
    for x in range(N):
        for y in range(N):
            d = ((x + .5 - 8) ** 2 + (y + .5 - 8) ** 2) ** 0.5
            if d <= 7.4:
                v.d[(x, y, h - 1)] = ring if int(d) % 3 == 0 else top
    # roots
    for (x, y) in ((0, 7), (15, 8), (7, 15)):
        for z in range(0, 3):
            v.d[(x, y, z)] = bark_d
    door(v, 6, 8, 6)
    return v


def mushroom_house(stem, cap, dot, seed=0):
    v = cylinder([stem], seed, r=5.5, h=9)
    for z in range(9, 15):
        k = z - 9
        rr = 8.4 - max(0, k - 2) * 1.6
        for x in range(-1, N + 1):
            for y in range(-1, N + 1):
                if (x + .5 - 8) ** 2 + (y + .5 - 8) ** 2 <= rr * rr:
                    spot = (x * 3 + y * 5 + z * 7) % 11 == 0
                    v.d[(x, y, z)] = dot if spot else cap
    door(v, 4, 6, 4, x0=6, frame=H('#c08549'))
    v.d[(11, 2, 5)] = H('#fff27a'); v.d[(4, 2, 5)] = H('#fff27a')
    # tidy: keep inside the cell
    v.d = {p: c for p, c in v.d.items() if 0 <= p[0] < N and 0 <= p[1] < N}
    return v


def round_hut(wall, wall_d, roof, roof_d, seed=0, tip=None, band=None):
    v = cylinder([wall, wall_d, wall], seed, r=6.6, h=8,
                 colfn=lambda x, y, z, n: wall_d if (z == 0 or n < 0.3) else wall)
    cone(v, [roof, roof_d, roof], 8, r=8.4, h=8, seed=seed, tip=tip, band=band)
    v.d = {p: c for p, c in v.d.items() if 0 <= p[0] < N and 0 <= p[1] < N}
    door(v, 4, 6, 4, x0=6)
    return v


def cave(cols, seed, cap=None, cap_z=9, door_w=6, door_h=7, rz=11, deco=None):
    def colfn(x, y, z, n):
        if cap and z >= cap_z and noise(x, y, z, 2.5, seed + 3) > 0.32:
            return cap
        return pick(cols, n)
    v = dome(cols, seed, rz=rz, colfn=colfn)
    # lumpy rocky outline
    r = random.Random(seed)
    for p in list(v.d):
        if p[2] > 3 and r.random() < 0.04:
            v.d.pop(p, None)
    door(v, door_w, door_h, 6)
    if deco:
        deco(v)
    return v


def igloo(seed=0):
    snow, line, ice = H('#f6f9fc'), H('#cfe2f0'), H('#bfe6f7')
    v = dome([snow], seed, rz=11, colfn=lambda x, y, z, n: line if z % 3 == 0 or (x + y + (z // 3) * 3) % 6 == 0 else snow)
    # entrance tunnel sticking out the front
    for x in range(4, 12):
        for y in range(0, 4):
            for z in range(0, 7):
                v.d[(x, y, z)] = line if z % 3 == 0 else snow
    door(v, 4, 5, 8, x0=6, dark=H('#2c4660'))
    v.d[(8, 8, max(p[2] for p in v.d if p[:2] == (8, 8)) + 1)] = ice
    return v


def shell_den(seed=0):
    pink, cream, coral = H('#ffb0cf'), H('#fbe9df'), H('#ff9a8a')
    def colfn(x, y, z, n):
        a = math.atan2(y + .5 - 8, x + .5 - 8)
        return pink if int((a + math.pi) / (2 * math.pi) * 14) % 2 else cream
    v = dome([pink], seed, rz=10, colfn=colfn)
    door(v, 7, 6, 6, x0=4, frame=coral)
    v.d[(8, 9, max(p[2] for p in v.d if p[:2] == (8, 9)) + 1)] = coral
    return v


def egg_den(seed=0):
    shell, spot, d = H('#f4efe0'), H('#9ed08a'), H('#e0d8c0')
    v = dome([shell], seed, rz=13, rx=7.8, ry=7.8,
             colfn=lambda x, y, z, n: spot if (x * 7 + y * 3 + z * 5) % 13 == 0 else (d if n < 0.3 else shell), hollow=True)
    # cracked open top
    for p in list(v.d):
        if p[2] >= 9 + ((p[0] * 5 + p[1] * 3) % 4):
            v.d.pop(p, None)
    # straw nest inside, seen through the top
    for x in range(3, 13):
        for y in range(3, 13):
            if (x - 7.5) ** 2 + (y - 7.5) ** 2 < 20:
                v.d[(x, y, 1)] = H('#e8c060') if (x + y) % 2 else H('#c9a24a')
    door(v, 6, 7, 3)
    return v


def cloud_den(seed=0):
    def colfn(x, y, z, n):
        return H('#ffffff') if n > 0.35 else H('#eef4ff')
    v = Vox()
    for (cx, cy, cz, r) in ((8, 8, 5, 6.5), (4, 9, 4, 4), (12, 9, 4, 4), (8, 10, 9, 4.6)):
        for x in range(N):
            for y in range(N):
                for z in range(0, 15):
                    if (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 + ((z + .5 - cz) * 1.2) ** 2 <= r * r:
                        v.d[(x, y, z)] = colfn(x, y, z, noise(x, y, z, 3, seed))
    door(v, 5, 6, 6, x0=6, dark=H('#8fb8ff'), frame=H('#ffd84d'))
    v.d[(8, 9, 14)] = H('#ffd84d'); v.d[(7, 9, 14)] = H('#ffd84d'); v.d[(8, 9, 15)] = H('#ffd84d')
    return lib.settle(v)


def ice_cave(seed=0):
    cols = [H('#bfe6f7'), H('#94cde9'), H('#e3f6fd')]
    v = cave(cols, seed, cap=H('#ffffff'), cap_z=8)
    # icicles over the door and tusks either side
    for x in (5, 7, 9, 10):
        y = min(p[1] for p in v.d if p[0] == x and p[2] in (7, 8))
        v.d[(x, y, 7)] = v.d[(x, max(0, y - 1), 7)] = H('#e3f6fd')
    for side in (2, 13):
        for i in range(7):
            v.d[(side + (1 if side < 8 else -1) * (i // 4), 0, i)] = H('#fff4e4')
        v.d[(side, 0, 4)] = H('#fff4e4')  # joins the bend
        for y in range(1, 5):  # a foot running back into the ice
            v.d.setdefault((side, y, 0), H('#e3f6fd'))
    return v


def coral_cave(seed=0):
    cols = [H('#ff9a8a'), H('#ff7a8a'), H('#ffb0a0')]
    def deco(v):
        for (x, y, z, c) in ((3, 4, 9, H('#c060ff')), (12, 6, 8, H('#60d0c0')), (8, 12, 11, H('#ffd84d')), (5, 11, 10, H('#60d0c0'))):
            top = max(p[2] for p in v.d if p[0] == x and p[1] == y)  # stand on the dome
            for k in range(3):
                v.d[(x, y, top + k + (z > top))] = c
    return cave(cols, seed, cap=None, deco=deco)


def lava_cave(seed=0):
    cols = [H('#3a3238'), H('#2a2428'), H('#4a4048')]
    v = cave(cols, seed, rz=12)
    r = random.Random(seed)
    for p in list(v.d):
        if p[2] > 1 and r.random() < 0.05 and v.d[p] != DARK:
            v.d[p] = H('#ff7a3a')
    door(v, 6, 7, 6, dark=H('#7a2a1a'))
    v.d[(8, 7, 0)] = H('#ffb03a')
    return v


def night_stump(seed=0):
    v = stump_den(H('#5a4a3a'), H('#4a3a2e'), H('#7a5a42'), H('#5a4a3a'), seed, h=13)
    # glowing lantern over the door + glowshrooms on top
    v.d[(8, 0, 10)] = H('#5a4a3a'); v.d[(8, 0, 9)] = H('#fff27a')
    for (x, y, c) in ((4, 5, H('#7ae0ff')), (11, 9, H('#c88aff'))):
        v.d[(x, y, 13)] = H('#f0e8d8')
        for dx in (-1, 0, 1):
            v.d[(x + dx, y, 14)] = c
    return v


def burrow(cols, seed, cap=None, stripes=None):
    def colfn(x, y, z, n):
        if stripes and z % 4 == 0:
            return stripes
        if cap and z >= 7:
            return cap
        return pick(cols, n)
    v = dome(cols, seed, rz=8, rx=7.8, ry=7.8, colfn=colfn)
    door(v, 6, 6, 6)
    return v


def bamboo_pavilion(seed=0):
    """Bamboo Forest den (Cam, 18 Dec: the old kennel looked cheap): a little bamboo pavilion on a
    stone step, walls of jointed bamboo poles, a two-tier curved roof with upturned corners, a red
    lantern by the door and a gold finial on top."""
    v = Vox()
    stone, stone_d = H('#c9c3b8'), H('#a9a296')
    poles = [H('#c9c46a'), H('#b8b35a'), H('#d6d07a')]
    node = H('#8f8a40')
    tile, tile_d, eave = H('#3f8a6a'), H('#2f6f55'), H('#c8463e')
    for x in range(0, 16):
        for y in range(0, 16):
            v.d[(x, y, 0)] = stone_d if (x + y) % 5 == 0 else stone
    for x in range(1, 15):
        for y in range(1, 15):
            if x in (1, 14) or y in (1, 14):
                c = poles[(x + y) % 3]
                for z in range(1, 11):
                    v.d[(x, y, z)] = node if z in (4, 8) else c
    # lower roof: z 11..13, overhanging, corners curl up
    for i, z in enumerate((11, 12, 13)):
        lo, hi = i * 2, 15 - i * 2
        for x in range(lo, hi + 1):
            for y in range(lo, hi + 1):
                edge = x in (lo, hi) or y in (lo, hi)
                if i == 0 and min(x - lo, hi - x, y - lo, hi - y) > 2:
                    continue  # an eave three wide, so it rests on the walls and meets the tiles
                v.d[(x, y, z)] = eave if (i == 0 and edge) else (tile_d if (x + y + z) % 3 == 0 else tile)
    for cx in (0, 15):
        for cy in (0, 15):
            v.d[(cx, cy, 12)] = eave
            v.d[(cx, cy, 13)] = H('#ffd84d')
    # upper roof: a short bamboo neck then a smaller curved tier
    for x in range(5, 11):
        for y in range(5, 11):
            v.d[(x, y, 14)] = poles[(x + y) % 3]
    for i, z in enumerate((15, 16, 17)):
        lo, hi = 2 + i * 2, 13 - i * 2
        for x in range(lo, hi + 1):
            for y in range(lo, hi + 1):
                v.d[(x, y, z)] = eave if (i == 0 and (x in (lo, hi) or y in (lo, hi))) else (tile_d if (x + y) % 3 == 0 else tile)
    for cx in (2, 13):
        for cy in (2, 13):
            v.d[(cx, cy, 16)] = H('#ffd84d')
    v.d[(7, 7, 18)] = H('#ffd84d'); v.d[(8, 8, 18)] = H('#ffd84d'); v.d[(7, 8, 18)] = H('#ffd84d'); v.d[(8, 7, 18)] = H('#ffd84d')
    v.d[(7, 7, 19)] = H('#ffe98a')
    door(v, 6, 8, 3, x0=5)
    # door frame of darker bamboo
    for z in range(1, 9):
        v.d[(4, 0, z)] = node
        v.d[(11, 0, z)] = node
    for x in range(4, 12):
        v.d[(x, 0, 9)] = node
    # red paper lantern hanging from the eave by the door
    v.d[(13, 0, 10)] = H('#4a3b45')
    for z in (7, 8, 9):
        v.d[(13, 0, z)] = H('#ef5b4a')
    v.d[(13, 0, 6)] = H('#ffd84d')
    return v


def dens():
    """zone key -> den Vox, same order as the pen kit zones."""
    return {
        'Garden': house(H('#e6b077'), H('#c08549'), H('#7fd6b9'), H('#63c09f'), H('#fffaf0'), sign=H('#ff9fb3')),
        'Farm': house(H('#e0594f'), H('#c8463e'), H('#8f5a35'), H('#7a4b31'), H('#fffaf0'), plank=True, sign=H('#ffd84d')),
        'Pond': cave([H('#a7a59d'), H('#8e8c85'), H('#bdbbb3')], 3, cap=H('#86b84e'), cap_z=8),
        'Woodland': log_den(H('#9a6542'), H('#7a4b31'), H('#e6c08a'), H('#c89a62'), H('#86b84e'), 4),
        'Mountain': cave([H('#b5b0a6'), H('#9a958c'), H('#cfcac0')], 5, cap=H('#f6f9fc'), cap_z=8),
        'Savanna': round_hut(H('#c8905a'), H('#a8744a'), H('#e8c060'), H('#d8b050'), 6, tip=H('#9a6542'), band=H('#c8603a')),
        'Jungle': round_hut(H('#a8d06a'), H('#7ab04a'), H('#4f9f4a'), H('#3e8540'), 7, tip=H('#ff5a8a')),
        'Desert': burrow([H('#e8b878'), H('#d8a060'), H('#f0c890')], 8, stripes=H('#d8a060')),
        'BambooForest': bamboo_pavilion(9),
        'Outback': cave([H('#c8603a'), H('#a84e2e'), H('#d87a4a')], 10),
        'Arctic': igloo(11),
        'Seashore': shell_den(12),
        'CoralReef': coral_cave(13),
        'Swamp': stump_den(H('#6b4a32'), H('#5a3e28'), H('#86b84e'), H('#6f9e3e'), 14),
        'NightHouse': night_stump(15),
        'DinoValley': egg_den(16),
        'IceAge': ice_cave(17),
        'FairyGlade': mushroom_house(H('#f6e7cf'), H('#ff9ec4'), H('#ffffff'), 18),
        'Volcano': lava_cave(19),
        'SkyIslands': cloud_den(20),
    }


# --------------------------------------------------------------------------------------------
# Premium clear glass walls (any zone). Each is a frame and a separate see-through pane.
# --------------------------------------------------------------------------------------------

GOLD, GOLD_D, PANE = H('#ffd27a'), H('#e8b450'), H('#d8f2ff')


def glass_wall(corner=False, h=14):
    frame, pane = Vox(), Vox()
    runs = [('f', x, 1) for x in range(N)]
    if corner:
        runs += [('l', 1, y) for y in range(N)]
    for side, x, y in runs:
        t = x if side == 'f' else y
        post = t in (0, 1) or t in (14, 15)
        for z in range(0, h + 1):
            edge = z in (0, 1, h) or post
            (frame if edge else pane).d[(x, y, z)] = (GOLD_D if z == 0 else GOLD) if edge else PANE
    # little gold finials on the posts
    for side, x, y in runs:
        t = x if side == 'f' else y
        if t in (0, 15):
            frame.d[(x, y, h + 1)] = GOLD
    for p in list(pane.d):
        frame.d.pop(p, None)
    return frame, pane


def glass_gate(h=14):
    frame, pane = Vox(), Vox()
    for x in range(N):
        post = x in (0, 1, 14, 15)
        for z in range(0, h + 5):
            if post and z <= h + 2:
                frame.d[(x, 1, z)] = GOLD
    for x in range(0, N):
        arch = h + 2 + (2 if 4 <= x < 12 else (1 if 2 <= x < 14 else 0))
        frame.d[(x, 1, arch)] = GOLD
        frame.d[(x, 1, arch - 1)] = GOLD_D
    # two glass half doors standing open a little
    for x in list(range(3, 7)) + list(range(9, 13)):
        for z in range(1, 9):
            edge = x in (3, 6, 9, 12) or z in (1, 8)
            (frame if edge else pane).d[(x, 2, z)] = GOLD if edge else PANE
    return frame, pane
