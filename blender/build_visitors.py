"""Build the 11 visitor designs from design pass 3 (blender/kit/visitors.py) as one mesh each.

Run from the repo root (needs `pip install bpy pillow`, Python 3.11):
    python blender/build_visitors.py

Outputs art/export/visitors/Visitors_All.fbx, Visitors_setup.lua and Visitors_palette.png.
In Studio: Import 3D the FBX, select it, paste Visitors_setup.lua into the Command Bar.
The pieces land in ReplicatedStorage > Assets > Visitors (Visitor_01 ... Visitor_11) and the
game picks one at random for each new visitor. The zookeeper design is left out: Nikki is
built in code (ZookeeperService).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, 'kit'))

import bpy  # noqa: E402,F401
import lib  # noqa: E402
import roblox_export as RX  # noqa: E402
import visitors as VS  # noqa: E402

OUT = os.path.join(ROOT, 'art', 'export', 'visitors')


def main():
    os.makedirs(OUT, exist_ok=True)
    lib.reset()
    pieces = []
    names = []
    for i, (title, kw) in enumerate(VS.VISITORS):
        if kw.get('topstyle') == 'staff':
            continue
        name = 'Visitor_%02d' % (len(pieces) + 1)
        pieces.append(RX.Piece(name, VS.visitor(**kw), collide='none', folder='Visitors'))
        names.append((name, title))
    palette = RX.Palette()
    for p in pieces:
        for c in p.d.values():
            palette.get(c)
    pal_path = os.path.join(OUT, 'Visitors_palette.png')
    palette.save(pal_path)
    mat = RX.make_material('TinyZooVisitors', pal_path)
    objects = []
    for i, p in enumerate(pieces):
        ob, tris = RX.build_object(p, palette, mat, location=((i % 6) * 12.0, (i // 6) * 12.0, 0))
        objects.append(ob)
        print(p.name, tris, 'tris', p.size_studs())
    RX.export_fbx(objects, os.path.join(OUT, 'Visitors_All.fbx'))
    RX.write_setup_lua('Visitors', pieces, os.path.join(OUT, 'Visitors_setup.lua'))
    with open(os.path.join(OUT, 'visitors.md'), 'w') as f:
        f.write('| Piece | Design |\n| --- | --- |\n')
        for n, t in names:
            f.write('| %s | %s |\n' % (n, t))


if __name__ == '__main__':
    main()
