"""Store page art for Tiny Zoo (Cam, 17 Dec): the game icon and thumbnails.

    python blender/render_store_art.py OUT_DIR [--fast]

Renders voxel scenes from the same kits the game models come from (pens20 enclosures,
zoo200 animals, cube visitors, cosy buildings and decor). tools/store_art.py then adds
the cosy title chips and frames them as 512x512 icon and 1920x1080 thumbnails.
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))

import lib  # noqa: E402
from lib import Vox, hexc as H  # noqa: E402
import blocks as B  # noqa: E402
import pens20 as PZ  # noqa: E402
import pens as P  # noqa: E402
import zoo200  # noqa: E402
import kit  # noqa: E402
import visitors as VI  # noqa: E402
import buildings as BL  # noqa: E402
import decor_ideas as DI  # noqa: E402

N, S, TOP = PZ.N, PZ.S, PZ.TOP
GAP = 32  # path between pens (2 blocks)
PATH = PZ.C('#e2aa78', '#cf956a', '#efc093')
GRASS = PZ.C('#84c864', '#74b858', '#98d676', '#ffd84d')
FAST = '--fast' in sys.argv
# Renders are made at SUPER x 1920x1080 and shrunk by tools/store_art.py, so voxel edges stay crisp
# after Roblox recompresses the upload (Cam, 21 Dec: thumbnails looked low quality).
SUPER = 1 if FAST else 1.5
RES = (int(1920 * SUPER), int(1080 * SUPER))
SAMPLES = 12 if FAST else 64

_KIT = {}


def kit_piece(name):
    """A pen kit piece exactly as the game imports it (build_penkit.kit())."""
    if not _KIT:
        import build_penkit as K
        for p in K.kit():
            _KIT[p.name] = p
    return _KIT.get(name)


def game_pen(w, zi, ox, oy, animals=(0, 1, 3), top=9):
    """One enclosure as players build it in the game: the bought zone floor and fence, a lookout
    platform, den, climb blocks and props from that zone's pen kit, and its animals."""
    import build_enclosures as BE
    import build_penkit as K
    import platforms as PL
    z = K.ZONES[zi]
    key = z['key']
    for (x, y, zz), c in BE.floor(z, zi).d.items():
        w.d[(ox + x, oy + y, TOP + zz)] = c
    for (x, y, zz), c in BE.fence(z).d.items():
        w.d[(ox + x, oy + y, TOP + zz)] = c

    def put(short, cx, cy, z0=0):
        p = kit_piece('%s_%s' % (key, short))
        if p is None:
            return None
        for (x, y, zz), c in p.d.items():
            w.d[(ox + cx * N + x, oy + cy * N + y, TOP + z0 + zz)] = c
        return p
    put('Platform', 3, 3)
    put('Den', 0, 4)
    put('Climb', 0, 3)
    put('ClimbHalf', 1, 4)
    if key == 'Pond':
        for cx, cy in ((1, 1), (2, 1), (1, 2)):
            put('Water', cx, cy, -N)
    props = [nm for nm in z['props'] if nm not in K.SMALL]
    small = [nm for nm in z['props'] if nm in K.SMALL]
    if props:
        put(props[0], 2, 4)
    if small:
        put(small[0], 4, 1)
        put(small[-1], 0, 1)
    _, stand, _ = PL.fitted(key, zi)
    for i, (idx, ax, ay) in enumerate(zip(animals, (14, 44, 26), (20, 22, 38))):
        PZ.animal(w, idx, zi, ox + ax, oy + ay, TOP)
    PZ.animal(w, top, zi, ox + 3 * N + 8, oy + 3 * N + 6, TOP + stand)


def pen(w, zi, ox, oy, level=2):
    """One enclosure from the design pass, decorated, with its animals (pens20 build_zone, one pen)."""
    z = PZ.ZONES[zi]
    for bx in range(5):
        for by in range(5):
            PZ.floor_cell(w, ox + bx * N, oy + by * N, z['floor'], zi * 100 + 60 + bx * 7 + by, base=H('#a8744a'))
    z['feature'](w, ox, oy)
    if level >= 1:
        z['cosy'](w, ox, oy)
    if level >= 2:
        z['deco'](w, ox, oy)
    z['fence'](w, ox, oy)
    for (idx, ax, ay, lev) in z['animals'][level]:
        PZ.animal(w, idx, zi, ox + ax, oy + ay, TOP + int(round(lev * 16)))
    if z.get('water_fill'):
        wc = H('#7cc8ef')
        B.WATER_COLS.add(wc)
        for x in range(ox + 2, ox + S - 2):
            for y in range(oy + 2, oy + S - 2):
                if (x, y, TOP + 26) not in w.d:
                    w.d[(x, y, TOP + 26)] = wc


