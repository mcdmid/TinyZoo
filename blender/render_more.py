"""Render the 21 Dec additions (blender/kit/zoo_more.py) as labelled group shots for review.

    blender -b --python blender/render_more.py -- OUT_DIR [paths|food|decor1..decor4|close0..close5 ...]

item:Swing_seat is one decor piece and closeN one building (kit order) on its own, seen from the front and from behind.

Writes OUT_DIR/more_<shot>.png for each shot named (all of them by default). Uses EEVEE, so a
shot takes seconds.
Moving parts are shown in place; labels are Blender text objects (no PIL needed).
"""
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))

import lib  # noqa: E402
from lib import Vox, hexc  # noqa: E402
from roblox_export import bbox  # noqa: E402
import zoo_more as ZM  # noqa: E402
import blocks as B  # noqa: E402

N = 16


def quick():
    """EEVEE instead of Cycles: plenty for a design check, and much faster."""
    s = bpy.context.scene
    for name in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
        try:
            s.render.engine = name
            return
        except TypeError:
            pass


def label(text, x, y, size=0.3):
    cu = bpy.data.curves.new('L', 'FONT')
    cu.body = text
    cu.size = size
    cu.align_x = 'CENTER'
    cu.extrude = 0.02
    ob = bpy.data.objects.new('L', cu)
    ob.location = (x, y, 0.02)
    m = bpy.data.materials.new('Lm')
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = hexc('#6b4a2e')
    cu.materials.append(m)
    bpy.context.scene.collection.objects.link(ob)


def whole(out):
    vox, m = out if isinstance(out, tuple) else (out, {})
    v = Vox()
    v.d.update(vox.d)
    if 'move' in m:
        v.d.update(m['move'][0].d)
    return v


def row(items, path, res=(2600, 1100), gap=1.2, elev=24, azim=-22):
    lib.reset()
    lib.setup_scene(res=res, samples=40, bg='#fff6e6', floor='#f3e6c8')
    quick()
    x = 0.0
    tallest = 0.0
    for name, v in items:
        lo, hi = bbox(v.d)
        w = (hi[0] - lo[0]) / N
        lib.build(v, name, loc=(x - lo[0] / N, -((lo[1] + hi[1]) / 2) / N, 0))
        label(name, x + w / 2, -1.6)
        tallest = max(tallest, hi[2] / N)
        x += w + gap
    width = x - gap
    lib.camera((width / 2, -0.6, tallest * 0.35), dist=80, elev=elev, azim=azim, ortho=max(width * 1.05, tallest * 2.6))
    lib.render(path)
    print('wrote', path)


def paths_shot(path):
    lib.reset()
    lib.setup_scene(res=(1600, 1200), samples=40, bg='#fff6e6', floor='#f3e6c8')
    quick()
    world = Vox()
    shape = ['......', '.####.', '.####.', '.##...', '.##...', '......']
    for r_, line in enumerate(shape):
        for c, ch in enumerate(line):
            t = ZM.paving(101 + ((r_ * 7 + c) % 3) * 17) if ch == '#' else lib.Vox()
            if ch != '#':
                t = Vox()
                g = B.grass(20 + (r_ * 7 + c) % 3, flowers=1 if (r_ + c) % 5 == 0 else 0)
                for (x, y, z), col in g.d.items():
                    t.d[(x, y, z + 0)] = col
            world.merge(t, c * 16, (len(shape) - 1 - r_) * 16, 0)
    lib.build(world, 'Paving', loc=(0, 0, -0.75))
    label('Paving slabs', 3.0, -1.2, 0.5)
    lib.camera((3.0, 2.6, 0), dist=60, elev=50, azim=-18, ortho=8.5)
    lib.render(path)


