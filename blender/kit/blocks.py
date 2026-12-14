"""Tiny Zoo pen building blocks. Each returns a Vox occupying 0..15 in x,y,z (+ decorations above)."""
import random
from lib import Vox, hexc, jitter, noise

N = 16
C = {k: hexc(v) for k, v in dict(
    grass='#7ccb5c', grass_l='#98dc72', grass_d='#63b24a',
    dirt='#a8744a', dirt_d='#8f6040', dirt_l='#bf8c5e', pebble='#c9b08a',
    mud='#7a5236', mud_d='#5f3e29', mud_wet='#4e3322', mud_l='#8d6444',
    sand='#f2d58f', sand_l='#f8e5b0', sand_d='#e3c072', shell='#fbe9df',
    stone='#cfcac0', stone_l='#e0dcd2', stone_d='#b5b0a6', grout='#97928a',
    plank='#d99d5f', plank_l='#e6b077', plank_d='#c08549', plank_gap='#8a5a33', nail='#6e6a66',
    hay='#f1cf5c', hay_l='#f8df85', hay_d='#dcb340', twine='#b8673b',
    water='#5bbbe9', water_l='#93d8f6', water_d='#3f9fd3',
    snow='#f6f9fc', snow_s='#dde9f4', ice='#bfe0f3', ice_d='#9ccbe8',
    rock='#a7a59d', rock_l='#bdbbb3', rock_d='#8e8c85', moss='#86b84e', moss_d='#6f9e3e',
    leaf='#4f9f4a', leaf_l='#66b85a', leaf_d='#3e8540', berry='#e8574f', blossom='#fff4f7',
    petal_p='#ff9ec4', petal_w='#ffffff', petal_y='#ffd84d', petal_b='#8fb8ff', stem='#4e9a3d', center='#ffcf3d',
).items()}

WATER_COLS = set()

def _rng(seed):
    return random.Random(seed)

def grass(seed=1, flowers=0, ox=0, oy=0):
    r = _rng(seed); v = Vox()
    def col(x, y, z):
        X, Y = x + ox, y + oy
        dd = 2 + int(noise(X, Y, 0, 3, seed + 7) * 3.2)
        if z == N - 1:
            n = noise(X, Y, 0, 4, seed)
            return C['grass_l'] if n > 0.68 else (C['grass_d'] if n < 0.25 else C['grass'])
        if z >= N - 1 - dd:
            return C['grass'] if z > N - 1 - dd else C['grass_d']
        return _dirtcol(X, y + z * 3, z, seed)
    v.box(0, 0, 0, N, N, N, col)
    for _ in range(4):
        x, y = r.randint(2, 13), r.randint(2, 13)
        v.set(x, y, N, C['grass_l']); v.set(x + 1, y, N, C['grass_l']); v.set(x, y, N + 1, C['grass_l'])
    petals = [C['petal_p'], C['petal_w'], C['petal_y'], C['petal_b']]
    for i in range(flowers):
        x, y = r.randint(2, 13), r.randint(2, 13)
        v.set(x, y, N, C['stem']); v.set(x, y, N + 1, C['stem'])
        p = petals[(i + seed) % len(petals)]
        v.set(x, y, N + 2, C['center'])
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            v.set(x+dx, y+dy, N + 2, p)
    return v