def ground(w, x0, y0, x1, y1, cols, seed):
    """Cells of path or grass (one block thick) over a rectangle in voxels."""
    for x in range(x0, x1, N):
        for y in range(y0, y1, N):
            PZ.floor_cell(w, x, y, cols, seed + x * 3 + y)


def visitor(w, i, x, y, turn=0):
    v = VI.visitor(**VI.VISITORS[i % len(VI.VISITORS)][1])
    if turn:
        v = lib.rot(v, turn)
    w.merge(v, x, y, TOP)


def thing(w, v, x, y, z=TOP, turn=0):
    if turn:
        v = lib.rot(v, turn, size=max(16, max(k[0] for k in v.d) + 1))
    w.merge(v, x, y, z)


def zoo_scene():
    """Six decorated enclosures round a path, with visitors, buildings and decor."""
    w = Vox()
    zones = [[0, 5, 6], [8, 2, 1]]  # Garden, Savanna, Jungle / Bamboo, Lily Pond, Farm
    step = S + GAP
    W = 3 * S + 2 * GAP
    Hh = 2 * S + GAP
    # grass border round everything, path cross between the pens
    ground(w, -48, -64, W + 48, Hh + 48, GRASS, 5)
    for r in range(2):
        for c in range(3):
            ox, oy = c * step, r * step
            game_pen(w, zones[r][c], ox, oy)
    for x in range(-32, W + 32):
        for y in range(-48, Hh + 32):
            inside = any(c * step <= x < c * step + S and r * step <= y < r * step + S for r in range(2) for c in range(3))
            band = -48 <= y < -16 or -32 <= x < -16 + 16 or W <= x < W + 32 or Hh <= y < Hh + 16
            gap = (S <= y - 0 < S + GAP) or any(c * step + S <= x < (c + 1) * step for c in range(2))
            if inside or not (band or gap):
                continue
            col = PZ.pick(PATH, lib.noise(x, y, 0, 5, 3))
            for zz in range(TOP - 3, TOP):
                w.d[(x, y, zz)] = col
    rng = random.Random(7)
    # visitors on the paths
    spots = [(40, -40), (120, -36), (200, -44), (260, -38), (60, S + 8), (150, S + 6), (230, S + 10),
             (S + 6, 30), (step + S + 6, 120), (-26, 100), (W + 8, 60), (300, -30)]
    for i, (x, y) in enumerate(spots):
        visitor(w, i, x, y, turn=rng.choice([0, 0, 1, 3]))
    # buildings and decor outside the pens
    thing(w, BL.snack_stall(), W + 40, 40)
    thing(w, BL.ice_cream_cart_v2(), -80, 30)
    thing(w, DI.palm_tree_v2(), -90, -60)
    thing(w, DI.blossom_tree_v2(), W + 40, Hh - 40)
    thing(w, DI.flower_bush(), -60, Hh - 30)
    thing(w, DI.log_bench_v2(), 100, -62)
    thing(w, DI.balloon_cart(), 180, -66)
    thing(w, DI.lamp_post(), 20, -62)
    thing(w, DI.lamp_post(), W - 20, -62)
    thing(w, DI.flower_bush(), 260, -64)
    # redone decor and buildings (Cam's 21 Dec art pass)
    thing(w, DI.fountain_v2(), S, S)
    thing(w, DI.park_bench_v2(), 2 * step - 26, -64)
    thing(w, DI.round_tree_v2(), W + 70, -40)
    return w, W, Hh


def render_zoo(out, close=False):
    lib.reset()
    lib.setup_scene(res=RES, samples=SAMPLES, floor='#84c864', bg='#cfe6f5')
    w, W, Hh = zoo_scene()
    lib.build(w, 'Zoo', water=B.WATER_COLS)
    cx, cy = W / 2 * lib.V, Hh / 2 * lib.V
    if close:
        lib.camera((cx + 0.2, cy - 1.4, 0.6), dist=60, elev=34, azim=-28, ortho=9.5)
        lib.render(os.path.join(out, 'raw_close.png'))
    else:
        lib.camera((cx, cy - 0.5, 0.6), dist=60, elev=38, azim=-28, ortho=19.5)
        lib.render(os.path.join(out, 'raw_zoo.png'))


