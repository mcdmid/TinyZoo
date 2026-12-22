"""Game icon ideas (Cam, 22 Dec: the square icon isn't eye-catching next to other games).
Renders big close-up cut-outs of real game animals on a transparent background;
tools/icon_ideas.py adds the bold background, title and framing.

    python blender/render_icon_ideas.py OUT_DIR [--fast]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
import lib  # noqa: E402
from lib import Vox  # noqa: E402
import kit  # noqa: E402
import pens20 as PZ  # noqa: E402
import render_store_art as R  # noqa: E402

FAST = '--fast' in sys.argv
OUT = sys.argv[1]


def animal(name, turn=0):
    v = kit.make(R.spec_of(name))
    if turn:
        v = lib.rot(v, turn, size=max(16, max(k[0] for k in v.d) + 1))
    xs = [k[0] for k in v.d]
    ys = [k[1] for k in v.d]
    zs = [k[2] for k in v.d]
    out = Vox()
    out.d = {(x - min(xs), y - min(ys), z - min(zs)): c for (x, y, z), c in v.d.items()}
    return out, max(xs) - min(xs) + 1, max(ys) - min(ys) + 1, max(zs) - min(zs) + 1


def scene(items, name, target, dist, elev, azim, lens=50, fence=False):
    lib.reset()
    lib.setup_scene(res=(1200, 1200) if FAST else (2000, 2000), samples=16 if FAST else 64)
    s = bpy.context.scene
    s.render.film_transparent = True
    for ob in list(bpy.data.objects):
        if ob.type == 'MESH':  # the floor plane: the icon gets its own background
            bpy.data.objects.remove(ob)
    w = Vox()
    for nm, x, y, z, turn in items:
        v, *_ = animal(nm, turn)
        w.merge(v, x, y, z)
    if fence:
        # a white picket fence run in front, like the Garden enclosure
        for x in range(-26, 74):
            for z in range(0, 14):
                if x % 4 in (0, 1) or z in (4, 9):
                    w.d[(x, -10, z)] = lib.hexc('#fbfbf4')
            if x % 4 in (0, 1):
                w.d[(x, -10, 14)] = lib.hexc('#ff9ec4')
    lib.build(w, 'Icon')
    lib.camera(target, dist=dist, elev=elev, azim=azim, lens=lens)
    lib.render(os.path.join(OUT, name))


os.makedirs(OUT, exist_ok=True)
V = lib.V
# A: one hero animal, face filling the icon
scene([('Giant Panda', 0, 0, 0, 0)], 'cut_hero.png', (0.55, 0.5, 0.62), 5.2, 8, -24, lens=60)
# B: a squad of favourites stacked in a little pyramid, the panda in front
scene([('Red Panda', -12, 22, 12, 0), ('Lion', 14, 22, 12, 0), ('Giant Panda', 2, 0, 0, 0),
       ('Puffbun', -20, -6, 0, 0), ('Penguin', 24, -6, 0, 0)],
      'cut_squad.png', (0.55, 0.3, 0.55), 8.5, 10, -18, lens=55)
# C: a Legendary reveal: the unicorn on a golden glow (the gacha chase is the game's hook)
scene([('Unicorn', 0, 0, 0, 0)], 'cut_legend.png', (0.55, 0.5, 0.9), 6.5, 10, -24, lens=60)