def strung_shot(path):
    """Bunting and string lights at 2, 4 and 7 squares, strung as Strung.luau does it (metres of 5 studs)."""
    from mathutils import Matrix, Vector
    lib.reset()
    lib.setup_scene(res=(2000, 900), samples=40, bg='#fff6e6', floor='#f3e6c8')
    quick()
    U = 1.0 / N

    def put(v, name, m):
        lo, hi = bbox(v.d)
        ob = lib.build(v, name)
        ob.matrix_world = m @ Matrix.Translation((-(lo[0] + hi[0]) / 2 * U, -(lo[1] + hi[1]) / 2 * U, -hi[2] * U))
        return (hi[0] - lo[0]) * U

    row_y = 0.0
    for title, (post, pieces, height, sag) in ZM.STRUNG.items():
        x = 0.0
        for squares, tilt in ((2, 0), (4, 0), (7, 0)):
            a, b = Vector((x, row_y, 0)), Vector((x + squares, row_y + tilt, 0))
            for p in (a, b):
                v = post()
                put(v, 'post', Matrix.Translation(p + Vector((0, 0, bbox(v.d)[1][2] * U))))
            along = (b - a).normalized()
            start, length = a + along * U, (b - a).length - 2 * U
            lo, hi = bbox(pieces[0]().d)
            wide = (hi[0] - lo[0]) * U
            droop, n = min(sag * U, length * 0.13), max(1, int(length / wide + 0.5))

            def point(i):
                t = i / n
                return start + along * (length * t) + Vector((0, 0, height * U - droop * math.sin(math.pi * t)))
            for i in range(n):
                p, q = point(i), point(i + 1)
                right = (q - p).normalized()
                back = Vector((0, 0, 1)).cross(right).normalized()
                up = right.cross(back)
                rot = Matrix((right, back, up)).transposed().to_4x4()
                put(pieces[i % len(pieces)](), 'piece', Matrix.Translation((p + q) / 2 + up * U / 2) @ rot @ Matrix.Diagonal(((q - p).length / wide, 1, 1, 1)))
            label('%s, %d squares' % (title, squares), x + squares / 2, row_y - 0.7, 0.26)
            x += squares + 1.2
        row_y -= 3.6
    lib.camera((7.7, -1.6, 0.9), dist=80, elev=24, azim=-14, ortho=17)
    lib.render(path)


def main():
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    out = args[0] if args else os.path.join(HERE, '..', 'art', 'design', 'more')
    shots = args[1:] or ['paths', 'food', 'decor1', 'decor2', 'decor3', 'decor4']
    os.makedirs(out, exist_ok=True)
    names = ['Burger shack', 'Pizza van', 'Popcorn cart', 'Smoothie hut', 'Hot cocoa kiosk', 'Bubble tea stand']
    for shot in shots:
        path = os.path.join(out, 'more_%s.png' % shot)
        if shot == 'paths':
            paths_shot(path)
        elif shot == 'strung':
            strung_shot(path)
        elif shot in ('shed', 'house'):  # existing buildings, before and after their redesign
            import buildings as BL
            old, new = (BL.cleaner_shed, BL.cleaner_shed_v2) if shot == 'shed' else (BL.animal_house, BL.animal_house_v3)
            row([('Now', old()), ('Redesign', new())], path, res=(1800, 1300), gap=0.8)
        elif shot in ('fix1', 'fix2'):
            import buildings as BL
            by = {n: f for n, f, *_ in BL.BUILDINGS}
            its = (('Snack stall', 'SnackStall'), ("Cleaner's shed", 'CleanerShed')) if shot == 'fix1' else (('Ice cream cart', 'IceCream'), ('Lemonade stand', 'Lemonade'))
            row([(t, by['Bld_' + k]()) for t, k in its], path, res=(1800, 1500), gap=0.8)
        elif shot == 'existing':
            import buildings as BL
            by = {n: f for n, f, *_ in BL.BUILDINGS}
            row([(t, by['Bld_' + k]()) for t, k in (('Ticket office', 'TicketOffice'), ('Toilets', 'Toilets'), ('Snack stall', 'SnackStall'),
                                                    ('Ice cream', 'IceCream'), ('Lemonade', 'Lemonade'))], path, res=(2000, 900))
        elif shot == 'food':
            row([(n, b[1]()) for n, b in zip(names, ZM.BUILDINGS)], path, res=(2000, 900))
        elif shot.startswith('item:'):
            title = shot[5:].replace('_', ' ')
            v = whole(next(d[1] for d in ZM.DECOR if d[0] == title)())
            back = Vox()
            back.d.update({(-x, -y, z): c for (x, y, z), c in v.d.items()})
            row([(title, v), ('from behind', back)], os.path.join(out, 'item_%s.png' % shot[5:]), res=(1800, 1500), gap=0.8)
        elif shot.startswith('close'):
            k = int(shot[5:])
            v, back = ZM.BUILDINGS[k][1](), Vox()
            back.d.update({(-x, -y, z): c for (x, y, z), c in v.d.items()})
            row([(names[k], v), ('from behind', back)], path, res=(1800, 1400), gap=0.8)
        else:
            k = (int(shot[5:]) - 1) * 5
            row([(t, whole(fn())) for t, fn, _p, _g in ZM.DECOR[k:k + (6 if k == 15 else 5)]], path, res=(2000, 900))


main()