def lineup(rows):
    """Rows of animals on a cream stage (first row at the back), by name from zoo200."""
    w = Vox()
    built = []
    for names in rows:
        row = []
        for nm in names:
            v = kit.make(spec_of(nm))
            xs = [k[0] for k in v.d]
            ys = [k[1] for k in v.d]
            row.append((v, min(xs), max(xs) - min(xs) + 1, min(ys)))
        built.append(row)
    widths = [sum(r[2] for r in row) + 8 * (len(row) - 1) for row in built]
    width = max(widths)
    depth, step = 30, 14
    n = len(built)
    for ri, row in enumerate(built):
        tier = n - 1 - ri  # back rows stand on higher steps
        y = tier * depth
        x = (width - widths[ri]) // 2
        for v, mx, wdt, my in row:
            w.merge(v, x - mx, y - my + 4, 4 + tier * step)
            x += wdt + 8
    for tier in range(n):
        top = 3 + tier * step
        for xx in range(-12, width + 12):
            for yy in range(tier * depth - 6 if tier else -6, depth * n):
                for zz in range(0, top + 1):
                    w.d[(xx, yy, zz)] = H('#fff4e0') if zz == top else H('#e8d3a8')
    return w, width, len(built) * depth


def render_lineup(out, rows, fname, samples):
    lib.reset()
    lib.setup_scene(res=RES, samples=samples, floor='#bfe6c4', bg='#bfe6c4')
    w, width, deep = lineup(rows)
    lib.build(w, 'Lineup')
    lib.camera((width / 2 * lib.V, deep / 2 * lib.V, 1.95), dist=40, elev=22, azim=-8, ortho=width * lib.V * 1.04)
    lib.render(os.path.join(out, fname))


def spec_of(nm):
    for zname, animals in zoo200.ZONES:
        for (n2, rar, spec) in animals:
            if n2 == nm:
                sp = dict(spec)
                sp['aquatic'] = False
                return sp
    raise KeyError(nm)


def render_icon(out, samples):
    """Game icon: one cosy show enclosure packed with favourite animals."""
    lib.reset()
    lib.setup_scene(res=(1200, 1200), samples=samples, floor='#84c864', bg='#bfe3f7')
    w = Vox()
    ground(w, -48, -48, 128, 128, GRASS, 2)
    ox, oy = 0, 0
    for bx in range(5):
        for by in range(5):
            PZ.floor_cell(w, ox + bx * N, oy + by * N, GRASS, 60 + bx * 7 + by, base=H('#a8744a'))
    hill = PZ.C('#a8744a', '#8f6040', '#bf8c5e')
    PZ.climb(w, ox, oy, [(4, 60, 1), (20, 60, 2), (36, 60, 1)], hill, 11, top=H('#7ccb5c'))
    PZ.water(w, ox + 50, oy + 30, ox + 76, oy + 54, 3, seed=5)
    PZ.flowers(w, ox + 8, oy + 40, 10, seed=3)
    PZ.flowers(w, ox + 56, oy + 8, 8, seed=7)
    PZ.flowers(w, ox + 30, oy + 4, 6, seed=9)
    P.tree(w, ox + 64, oy + 64, seed=2, height=18, rad=9)
    P.picket_fence(w, ox, oy, S)
    for nm, x, y, z in (('Giant Panda', 20, 60, 32), ('Peacock', 6, 61, 16), ('Unicorn', 36, 58, 16),
                        ('Puffbun', 8, 10, 0), ('Sunflower Owl', 26, 30, 0), ('Lily-crown Capybara', 6, 30, 0),
                        ('Sea Otter', 56, 34, 0), ('Axolotl', 42, 28, 0)):
        w.merge(kit.make(spec_of(nm)), ox + x, oy + y, TOP + z)
    thing(w, DI.sunflowers_v2(), -24, 20)
    thing(w, DI.flower_bush(), 90, 30)
    lib.build(w, 'Icon', water=B.WATER_COLS)
    lib.camera((2.5, 2.7, 3.0), dist=60, elev=40, azim=-26, ortho=7.0)
    lib.render(os.path.join(out, 'raw_icon.png'))


