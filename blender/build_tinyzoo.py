"""Build Tiny Zoo's modular models and starter map layout.

Run from the repo root (needs `pip install bpy pillow`):
    python blender/build_tinyzoo.py            # export FBX sets + setup scripts + layout
    python blender/build_tinyzoo.py --preview  # also render a preview of the assembled map

Outputs:
    art/export/<Set>_All.fbx, art/export/<Set>_setup.lua, art/export/palette.png
    src/shared/MapLayout.luau  (where every piece goes on the starter map)
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, 'kit'))

import bpy  # noqa: E402
import lib  # noqa: E402
from lib import Vox, hexc  # noqa: E402
import blocks as B  # noqa: E402
import env as E  # noqa: E402
import pens as P  # noqa: E402
import animals as A  # noqa: E402
import roblox_export as RX  # noqa: E402

N = 16
TOP = 16
OUT = os.path.join(ROOT, 'art', 'export')

# --------------------------------------------------------------------------------------------
# Tileable ground (top slab only: tiles sit edge to edge, so their sides are never seen)
# --------------------------------------------------------------------------------------------

def slab(fn):
    Vox.zmin = 12
    try:
        return fn()
    finally:
        Vox.zmin = -999


def warm_cobble_tile(seed):
    """Warm cobble that repeats cleanly every 16 voxels: rows of 4, stones of 8, half-offset rows."""
    r = random.Random(seed)
    tones = [E.E['wc1'], E.E['wc2'], E.E['wc3'], E.E['wc4'], E.E['wc5'], E.E['wc2'], E.E['wc3']]
    stone_col = {}

    def stone(x, y):
        row = y // 4
        u = x + (4 if row % 2 else 0)
        if y % 4 == 0 or u % 8 == 0:
            return None
        key = ((u // 8) % 2, row)
        if key not in stone_col:
            stone_col[key] = r.choice(tones)
        return stone_col[key]

    v = Vox()
    for x in range(N):
        for y in range(N):
            c = stone(x, y)
            for z in range(12, N - 1):
                v.d[(x, y, z)] = E.E['wc_grout']
            if c:
                v.d[(x, y, N - 1)] = c
    return v


def lawn_tile(seed):
    v = Vox()
    for x in range(N):
        for y in range(N):
            for z in range(12, N):
                v.d[(x, y, z)] = E.E['lawn'] if (x // 4) % 2 == 0 else E.E['lawn_s']
    return v


def tarmac_tile(seed):
    return E.tarmac(seed * 7, seed * 13, seed=seed)


# --------------------------------------------------------------------------------------------
# Catalogue
# --------------------------------------------------------------------------------------------

def vox_of(draw, *args, **kw):
    v = Vox()
    draw(v, *args, **kw)
    return v


def split(v, keep):
    out = Vox()
    out.d = {p: c for p, c in v.d.items() if keep(c)}
    return out


def kit():
    pieces = []

    def add(name, vox, folder, **kw):
        pieces.append(RX.Piece(name, vox, folder=folder, **kw))

    W = 'WorldKit'
    # ground tiles (slabs) and full edge blocks
    for i in range(3):
        add('Tile_Grass_%d' % (i + 1), slab(lambda: B.grass(20 + i, flowers=1 if i == 2 else 0)), W, collide='none', slab=True)
        add('Tile_Cobble_%d' % (i + 1), slab(lambda: warm_cobble_tile(30 + i)), W, collide='none', slab=True)
    for i in range(2):
        add('Tile_Tarmac_%d' % (i + 1), slab(lambda: tarmac_tile(40 + i)), W, collide='none', slab=True)
    add('Tile_Pavement', slab(lambda: E.pavement()), W, collide='none', slab=True)
    add('Tile_Lawn', lawn_tile(0), W, collide='none', slab=True)
    add('Block_Grass', B.grass(50), W, collide='none')
    add('Block_Tarmac', E.tarmac(seed=51), W, collide='none')
    add('Block_Pavement', E.pavement(seed=52), W, collide='none')
    # painted lines + kerb
    line = Vox(); line.box(0, 0, N - 1, 2, 30, N, E.E['line'])
    add('Decal_BayLine', line, W, collide='none', top_only=True)
    dash = Vox(); dash.box(0, 0, N - 1, 6, 2, N, E.E['line'])
    add('Decal_LaneDash', dash, W, collide='none', top_only=True)
    pad = Vox(); E.spawn_pad(pad, 0, 0)
    add('Decal_SpawnPad', pad, W, collide='none', top_only=True)
    kerb = Vox(); kerb.box(0, 0, TOP, N, 1, TOP + 1, E.E['kerb'])
    add('Kerb', kerb, W, collide='none')
    # entrance
    for i in range(2):
        add('TallHedge_%d' % (i + 1), E.tall_hedge(seed=3 * i + 1), W)
    add('EntranceArch', vox_of(E.entrance_arch, 0, 6 * N, 0), W, collide='precise')
    add('TicketBooth', vox_of(E.ticket_booth, 0, 0), W)
    add('Turnstile', vox_of(E.turnstile, 0, 0), W, collide='none')
    add('Railing_3', vox_of(E.railing, 0, 3 * N, 0), W)
    # props
    add('Lamp', vox_of(E.lamp, 0, 0), W)
    add('Bench', vox_of(E.bench, 0, 0), W)
    add('Planter', E.flower_bed(seed=3), W)
    add('MapBoard', vox_of(E.map_board, 0, 0), W)
    add('PlotMarker_Plus', vox_of(E.plot_marker, 0, 0, 5 * N, star=False), W, collide='none')
    add('PlotMarker_Star', vox_of(E.plot_marker, 0, 0, 5 * N, star=True), W, collide='none')
    fountain = Vox(); E.fountain(fountain, 0, 0)
    water = {B.C['water'], B.C['water_l']}
    add('Fountain', split(fountain, lambda c: c not in water), W)
    add('FountainWater', split(fountain, lambda c: c in water), W, collide='none', transparency=0.25)
    for i, (h, r) in enumerate(((18, 10), (16, 9))):
        add('Tree_Round_%d' % (i + 1), vox_of(P.tree, 0, 0, seed=7 + i, apples=False, height=h, rad=r), W, collide='none')
    car_cols = [('Mint', '#7fd6b9', '#63c09f'), ('Coral', '#ff8f80', '#e8756a'), ('Sunny', '#ffd166', '#f0b93a'),
                ('Sky', '#8fb8ff', '#739ee8'), ('Lilac', '#c9a2f0', '#b088dc')]
    for name, a, b in car_cols:
        add('Car_' + name, E.car(hexc(a), hexc(b)), W)

    PN = 'Pens'
    add('GardenFence', vox_of(P.picket_fence, 0, 0, 5 * N), PN, collide='none')
    add('Hutch', vox_of(P.hutch, 0, 0), PN)
    for i in range(2):
        g = B.grass(60 + i, flowers=1)
        lib.soften(g, 0, 0, 0)
        add('GrassStep_%d' % (i + 1), g, PN)
    add('Carrot', vox_of(P.carrot, 0, 0), PN, collide='none')

    CR = 'Creatures'
    add('Puffbun', A.puffbun(), CR, collide='none')
    add('Bristle', A.bristle(), CR, collide='none')
    add('Pottle', A.pottle(), CR, collide='none')

    CH = 'Characters'
    add('Visitor', A.visitor(), CH, collide='none')
    return pieces


# --------------------------------------------------------------------------------------------
# Starter map layout (mirrors the approved design pass 2 map)
# --------------------------------------------------------------------------------------------

OFF = {0: (0, 0), 1: (1, 0), 2: (1, 1), 3: (0, 1)}


class Layout:
    def __init__(self, pieces):
        self.by_name = {p.name: p for p in pieces}
        self.items = []

    def put(self, name, x, y, z=0, k=0, square=None, lift=0.0):
        """Place a piece with its local voxel origin at (x, y, z), turned k * 90 degrees.
        square: rotate within a square of this many voxels (like lib.rot) instead of about the origin."""
        p = self.by_name[name]
        k %= 4
        if square:
            ox, oy = OFF[k]
            x += ox * square; y += oy * square
        cx, cy, cz = p.centre
        for _ in range(k):
            cx, cy = -cy, cx
        self.items.append((name, x + cx, y + cy, z + cz, k, lift))


def starter_map(L):
    MAP_W, MAP_D = 16, 26
    CAR_ROWS = range(0, 6)
    PAVE_ROW, HEDGE_ROW = 6, 7
    COURT_ROWS = range(8, 13)
    GAP = range(6, 10)
    PLOTS = [(1, 13), (10, 13), (1, 20), (10, 20)]
    GARDEN = PLOTS[0]

    def kind_at(bx, by):
        if by in CAR_ROWS:
            return 'Tarmac'
        if by == PAVE_ROW:
            return 'Pavement'
        if by == HEDGE_ROW:
            return 'Cobble' if bx in GAP else 'Grass'
        if by in COURT_ROWS:
            return 'Cobble' if 3 <= bx <= 12 else 'Grass'
        for (px, py) in PLOTS:
            if px <= bx < px + 5 and py <= by < py + 5:
                return 'Grass' if (px, py) == GARDEN else 'Lawn'
        if 6 <= bx <= 9 and by < MAP_D - 1:
            return 'Cobble'
        if by in (18, 19) and 1 <= bx <= 14:
            return 'Cobble'
        return 'Grass'

    rng = random.Random(7)
    for bx in range(MAP_W):
        for by in range(MAP_D):
            kind = kind_at(bx, by)
            edge = bx in (0, MAP_W - 1) or by in (0, MAP_D - 1)
            if edge:
                L.put('Block_' + ('Grass' if kind in ('Lawn', 'Cobble') else kind), bx * N, by * N)
                continue
            if kind == 'Grass':
                name, k = 'Tile_Grass_%d' % rng.choice((1, 1, 2, 2, 3)), rng.randrange(4)
            elif kind == 'Cobble':
                name, k = 'Tile_Cobble_%d' % rng.randint(1, 3), 0
            elif kind == 'Tarmac':
                name, k = 'Tile_Tarmac_%d' % rng.randint(1, 2), rng.randrange(4)
            elif kind == 'Pavement':
                name, k = 'Tile_Pavement', 0
            else:
                name, k = 'Tile_Lawn', 0
            L.put(name, bx * N, by * N, 0, k, square=N)

    # car park: bay lines, lane dashes, spawn pad, cars
    bay = 24
    for x in range(4, MAP_W * N - 4, bay):
        L.put('Decal_BayLine', x, 1, lift=0.02)
        L.put('Decal_BayLine', x, 4 * N, lift=0.02)
    for x in range(8, MAP_W * N - 14, 12):
        L.put('Decal_LaneDash', x, 3 * N - 1, lift=0.02)
    L.put('Decal_SpawnPad', 8 * N, int(2.6 * N), lift=0.03)
    cars = ['Car_Mint', 'Car_Coral', 'Car_Sunny', 'Car_Sky', 'Car_Lilac']
    for i, b in enumerate([0, 1, 3, 5, 8]):
        L.put(cars[i % 5], 4 + b * bay + 5, 1, TOP)
    for i, b in enumerate([1, 2, 6, 7]):
        L.put(cars[(i + 2) % 5], 4 + b * bay + 5 - 16, 4 * N - 1, TOP, 2, square=32)
    # pavement
    for bx in range(MAP_W):
        L.put('Kerb', bx * N, PAVE_ROW * N)
    for bx in (1, 5, 10, 14):
        L.put('Lamp', bx * N + 7, PAVE_ROW * N + 8)
    # hedge wall + arch
    for bx in range(MAP_W):
        if bx in GAP or bx in (GAP[0] - 1, GAP[-1] + 1):
            continue
        L.put('TallHedge_%d' % (bx % 2 + 1), bx * N, HEDGE_ROW * N, TOP)
    L.put('EntranceArch', (GAP[0] - 1) * N, HEDGE_ROW * N, TOP)
    # courtyard
    ry = 10 * N + 4
    L.put('TicketBooth', 7 * N, 10 * N - 2)
    L.put('Turnstile', 6 * N, ry)
    L.put('Turnstile', 9 * N, ry)
    L.put('Railing_3', 3 * N, ry)
    L.put('Railing_3', 10 * N, ry)
    for (bx, by) in ((3, 8), (12, 8), (3, 12), (12, 12)):
        L.put('Planter', bx * N, by * N, 8)
    L.put('Bench', 4 * N + 4, 8 * N + 2)
    L.put('Bench', 10 * N + 6, 8 * N + 2)
    L.put('MapBoard', 5 * N - 4, 9 * N - 2)
    for i, (bx, by) in enumerate(((1, 9), (14, 10), (1, 12), (14, 8))):
        L.put('Tree_Round_1', bx * N + 8, by * N + 8, 0, i)
    # plots, fountain, path lamps, benches, trees
    for (px, py) in PLOTS[1:]:
        L.put('PlotMarker_Plus', px * N, py * N)
    L.put('Fountain', 8 * N, 19 * N)
    L.put('FountainWater', 8 * N, 19 * N)
    for (bx, by) in ((6, 15), (9, 15), (6, 22), (9, 22)):
        L.put('Lamp', bx * N + (2 if bx == 6 else 12), by * N + 6)
    L.put('Bench', 6 * N + 2, 13 * N + 2 + 22, 0, 3)
    for i, (bx, by) in enumerate(((0, 15), (15, 17), (0, 23), (15, 24), (5, 25), (11, 25))):
        L.put('Tree_Round_2', bx * N + 8, by * N + 8, 0, i)

    # the Garden pen on plot 1
    x, y = GARDEN[0] * N, GARDEN[1] * N
    L.put('GardenFence', x, y)
    L.put('Hutch', x + 48, y + 52)
    for i, (dx, dy) in enumerate(((5, 56), (21, 56), (5, 40))):
        L.put('GrassStep_%d' % (i % 2 + 1), x + dx, y + dy, TOP)
    L.put('GrassStep_2', x + 5, y + 56, TOP + N)
    for cx, cy in ((x + 34, y + 40), (x + 40, y + 46), (x + 30, y + 50)):
        L.put('Carrot', cx, cy)
    # (animals are placed and moved by the game's AnimalService, not baked into the map)

    # visitor route (voxel x, y): car park -> arch -> ticket window -> left turnstile -> path
    # past the Garden pen -> round the fountain -> right turnstile -> back out to the car park
    visitor_in = [(118, 41), (118, 92), (118, 122), (128, 146)]          # last point: ticket window
    visitor_tour = [(104, 150), (104, 186), (110, 214), (110, 228)]       # last point: first pen view
    visitor_out = [(110, 268), (106, 300), (112, 332), (144, 332), (152, 300), (148, 214), (152, 186),
                   (152, 150), (140, 122), (140, 92), (140, 41)]
    view_spots = [((110, 228), (90, 228)), ((110, 268), (90, 262))]      # (stand at, look at)
    return {
        'size': (MAP_W * N, MAP_D * N),
        'spawn': (8 * N, int(2.6 * N), TOP),
        'garden': (x, y, 5 * N),
        'visitor_in': visitor_in, 'visitor_tour': visitor_tour, 'visitor_out': visitor_out,
        'view_spots': view_spots,
        # every 5x5 plot and the side its visitors' path is on ('E' = +X, 'W' = -X); plot 1 is the Garden
        'plots': [(px * N, py * N, 5 * N, 'E' if px < MAP_W // 2 else 'W') for (px, py) in PLOTS],
    }


# --------------------------------------------------------------------------------------------
# Output
# --------------------------------------------------------------------------------------------

def to_roblox(x, y, z):
    V = RX.VOXEL_STUDS
    return (x * V, z * V, -y * V)


def fmt(v):
    s = ('%.3f' % v).rstrip('0').rstrip('.')
    return '0' if s in ('-0', '') else s


def write_layout(L, info, path):
    w, d = info['size']
    cx, cy = w / 2, d / 2
    lines = [
        '--!strict',
        '-- GENERATED by blender/build_tinyzoo.py. Do not edit by hand; change the build script and re-run it.',
        '-- Every piece of the starter map. Positions are in studs, relative to the map centre at ground level.',
        '',
        'export type Item = { Name: string, Position: Vector3, Turn: number }',
        '',
        'local MapLayout = {}',
        '',
        'MapLayout.GroundHeight = %s' % fmt(TOP * RX.VOXEL_STUDS),
        'MapLayout.Size = Vector3.new(%s, 0, %s)' % (fmt(w * RX.VOXEL_STUDS), fmt(d * RX.VOXEL_STUDS)),
    ]
    sx, sy, sz = info['spawn']
    lines.append('MapLayout.Spawn = Vector3.new(%s, %s, %s)' % tuple(fmt(a) for a in to_roblox(sx - cx, sy - cy, sz)))
    gx, gy, gs = info['garden']
    lines.append('MapLayout.GardenPen = { Min = Vector3.new(%s, 0, %s), Max = Vector3.new(%s, 0, %s) }' % (
        fmt((gx - cx) * RX.VOXEL_STUDS), fmt(-(gy + gs - cy) * RX.VOXEL_STUDS),
        fmt((gx + gs - cx) * RX.VOXEL_STUDS), fmt(-(gy - cy) * RX.VOXEL_STUDS)))
    lines.append('-- Every 5x5 plot (plot 1 = Garden). PathSide is the side the visitors\' path runs along:')
    lines.append('-- "E" = +X, "W" = -X. Pen designs are built with the path on the east (+X) side.')
    lines.append('MapLayout.Plots = {')
    for (px, py, ps, side) in info['plots']:
        lines.append('\t{ Min = Vector3.new(%s, 0, %s), Max = Vector3.new(%s, 0, %s), PathSide = "%s" },' % (
            fmt((px - cx) * RX.VOXEL_STUDS), fmt(-(py + ps - cy) * RX.VOXEL_STUDS),
            fmt((px + ps - cx) * RX.VOXEL_STUDS), fmt(-(py - cy) * RX.VOXEL_STUDS), side))
    lines.append('}')
    def pts(name, seq):
        lines.append('MapLayout.%s = {' % name)
        for (px, py) in seq:
            X, Y, Z = to_roblox(px - cx, py - cy, TOP)
            lines.append('\tVector3.new(%s, %s, %s),' % (fmt(X), fmt(Y), fmt(Z)))
        lines.append('}')
    lines.append('')
    lines.append('-- Visitor route at ground level: walk In, pay at the ticket window (last In point), walk Tour,')
    lines.append('-- look into the pen at each ViewSpot, then walk Out and leave.')
    pts('VisitorIn', info['visitor_in'])
    pts('VisitorTour', info['visitor_tour'])
    pts('VisitorOut', info['visitor_out'])
    lines.append('MapLayout.ViewSpots = {')
    for (sx_, sy_), (lx, ly) in info['view_spots']:
        A = to_roblox(sx_ - cx, sy_ - cy, TOP); B_ = to_roblox(lx - cx, ly - cy, TOP)
        lines.append('\t{ Stand = Vector3.new(%s, %s, %s), LookAt = Vector3.new(%s, %s, %s) },' % tuple(fmt(a) for a in A + B_))
    lines.append('}')
    lines += ['', 'MapLayout.Items = {']
    for name, x, y, z, k, lift in L.items:
        X, Y, Z = to_roblox(x - cx, y - cy, z)
        lines.append('\t{ Name = "%s", Position = Vector3.new(%s, %s, %s), Turn = %d },' % (
            name, fmt(X), fmt(Y + lift), fmt(Z), k))
    lines += ['} :: { Item }', '', 'return MapLayout', '']
    with open(path, 'w') as f:
        f.write('\n'.join(lines))


def main():
    preview = '--preview' in sys.argv
    os.makedirs(OUT, exist_ok=True)
    lib.reset()
    pieces = kit()
    palette = RX.Palette()
    for p in pieces:
        for c in p.d.values():
            palette.get(c)
    pal_path = os.path.join(OUT, 'palette.png')
    palette.save(pal_path)
    mat = RX.make_material('TinyZooPalette', pal_path)
    print('palette colours:', len(palette.colours))

    objects = {}
    sets = {}
    report = []
    for i, p in enumerate(pieces):
        col = sets.setdefault(p.folder, [])
        ob, tris = RX.build_object(p, palette, mat, location=((len(col) % 8) * 12.0, (len(col) // 8) * 12.0, 0))
        objects[p.name] = ob
        col.append(p)
        report.append((p.folder, p.name, tris, p.size_studs()))
        assert tris <= 20000, '%s has %d triangles (Roblox limit 20,000)' % (p.name, tris)
    for set_name, ps in sets.items():
        RX.export_fbx([objects[p.name] for p in ps], os.path.join(OUT, '%s_All.fbx' % set_name))
        RX.write_setup_lua(set_name, ps, os.path.join(OUT, '%s_setup.lua' % set_name))

    L = Layout(pieces)
    info = starter_map(L)
    write_layout(L, info, os.path.join(ROOT, 'src', 'shared', 'MapLayout.luau'))

    with open(os.path.join(OUT, 'pieces.md'), 'w') as f:
        f.write('| Set | Piece | Triangles | Size (studs) |\n| --- | --- | --- | --- |\n')
        for s, n, t, size in report:
            f.write('| %s | %s | %d | %s |\n' % (s, n, t, ' x '.join(fmt(a) for a in size)))
    total = sum(r[2] for r in report)
    placed = {}
    for it in L.items:
        placed[it[0]] = placed.get(it[0], 0) + 1
    scene_tris = sum(next(r[2] for r in report if r[1] == n) * c for n, c in placed.items())
    print('pieces:', len(pieces), 'kit triangles:', total, 'placed:', len(L.items), 'map triangles:', scene_tris)

    if preview:
        render_preview(L, info, objects)


def render_preview(L, info, objects):
    s = bpy.context.scene
    for ob in objects.values():
        ob.hide_render = True
    V = RX.VOXEL_STUDS
    for name, x, y, z, k, lift in L.items:
        src = objects[name]
        ob = bpy.data.objects.new(name + '_i', src.data)
        ob.location = (x * V, y * V, z * V + lift)
        ob.rotation_euler = (0, 0, k * math.pi / 2)
        s.collection.objects.link(ob)
    s.render.engine = 'CYCLES'
    s.cycles.samples = 24
    s.cycles.use_denoising = True
    s.render.resolution_x, s.render.resolution_y = 1600, 1100
    s.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('W'); s.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = hexc('#cfe6f5')
    sd = bpy.data.lights.new('Sun', 'SUN'); sd.energy = 3.2; sd.angle = math.radians(12)
    so = bpy.data.objects.new('Sun', sd); so.rotation_euler = [math.radians(a) for a in (50, 0, 32)]
    s.collection.objects.link(so)
    wd, dd = info['size']
    targets = {
        'map': ((wd / 2 * V, dd / 2 * V * 0.9, 2), 150, 38, -36),
        'entrance': ((8 * N * V, 9.2 * N * V, 4), 62, 45, -26),
        'garden': ((3.5 * N * V, 15.5 * N * V, 3), 44, 45, -30),
    }
    for key, (t, ortho, elev, azim) in targets.items():
        lib.camera(t, dist=400, elev=elev, azim=azim, ortho=ortho)
        s.render.filepath = os.path.join(OUT, 'preview_%s.png' % key)
        bpy.ops.render.render(write_still=True)


if __name__ == '__main__':
    main()
