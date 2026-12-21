"""Build the zoo decoration set (Cam picked all 28 ideas, 16 Dec).

Run from the repo root (needs `pip install bpy pillow`):
    python blender/build_decor.py

Outputs:
    art/export/decor/Decor_All.fbx        every piece, one mesh each (Dec_<Name>)
    art/export/decor/Decor_setup.lua      Command Bar script -> ReplicatedStorage.Assets.Decor
    src/server/StudioTools/DecorSetup.luau  the same as a one-line Studio helper
    src/shared/DecorSet.luau              the Build menu entries (generated: name, price, size)

Designs live in blender/kit/decor_ideas.py (IDEAS). The game skips a piece that isn't
imported yet (it just doesn't show), so pulling the code before importing is safe.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, 'kit'))

import lib  # noqa: E402
import decor_ideas as D  # noqa: E402
import decor_packs as DP  # noqa: E402
import roblox_export as RX  # noqa: E402

OUT = os.path.join(ROOT, 'art', 'export', 'decor')

# Pieces whose whole bounding box would block too much (Cam, 20 Dec): players bump into this
# smaller box instead (studs, centred on the piece, from the ground up).
COLLIDERS = {'Parasol table': (5.6, 3.75, 5.6)}
# Spacing overrides (studs): Bamboo clumps can be planted close together (Cam, 20 Dec).
RADIUS = {'Bamboo clump': 2.0}

ICONS = {
    'Blossom tree': '🌸', 'Autumn maple': '🍁', 'Palm tree': '🌴', 'Flowering bush': '🌺',
    'Sunflower box': '🌻', 'Toadstools': '🍄', 'Mossy rocks': '🪨', 'Bamboo clump': '🎋',
    'Picnic table': '🧺', 'Log bench': '🪵', 'Parasol table': '⛱', 'Hay bales': '🌾',
    'Signpost': '🪧', 'Bunny topiary': '🐰', 'Animal fact board': '📋', 'Panda photo board': '🐼',
    'Balloon cart': '🎈', 'Coin viewer': '🔭', 'Bird bath': '🐦', 'Lily pond': '🪷',
    'Wishing well': '⛲', 'String lights': '💡', 'Paper lanterns': '🏮', 'Bunting': '🎏',
    'Flower arch': '💐', 'Picket fence': '🏡', 'Pinwheel bed': '🎡', 'Zoo bin': '🗑',
    # Robux decor packs (Cam, 17 Dec): Sweet Treats and Spring Blossom.
    'Lollipop tree': '🍭', 'Cupcake seat': '🧁', 'Gumdrop bushes': '🍬', 'Candy-cane lamp': '🍬',
    'Ice cream fountain': '🍦', 'Donut arch': '🍩',
    'Blossom swing tree': '🌸', 'Flower cart': '💐', 'Little bridge': '🌉', 'Butterfly topiary': '🦋',
    'Tulip planter': '🌷', 'Birdhouse': '🐦', 'Blossom arch': '🌸', 'Picnic blanket': '🧺',
    'Watering-can fountain': '🚿', 'Beehive': '🐝', 'Blossom lantern': '🏮', 'Blossom bunny': '🐰',
}
# Robux decor packs on sale (decor_packs.PACKS name -> game pass key in Config.GamePasses).
# Their pieces cost no coins once the pack is owned. Starry Night stays a concept for now.
PACKS = {'Sweet Treats': 'SweetTreats', 'Spring Blossom': 'SpringBlossom'}
# Pieces you can walk through (thin overhead bits), or walk over (flat ones).
OPEN = {'String lights', 'Bunting', 'Flower arch', 'Lily pond', 'Paper lanterns',
        'Donut arch', 'Little bridge', 'Blossom arch', 'Picnic blanket'}


def piece_id(title):
    return 'Dec_' + re.sub(r'[^A-Za-z]', '', title.title())


# Third art pass (21 Dec): a builder with a *_v2 twin is drawn by the twin. The paper lanterns'
# old builder is lantern_post.
V2_NAMES = {'lantern_post': 'paper_lanterns_v2'}


def v2(mod, fn):
    return getattr(mod, V2_NAMES.get(fn.__name__, fn.__name__ + '_v2'), fn)


def main():
    os.makedirs(OUT, exist_ok=True)
    lib.reset()
    ps = []
    for title, fn, price, group in D.IDEAS:
        ps.append((RX.Piece(piece_id(title), v2(D, fn)(), collide='none' if title in OPEN else 'box'), title, price, group, None))
    for name, _blurb, _price, _rgb, items in DP.PACKS:
        if name in PACKS:
            for title, fn in items:
                ps.append((RX.Piece(piece_id(title), v2(DP, fn)(), collide='none' if title in OPEN else 'box'), title, 0, name, PACKS[name]))
    # Meshes that stand in for older pieces (not new Build menu entries): the zoo Flower bed
    # (Config.ZooDecor "Planter", Mesh = "Dec_FlowerBed"), half a block tall since 18 Dec.
    # The zoo Lamp post (Config.ZooDecor "Lamp", Mesh = "Dec_LampPost") was redone 21 Dec.
    extra = [RX.Piece('Dec_FlowerBed', D.flower_bed_half(), collide='box'),
             RX.Piece('Dec_LampPost', D.lamp_post(), collide='box'),
             # Third pass (21 Dec): the rest of the starter zoo decor (Config.ZooDecor Mesh).
             RX.Piece('Dec_RoundTree', D.round_tree_v2(), collide='box'),
             RX.Piece('Dec_LittleTree', D.little_tree_v2(), collide='box'),
             RX.Piece('Dec_Bench', D.park_bench_v2(), collide='box'),
             RX.Piece('Dec_Fountain', D.fountain_v2(), collide='box')]
    ids = [p.name for p, *_ in ps] + [p.name for p in extra]
    assert len(ids) == len(set(ids)), 'duplicate decor ids'
    palette = RX.Palette()
    for p in [q for q, *_ in ps] + extra:
        for c in p.d.values():
            palette.get(c)
    pal_path = os.path.join(OUT, 'Decor_palette.png')
    palette.save(pal_path)
    mat = RX.make_material('TinyZooDecor', pal_path)
    objects = []
    for i, (p, *_rest) in enumerate(ps):
        ob, tris = RX.build_object(p, palette, mat, location=(i * 6.0, 0, 0))
        objects.append(ob)
        print('%-22s %5d tris  size %s' % (p.name, tris, tuple(round(x, 2) for x in p.size_studs())))
        assert tris <= 20000
    for p in extra:
        ob, tris = RX.build_object(p, palette, mat, location=(len(objects) * 6.0, 0, 0))
        objects.append(ob)
        print('%-22s %5d tris  size %s' % (p.name, tris, tuple(round(x, 2) for x in p.size_studs())))
    RX.export_fbx(objects, os.path.join(OUT, 'Decor_All.fbx'))
    setup = os.path.join(OUT, 'Decor_setup.lua')
    RX.write_setup_lua('Decor', [p for p, *_ in ps] + extra, setup)
    body = open(setup).read().rstrip('\n').split('\n')
    with open(os.path.join(ROOT, 'src', 'server', 'StudioTools', 'DecorSetup.luau'), 'w') as f:
        f.write('--!nocheck\n-- Studio helper (not part of the game): the Decor set-up script as a module, so it can be\n'
                '-- run from the Command Bar with one short line after importing Decor_All.fbx:\n'
                '--     require(game.ServerScriptService.Server.StudioTools.DecorSetup)()\n'
                '-- Select the imported Decor_All model first. GENERATED by blender/build_decor.py.\n'
                'return function()\n' + '\n'.join(('\t' + l) if l else l for l in body) + '\nend\n')
    lines = ['--!strict', '-- GENERATED by blender/build_decor.py. Do not edit by hand.',
             '-- The zoo decoration set (Assets.Decor): Build menu entries for Config.ZooDecor.',
             '-- Radius = half the footprint in studs (how close other pieces may go).', '',
             'export type Item = { Id: string, Name: string, Icon: string, Price: number, Radius: number, Group: string, Solid: boolean, Pack: string?, Collider: Vector3? }',
             '', 'return {']
    for p, title, price, group, pack in ps:
        sx, sy, sz = p.size_studs()
        radius = RADIUS.get(title, round(max(sx, sz) / 2, 2))
        col = COLLIDERS.get(title)
        lines.append('\t{ Id = "%s", Name = "%s", Icon = "%s", Price = %d, Radius = %s, Group = "%s", Solid = %s%s },' % (
            p.name, title, ICONS[title], price, radius, group, 'false' if title in OPEN else 'true',
            ((', Pack = "%s"' % pack) if pack else '') + ((', Collider = Vector3.new(%s, %s, %s)' % col) if col else '')))
    lines += ['} :: { Item }', '']
    with open(os.path.join(ROOT, 'src', 'shared', 'DecorSet.luau'), 'w') as f:
        f.write('\n'.join(lines))


if __name__ == '__main__':
    main()