def render_island(out, samples):
    """Zoo Island, reusing the approved island design render."""
    import render_island_design as RI
    lib.reset()
    lib.setup_scene(res=RES, samples=samples, floor='#6ec8eb')
    RI.island()
    RI.place(RI.hut(), 'Hut', (0, 0, 0))
    RI.place(RI.lighthouse(), 'Lighthouse', (78, 52, 0))
    n = 12
    for i in range(n):
        a = (i + 0.5) / n * math.pi * 2
        v, _, _ = RI.billboard(1, i + 3, (i * 7 + 5) % 31, i % 3 != 1)
        RI.place(v, 'Board%d' % i, (math.cos(a) * RI.RING, math.sin(a) * RI.RING, 1), rot=a + math.pi / 2)  # pictures face the middle, so the near ones face the camera
    for i in range(8):
        a = i / 8 * math.pi * 2 + 0.2
        RI.place_kit(DI.palm_tree_v2(), 'Palm%d' % i, (math.cos(a) * 92, math.sin(a) * 92, 0.4), (18, 16), rot=random.Random(i).random() * 6)
    for i in range(8):
        a = i / 8 * math.pi * 2 + math.pi / 8
        RI.place_kit(DI.flower_bush(), 'Bush%d' % i, (math.cos(a) * 46, math.sin(a) * 46, 1), (12, 12))
    RI.place_kit(DI.string_lights_v2(), 'Lights', (0, -24, 1), (24, 7))
    RI.place_kit(BL.airplane(), 'Plane', (0, -36, 1), (32, 24), rot=math.pi)
    lib.camera((0, -10 * RI.STUD, 0), dist=200, elev=34, azim=160, ortho=27)
    lib.render(os.path.join(out, 'raw_island.png'))


