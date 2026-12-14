"""Tiny Zoo characters. 16 voxels = 1 block. Face toward -y."""
from lib import Vox, hexc

def H(h):
    return hexc(h)

def visitor():
    """A little cube kid: one chunky head-body block on tiny legs, with a bucket hat."""
    v = Vox()
    skin, hood, hood_d, pants, shoe = H('#f3c9a0'), H('#4fb8a8'), H('#3e9c8e'), H('#4a6fa5'), H('#fbfbfb')
    hair, hat, hat_band, eye, blush, mouth = H('#6a4330'), H('#ffcf5a'), H('#e35d6a'), H('#2b2330'), H('#f59a8e'), H('#d9826f')
    # tiny legs + shoes
    for x0 in (4, 9):
        v.box(x0, 6, 0, x0 + 3, 10, 1, shoe)
        v.box(x0, 6, 1, x0 + 3, 10, 2, pants)
    # the cube: hoodie bottom half, face/hair top half
    v.box(2, 3, 2, 14, 13, 8, hood)
    v.box(2, 3, 2, 14, 13, 3, hood_d)
    v.box(2, 3, 8, 14, 13, 14, hair)
    v.box(3, 3, 8, 13, 4, 12, skin)          # face panel on the front
    v.box(5, 3, 12, 11, 4, 13, skin)          # fringe gap
    v.box(2, 3, 7, 14, 4, 8, hood_d)          # collar line
    for x in (2, 13):                         # rounded cube corners
        for y in (3, 12):
            v.d.pop((x, y, 2), None); v.d.pop((x, y, 13), None)
    # face, painted one voxel proud
    for x0 in (4, 10):
        v.box(x0, 2, 9, x0 + 2, 3, 11, eye)
        v.set(x0, 2, 10, H('#ffffff'))
    v.box(3, 2, 8, 4, 3, 9, blush); v.box(12, 2, 8, 13, 3, 9, blush)
    v.box(7, 2, 8, 9, 3, 9, mouth)
    # hoodie pocket + drawstrings
    v.box(5, 2, 3, 11, 3, 5, hood_d)
    v.set(6, 2, 6, shoe); v.set(9, 2, 6, shoe)
    # stubby arm nubs
    for x in (1, 14):
        v.box(x, 6, 3, x + 1, 10, 7, hood)
        v.box(x, 6, 3, x + 1, 10, 4, skin)
    # bucket hat
    v.box(1, 2, 14, 15, 14, 15, hat)
    v.box(3, 4, 15, 13, 12, 16, hat_band)
    v.box(3, 4, 16, 13, 12, 17, hat)
    return v

def puffbun():
    """Garden zone starter: a cube bunny with a clover sprout."""
    v = Vox()
    fur, fur_s, belly, pink, eye, wht = H('#fff4e4'), H('#f6e2c8'), H('#ffe2c4'), H('#ff9fb3'), H('#2b2330'), H('#ffffff')
    leaf, leaf_d, stem = H('#6cc65a'), H('#4fa846'), H('#4e9a3d')
    v.box(2, 3, 1, 14, 13, 11, fur)
    v.box(2, 3, 1, 14, 13, 2, fur_s)
    # soft corners
    for x in (2, 13):
        for y in (3, 12):
            v.d.pop((x, y, 10), None); v.d.pop((x, y, 1), None)
    v.box(5, 2, 1, 11, 3, 5, belly)            # tummy patch
    # feet
    for x0 in (3, 10):
        v.box(x0, 2, 0, x0 + 3, 6, 1, belly)
    for x0 in (3, 10):
        v.box(x0, 9, 0, x0 + 3, 12, 1, fur_s)
    # face (on the front plane y=3, painted at y=2 one voxel proud for crisp read)
    for x0 in (4, 10):
        v.box(x0, 2, 6, x0 + 2, 3, 8, eye)
        v.set(x0, 2, 7, wht)
    v.box(3, 2, 5, 5, 3, 6, pink); v.box(11, 2, 5, 13, 3, 6, pink)
    v.box(7, 2, 5, 9, 3, 6, pink)
    # ears
    for x0 in (3, 10):
        v.box(x0, 6, 11, x0 + 3, 8, 17, fur)
        v.box(x0 + 1, 5, 12, x0 + 2, 6, 16, pink)
        v.d.pop((x0, 6, 16), None); v.d.pop((x0 + 2, 6, 16), None)
        v.d.pop((x0, 7, 16), None); v.d.pop((x0 + 2, 7, 16), None)
    # clover sprout
    v.box(7, 8, 11, 8, 9, 13, stem)
    for (x, y) in ((5, 8), (8, 8), (6, 6)):
        v.box(x, y, 13, x + 2, y + 2, 14, leaf)
    v.set(6, 8, 13, leaf_d); v.set(8, 9, 13, leaf_d)
    # tail puff
    v.box(6, 13, 3, 10, 16, 7, wht)
    return v

