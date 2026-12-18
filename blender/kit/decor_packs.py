"""Robux decor pack ideas (Cam, 17 Dec): three themed packs of 6 pieces each, for Cam to
pick one. Same voxel style as decor_ideas.py (16 voxels = 1 block = 5 studs, z up, front -y).
Rendered as one sheet per pack by blender/render_decor_packs.py.
"""
import math
from lib import Vox, hexc as H
from buildings import C, box
from decor_ideas import ball, cyl, shade, speckle

P = {k: H(v) for k, v in dict(
    # sweet treats
    candy_pink='#ff9ec4', candy_pink_d='#f27aa8', candy_mint='#9ee8c8', candy_mint_d='#78d3ae',
    candy_lemon='#ffe27a', candy_lilac='#c9a8ff', candy_red='#ff6b7a', cream='#fff6e8', cream_d='#f3e2c6',
    cone='#e8b46a', cone_d='#c98f4a', choc='#8a5a44', choc_d='#6e4434', sprinkle_b='#7cc8ff',
    # starry night
    night='#4a5a9a', night_d='#38457c', moon='#ffe9a0', moon_d='#f2cf6a', star='#ffe066',
    glow_c='#7ef2ff', glow_p='#d49bff', glow_s='#fff3b0', cloud='#f4f6ff', cloud_d='#d9def5',
    brass='#e8b85a', brass_d='#c4923c', scope='#6f7fc4',
    # spring blossom
    blossom='#ffc2d6', blossom_d='#f59ab8', petal='#ffffff', leaf='#8fd46a', leaf_d='#6fb852',
    tulip_r='#ff7a8a', tulip_y='#ffd84d', tulip_p='#c9a0ff', bfly='#ffb84d', bfly2='#8fd0ff',
    rope='#e8d2a8', roof='#ff9a7a',
).items()}


# ------------------------------------------------------------------ sweet treats

def lollipop_tree():
    v = Vox()
    cyl(v, 16, 16, 0, 22, 1.4, P['cream'])
    # swirl disc facing front
    for x in range(4, 29):
        for z in range(18, 43):
            dx, dz = x + 0.5 - 16, z + 0.5 - 30
            r = math.hypot(dx, dz)
            if r <= 12.4:
                a = math.atan2(dz, dx)
                band = int((r * 0.55 + a / math.pi * 2) % 2)
                col = P['candy_pink'] if band else P['cream']
                for y in range(13, 19):
                    v.d[(x, y, z)] = col if y in (13, 18) else P['candy_pink_d']
    ball(v, 16, 16, 21, 2.2, P['candy_mint'])  # bow knot
    return v


def cupcake_seat():
    v = Vox()
    for z in range(0, 9):
        r = 9 + z * 0.25
        cyl(v, 16, 16, z, z + 1, r, (lambda x, y, zz: P['cone'] if (x + y) % 3 else P['cone_d']))
    ball(v, 16, 16, 12, 10.5, speckle(shade(P['candy_pink'], P['candy_pink_d'], 12), P['sprinkle_b'], 6, 2), 0.5)
    ball(v, 16, 16, 16, 2.6, P['candy_red'])  # cherry
    return v


def gumdrop_bushes():
    v = Vox()
    for (x, y, r, col) in ((10, 14, 6.5, P['candy_mint']), (22, 18, 5.5, P['candy_lemon']), (17, 8, 4.5, P['candy_lilac'])):
        for z in range(0, int(r * 1.6)):
            rr = r * math.sqrt(max(0.0, 1 - (z / (r * 1.6)) ** 2)) + 0.6
            cyl(v, x, y, z, z + 1, rr, speckle(col, P['cream'], 9, int(x)))
    return v