def life_scene():
    """A busy zoo walk (Cam, 18 Dec): two rows of decorated pens either side of a wide path,
    crowded with visitors watching the animals, and decor everywhere."""
    w = Vox()
    SIDE = 48                     # side path between pens (3 blocks)
    MAIN = 64                     # main path (4 blocks)
    step = S + SIDE
    front = [2, 0, 5, 1]          # Lily Pond, Garden, Savanna, Farm (nearest the camera)
    back = [8, 6, 10, 17]         # Bamboo, Jungle, Arctic, Fairy Glade
    W = 4 * S + 3 * SIDE
    yb = S + MAIN                 # back row starts here
    Hh = yb + S
    ground(w, -96, -176, W + 160, Hh + 64, GRASS, 11)
    for c in range(4):
        game_pen(w, front[c], c * step, 0)
        game_pen(w, back[c], c * step, yb)

    def in_pen(x, y):
        for c in range(4):
            if c * step <= x < c * step + S and (0 <= y < S or yb <= y < Hh):
                return True
        return False
    for x in range(-24, W + 24):
        for y in range(-40, Hh + 24):
            if in_pen(x, y):
                continue
            main = S <= y < yb
            side = any(c * step + S <= x < (c + 1) * step - 0 for c in range(3)) and -40 <= y < Hh + 24
            edge = -24 <= x < 0 or W <= x < W + 24
            if not (main or side or edge or -40 <= y < -16):
                continue
            col = PZ.pick(PATH, lib.noise(x, y, 0, 5, 3))
            for zz in range(TOP - 3, TOP):
                w.d[(x, y, zz)] = col
    rng = random.Random(18)
    vi = 0

    def guest(x, y, turn):
        nonlocal vi
        visitor(w, vi, x, y, turn=turn)
        vi += 1
    # crowd at the front pens' back fences, looking at the animals (towards the camera)
    for c in range(4):
        x0 = c * step
        for k, dx in enumerate((4, 26, 50)):
            if (c, k) in ((0, 2), (3, 0)):
                continue
            guest(x0 + dx + rng.randint(-2, 2), S + 2 + rng.randint(0, 3), 0)
    # people at the back pens' fences (seen from behind) and strolling along the path
    for c, dx in ((0, 30), (1, 10), (1, 52), (2, 28), (3, 12), (3, 56)):
        guest(c * step + dx, yb - 18, 2)
    for x, y, t in ((S + 14, S + 30, 3), (step + S + 20, S + 34, 0), (2 * step + S + 6, S + 28, 3),
                    (-20, S + 26, 0), (W + 4, S + 34, 3)):
        guest(x, y, t)
    # in the side paths, turned to the pens either side
    for c in range(3):
        gx = c * step + S
        guest(gx + 2, 44 + 8 * (c % 2), 3)
        guest(gx + 4, 12 + 6 * (c % 2), 3)
    # front path: a few guests peeking over the front fences
    for x in (step + 54, 3 * step + 44):
        guest(x, -34, 2)
    for x, t in ((step - 26, 0), (2 * step - 10, 3), (3 * step - 20, 3)):
        guest(x, -36, t)
    # decor along the walk
    for c in range(5):
        x = c * step - SIDE // 2 - 4 if c else -22
        if c == 4:
            x = W + 6
        thing(w, DI.lamp_post(), x, S + 4)
        thing(w, DI.flower_bush(), x - 4, yb - 14)
    for c in range(3):
        gx = c * step + S
        thing(w, DI.flower_bed_half(), gx + 6, -30)
        thing(w, DI.sunflowers_v2() if c % 2 else DI.flower_bush(), gx + 14, 4)
        thing(w, DI.zoo_bin(), gx + 30, yb + 50)
    thing(w, DI.balloon_cart(), step + S + 8, yb + 14)
    thing(w, BL.ice_cream_cart_v2(), 2 * step + S + 4, yb + 10)
    thing(w, DI.log_bench_v2(), S + 4, yb + 30, turn=1)
    thing(w, DI.viewer(), 3 * step - 30, S + 34)
    thing(w, DI.photo_board(), -90, S + 10, turn=1)
    thing(w, DI.blossom_tree_v2(), -96, -40)
    thing(w, DI.blossom_tree_v2(), W + 40, Hh - 30)
    thing(w, DI.maple_tree_v2(), W + 40, -40)
    thing(w, DI.palm_tree_v2(), -90, Hh - 20)
    thing(w, DI.sunflowers_v2(), -60, 40)
    thing(w, DI.pinwheels(), W + 30, 50)
    thing(w, DI.bunny_topiary(), W + 50, S + 30)
    thing(w, DI.bird_bath(), -70, S + 60)
    # grass verge in front: trees, benches and beds
    for k, x in enumerate(range(-40, W + 40, 70)):
        r = k % 4
        if r == 0:
            thing(w, DI.blossom_tree_v2(), x, -86)
        elif r == 1:
            thing(w, DI.log_bench_v2(), x, -64)
        elif r == 2:
            thing(w, DI.flower_bed_half(), x, -60)
        else:
            thing(w, DI.maple_tree_v2(), x, -90)
    thing(w, DI.lamp_post(), step - 30, -60)
    thing(w, DI.lamp_post(), 3 * step - 30, -60)
    return w, W, Hh


def render_life(out, samples):
    lib.reset()
    lib.setup_scene(res=RES, samples=samples, floor='#84c864', bg='#cfe6f5')
    w, W, Hh = life_scene()
    lib.build(w, 'Life', water=B.WATER_COLS)
    cx, cy = W / 2 * lib.V, S * lib.V
    lib.camera((cx + 0.6, cy + 0.4, 0.6), dist=60, elev=36, azim=-24, ortho=float(os.environ.get('ORTHO', 20)))
    lib.render(os.path.join(out, 'raw_life.png'))


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    smp = SAMPLES
    sys.path.insert(0, HERE)
    what = [a for a in sys.argv[2:] if not a.startswith('--')] or ['icon', 'zoo', 'lineup', 'island']
    if 'icon' in what:
        render_icon(out, smp)
    if 'zoo' in what:
        render_zoo(out)
    if 'close' in what:
        render_zoo(out, close=True)
    if 'lineup' in what:
        render_lineup(out, [['Axolotl', 'Peacock', 'Giant Panda', 'Unicorn', 'Lion', 'Snow Leopard', 'Lily-crown Capybara', 'Sea Otter'],
                            ['Red Panda', 'Koala', 'Penguin', 'Fox Kit', 'Quokka', 'Puffin', 'Moon Bunny', 'Fairy Fox']], 'raw_lineup.png', smp)
    if 'island' in what:
        render_island(out, smp)
    if 'life' in what:
        render_life(out, smp)