def bristle():
    """Garden zone starter: a round hedgehog carrying an apple."""
    v = Vox()
    face, spine, spine_d, spine_l, eye, nose, wht = H('#f2d1a8'), H('#9a6542'), H('#7a4b31'), H('#b88158'), H('#2b2330'), H('#3a2a2a'), H('#ffffff')
    apple, apple_d, leaf, stem, blush, foot = H('#ef5b4f'), H('#d34640'), H('#6cc65a'), H('#6b4a2e'), H('#f59a8e'), H('#c79b74')
    # body
    v.box(2, 4, 1, 14, 15, 10, spine)
    for x in (2, 13):
        for y in (4, 14):
            for z in (1, 9):
                v.d.pop((x, y, z), None)
    # face block in front
    v.box(3, 2, 1, 13, 5, 8, face)
    v.box(6, 0, 2, 10, 2, 5, face)                # snout
    v.box(7, -1, 3, 9, 0, 5, nose)
    for x in (5, 10):
        v.box(x, 1, 5, x + 1, 2, 7, eye)
        v.set(x, 1, 6, wht) if False else None
    v.box(4, 1, 3, 5, 2, 4, blush); v.box(11, 1, 3, 12, 2, 4, blush)
    # spikes: protruding tufts in a staggered pattern over top/back/sides
    for (x, y, z), c in list(v.d.items()):
        if c is not spine:
            continue
        on = (x + 2 * y + 3 * z) % 4 == 0
        shade = spine_d if (x + y + z) % 3 == 0 else (spine_l if (x - y) % 5 == 0 else spine)
        v.d[(x, y, z)] = shade
        if not on:
            continue
        for n in ((0, 0, 1), (1, 0, 0), (-1, 0, 0), (0, 1, 0)):
            p = (x + n[0], y + n[1], z + n[2])
            if p not in v.d and not (n == (0, 0, 1) and z < 9) and not (n[0] and z < 3):
                v.d[p] = spine_d
    # feet
    for x0 in (3, 10):
        v.box(x0, 3, 0, x0 + 3, 6, 1, foot)
        v.box(x0, 11, 0, x0 + 3, 14, 1, foot)
    # apple riding on its back: a whole, upright, straight-edged apple
    for p in [p for p in v.d if 5 <= p[0] <= 10 and 6 <= p[1] <= 11 and p[2] >= 10]:
        v.d.pop(p)
    v.box(5, 6, 10, 11, 12, 15, apple)
    v.box(5, 6, 10, 11, 12, 11, apple_d)          # even shaded base row
    v.box(7, 8, 15, 9, 10, 17, stem)              # centred stem
    v.box(9, 8, 16, 11, 10, 17, leaf)             # leaf to one side
    v.box(9, 10, 16, 11, 12, 17, leaf)
    v.set(7, 9, 13, H('#ff8a7a'))                 # shine
    return v

def pottle():
    """Garden zone starter: a snail whose shell is a painted flowerpot."""
    v = Vox()
    body, body_d, eye, wht, blush = H('#9fe0b4'), H('#83cf9c'), H('#2b2330'), H('#ffffff'), H('#f59a8e')
    pot, pot_l, pot_d, dot, soil = H('#e07a4c'), H('#ee9363'), H('#c4643c'), H('#fff4e4'), H('#6b4a2e')
    stem, leaf, petal, center = H('#4e9a3d'), H('#6cc65a'), H('#ffb0cf'), H('#ffd84d')
    # foot (long, low)
    v.box(4, 1, 0, 12, 16, 3, body)
    v.box(4, 1, 0, 12, 16, 1, body_d)
    v.box(5, 16, 0, 11, 18, 2, body)              # tail tip
    # head / neck
    v.box(4, 0, 0, 12, 6, 10, body)
    for p in ((4, 0, 9), (11, 0, 9), (4, 5, 9), (11, 5, 9)):
        v.d.pop(p, None)
    for x in (6, 9):
        v.box(x, -1, 5, x + 1, 0, 7, eye)
    v.box(4, -1, 4, 6, 0, 5, blush); v.box(10, -1, 4, 12, 0, 5, blush)
    v.box(7, -1, 3, 9, 0, 4, H('#5a8f6a'))         # smile
    # eye stalks (antennae with little bobbles)
    for x in (5, 10):
        v.box(x, 2, 10, x + 1, 3, 13, body)
        v.box(x - 0, 2, 13, x + 1, 3, 14, body_d)
    # flowerpot shell, tapered: narrow base, wider top, rim
    for z in range(3, 12):
        inset = 1 if z < 6 else 0
        v.box(3 + inset, 6 + inset, z, 13 - inset, 16 - inset, z + 1,
              lambda x, y, zz: (dot if ((x + y + zz) % 4 == 0 and zz in (7, 8)) else (pot_d if zz == 6 else pot)))
    v.box(2, 5, 12, 14, 17, 14, pot_l)
    v.box(3, 6, 13, 13, 16, 14, soil)
    # sprouting flower
    v.box(8, 11, 14, 9, 12, 18, stem)
    v.box(9, 11, 15, 11, 12, 16, leaf); v.box(6, 11, 16, 8, 12, 17, leaf)
    v.box(7, 10, 18, 10, 13, 19, petal)
    v.box(8, 11, 18, 9, 12, 20, center)
    v.box(8, 10, 19, 9, 13, 20, petal); v.box(7, 11, 19, 10, 12, 20, petal)
    v.set(8, 11, 20, center)
    return v

STARTERS = [('Puffbun', puffbun), ('Bristle', bristle), ('Pottle', pottle)]