def _dirtcol(a, b, z, seed):
    n = noise(a, b, z, 4, seed + 3)
    if _rng(hash((a // 2, b // 2, z // 2, seed))).random() < 0.05:
        return C['pebble']
    return C['dirt_d'] if n < 0.3 else (C['dirt_l'] if n > 0.75 else C['dirt'])

def dirt(seed=2):
    v = Vox()
    v.box(0, 0, 0, N, N, N, lambda x, y, z: _dirtcol(x + y, (y if z == N-1 else z) * 2 + x, z, seed))
    return v

def mud(seed=3):
    v = Vox()
    def col(x, y, z):
        if z == N - 1 and (x-8)**2*0.8 + (y-7)**2 < 22:
            return C['mud_wet']
        n = noise(x + y, z * 2, x - y, 4, seed)
        return C['mud_d'] if n < 0.3 else (C['mud_l'] if n > 0.75 else C['mud'])
    v.box(0, 0, 0, N, N, N, col)
    for x, y in ((3, 3), (12, 12), (3, 12)):
        v.set(x, y, N, C['mud_l']); v.set(x+1, y, N, C['mud_l'])
    return v

def sand(seed=4):
    v = Vox()
    def col(x, y, z):
        if z < N - 1 and (z + int(noise(x, y, 0, 5, seed) * 3)) % 6 == 2:
            return C['sand_d']
        n = noise(x, y, z, 3, seed)
        return C['sand_l'] if n > 0.7 else C['sand']
    v.box(0, 0, 0, N, N, N, col)
    for p in ((4, 10), (5, 10), (5, 11), (11, 4)):
        v.set(p[0], p[1], N, C['shell'])
    return v

def cobble(seed=5):
    r = _rng(seed); v = Vox()
    # 4 stones per face of 7x7 with 1-voxel grout lines at 0 / 8 offsets (with slight bevel = stones raised)
    tone = {}
    def stone_id(a, b):
        return (a // 8, b // 8)
    def col_face(a, b, key):
        if a % 8 == 0 or b % 8 == 0:
            return C['grout']
        sid = (key, stone_id(a, b))
        if sid not in tone:
            tone[sid] = r.choice([C['stone'], C['stone_l'], C['stone_d']])
        return tone[sid]
    def col(x, y, z):
        if z == N - 1:
            return col_face(x, y, 'top')
        if y == 0:
            return col_face(x + (4 if (z // 8) % 2 else 0), z, 'f')
        if x == N - 1:
            return col_face(y + (4 if (z // 8) % 2 else 0), z, 'r')
        if x == 0:
            return col_face(y + (4 if (z // 8) % 2 else 0), z, 'l')
        if y == N - 1:
            return col_face(x + (4 if (z // 8) % 2 else 0), z, 'b')
        return C['grout']
    v.box(0, 0, 0, N, N, N, col)
    # grout recessed on top: drop top grout voxels
    for x in range(N):
        for y in range(N):
            if x % 8 == 0 or y % 8 == 0:
                v.d.pop((x, y, N - 1), None)
    return v

def planks(seed=6):
    r = _rng(seed); v = Vox()
    shades = [C['plank'], C['plank_l'], C['plank_d'], C['plank']]
    def col(x, y, z):
        if y % 4 == 3:
            return C['plank_gap'] if z == N - 1 else C['plank_d']
        if z == N - 1 and x in (2, 13) and y % 4 == 1:
            return C['nail']
        if z < N - 3:
            return C['plank_d'] if (z % 4 == 0) else C['plank']
        return shades[(y // 4) % 4] if not (z == N - 1 and (x + 5 * (y // 4)) % 11 == 0) else C['plank_d']
    v.box(0, 0, 0, N, N, N, col)
    for x in range(N):
        for y in range(N):
            if y % 4 == 3:
                v.d.pop((x, y, N - 1), None)
    return v

def hay(seed=7):
    r = _rng(seed); v = Vox()
    def col(x, y, z):
        if z in (5, 6, 10, 11) and (x in (0, N-1) or y in (0, N-1)):
            return C['twine']
        a = x if y in (0, N-1) else y
        if z == N - 1:
            return C['hay_d'] if (x + y) % 4 == 0 else (C['hay_l'] if (x - y) % 5 == 0 else C['hay'])
        return C['hay_d'] if (a + z) % 4 == 0 else (C['hay_l'] if (a - z) % 6 == 0 else C['hay'])
    v.box(0, 0, 0, N, N, N, col)
    # straw sticking out
    for _ in range(5):
        x, y = r.randint(1, 14), r.randint(1, 14)
        v.set(x, y, N, C['hay_l'])
    return v

def water(seed=8, top=N - 2):
    r = _rng(seed); v = Vox()
    def col(x, y, z):
        if z == top - 1 and ((x + 2*y) % 9 == 0 or (x * 3 + y) % 13 == 0) and r.random() < 0.6:
            return C['water_l']
        return C['water'] if z > 4 else C['water_d']
    v.box(0, 0, 0, N, N, top, col)
    WATER_COLS.update({C['water'], C['water_l'], C['water_d']})
    return v

def snow(seed=9):
    v = Vox()
    def col(x, y, z):
        dd = 3 + int(noise(x, y, 0, 3, seed) * 4)
        if z >= N - 1 - dd:
            return C['snow_s'] if (z == N - 1 - dd) else C['snow']
        return C['ice_d'] if noise(x + y, z, 0, 4, seed + 1) < 0.35 else C['ice']
    v.box(0, 0, 0, N, N, N, col)
    for x, y in ((3, 4), (4, 4), (3, 5), (11, 10), (12, 10)):
        v.set(x, y, N, C['snow'])
    return v

def mossy_rock(seed=10):
    v = Vox()
    def col(x, y, z):
        dd = int(noise(x, y, 0, 3, seed) * 7) - 1
        if z == N - 1:
            return C['moss_d'] if noise(x, y, 1, 3, seed) < 0.3 else C['moss']
        if z >= N - 1 - dd:
            return C['moss']
        n = noise(x + y, z, x - y, 4, seed + 2)
        return C['rock_d'] if n < 0.32 else (C['rock_l'] if n > 0.7 else C['rock'])
    v.box(0, 0, 0, N, N, N, col)
    return v

def hedge(seed=11):
    r = _rng(seed); v = Vox()
    def col(x, y, z):
        edge = (x in (0, N-1)) + (y in (0, N-1)) + (z in (0, N-1))
        n = noise(x, y, z, 3, seed)
        if edge >= 1 and n < 0.22:
            return None
        if edge >= 1 and r.random() < 0.025:
            return C['blossom']
        return C['leaf_d'] if n < 0.4 else (C['leaf_l'] if n > 0.68 else C['leaf'])
    v.box(0, 0, 0, N, N, N, col)
    return v

BLOCKS = [
    ('Grass', lambda: grass(1)),
    ('Flower Grass', lambda: grass(12, flowers=4)),
    ('Dirt', dirt),
    ('Mud', mud),
    ('Sand', sand),
    ('Cobble Path', cobble),
    ('Wood Deck', planks),
    ('Hay Bale', hay),
    ('Pond Water', water),
    ('Snow', snow),
    ('Mossy Rock', mossy_rock),
    ('Hedge', hedge),
]
