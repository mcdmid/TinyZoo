"""Design renders for Zoo Island (the visiting hub) and its zoo billboards (Cam, 16 Dec).

    python blender/render_island_design.py OUT_DIR [FONT_DIR]

Writes OUT_DIR/zoo_island.png (the whole island from above) and OUT_DIR/billboards.png
(a close-up of two billboards: keeper home and keeper away). Concept art only: the island in
the game is built in HubService.luau; once Cam approves, the game is changed to match.

Island units: 1 voxel = 1 stud (objects scaled up to the kit's 16-voxels-per-block size).
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))

import lib  # noqa: E402
from lib import Vox, hexc as H  # noqa: E402
import buildings as BL  # noqa: E402
import decor_ideas as DI  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

STUD = 1 / 5.0  # blocks per stud (scene units are blocks)
RING = 62
BOARD_W, BOARD_H = 16, 10

P = {k: H(v) for k, v in dict(
    sea='#6ec8eb', sea_l='#9fdcf2', foam='#e8f7fb', sand='#f6e2ac', sand_d='#ead08f',
    grass='#84c864', grass_d='#74b858', grass_l='#98d676', cobble='#e2aa78', cobble_d='#cf956a',
    wood='#b9824f', wood_d='#8f6040', cream='#fff4e0', heart='#ffd65c', heart_d='#f1b93c',
    sky='#cfe9f7', sky_l='#e4f3fb', fence='#fff4e0', path='#e2c08f', water='#8fd3ee',
    tree='#5fae55', tree_l='#7cc66a', roof='#ff9a7a', roof_d='#e97c5e', lamp='#9ef08a', lamp_d='#5fc45a',
    moon='#ffe9a0', night='#7d8fcf', white='#ffffff', coral='#ff9a7a', sky_b='#9fd0f5', dark='#4a3b45',
    f1='#ff8fb1', f2='#ffe066', f3='#ffffff', f4='#9cc4ff',
).items()}


def place(v, name, studs_xyz, px=1, rot=0.0):
    """Build a stud-unit Vox (px voxels per stud) at a position in studs."""
    ob = lib.build(v, name, loc=(studs_xyz[0] * STUD, studs_xyz[1] * STUD, studs_xyz[2] * STUD))
    s = 16 * STUD / px
    ob.scale = (s, s, s)
    ob.rotation_euler = (0, 0, rot)
    return ob


def place_kit(v, name, studs_xyz, centre, rot=0.0):
    """Place a kit-scale Vox (16 voxels per block) with its footprint centre at a stud spot."""
    ob = lib.build(v, name)
    # rotate about the centre: shift mesh so centre sits at the object origin
    me = ob.data
    for vert in me.vertices:
        vert.co.x -= centre[0] / 16.0
        vert.co.y -= centre[1] / 16.0
    ob.location = (studs_xyz[0] * STUD, studs_xyz[1] * STUD, studs_xyz[2] * STUD)
    ob.rotation_euler = (0, 0, rot)
    return ob


# ------------------------------------------------------------------ the island

def island():
    rng = random.Random(4)
    ground = Vox()
    for x in range(-101, 102):
        for y in range(-101, 102):
            r = math.hypot(x + 0.5, y + 0.5)
            if r > 100:
                continue
            if r > 86:
                ground.d[(x, y, 0)] = P['sand'] if rng.random() > 0.12 else P['sand_d']
                continue
            ground.d[(x, y, 0)] = P['sand']
            col = P['grass'] if rng.random() > 0.15 else (P['grass_d'] if rng.random() > 0.4 else P['grass_l'])
            ang = math.atan2(y, x)
            on_ring = 51 <= r <= 57
            on_spoke = any(abs(math.sin(ang - (k * math.pi / 2 + math.pi / 4))) * r <= 2.5 and math.cos(ang - (k * math.pi / 2 + math.pi / 4)) > 0 and r < 54 for k in range(4))
            on_plaza = r <= 18
            on_pad = abs(x) <= 9 and -46 <= y <= -24
            if on_plaza or on_ring or on_spoke or on_pad:
                col = P['cobble'] if rng.random() > 0.2 else P['cobble_d']
                if on_plaza and 15.5 <= r <= 16.5:
                    col = P['cream']
            elif rng.random() < 0.02:
                ground.d[(x, y, 2)] = rng.choice([P['f1'], P['f2'], P['f3'], P['f4']])
            ground.d[(x, y, 1)] = col
    place(ground, 'Island', (0, 0, 0))
    sea = Vox()
    for x in range(-60, 61):
        for y in range(-60, 61):
            r = math.hypot(x + 0.5, y + 0.5) * 4
            if r <= 240:
                sea.d[(x, y, 0)] = P['foam'] if r < 106 else (P['sea_l'] if r < 128 else P['sea'])
    place(sea, 'Sea', (0, 0, -3.2), px=0.25)


def hut():
    """A round departures hut in the plaza: cream walls, coral cone roof, a windsock."""
    v = Vox()
    for x in range(-7, 8):
        for y in range(-7, 8):
            r = math.hypot(x + 0.5, y + 0.5)
            if r <= 6:
                for z in range(2, 9):
                    door = y < -4 and abs(x + 0.5) <= 1.5 and z < 7
                    window = abs(y + 0.5) <= 1 and abs(abs(x + 0.5) - 5.5) < 1 and 4 <= z <= 6
                    if r > 5 and not door:
                        v.d[(x, y, z)] = P['sky_b'] if window else P['cream']
            for z in range(9, 15):
                rr = 7.5 - (z - 9) * 1.3
                if r <= rr:
                    v.d[(x, y, z)] = P['roof'] if (z % 2) else P['roof_d']
    for z in range(2, 22):
        v.d[(5, 5, z)] = P['wood_d']
    for i in range(6):
        v.d[(6 + i, 5, 20 - i // 3)] = P['coral'] if i % 2 == 0 else P['white']
        v.d[(6 + i, 5, 21 - i // 3)] = P['coral'] if i % 2 == 0 else P['white']
    return v


def lighthouse():
    v = Vox()
    for z in range(1, 26):
        rr = 4.2 - z * 0.06
        for x in range(-5, 6):
            for y in range(-5, 6):
                if math.hypot(x + 0.5, y + 0.5) <= rr:
                    v.d[(x, y, z)] = P['coral'] if (z // 4) % 2 else P['white']
    for x in range(-4, 5):
        for y in range(-4, 5):
            r = math.hypot(x + 0.5, y + 0.5)
            if r <= 3.2:
                for z in range(26, 29):
                    v.d[(x, y, z)] = P['heart'] if r > 2 else P['lemon'] if False else P['moon']
            if r <= 3.6:
                for z in range(29, 32):
                    if r <= 3.6 - (z - 29):
                        v.d[(x, y, z)] = P['roof_d']
    return v


def bench(px=1):
    v = Vox()
    for x in range(-2, 2):
        v.d[(x, 0, 2)] = P['wood']
        v.d[(x, 1, 3)] = P['wood']
    for x in (-2, 1):
        v.d[(x, 0, 1)] = P['wood_d']
    return v


# ------------------------------------------------------------------ billboards

def painting(w, h, seed):
    """A little picture of someone's zoo (the game draws a live mini copy from the owner's
    camera angle; this is a painted stand-in): sky, grass, a path, fenced enclosures."""
    rng = random.Random(seed)
    img = {}
    sky_h = int(h * 0.28)
    for x in range(w):
        for y in range(h):
            if y < sky_h:
                img[(x, y)] = P['sky_l'] if y < sky_h // 2 else P['sky']
            else:
                img[(x, y)] = P['grass'] if rng.random() > 0.1 else P['grass_d']
    # a hedge line on the horizon and a few round trees
    for x in range(w):
        img[(x, sky_h)] = P['tree']
    for _ in range(max(2, w // 10)):
        cx, cy, r = rng.randrange(w), rng.randrange(sky_h - 2, sky_h + 2), rng.uniform(1.2, 2.5) * w / 64 * 1.6
        for x in range(w):
            for y in range(h):
                if math.hypot(x - cx, (y - cy) * 1.2) <= r:
                    img[(x, y)] = P['tree_l'] if y < cy else P['tree']
    # a winding path
    px = w * rng.uniform(0.3, 0.7)
    for y in range(sky_h + 1, h):
        px += rng.uniform(-0.6, 0.6) * w / 64
        for x in range(int(px - w / 22), int(px + w / 22) + 1):
            if 0 <= x < w:
                img[(x, y)] = P['path']
    # enclosures either side
    fills = [P['sand'], P['water'], P['grass_l'], P['sand_d']]
    animals = [P['f1'], P['white'], P['dark'], P['heart'], P['f4']]
    for k in range(4):
        ew, eh = int(w * rng.uniform(0.18, 0.26)), int(h * rng.uniform(0.2, 0.28))
        side = -1 if k % 2 == 0 else 1
        ex = int(px + side * (w * 0.09) + (0 if side > 0 else -ew))
        ey = sky_h + 2 + (k // 2) * int(h * 0.34)
        for x in range(ex, ex + ew):
            for y in range(ey, ey + eh):
                if 0 <= x < w and 0 <= y < h:
                    edge = x in (ex, ex + ew - 1) or y in (ey, ey + eh - 1)
                    img[(x, y)] = P['fence'] if edge else fills[k % len(fills)]
        if ew < 5 or eh < 5:
            continue
        for _ in range(2):
            ax, ay = rng.randrange(ex + 2, ex + ew - 2), rng.randrange(ey + 2, ey + eh - 2)
            for dx in range(-(w // 64), w // 64 + 1):
                for dy in range(-(w // 64), w // 64 + 1):
                    if 0 <= ax + dx < w and 0 <= ay + dy < h:
                        img[(ax + dx, ay + dy)] = animals[rng.randrange(len(animals))]
    return img


HEART = ['.##.##.', '#######', '#######', '.#####.', '..###..', '...#...']


def billboard(px, seed, likes, home):
    """One billboard in stud units x px. Local: x across, front faces -y, z up from ground.
    Wooden frame on two posts, the zoo picture, gold heart pins (one per like, up to 30)
    round the frame, a cream name plank on top and a keeper lamp: a glowing green lantern
    when the keeper's home, a sleepy moon when they're away."""
    v = Vox()
    W, Hh = BOARD_W * px, BOARD_H * px
    x0, z0 = -W // 2, 4 * px
    t = max(1, int(0.9 * px))
    for x in (x0 + px, x0 + W - 2 * px):
        for xx in range(x, x + px):
            for yy in range(px // 2, px // 2 + px):
                for z in range(0, z0 + Hh + px):
                    v.d[(xx, yy, z)] = P['wood_d']
    pic = painting(W, Hh, seed)
    for (x, y), c in pic.items():
        v.d[(x0 + x, 0, z0 + Hh - 1 - y)] = c
        for yy in range(1, max(1, px // 3) + 1):
            v.d[(x0 + x, yy, z0 + Hh - 1 - y)] = P['cream']
    depth = max(2, px // 2)
    for x in range(x0 - t, x0 + W + t):
        for z in list(range(z0 - t, z0)) + list(range(z0 + Hh, z0 + Hh + t)):
            for y in range(-depth // 2, depth // 2 + 1):
                v.d[(x, y, z)] = P['wood']
    for z in range(z0, z0 + Hh):
        for x in list(range(x0 - t, x0)) + list(range(x0 + W, x0 + W + t)):
            for y in range(-depth // 2, depth // 2 + 1):
                v.d[(x, y, z)] = P['wood']
    # heart pins round the frame
    perim = (W + Hh) * 2
    pins = min(likes, 30)
    for i in range(pins):
        d = (i + 0.5) / 30 * perim
        if d < W:
            cx, cz = x0 + d, z0 + Hh + t / 2
        elif d < W + Hh:
            cx, cz = x0 + W + t / 2, z0 + Hh - (d - W)
        elif d < 2 * W + Hh:
            cx, cz = x0 + W - (d - W - Hh), z0 - t / 2
        else:
            cx, cz = x0 - t / 2, z0 + (d - 2 * W - Hh)
        if px >= 4:
            for r, row in enumerate(HEART):
                for c, ch in enumerate(row):
                    if ch == '#':
                        v.d[(int(cx) - 3 + c, -depth // 2 - 1, int(cz) + 3 - r)] = P['heart'] if r < 3 else P['heart_d']
        else:
            v.d[(int(cx), -depth // 2 - 1, int(cz))] = P['heart']
    # name plank (text is drawn on in the sheet)
    pw = int(W * 0.8)
    pz = z0 + Hh + t + px // 2
    for x in range(-pw // 2, pw // 2):
        for z in range(pz, pz + int(2.4 * px)):
            for y in range(-1, 1):
                v.d[(x, y, z)] = P['cream'] if y == -1 else P['wood']
    # keeper lamp on top
    lz = pz + int(2.4 * px) + 1
    if home:
        for x in range(-px, px + 1):
            for z in range(lz, lz + 2 * px + 1):
                for y in range(-px, px + 1):
                    if math.hypot(x, (z - lz - px) * 0.9, y) <= px * 0.95:
                        v.d[(x, y, z)] = P['lamp'] if z > lz + px * 0.6 else P['lamp_d']
        for z in range(lz + 2 * px, lz + 2 * px + max(1, px // 2)):
            v.d[(0, 0, z)] = P['dark']
    else:
        for x in range(-px * 2, px * 2 + 1):
            for z in range(lz, lz + 4 * px):
                d1 = math.hypot(x, z - lz - 2 * px)
                d2 = math.hypot(x - px * 0.9, z - lz - 2.4 * px)
                if d1 <= 2 * px and d2 > 1.6 * px:
                    for y in range(-max(1, px // 3), 1):
                        v.d[(x, y, z)] = P['moon']
    return v, pz + 1.2 * px, z0 + Hh / 2


# ------------------------------------------------------------------ renders

NAMES = ['Cam', 'Pip', 'Juno', 'Milo', 'Rosa', 'Kit', 'Bea', 'Otto', 'Ivy', 'Nell', 'Sol', 'Fern']


def font(font_dir, name, size):
    p = os.path.join(font_dir or '', name)
    if font_dir and os.path.exists(p):
        return ImageFont.truetype(p, size)
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', size)


def draw_labels(path, labels, font_dir, title, subtitle):
    img = Image.open(path).convert('RGB')
    d = ImageDraw.Draw(img)
    for (x, y, text, size, colour) in labels:
        f = font(font_dir, 'Fredoka.ttf', size)
        tw = d.textlength(text, font=f)
        d.text((x - tw / 2, y - size * 0.62), text, font=f, fill=colour)
    big = font(font_dir, 'Fredoka.ttf', 64)
    small = font(font_dir, 'Nunito.ttf', 26)
    d.rounded_rectangle([24, 22, 60 + max(d.textlength(title, font=big), d.textlength(subtitle, font=small)), 150], 30, fill=(255, 250, 236))
    d.text((44, 30), title, font=big, fill=(110, 82, 60))
    d.text((46, 108), subtitle, font=small, fill=(158, 128, 100))
    img.save(path)


def render_island(out, font_dir):
    lib.reset()
    lib.setup_scene(res=(2400, 1500), samples=40, floor='#6ec8eb')
    island()
    place(hut(), 'Hut', (0, 0, 0))
    place(lighthouse(), 'Lighthouse', (78, 52, 0))
    labels = []
    n = 12
    for i in range(n):
        a = (i + 0.5) / n * math.pi * 2
        v, plank_z, _ = billboard(1, i + 3, (i * 7 + 5) % 31, i % 3 != 1)
        place(v, 'Board%d' % i, (math.cos(a) * RING, math.sin(a) * RING, 1), rot=a - math.pi / 2)
        labels.append((a, plank_z))
    for i in range(8):
        a = i / 8 * math.pi * 2 + 0.2
        r = 92
        palm = DI.palm_tree()
        place_kit(palm, 'Palm%d' % i, (math.cos(a) * r, math.sin(a) * r, 0.4), (18, 16), rot=random.Random(i).random() * 6)
    for i in range(8):
        a = i / 8 * math.pi * 2 + math.pi / 8
        place_kit(DI.flower_bush(), 'Bush%d' % i, (math.cos(a) * 46, math.sin(a) * 46, 1), (12, 12))
    for i in range(4):
        a = i / 4 * math.pi * 2
        place_kit(DI.log_bench(), 'Bench%d' % i, (math.cos(a) * 21, math.sin(a) * 21, 1), (15, 6), rot=a + math.pi / 2)
    place_kit(DI.string_lights(), 'Lights', (0, -24, 1), (24, 7))
    plane = BL.airplane()
    place_kit(plane, 'Plane', (0, -36, 1), (32, 24), rot=math.pi)
    lib.camera((0, -4 * STUD, 0), dist=200, elev=40, azim=-24, ortho=56)
    path = os.path.join(out, 'zoo_island.png')
    lib.render(path)
    txt = []
    for i, (a, pz) in enumerate(labels):
        x, y = lib.project((math.cos(a) * RING * STUD, math.sin(a) * RING * STUD, (pz + 1) * STUD))
        txt.append((x, y, NAMES[i], 22, (110, 82, 60)))
    draw_labels(path, txt, font_dir, 'Zoo Island', 'Fly in by airplane. Walk the ring of billboards, tap one to fly to that zoo.')


def render_billboards(out, font_dir):
    lib.reset()
    lib.setup_scene(res=(2400, 1500), samples=48, floor='#84c864')
    px = 6
    spots = []
    for k, (seed, likes, home) in enumerate(((7, 23, True), (12, 9, False))):
        v, plank_z, _ = billboard(px, seed, likes, home)
        sx = (-11 if k == 0 else 11)
        place(v, 'Board%d' % k, (sx, 0, 0), px=px)
        spots.append((sx, plank_z / px))
    place_kit(DI.flower_bush(), 'Bush', (0, 6, 0), (12, 12))
    place_kit(DI.flower_bush(), 'Bush2', (24, 5, 0), (12, 12))
    lib.camera((0, 0, 9 * STUD), dist=120, elev=12, azim=-14, ortho=10.5)
    path = os.path.join(out, 'billboards.png')
    lib.render(path)
    txt = []
    for (sx, pz), (name, likes) in zip(spots, (('Cam', 23), ('Juno', 9))):
        x, y = lib.project((sx * STUD, -0.4 * STUD, pz * STUD))
        txt.append((x, y, "%s's zoo  ·  %d likes" % (name, likes), 34, (110, 82, 60)))
    draw_labels(path, txt, font_dir, 'Zoo billboards',
                'A live mini picture of each zoo. Gold hearts = likes. Green lantern: keeper home. Moon: keeper away.')


if __name__ == '__main__':
    out = sys.argv[1]
    font_dir = sys.argv[2] if len(sys.argv) > 2 else None
    os.makedirs(out, exist_ok=True)
    render_billboards(out, font_dir)
    render_island(out, font_dir)
