"""Cube visitors: one fused head-body block on tiny legs (Cam-approved shape), many outfits."""
from lib import Vox, hexc as H

EYE, WHITE, BLUSH = H('#2b2330'), H('#ffffff'), H('#f59a8e')

def shade(c, f):
    return (min(c[0] * f, 1), min(c[1] * f, 1), min(c[2] * f, 1), 1.0)

def visitor(skin='#f3c9a0', hair='#6a4330', top='#4fb8a8', legs='#4a6fa5', shoes='#fbfbfb',
            hairstyle='short', hat=None, hatc='#ffcf5a', topstyle='hoodie', acc=None, accc=None,
            tall=0, glasses=None, beard=None):
    v = Vox()
    skin, hair, top, legs, shoes = H(skin), H(hair), H(top), H(legs), H(shoes)
    hatc = H(hatc)
    T = tall
    # legs
    for x0 in (4, 9):
        v.box(x0, 6, 0, x0 + 3, 10, 1, shoes)
        v.box(x0, 6, 1, x0 + 3, 10, 2 + T // 2, legs)
    z0 = 2 + T // 2
    zm = z0 + 6 + (T - T // 2)       # top of clothes
    zt = zm + 6                      # top of head
    v.box(2, 3, z0, 14, 13, zm, top)
    v.box(2, 3, z0, 14, 13, z0 + 1, shade(top, 0.85))
    v.box(2, 3, zm, 14, 13, zt, hair)
    v.box(3, 3, zm, 13, 4, zt - 2, skin)
    v.box(5, 3, zt - 2, 11, 4, zt - 1, skin)
    if hairstyle in ('bald',):
        v.box(2, 3, zm, 14, 13, zt, skin)
        v.box(2, 5, zm, 3, 12, zt - 2, hair); v.box(13, 5, zm, 14, 12, zt - 2, hair)
    v.box(2, 3, zm - 1, 14, 4, zm, shade(top, 0.85))
    for x in (2, 13):
        for y in (3, 12):
            v.d.pop((x, y, z0), None); v.d.pop((x, y, zt - 1), None)
    # face
    ez = zm + 1
    for x0 in (4, 10):
        v.box(x0, 2, ez, x0 + 2, 3, ez + 2, EYE)
        v.set(x0, 2, ez + 1, WHITE)
    v.box(3, 2, ez - 1, 4, 3, ez, BLUSH); v.box(12, 2, ez - 1, 13, 3, ez, BLUSH)
    v.box(7, 2, ez - 1, 9, 3, ez, H('#d9826f'))
    if glasses:
        g = H(glasses)
        for x0 in (3, 9):
            v.box(x0, 1, ez - 1, x0 + 4, 2, ez + 3, g)
            v.box(x0 + 1, 1, ez, x0 + 3, 2, ez + 2, (0, 0, 0, 0)) if False else None
            for (a, b) in ((x0 + 1, ez), (x0 + 2, ez), (x0 + 1, ez + 1), (x0 + 2, ez + 1)):
                v.d.pop((a, 1, b), None)
        v.box(7, 1, ez + 1, 9, 2, ez + 2, g)
    if beard:
        v.box(4, 2, zm - 2, 12, 3, ez, H(beard))
        v.box(7, 2, ez - 1, 9, 3, ez, H('#d9826f'))
    # hair styles
    if hairstyle == 'pigtails':
        for x in (0, 14):
            v.box(x, 7, zt - 5, x + 2, 10, zt - 1, hair)
            v.box(x, 7, zt - 3, x + 2, 8, zt - 2, H('#ff9ec4'))
    elif hairstyle == 'bun':
        v.box(6, 6, zt, 10, 10, zt + 3, hair)
    elif hairstyle == 'long':
        v.box(1, 4, z0 + 2, 2, 13, zt - 1, hair); v.box(14, 4, z0 + 2, 15, 13, zt - 1, hair)
        v.box(2, 13, z0 + 2, 14, 14, zt - 1, hair)
    elif hairstyle == 'curly':
        for x in range(2, 14, 2):
            for y in range(3, 13, 2):
                v.set(x, y, zt, hair)
    elif hairstyle == 'spiky':
        for x in range(3, 13, 3):
            v.box(x, 5, zt, x + 2, 9, zt + 2, hair)
    # top styles
    if topstyle == 'hoodie':
        v.box(5, 2, z0 + 1, 11, 3, z0 + 3, shade(top, 0.85))
        v.set(6, 2, zm - 2, WHITE); v.set(9, 2, zm - 2, WHITE)
    elif topstyle == 'stripes':
        for z in range(z0 + 1, zm, 2):
            v.box(2, 3, z, 14, 13, z + 1, WHITE)
    elif topstyle == 'overalls':
        v.box(4, 2, z0, 12, 3, zm - 2, legs)
        v.box(4, 2, zm - 2, 5, 3, zm, legs); v.box(11, 2, zm - 2, 12, 3, zm, legs)
        v.set(4, 1, zm - 3, H('#ffd84d')); v.set(11, 1, zm - 3, H('#ffd84d'))
    elif topstyle == 'dress':
        v.box(1, 2, z0, 15, 14, z0 + 2, top)
        v.box(2, 2, z0 + 2, 14, 3, z0 + 3, WHITE)
    elif topstyle == 'jacket':
        v.box(7, 2, z0, 9, 3, zm, H('#fbfbfb'))
        v.set(7, 1, z0 + 3, H('#ffd84d'))
    elif topstyle == 'staff':
        v.box(2, 2, zm - 2, 14, 3, zm, H('#ffd84d'))
        v.box(4, 2, z0 + 2, 7, 3, z0 + 4, H('#fff4e4'))
        v.set(5, 1, z0 + 3, H('#e3743c'))
    # arms
    for x in (1, 14):
        v.box(x, 6, z0 + 1, x + 1, 10, zm - 1, top)
        v.box(x, 6, z0 + 1, x + 1, 10, z0 + 2, skin)
    # hats
    if hat == 'bucket':
        v.box(1, 2, zt, 15, 14, zt + 1, hatc)
        v.box(3, 4, zt + 1, 13, 12, zt + 2, H('#e35d6a'))
        v.box(3, 4, zt + 2, 13, 12, zt + 3, hatc)
    elif hat == 'cap':
        v.box(2, 3, zt, 14, 13, zt + 2, hatc)
        v.box(3, 0, zt, 13, 3, zt + 1, hatc)
        v.set(8, 8, zt + 2, WHITE)
    elif hat == 'beanie':
        v.box(2, 3, zt - 1, 14, 13, zt + 2, hatc)
        v.box(2, 2, zt - 1, 14, 3, zt, shade(hatc, 0.85))
        v.box(7, 7, zt + 2, 9, 9, zt + 4, WHITE)
    elif hat == 'sunhat':
        v.box(0, 1, zt, 16, 15, zt + 1, hatc)
        v.box(3, 4, zt + 1, 13, 12, zt + 3, hatc)
        v.box(3, 3, zt + 1, 13, 4, zt + 2, H('#ff9ec4'))
        v.set(11, 3, zt + 2, H('#ffffff'))
    elif hat == 'keeper':
        v.box(1, 1, zt, 15, 15, zt + 1, hatc)
        v.box(3, 3, zt + 1, 13, 13, zt + 4, hatc)
        v.box(3, 2, zt + 1, 13, 3, zt + 2, H('#2f7a4f'))
    elif hat == 'ears':
        for x in (3, 10):
            v.box(x, 7, zt, x + 3, 9, zt + 3, hatc)
            v.box(x + 1, 6, zt + 1, x + 2, 7, zt + 2, H('#ff9ec4'))
    # accessories
    if acc == 'balloon':
        c = H(accc or '#ff7b6b')
        for z in range(z0 + 3, zt + 8):
            v.set(15, 7, z, WHITE)
        v.box(13, 5, zt + 8, 18, 10, zt + 14, c)
        v.set(14, 5, zt + 12, WHITE)
    elif acc == 'icecream':
        v.box(15, 4, z0 + 2, 17, 6, z0 + 5, H('#e8b878'))
        v.box(14, 3, z0 + 5, 18, 7, z0 + 8, H(accc or '#ffb0cf'))
        v.set(16, 5, z0 + 8, H('#ff4a4a'))
    elif acc == 'camera':
        v.box(5, 1, z0 + 3, 11, 3, z0 + 7, H('#3a3640'))
        v.box(7, 0, z0 + 4, 9, 1, z0 + 6, H('#8fd0f0'))
        v.box(2, 2, zm - 1, 14, 3, zm, H('#3a3640'))
    elif acc == 'backpack':
        v.box(3, 13, z0 + 1, 13, 16, zm, H(accc or '#ff9a3c'))
        v.box(5, 16, z0 + 2, 11, 17, z0 + 5, shade(H(accc or '#ff9a3c'), 0.85))
    elif acc == 'plush':
        v.box(14, 2, z0 + 1, 18, 6, z0 + 5, H('#fff4e4'))
        v.box(14, 3, z0 + 5, 15, 4, z0 + 8, H('#fff4e4')); v.box(17, 3, z0 + 5, 18, 4, z0 + 8, H('#fff4e4'))
        v.set(15, 1, z0 + 3, EYE); v.set(17, 1, z0 + 3, EYE)
    elif acc == 'cane':
        for z in range(0, z0 + 4):
            v.set(16, 5, z, H('#8f5a35'))
        v.box(15, 5, z0 + 4, 17, 6, z0 + 5, H('#8f5a35'))
    elif acc == 'map':
        v.box(14, 2, z0 + 2, 19, 3, z0 + 7, H('#f2e2bf'))
        v.box(15, 1, z0 + 3, 18, 2, z0 + 4, H('#6cc65a')); v.box(16, 1, z0 + 5, 18, 2, z0 + 6, H('#7cc8ef'))
    elif acc == 'bucket':
        v.box(15, 4, z0, 19, 8, z0 + 4, H('#9aa3ad'))
        v.box(16, 5, z0 + 3, 18, 7, z0 + 4, H('#ff9a3c'))
    return v

VISITORS = [
    ('Explorer kid', dict(hat='bucket')),
    ('Balloon kid', dict(skin='#8a5a3c', hair='#2b2330', hairstyle='pigtails', top='#ff8fb8', topstyle='dress', legs='#ff8fb8', acc='balloon', accc='#8fb8ff')),
    ('Ice cream fan', dict(skin='#c68c5a', hair='#e8a040', hairstyle='spiky', top='#ffd166', topstyle='stripes', legs='#3e6fb0', acc='icecream')),
    ('Teen with camera', dict(skin='#c68a5e', hair='#3a2a24', top='#7c6ad8', topstyle='jacket', legs='#3a3640', hat='cap', hatc='#ff7b6b', acc='camera', tall=2)),
    ('Parent with map', dict(skin='#f0c8a8', hair='#a8743f', hairstyle='long', top='#7fd6b9', topstyle='jacket', legs='#4a6fa5', acc='map', tall=3)),
    ('Dad with backpack', dict(skin='#6b4430', hair='#1f1a1c', beard='#1f1a1c', top='#5fa0e6', topstyle='hoodie', legs='#8a7a68', acc='backpack', tall=3)),
    ('Grandma', dict(skin='#f3d2b8', hair='#e8e8ee', hairstyle='bun', top='#c86a8a', topstyle='hoodie', legs='#6a5a78', glasses='#8f5a35', acc='cane', tall=2)),
    ('Grandpa', dict(skin='#d8a47e', hair='#d8d8de', hairstyle='bald', beard='#e8e8ee', top='#8fb46a', topstyle='jacket', legs='#7a6a58', glasses='#3a3640', hat='sunhat', hatc='#e8d8a8', tall=2)),
    ('Bunny-ears fan', dict(skin='#ffe2c8', hair='#5a3a28', hairstyle='curly', top='#ffb0cf', topstyle='overalls', legs='#7fb0d8', hat='ears', hatc='#fff4e4', acc='plush')),
    ('Beanie kid', dict(skin='#a86a48', hair='#2b2330', top='#ff9a3c', topstyle='hoodie', legs='#3e6fb0', hat='beanie', hatc='#4fb8a8')),
    ('Sunhat visitor', dict(skin='#c99560', hair='#d8602a', hairstyle='long', top='#fff4e4', topstyle='dress', legs='#fff4e4', hat='sunhat', hatc='#ffe08a', tall=2)),
    ('Zookeeper (staff)', dict(skin='#e8b894', hair='#6a4330', top='#5f8f52', topstyle='staff', legs='#8a6a48', shoes='#6a4330', hat='keeper', hatc='#d8c08a', acc='bucket', tall=3)),
]