def candy_cane_lamp():
    v = Vox()
    for z in range(0, 40):
        col = P['candy_red'] if (z // 3) % 2 else P['cream']
        cyl(v, 12, 16, z, z + 1, 1.6, col)
    for i in range(0, 16):
        a = math.pi * i / 15
        x = 18 - 6 * math.cos(a)
        z = 40 + 6 * math.sin(a)
        col = P['candy_red'] if (i // 2) % 2 else P['cream']
        ball(v, x, 16, z, 1.7, col)
    ball(v, 24, 16, 34, 3.2, P['candy_lemon'])  # glowing gumdrop bulb
    return v


def ice_cream_fountain():
    v = Vox()
    cyl(v, 16, 16, 0, 4, 13, P['cream_d'])
    cyl(v, 16, 16, 2, 4, 11, P['candy_mint'])  # minty pool
    for z in range(4, 20):
        r = 1 + (z - 4) * 0.32
        cyl(v, 16, 16, z, z + 1, r, lambda x, y, zz: P['cone'] if (x + zz) % 3 else P['cone_d'])
    ball(v, 16, 16, 23, 5.6, P['candy_pink'])
    ball(v, 16, 16, 30, 4.8, P['cream'])
    ball(v, 16, 16, 35, 3.6, P['choc'])
    ball(v, 16, 16, 39, 1.8, P['candy_red'])
    return v


def donut_arch():
    v = Vox()
    R, r = 14, 4.2
    for x in range(-2, 34):
        for z in range(0, 38):
            d = math.hypot(x + 0.5 - 16, z + 0.5 - 16)
            for y in range(12, 21):
                t = math.hypot(d - R, y + 0.5 - 16)
                if t <= r and z >= 0:
                    icing = (y < 15) or (z > 16 and t > r * 0.3 and (y < 16))
                    col = P['candy_pink'] if icing else P['cone']
                    if icing and (x * 5 + z * 3) % 11 == 0:
                        col = P['sprinkle_b'] if (x + z) % 2 else P['candy_lemon']
                    v.d[(x, y, z)] = col
    return v


# ------------------------------------------------------------------ starry night

def moon_bench():
    v = Vox()
    for x in range(0, 34):
        for z in range(0, 26):
            d1 = math.hypot(x + 0.5 - 17, z + 0.5 - 22)
            d2 = math.hypot(x + 0.5 - 17, z + 0.5 - 28)
            if d1 <= 17 and d2 > 15 and z < 22:
                for y in range(8, 20):
                    v.d[(x, y, z)] = P['moon'] if y > 9 else P['moon_d']
    box(v, 6, 9, 10, 28, 19, 12, P['night'])  # cushion
    for (x, z) in ((5, 18), (28, 20), (16, 5)):
        ball(v, x, 8, z, 1.2, P['star'])
    return v


def star_lamp():
    v = Vox()
    cyl(v, 16, 16, 0, 2, 4, P['night_d'])
    cyl(v, 16, 16, 2, 34, 1.2, P['night'])
    # five-point star facing front
    cx, cz = 16, 42
    for x in range(4, 29):
        for z in range(30, 55):
            a = math.atan2(z + 0.5 - cz, x + 0.5 - cx) - math.pi / 2
            r = math.hypot(x + 0.5 - cx, z + 0.5 - cz)
            k = (a % (2 * math.pi / 5)) / (2 * math.pi / 5)
            lim = 4.5 + 6.5 * abs(1 - 2 * k)
            lim = 11 - 6.5 * (1 - abs(1 - 2 * k))
            if r <= lim:
                for y in range(13, 19):
                    v.d[(x, y, z)] = P['star'] if y in (13, 18) else P['moon_d']
    return v


def glow_mushrooms():
    v = Vox()
    for (x, y, h, r, col) in ((10, 14, 14, 6, P['glow_c']), (22, 18, 10, 5, P['glow_p']), (18, 8, 6, 3.5, P['glow_c']), (25, 8, 5, 3, P['glow_p'])):
        cyl(v, x, y, 0, h, 1.4, P['cloud'])
        for z in range(h, h + int(r)):
            rr = r * math.sqrt(max(0.0, 1 - ((z - h) / r) ** 2)) + 0.5
            cyl(v, x, y, z, z + 1, rr, speckle(col, P['glow_s'], 7, x))
    return v


def telescope():
    v = Vox()
    for (dx, dy) in ((-5, -4), (5, -4), (0, 6)):
        for z in range(0, 16):
            t = z / 16
            ball(v, 16 + dx * (1 - t), 16 + dy * (1 - t), z, 0.9, P['brass_d'])
    for i in range(0, 26):
        x = 9 + i * 0.6
        z = 15 + i * 0.55
        rad = 2.2 + i * 0.05
        ball(v, x, 16, z, rad, P['scope'] if (i // 5) % 2 == 0 else P['brass'])
    ball(v, 25, 16, 30, 3.0, P['brass'])
    return v


def cloud_bush():
    v = Vox()
    for (x, y, z, r) in ((10, 16, 6, 6), (19, 15, 8, 7.5), (26, 17, 5, 5), (15, 10, 11, 5)):
        ball(v, x, y, z, r, shade(P['cloud'], P['cloud_d'], 6))
    for (x, z) in ((8, 16), (24, 17), (17, 21)):
        ball(v, x, 7, z, 1.0, P['star'])
    return v


def shooting_star_arch():
    v = Vox()
    for i in range(0, 60):
        a = math.pi * i / 59
        x = 16 - 15 * math.cos(a)
        z = 30 * math.sin(a)
        col = P['night'] if i % 8 < 6 else P['glow_s']
        ball(v, x, 16, z, 1.8, col)
    # little star on top and a trail
    for i in range(6):
        ball(v, 10 - i * 2.2, 16, 38 - i * 1.1, 1.4 - i * 0.15, P['glow_s'])
    ball(v, 13, 16, 40, 3.2, P['star'])
    return v


# ------------------------------------------------------------------ spring blossom

def swing_tree():
    v = Vox()
    cyl(v, 10, 18, 0, 30, 2.4, C['wood'])
    for i in range(0, 14):
        ball(v, 10 + i, 18, 28 + i * 0.25, 1.4, C['wood'])  # branch
    for (x, y, z, r) in ((12, 18, 36, 10), (4, 16, 31, 6), (22, 19, 36, 7), (14, 22, 42, 6)):
        ball(v, x, y, z, r, speckle(shade(P['blossom'], P['blossom_d'], 34), P['petal'], 8))
    for x in (17, 22):
        for z in range(8, 29):
            v.d[(x, 18, z)] = P['rope']
    box(v, 15, 15, 7, 25, 21, 9, C['plank'])
    return v


def flower_cart():
    v = Vox()
    box(v, 2, 8, 6, 30, 24, 16, C['wood_l'])
    box(v, 3, 9, 8, 29, 23, 16, C['wood'])
    for (x, y) in ((6, 16), (26, 16)):
        for z in range(0, 12):
            for yy in range(10, 22):
                if math.hypot(yy + 0.5 - 16, z + 0.5 - 6) <= 5.6 and math.hypot(yy + 0.5 - 16, z + 0.5 - 6) > 3.8:
                    v.d[(x, yy, z)] = C['wood_d']
    cols = [P['tulip_r'], P['tulip_y'], P['tulip_p'], P['blossom']]
    for i, x in enumerate(range(5, 28, 4)):
        for j, y in enumerate(range(11, 23, 4)):
            ball(v, x, y, 18, 1.8, cols[(i + j) % 4])
            v.d[(x, y, 16)] = P['leaf']
    box(v, 30, 14, 14, 36, 17, 15, C['wood_d'])  # handle
    return v


def arch_bridge():
    v = Vox()
    for x in range(0, 40):
        h = int(8 * math.sin(math.pi * x / 39))
        for y in range(10, 22):
            for z in range(h, h + 3):
                v.d[(x, y, z)] = C['plank'] if x % 4 else C['wood_d']
        if x % 6 == 1:
            for y in (10, 21):
                for z in range(h + 3, h + 9):
                    v.d[(x, y, z)] = C['wood']
        for y in (10, 21):
            v.d[(x, y, h + 8)] = C['wood_l']
    for x in range(4, 36):
        for y in range(12, 20):
            if (x * 3 + y) % 5 == 0:
                v.d[(x, y, 0)] = H('#8fd3ee')
    return v


def butterfly_topiary():
    v = Vox()
    box(v, 10, 10, 0, 22, 22, 6, C['coral'])  # planter
    cyl(v, 16, 16, 6, 10, 1.2, P['leaf_d'])
    ball(v, 16, 16, 18, 2.2, P['leaf_d'], 2.6)
    for s in (-1, 1):
        ball(v, 16 + s * 6.5, 16, 21, 5.5, speckle(P['leaf'], P['tulip_r'], 7, 3))
        ball(v, 16 + s * 5, 16, 13, 3.8, speckle(P['leaf'], P['tulip_y'], 6, 5))
    for i in range(3):
        v.d[(15 + i, 16, 27 + i)] = P['leaf_d']
    return v


def tulip_planter():
    v = Vox()
    box(v, 2, 10, 0, 30, 22, 7, C['wood_l'])
    box(v, 3, 11, 6, 29, 21, 7, C['wood_d'])
    cols = [P['tulip_r'], P['tulip_y'], P['tulip_p'], P['blossom']]
    for i, x in enumerate(range(5, 28, 3)):
        y = 14 if i % 2 else 18
        h = 12 + (i * 5) % 4
        for z in range(7, h):
            v.d[(x, y, z)] = P['leaf_d']
        ball(v, x + 0.5, y + 0.5, h + 1, 1.9, cols[i % 4], 1.4)
    return v


def birdhouse_post():
    v = Vox()
    cyl(v, 16, 16, 0, 26, 1.3, C['wood'])
    box(v, 10, 11, 26, 22, 21, 36, C['sky'])
    for z in range(0, 7):
        box(v, 9 + z, 10, 36 + z, 23 - z, 22, 37 + z, P['roof'])
    cyl(v, 16, 10, 30, 33, 1.8, C['wood_d'])
    v.d[(16, 9, 28)] = C['wood_d']
    ball(v, 21, 13, 38, 2.2, P['bfly'])  # a bird on the roof
    return v


def blossom_arch():
    v = Vox()
    for x in (2, 29):
        box(v, x, 14, 0, x + 3, 18, 30, C['wood_l'])
    for i in range(0, 40):
        a = math.pi * i / 39
        x = 16 - 14 * math.cos(a)
        z = 28 + 9 * math.sin(a)
        ball(v, x, 16, z, 3.0, speckle(shade(P['blossom'], P['blossom_d'], 32), P['petal'], 6, i))
    for z in range(4, 26, 5):
        for x in (1, 32):
            ball(v, x + 0.5, 16, z, 1.8, P['leaf'] if z % 2 else P['blossom'])
    return v


def picnic_blanket():
    v = Vox()
    for x in range(0, 32):
        for y in range(4, 28):
            v.d[(x, y, 0)] = P['tulip_r'] if ((x // 4) + (y // 4)) % 2 else P['petal']
    box(v, 18, 14, 1, 28, 22, 7, C['wood_l'])  # basket
    box(v, 19, 15, 7, 27, 21, 8, P['tulip_r'])
    for x in range(19, 28):
        v.d[(x, 18, 8 + int(3 * math.sin(math.pi * (x - 19) / 8)))] = C['wood_d']
    ball(v, 8, 10, 2, 2.4, P['tulip_y'])  # lemon cake
    ball(v, 9, 20, 2, 1.8, P['tulip_r'])  # apple
    return v


def watering_can_fountain():
    """Spring Blossom fountain (Cam, 18 Dec: make it look professionally made): a round stone
    basin with lily pads and tulips, and a big rounded watering can on a plinth pouring a
    sparkling arc of water from its rose back into the pool."""
    v = Vox()
    st, sd = C['stone'], C['stone_d']
    water, ripple = H('#8fd3ee'), H('#bfe9ff')
    # basin: a two-step stone rim with a scalloped top, water inside
    for x in range(0, 33):
        for y in range(0, 33):
            d = math.hypot(x + 0.5 - 16.5, y + 0.5 - 16.5)
            if d <= 16:
                v.d[(x, y, 0)] = sd
                if d > 13.4:
                    for z in range(1, 5):
                        v.d[(x, y, z)] = st if z < 4 else (C['cream'] if int(math.atan2(y - 16, x - 16) * 6) % 2 else st)
                elif d <= 13.4:
                    for z in range(1, 3):
                        v.d[(x, y, z)] = sd
                    v.d[(x, y, 3)] = ripple if (abs(d - 9) < 0.5 or abs(d - 5.5) < 0.5) else water
    # lily pads with a pink flower
    for (lx, ly, fl) in ((7, 10, True), (24, 8, False), (9, 24, False)):
        for x in range(lx - 2, lx + 3):
            for y in range(ly - 2, ly + 3):
                if math.hypot(x - lx, y - ly) <= 2.3 and not (x > lx and y == ly):
                    v.d[(x, y, 4)] = P['leaf']
        if fl:
            v.d[(lx, ly, 5)] = P['blossom_d']
            v.d[(lx - 1, ly, 5)] = P['blossom']
            v.d[(lx, ly + 1, 5)] = P['blossom']
    # plinth: a stout round stone pillar
    cyl(v, 16.5, 16.5, 3, 9, 4.6, lambda x, y, z: sd if z in (3, 8) else st)
    # the can: a rounded barrel in sage-teal with a cream band and a painted blossom
    can, can_d, band = H('#7fc8b8'), H('#5fae9c'), C['cream']
    cx, cy = 16.5, 16.5
    for z in range(9, 23):
        r = 6.2 - (0.8 if z in (9, 22) else 0) - (0.6 if z == 21 else 0)
        for x in range(int(cx - 7), int(cx + 8)):
            for y in range(int(cy - 7), int(cy + 8)):
                if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= r:
                    v.d[(x, y, z)] = band if z in (19, 20) else (can_d if z in (9, 22) else can)
    # dome lid with a knob
    for z, r in ((23, 4.6), (24, 3.4)):
        cyl(v, cx, cy, z, z + 1, r, can_d)
    v.d[(16, 16, 25)] = P['blossom_d']
    # blossom painted on the front (-y)
    for (dx, dz) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
        v.d[(16 + dx, 10, 14 + dz)] = C['sun'] if (dx, dz) == (0, 0) else P['blossom']
    v.d[(14, 10, 12)] = P['leaf']
    v.d[(18, 10, 12)] = P['leaf']
    # handle on the back, opposite the spout: a loop out from the body
    for i in range(0, 15):
        a = math.pi * i / 14
        x = cx - 6 - 4.5 * math.sin(a)
        z = 16.5 + 5.5 * math.cos(a)
        for y in (16, 17):
            v.d[(int(round(x)), y, int(round(z)))] = can_d
    # spout: from low on the right side up and out, ending in a rose (sprinkler head)
    for i in range(0, 12):
        ball(v, cx + 5 + i * 0.85, cy, 11 + i * 0.95, 1.25, can_d)
    rx, rz = cx + 15.5, 22.5
    for dy in range(-2, 3):
        for dz in range(-2, 3):
            if dy * dy + dz * dz <= 5:
                v.d[(int(rx), int(cy) + dy, int(rz) + dz)] = band
                v.d[(int(rx) + 1, int(cy) + dy, int(rz) + dz)] = C['grey'] if (dy + dz) % 2 else band
    # water: a fan of droplets arcing from the rose down into the basin
    for lane in (-1, 0, 1):
        for i in range(0, 16):
            t = i / 15
            x = rx + 2 + t * 3 - t * t * 9
            z = rz - t * t * 19
            y = cy + lane * (1 + t * 2)
            if z > 3.5:
                v.d[(int(x), int(y), int(z))] = ripple if i % 3 else C['white']
    # tulips round the rim
    tul = [P['tulip_r'], P['tulip_y'], P['tulip_p'], P['blossom_d']]
    for i in range(10):
        a = 2 * math.pi * i / 10 + 0.3
        x, y = int(16.5 + 14.6 * math.cos(a)), int(16.5 + 14.6 * math.sin(a))
        if (x, y, 4) in v.d:
            v.d[(x, y, 5)] = P['leaf_d']
            v.d[(x, y, 6)] = tul[i % 4]
            v.d[(x, y, 7)] = tul[i % 4]
    return v


def beehive_stand():
    v = Vox()
    box(v, 9, 9, 0, 23, 23, 8, C['wood'])
    for z in range(8, 24):
        r = 7.5 - abs(z - 15) * 0.32
        cyl(v, 16, 16, z, z + 1, r, P['tulip_y'] if (z // 2) % 2 else H('#e8b840'))
    box(v, 15, 8, 10, 18, 10, 13, C['wood_d'])  # door
    for (x, y, z) in ((5, 10, 22), (27, 14, 26), (22, 6, 30)):
        box(v, x, y, z, x + 2, y + 1, z + 2, H('#3a3030'))
        v.d[(x + 1, y, z + 2)] = P['petal']
    for (x, y) in ((4, 4), (26, 26), (28, 6)):
        ball(v, x, y, 2, 1.8, P['tulip_p'])
        v.d[(x, y, 0)] = P['leaf']
    return v


def blossom_lantern():
    v = Vox()
    box(v, 13, 13, 0, 19, 19, 3, C['wood_d'])
    box(v, 15, 15, 3, 17, 17, 34, C['wood'])
    for i in range(0, 9):
        box(v, 16, 15, 34 + i // 3, 17 + i, 17, 35 + i // 3, C['wood'])  # hook arm
    box(v, 22, 14, 22, 29, 18, 31, P['blossom'])  # lantern
    box(v, 23, 13, 23, 28, 19, 30, P['petal'])
    box(v, 21, 13, 31, 30, 19, 32, C['wood_d'])
    box(v, 25, 15, 32, 26, 17, 34, C['wood_d'])
    for (x, y, z) in ((12, 12, 28), (20, 17, 36), (11, 18, 20)):
        ball(v, x, y, z, 2.0, P['blossom_d'])
    return v


def bunny_topiary():
    v = Vox()
    box(v, 8, 8, 0, 24, 24, 6, P['roof'])
    box(v, 7, 7, 6, 25, 25, 7, C['wood_l'])
    ball(v, 16, 16, 14, 7.0, speckle(P['leaf'], P['blossom'], 7, 3))  # body
    ball(v, 16, 13, 24, 5.0, speckle(P['leaf'], P['leaf_d'], 5, 4))  # head
    for x in (13, 19):
        for z in range(27, 37):
            ball(v, x, 14, z, 1.6, P['leaf'])
    ball(v, 16, 24, 12, 2.6, P['petal'])  # tail
    for x in (14, 18):
        v.d[(x, 8, 25)] = H('#3a3030')
    ball(v, 16, 8, 22, 1.0, P['blossom_d'])
    return v


PACKS = [
    ('Sweet Treats', 'A candy land for your paths: everything looks good enough to eat.', 299, (255, 158, 196), [
        ('Lollipop tree', lollipop_tree), ('Cupcake seat', cupcake_seat), ('Gumdrop bushes', gumdrop_bushes),
        ('Candy-cane lamp', candy_cane_lamp), ('Ice cream fountain', ice_cream_fountain), ('Donut arch', donut_arch)]),
    ('Starry Night', 'Dreamy moonlit pieces with glowing mushrooms and stars.', 299, (120, 140, 220), [
        ('Moon bench', moon_bench), ('Star lamp', star_lamp), ('Glow mushrooms', glow_mushrooms),
        ('Telescope', telescope), ('Cloud bush', cloud_bush), ('Shooting-star arch', shooting_star_arch)]),
    ('Spring Blossom', 'Blossom, tulips, bees and butterflies for a sunny spring zoo.', 399, (132, 206, 112), [
        ('Blossom swing tree', swing_tree), ('Flower cart', flower_cart), ('Little bridge', arch_bridge),
        ('Butterfly topiary', butterfly_topiary), ('Tulip planter', tulip_planter), ('Birdhouse', birdhouse_post),
        ('Blossom arch', blossom_arch), ('Picnic blanket', picnic_blanket), ('Watering-can fountain', watering_can_fountain),
        ('Beehive', beehive_stand), ('Blossom lantern', blossom_lantern), ('Blossom bunny', bunny_topiary)]),
]
