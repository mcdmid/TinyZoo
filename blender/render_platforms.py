"""Preview sheet of the 20 themed climb platforms (kit/platforms.py), each with its zone's Legendary on top.

    python blender/render_platforms.py OUT_DIR
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit')); sys.path.insert(0, HERE)
from lib import Vox
import roblox_export as RX, review, kit, zoo200, platforms as PL
out = sys.argv[1]
only = sys.argv[2].split(',') if len(sys.argv) > 2 else None
items = []
for zi, (key, name, fn) in enumerate(PL.PLATFORMS):
    if only and key not in only:
        continue
    v = fn()
    spec = dict(zoo200.ZONES[zi][1][9][2]); spec['aquatic'] = False
    a = kit.make(spec)
    xs = [k[0] for k in a.d]; ys = [k[1] for k in a.d]
    ax = 16 - (max(xs) + min(xs)) // 2; ay = 9 - (max(ys) + min(ys)) // 2
    v.merge(a, ax, ay, 32 if key not in ('FairyGlade',) else 32)
    items.append(('%s' % name, RX.Piece('Plat_%s' % key, v)))
tiles = review.render_tiles(items, os.path.join(out, '_tiles'), samples=int(os.environ.get('SMP', 14)))
review.compose(tiles, [l for l, _ in items], 'Themed climb platforms: one per enclosure', os.path.join(out, 'platforms.png'), cols=5,
               subtitle='2x2 blocks, deck at 2 blocks high so an animal can sit on top, under the 3-block build limit')
