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
import visitors as VI  # noqa: E402

FAST = '--fast' in sys.argv
MID = '--mid' in sys.argv  # 1600px: enough for the animals in the wide store thumbnails
OUT = sys.argv[1]
ONLY = [a for a in sys.argv[2:] if not a.startswith('--')]


def animal(name, turn=0):
    if name.startswith('visitor:'):
        v = VI.visitor(**VI.VISITORS[int(name.split(':')[1])][1])
    else:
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
    lib.setup_scene(res=(900, 900) if FAST else (1600, 1600) if MID else (3000, 3000),
                    samples=12 if FAST else 96 if MID else 128)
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
# One big hero animal per icon (Cam, 22 Dec: five icons like the panda and the unicorn, to A/B test).
# (file, animal, turn, camera elevation, camera azimuth)
HEROES = [
    ('cut_panda.png', 'Giant Panda', 0, 8, -24),
    ('cut_unicorn.png', 'Unicorn', 0, 10, -24),
    ('cut_redpanda.png', 'Red Panda', 0, 8, -24),
    ('cut_lion.png', 'Lion', 0, 8, -24),
    ('cut_koala.png', 'Koala', 0, 8, -24),
]
for fname, nm, turn, elev, azim in HEROES:
    if ONLY and fname not in ONLY and nm not in ONLY:
        continue
    scene([(nm, 0, 0, 0, turn)], fname, (0.55, 0.5, 0.62), 6.0, elev, azim, lens=60)

# Extra cut-outs for the bold wide store thumbnails (Cam, 22 Dec: icon and thumbnails sorted).
# Framed automatically from each model's size.
EXTRA = [
    ('cut_giraffe.png', 'Giraffe Calf'), ('cut_penguin.png', 'Penguin'), ('cut_tiger.png', 'Tiger Cub'),
    ('cut_elephant.png', 'Elephant Calf'), ('cut_fox.png', 'Fox Kit'), ('cut_bunny.png', 'Moon Bunny'),
    ('cut_vis_balloon.png', 'visitor:1'), ('cut_vis_icecream.png', 'visitor:2'), ('cut_vis_camera.png', 'visitor:3'),
    ('cut_vis_ears.png', 'visitor:8'),
]
for fname, nm in EXTRA:
    if not ONLY or fname not in ONLY and nm not in ONLY:
        continue
    _, w, d, h = animal(nm)
    big = max(w, d, h) / 16
    scene([(nm, 0, 0, 0, 0)], fname, (w / 32, d / 32, h / 32), 2.6 * big + 0.6, 8, -24, lens=60)
