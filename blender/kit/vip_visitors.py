"""VIP visitors (Cam, 21 Dec): 10 unique, original celebrity-style characters on the cube
visitor body. One is picked at random each time a player buys the VIP visitor.
Each is the plain visitor() from visitors.py plus costume details drawn on top."""
from lib import hexc as H
from visitors import visitor, shade, WHITE, EYE

GOLD, GOLD_D = H('#ffce54'), H('#e8a83a')


def _z(tall):
    z0 = 2 + tall // 2
    zm = z0 + 6 + (tall - tall // 2)
    return z0, zm, zm + 6


def business_woman():
    T = 3
    v = visitor(skin='#8a5a3c', hair='#2b2330', hairstyle='bun', top='#2f4a7a', legs='#2f4a7a', shoes='#2b2330', tall=T)
    z0, zm, zt = _z(T)
    v.box(6, 2, z0 + 2, 10, 3, zm, WHITE)            # shirt
    v.box(7, 2, z0 + 3, 9, 3, zm - 1, H('#e35d6a'))   # silk scarf
    v.set(2, 6, zm + 1, GOLD); v.set(13, 6, zm + 1, GOLD)  # earrings
    v.box(15, 5, z0 - 1, 20, 9, z0 + 4, H('#7a4a2a'))  # briefcase
    v.box(17, 6, z0 + 4, 18, 8, z0 + 5, GOLD)
    v.set(17, 4, z0 + 2, GOLD)
    return v


def pop_singer():
    T = 2
    v = visitor(skin='#f0c8a8', hair='#b07ad8', hairstyle='long', top='#ff7ab8', topstyle='jacket', legs='#3a3640', shoes='#ff7ab8', tall=T)
    z0, zm, zt = _z(T)
    for x in range(2, 14, 2):                         # sequins
        for z in range(z0 + 1, zm, 2):
            v.set(x + (z % 2), 2, z, H('#ffd6ec'))
    for x0 in (3, 9):                                 # star sunglasses
        v.box(x0, 1, zm + 1, x0 + 4, 2, zm + 3, GOLD)
    v.box(7, 1, zm + 2, 9, 2, zm + 3, GOLD)
    for z in range(z0 + 1, z0 + 6):                   # microphone
        v.set(16, 4, z, H('#3a3640'))
    v.box(15, 3, z0 + 6, 18, 6, z0 + 9, H('#c8ccd4'))
    v.box(4, 3, zt, 12, 13, zt + 2, H('#b07ad8'))     # big hair
    return v


def pro_golfer():
    T = 3
    v = visitor(skin='#c68c5a', hair='#3a2a24', top='#ffffff', topstyle='none', legs='#e8d8a8', shoes='#ffffff', hat='cap', hatc='#2f7a4f', tall=T)
    z0, zm, zt = _z(T)
    for x in range(2, 14):                            # argyle vest
        for z in range(z0, zm - 1):
            v.set(x, 2, z, H('#7cc46a') if (x + z) % 4 < 2 else H('#4f9a4a'))
    v.box(6, 2, zm - 2, 10, 3, zm, WHITE)             # polo collar
    v.box(1, 6, z0 + 1, 2, 10, zm - 1, WHITE); v.box(14, 6, z0 + 1, 15, 10, zm - 1, WHITE)
    for z in range(0, zm):                            # golf club
        v.set(16, 4, z, H('#c8ccd4'))
    v.box(16, 2, 0, 19, 5, 1, H('#3a3640'))
    v.box(15, 4, z0 + 2, 17, 5, z0 + 4, WHITE)        # glove
    return v


def movie_star():
    T = 2
    v = visitor(skin='#f3d2b8', hair='#ffd66b', hairstyle='long', top='#d8323f', topstyle='dress', legs='#d8323f', shoes='#d8323f', tall=T)
    z0, zm, zt = _z(T)
    v.box(0, 1, 0, 16, 15, z0, H('#d8323f'))          # gown to the floor
    v.box(1, 1, z0, 15, 15, z0 + 1, shade(H('#d8323f'), 0.85))
    v.box(2, 2, zm - 1, 14, 3, zm, H('#f3d2b8'))      # off-the-shoulder
    for x0 in (3, 9):                                 # dark glasses
        v.box(x0, 1, zm + 1, x0 + 4, 2, zm + 3, H('#2b2330'))
    v.box(7, 1, zm + 2, 9, 2, zm + 3, H('#2b2330'))
    v.box(5, 2, zm - 2, 11, 3, zm - 1, WHITE)         # pearls
    v.box(15, 4, z0 + 2, 19, 7, z0 + 5, GOLD)         # gold clutch
    return v


def rock_star():
    T = 2
    v = visitor(skin='#e8b894', hair='#2b2330', hairstyle='spiky', top='#2b2330', topstyle='jacket', legs='#3e4a6a', shoes='#2b2330', tall=T)
    z0, zm, zt = _z(T)
    for z in range(z0, zm):                           # silver zips and studs
        v.set(3, 2, z, H('#c8ccd4')) if z % 2 else None
    v.box(6, 2, z0 + 1, 10, 3, zm - 1, H('#ff5a5a'))  # red tee
    v.box(7, 1, z0 + 3, 9, 2, z0 + 5, WHITE)
    # electric guitar held at the side: a blue body, white guard, a long neck and a headstock
    v.box(14, 3, z0 - 1, 19, 5, z0 + 3, H('#3fa9f5'))
    v.box(15, 2, z0, 17, 3, z0 + 2, WHITE)
    for z in range(z0 + 3, zm + 2):
        v.set(16, 3, z, H('#7a4a2a')); v.set(16, 4, z, H('#7a4a2a'))
    v.box(15, 3, zm + 2, 18, 5, zm + 4, H('#2b2330'))
    v.box(2, 2, zm - 1, 14, 3, zm, H('#c8ccd4'))      # strap
    return v


def celebrity_chef():
    T = 3
    v = visitor(skin='#d8a47e', hair='#6a4330', beard='#6a4330', top='#ffffff', topstyle='none', legs='#3a3640', shoes='#2b2330', tall=T)
    z0, zm, zt = _z(T)
    for z in range(z0 + 1, zm - 1, 2):                # double-breasted buttons
        v.set(5, 2, z, H('#3a3640')); v.set(10, 2, z, H('#3a3640'))
    v.box(5, 2, zm - 2, 11, 3, zm, H('#e35d6a'))      # neckerchief
    v.box(2, 3, zt, 14, 13, zt + 2, WHITE)            # tall puffy chef hat
    v.box(1, 2, zt + 2, 15, 14, zt + 7, WHITE)
    v.box(2, 2, zt, 14, 3, zt + 2, H('#f0f0f0'))
    v.box(15, 3, z0 + 2, 17, 7, z0 + 3, H('#c8ccd4'))  # frying pan + handle
    v.box(14, 4, z0 + 3, 19, 9, z0 + 4, H('#3a3640'))
    v.box(15, 5, z0 + 4, 18, 8, z0 + 5, H('#ffd84d'))  # an egg
    v.set(16, 6, z0 + 5, H('#ff9a3c'))
    return v


def astronaut():
    T = 3
    v = visitor(skin='#c99560', hair='#2b2330', top='#f4f6fa', topstyle='none', legs='#f4f6fa', shoes='#9aa3ad', tall=T)
    z0, zm, zt = _z(T)
    v.box(1, 3, zm - 1, 15, 14, zt + 2, H('#f4f6fa'))  # round space helmet
    v.box(3, 3, zm, 13, 4, zt, H('#c99560'))           # face shows through the open visor
    v.box(2, 1, zt, 14, 3, zt + 2, H('#8fd0f0'))       # visor pushed up
    v.set(3, 0, zt + 1, WHITE)
    for z in range(zm - 1, zt + 2):
        v.set(2, 2, z, H('#c8ccd4')); v.set(13, 2, z, H('#c8ccd4'))
    v.box(5, 2, z0 + 2, 11, 3, z0 + 5, H('#3fa9f5'))    # chest panel
    v.set(6, 1, z0 + 3, H('#ff5a5a')); v.set(8, 1, z0 + 3, H('#ffd84d'))
    v.box(4, 13, z0 + 1, 12, 16, zm, H('#c8ccd4'))     # backpack
    v.box(12, 5, zt + 2, 13, 6, zt + 5, H('#c8ccd4'))  # antenna
    v.set(12, 5, zt + 5, H('#ff5a5a'))
    return v


def tv_explorer():
    T = 3
    v = visitor(skin='#6b4430', hair='#1f1a1c', beard='#1f1a1c', top='#c8a86a', topstyle='none', legs='#8a7a58', shoes='#6a4330', hat='sunhat', hatc='#d8c08a', tall=T)
    z0, zm, zt = _z(T)
    for x in (4, 10):                                 # safari pockets
        v.box(x, 2, z0 + 3, x + 3, 3, z0 + 5, shade(H('#c8a86a'), 0.85))
    v.box(6, 1, z0 + 5, 10, 2, z0 + 7, H('#2b2330'))   # binoculars
    v.box(4, 2, zm - 1, 12, 3, zm, H('#2b2330'))
    v.box(15, 2, z0 + 2, 17, 4, z0 + 8, H('#3a3640'))  # microphone with a fluffy top
    v.box(14, 1, z0 + 8, 18, 5, z0 + 11, H('#9aa3ad'))
    v.box(13, 1, zt + 1, 16, 15, zt + 2, H('#4f9a4a'))  # hat band (side)
    return v


def football_star():
    T = 2
    v = visitor(skin='#a86a48', hair='#2b2330', hairstyle='curly', top='#3fa9f5', topstyle='none', legs='#ffffff', shoes='#ff9a3c', tall=T)
    z0, zm, zt = _z(T)
    v.box(2, 3, z0, 14, 13, z0 + 2, WHITE)            # shorts line
    # a big white "10" on the shirt
    for z in range(z0 + 3, zm - 1):
        v.set(5, 2, z, WHITE)
    v.set(4, 2, zm - 3, WHITE)
    for z in range(z0 + 3, zm - 1):
        v.set(8, 2, z, WHITE); v.set(10, 2, z, WHITE)
    v.set(9, 2, z0 + 3, WHITE); v.set(9, 2, zm - 2, WHITE)
    v.box(15, 4, z0 + 2, 18, 7, z0 + 3, GOLD_D)        # trophy
    v.box(15, 4, z0 + 3, 18, 7, z0 + 8, GOLD)
    v.set(14, 5, z0 + 6, GOLD); v.set(18, 5, z0 + 6, GOLD)
    v.box(2, 2, zm + 4, 14, 3, zm + 5, H('#ff5a5a'))  # headband
    return v


def magician():
    T = 3
    v = visitor(skin='#f0c8a8', hair='#a8743f', top='#5a3a8a', topstyle='none', legs='#2b2330', shoes='#2b2330', tall=T)
    z0, zm, zt = _z(T)
    v.box(6, 2, z0 + 1, 10, 3, zm, WHITE)             # shirt front
    v.box(7, 1, zm - 2, 9, 2, zm - 1, H('#d8323f'))    # bow tie
    v.box(1, 13, 0, 15, 14, zm, H('#d8323f'))         # cape (red lining)
    v.box(1, 14, 0, 15, 15, zm, H('#2b2330'))
    v.box(1, 1, zt, 15, 15, zt + 1, H('#2b2330'))     # top hat
    v.box(3, 3, zt + 1, 13, 13, zt + 9, H('#2b2330'))
    v.box(3, 2, zt + 1, 13, 3, zt + 3, H('#d8323f'))
    for z in range(z0 + 2, z0 + 9):                   # wand
        v.set(16, 4, z, H('#2b2330') if z < z0 + 8 else WHITE)
    for (x, z) in ((17, z0 + 10), (15, z0 + 11), (18, z0 + 12)):
        v.set(x, 4, z, GOLD)
    return v


VIPS = [
    ('Business woman', business_woman), ('Pop singer', pop_singer), ('Pro golfer', pro_golfer),
    ('Movie star', movie_star), ('Rock star', rock_star), ('Celebrity chef', celebrity_chef),
    ('Astronaut', astronaut), ('Wildlife TV presenter', tv_explorer), ('Football star', football_star),
    ('Magician', magician),
]
