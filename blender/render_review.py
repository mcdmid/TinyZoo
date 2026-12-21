"""Quality-review contact sheets of every enclosure and zoo decor model (Cam, 18 Dec).

Run from the repo root (needs `pip install bpy pillow`):
    python blender/render_review.py [outdir]          # default art/design/review

Sheets:
    review_01_enclosures.png        all 20 enclosures (floor + fence, as bought)
    review_02_pen_decor_<a-d>.png   everything players can put inside an enclosure, per zone
    review_03_zoo_decor.png         the zoo decor in the Build menu (trees, benches, Decor set)
    review_04_robux_packs.png       Sweet Treats and Spring Blossom pack pieces
Each tile is the exported mesh (same greedy mesh and palette as Studio).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, 'kit'))
sys.path.insert(0, HERE)

from lib import Vox  # noqa: E402
import roblox_export as RX  # noqa: E402
import review  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('-') else os.path.join(ROOT, 'art', 'design', 'review')
ONLY = os.environ.get('REVIEW_ONLY', '')
PRETTY = {'BambooForest': 'Bamboo', 'CoralReef': 'Coral Reef', 'NightHouse': 'Night House', 'DinoValley': 'Dino Valley',
          'IceAge': 'Ice Age', 'FairyGlade': 'Fairy Glade', 'SkyIslands': 'Sky Islands'}
PEN_SKIP = {'Floor', 'Floor2', 'Water', 'Fence', 'FenceCorner', 'Gate'}


def split_words(s):
    out = ''
    for ch in s:
        if ch.isupper() and out and not out.endswith(' '):
            out += ' '
        out += ch
    return out


def want(tag):
    return not ONLY or tag in ONLY.split(',')


def sheet(tag, items, title, cols, subtitle=None, **kw):
    folder = os.path.join(OUT, '_tiles_' + tag)
    tiles = review.render_tiles(items, folder, **kw)
    path = os.path.join(OUT, 'review_%s.png' % tag)
    review.compose(tiles, [l for l, _ in items], title, path, cols=cols, subtitle=subtitle)
    print('wrote', path)


def enclosures():
    import build_enclosures as BE
    import build_penkit as K
    items = []
    for zi, z in enumerate(K.ZONES):
        v = Vox()
        if z['key'] in BE.POOL_ZONES:
            for cx, cz, t in BE.floor_tiles(z, zi):
                v.d.update(t.d)
        else:
            v.d.update(BE.floor(z, zi).d)
        v.d.update(BE.fence(z).d)
        items.append(('%s' % BE.NAMES[zi], RX.Piece('Enc_%d' % zi, v)))
    return items


def pen_decor():
    import build_penkit as K
    groups = {}
    for p in K.kit():
        if p.zone == 'Premium' or p.short in PEN_SKIP or p.join_to:
            continue
        groups.setdefault(p.zone, []).append(('%s %s' % (PRETTY.get(p.zone, p.zone), split_words(p.short).lower()), p))
    return [g for g in groups.values()]


def zoo_decor():
    import build_tinyzoo as T
    import build_decor as BD
    import decor_ideas as D
    import decor_packs as DP
    names = {'Tree_Round_1': 'Round tree', 'Tree_Round_2': 'Little tree', 'Planter': 'Flower bed', 'Bench': 'Bench',
             'Lamp': 'Lamp post', 'Fountain': 'Fountain'}
    by = {p.name: p for p in T.kit()}
    base = [(names[k], by[k]) for k in names]
    if 'FountainWater' in by:
        f = Vox()
        f.d.update(by['Fountain'].d)
        f.d.update(by['FountainWater'].d)
        base[-1] = ('Fountain', RX.Piece('FountainAll', f))
    base[2] = ('Flower bed', RX.Piece('Dec_FlowerBed', D.flower_bed_half()))  # the game shows this mesh
    base[4] = ('Lamp post', RX.Piece('Dec_LampPost', D.lamp_post()))
    base[0] = ('Round tree', RX.Piece('Dec_RoundTree', D.round_tree_v2()))
    base[1] = ('Little tree', RX.Piece('Dec_LittleTree', D.little_tree_v2()))
    base[3] = ('Bench', RX.Piece('Dec_Bench', D.park_bench_v2()))
    base[5] = ('Fountain', RX.Piece('Dec_Fountain', D.fountain_v2()))
    for title, fn, _price, _group in D.IDEAS:
        base.append((title, RX.Piece(BD.piece_id(title), BD.v2(D, fn)())))
    packs = []
    for name, _b, _p, _rgb, its in DP.PACKS:
        if name in BD.PACKS:
            for title, fn in its:
                packs.append(('%s' % title, RX.Piece(BD.piece_id(title), BD.v2(DP, fn)())))
    return base, packs


def main():
    os.makedirs(OUT, exist_ok=True)
    if want('01_enclosures'):
        sheet('01_enclosures', enclosures(), 'Enclosures: all 20 zones (floor and fence as bought)', 5, tile=440, elev=38)
    if any(want('02_pen_decor_' + c) for c in 'abcd'):
        groups = pen_decor()
        for gi, c in enumerate('abcd'):
            tag = '02_pen_decor_' + c
            if want(tag):
                items = [it for g in groups[gi * 5:(gi + 1) * 5] for it in g]
                first, last = groups[gi * 5][0][1].zone, groups[min(len(groups), gi * 5 + 5) - 1][0][1].zone
                sheet(tag, items, 'Enclosure decor, zones %d-%d (%s to %s)' % (gi * 5 + 1, gi * 5 + 5, PRETTY.get(first, first), PRETTY.get(last, last)), 8,
                      subtitle='Climb blocks, half blocks, sleeping dens, props and little decor players place inside a pen')
    if want('03_zoo_decor') or want('04_robux_packs'):
        base, packs = zoo_decor()
        if want('03_zoo_decor'):
            sheet('03_zoo_decor', base, 'Zoo decor in the Build menu', 7)
        if want('04_robux_packs'):
            sheet('04_robux_packs', packs, 'Robux decor packs: Sweet Treats and Spring Blossom', 6)


if __name__ == '__main__':
    main()
