"""Build the Tiny Zoo pen building kit: Minecraft-style pieces for designing pens by hand in Studio.

Run from the repo root (needs `pip install bpy pillow`):
    python blender/build_penkit.py            # FBX + Studio setup script
    python blender/build_penkit.py --preview  # also renders art/export/penkit/preview_*.png

Every piece sits in a whole number of 5-stud cells (1 cell = 1 block = 16 voxels), so with Studio's
grid snap at 5 studs and rotation at 90 degrees the pieces click together like building blocks.
Per zone you get floor blocks, a water block, a fence, fence corner, gate, climbing blocks and props.

Outputs (art/export/penkit/):
    PenKit_All.fbx      every piece, one mesh each (named <Zone>_<Piece>)
    PenKit_setup.lua    Command Bar script: turns the import into ReplicatedStorage.Assets.PenKit
                        and builds the PenWorkshop (piece palette + build plots) in Workspace
    SavePen.lua         Command Bar script: saves a finished pen for the game
    PenKit_palette.png  shared colour texture
    pieces.md           list of every piece
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, 'kit'))

import bpy  # noqa: E402
import lib  # noqa: E402
from lib import Vox, hexc, noise  # noqa: E402
import blocks as B  # noqa: E402
import pens as P  # noqa: E402
import pens20 as Z  # noqa: E402
import roblox_export as RX  # noqa: E402
import dens as D  # noqa: E402

N = 16
TOP = Z.TOP  # pens20 draws with the ground top at z = 16
OUT = os.path.join(ROOT, 'art', 'export', 'penkit')
H = hexc
C = Z.C
CELL_STUDS = 5

# --------------------------------------------------------------------------------------------
# Drawing helpers
# --------------------------------------------------------------------------------------------


def fresh():
    return Vox()


def crop(w, x0, y0, x1, y1, z0=TOP, z1=10 ** 6, dz=-TOP):
    """Keep voxels inside the box and shift them down so the old ground (z = TOP) becomes z = 0."""
    out = Vox()
    for (x, y, z), c in w.d.items():
        if x0 <= x < x1 and y0 <= y < y1 and z0 <= z < z1:
            out.d[(x - x0, y - y0, z + dz)] = c
    return out


class Fence:
    """Patch pens.perimeter so pens20's fence painters draw one straight 16-voxel run along the
    front edge (y = 0 side) of a cell, or an L for a corner (front + left)."""

    def __init__(self, corner=False):
        self.corner = corner

    def __enter__(self):
        self.old = P.perimeter
        corner = self.corner

        def perimeter(x0, y0, size, inset=0, thick=1):
            for x in range(x0, x0 + N):
                for y in range(y0 + inset, y0 + inset + thick):
                    yield x, y, 'f', x - x0
            if corner:
                for x in range(x0 + inset, x0 + inset + thick):
                    for y in range(y0, y0 + N):
                        yield x, y, 'l', y - y0

        P.perimeter = perimeter
        Z.P.perimeter = perimeter
        return self

    def __exit__(self, *a):
        P.perimeter = self.old
        Z.P.perimeter = self.old


def picket(w, x0, y0, size):
    """White picket run with a post every 16 voxels (the original repeats every 13)."""
    white, white_d, rail, cap = H('#fffaf0'), H('#ece3d3'), H('#f2ead9'), H('#ff9fb3')
    for x, y, side, t in P.perimeter(x0, y0, size, inset=1, thick=1):
        if t % 16 == 0:
            for z in range(TOP, TOP + 13):
                w.d[(x, y, z)] = white_d if z == TOP else white
            w.d[(x, y, TOP + 13)] = cap
            continue
        for z in (TOP + 3, TOP + 8):
            w.d[(x, y, z)] = rail
        if t % 3 != 2:
            for z in range(TOP, TOP + 10 + (1 if t % 3 == 0 else 0)):
                w.d[(x, y, z)] = white_d if z == TOP else white


def every16(fn, **kw):
    return lambda w, x, y: fn(w, x, y, every=16, **kw)


# --------------------------------------------------------------------------------------------
# The 20 zones (themes from design pass 4, pens20.py)
# --------------------------------------------------------------------------------------------
# floor: 4 colours (main, dark, light, accent); base: soil under the top; water: (water, ripple)
# fence(w, x, y): one fence run; gate: (post, trim, dots); climb: (cols, top); props: name -> draw(w, x, y)

BLUE = C('#5bbbe9', '#93d8f6')
BROWN = H('#a8744a')


def zone(**k):
    k.setdefault('base', BROWN)
    k.setdefault('water', BLUE)
    k.setdefault('dots', None)
    return k


def flowers_patch(cols=None, seed=1):
    return lambda w, x, y: Z.flowers(w, x + 8, y + 8, 9, cols, seed, r=5)


def rock_p(cols=None, s=4, seed=1):
    return lambda w, x, y: Z.rock(w, x + 8, y + 8, s, cols, seed)


ZONES = [
    zone(key='Garden', floor=Z.GRASS, fence=lambda w, x, y: picket(w, x, y, 80),
         gate=(H('#fffaf0'), H('#ece3d3'), C('#ff9fb3', '#ffd84d', '#ffffff', '#8fb8ff')),
         climb=(C('#a8744a', '#8f6040', '#bf8c5e'), H('#7ccb5c')),
         props={'Hutch': lambda w, x, y: P.hutch(w, x + 6, y + 9), 'Flowers': flowers_patch(),
                'Carrots': lambda w, x, y: [P.carrot(w, x + a, y + b) for a, b in ((4, 5), (9, 10), (12, 4))],
                'Tree': lambda w, x, y: P.tree(w, x + 16, y + 16, seed=2, height=18, rad=9),
                'Pebbles': lambda w, x, y: [Z.rock(w, x + 4 + i * 4, y + 10 - i * 3, 2, C('#e0dcd2', '#cfcac0', '#f0ece4'), i) for i in range(3)]}),
    zone(key='Farm', floor=C('#c9a26a', '#a8744a', '#e0c27a', '#7a5236'),
         fence=every16(Z.fence_rails, post=H('#9a6542'), rail=H('#c08549'), h=12, rails=(4, 8)),
         gate=(H('#9a6542'), H('#c08549'), C('#ef6b62')), water=C('#7a5236', '#8d6444'),
         climb=(C('#f1cf5c', '#dcb340', '#f8df85'), None),
         props={'Trough': lambda w, x, y: Z.trough(w, x + 3, y + 6), 'Sign': lambda w, x, y: Z.sign(w, x + 8, y + 8, H('#ef6b62')),
                'FeedBowl': lambda w, x, y: Z.bowl(w, x + 6, y + 6, H('#ffd84d')),
                'Tufts': lambda w, x, y: [Z.tuft(w, x + 3 + i * 4, y + 5 + (i % 2) * 6, H('#e8c060')) for i in range(3)]}),
    zone(key='Pond', floor=Z.GRASS, fence=lambda w, x, y: P.stone_wall(w, x, y, 80, gate='x'),
         gate=(H('#cfcac0'), H('#e07a4c'), C('#ffb0cf', '#ffd84d')),
         climb=(C('#a7a59d', '#8e8c85', '#bdbbb3'), H('#86b84e')),
         props={'Reeds': lambda w, x, y: Z.reeds(w, x + 8, y + 8, 6, 1), 'Mushroom': lambda w, x, y: P.mushroom(w, x + 8, y + 8, True),
                'Flowers': flowers_patch(seed=6), 'LilyPad': lambda w, x, y: P.lilypad(w, x + 8, y + 8, True)}),
    zone(key='Woodland', floor=C('#8a6a3a', '#a8744a', '#6f9e3e', '#e0703a'),
         fence=every16(Z.fence_rails, post=H('#7a4b31'), rail=H('#9a6542'), h=11, rails=(3, 7), thick=3, cap=H('#86b84e')),
         gate=(H('#7a4b31'), H('#9a6542'), C('#86b84e', '#e0703a')),
         climb=(C('#9a6542', '#7a4b31', '#b5794a'), H('#e6c08a')),
         props={'Stump': lambda w, x, y: Z.big_stump(w, x + 8, y + 8, 16), 'Log': lambda w, x, y: Z.logp(w, x + 2, y + 6, 12),
                'LeafPile': lambda w, x, y: P.leaf_pile(w, x + 8, y + 8), 'Mushroom': lambda w, x, y: P.mushroom(w, x + 8, y + 8, True),
                'Tree': lambda w, x, y: P.tree(w, x + 16, y + 16, seed=7, apples=False, height=20, rad=10)}),
    zone(key='Mountain', floor=C('#a7a59d', '#8e8c85', '#bdbbb3', '#f6f9fc'), base=H('#8e8c85'),
         fence=lambda w, x, y: Z.fence_wall(w, x, y, C('#b5b0a6', '#9a958c', '#cfcac0', '#a7a59d'), h=9, cap=H('#f6f9fc'), seed=5),
         gate=(H('#9a958c'), H('#f6f9fc'), C('#c8a0ff', '#ffffff')),
         climb=(C('#a7a59d', '#8e8c85', '#bdbbb3'), H('#f6f9fc')),
         props={'Pine': lambda w, x, y: P.pine(w, x + 16, y + 16), 'Rock': rock_p(), 'Snowballs': lambda w, x, y: P.snowballs(w, x + 5, y + 5),
                'Flowers': flowers_patch(C('#ffffff', '#c8a0ff'), 3)}),
    zone(key='Savanna', floor=C('#e0c070', '#c9a24a', '#ecd48a', '#c8603a'),
         fence=lambda w, x, y: Z.fence_stakes(w, x, y, C('#b5794a', '#9a6542', '#c9905a'), 9, 13, gap=1, band=((5,), H('#e8c060'))),
         gate=(H('#9a6542'), H('#e8c060'), C('#c8603a')),
         climb=(C('#c8603a', '#a84e2e', '#d87a4a'), None),
         props={'Acacia': lambda w, x, y: Z.palm_acacia(w, x + 22, y + 23), 'Tufts': lambda w, x, y: [Z.tuft(w, x + 4 + i * 4, y + 5 + (i % 2) * 5, H('#d8b050'), 4) for i in range(3)],
                'Rock': rock_p(C('#d87a4a', '#c8603a', '#e8a070'), 3)}),
    zone(key='Jungle', floor=C('#4f9f4a', '#3e8540', '#7a5236', '#66b85a'),
         fence=lambda w, x, y: Z.fence_stakes(w, x, y, C('#a8d06a', '#8ab858', '#c0e080'), 11, 14, gap=1, band=((4, 9), H('#3e8540'))),
         gate=(H('#8ab858'), H('#3e8540'), C('#ff5a8a', '#ffb03a', '#c060ff')),
         climb=(C('#7a5236', '#6b4a32', '#8d6444'), H('#4f9f4a')),
         props={'Palm': lambda w, x, y: Z.palm(w, x + 13, y + 15), 'Bamboo': lambda w, x, y: Z.bamboo(w, x + 7, y + 7, 26),
                'Bush': lambda w, x, y: Z.blob(w, x + 8, y + 8, TOP + 3, 5, 4, 3, C('#3e8540', '#4f9f4a', '#66b85a'), 2, under=False),
                'Flowers': flowers_patch(C('#ff5a8a', '#ffb03a', '#c060ff'), 9)}),
    zone(key='Desert', floor=C('#f2d58f', '#e3c072', '#f8e5b0', '#d8a860'), base=H('#d8a860'),
         fence=lambda w, x, y: Z.fence_wall(w, x, y, C('#e8b878', '#d8a060', '#f0c890'), h=8, seed=8, grout=H('#c08850')),
         gate=(H('#d8a060'), H('#f0c890'), C('#ff9ec4')),
         climb=(C('#e8a868', '#d88a50', '#f0c080'), None),
         props={'Cactus': lambda w, x, y: Z.cactus(w, x + 7, y + 6, 14), 'Bone': lambda w, x, y: Z.bone(w, x + 4, y + 8),
                'Rock': rock_p(C('#e8a868', '#d88a50', '#f0c080'), 3), 'WaterBowl': lambda w, x, y: Z.bowl(w, x + 6, y + 6, H('#5bbbe9'))}),
    zone(key='BambooForest', floor=C('#86b84e', '#6f9e3e', '#c9c0a8', '#a8d06a'),
         fence=lambda w, x, y: Z.fence_stakes(w, x, y, C('#a8d06a', '#7ab04a'), 12, 12, gap=1, band=((3, 8), H('#c08549'))),
         gate=(H('#7ab04a'), H('#c08549'), C('#ffb0cf', '#ffffff')),
         climb=(C('#c08549', '#8f5a35', '#d99d5f'), None),
         props={'Bamboo': lambda w, x, y: [Z.bamboo(w, x + 3 + i * 5, y + 5 + (i % 2) * 5, 22 + i * 2) for i in range(3)],
                'Rock': rock_p(None, 3), 'FoodBowl': lambda w, x, y: Z.bowl(w, x + 6, y + 6, H('#a8d06a')), 'Flowers': flowers_patch(C('#ffb0cf', '#ffffff'), 5)}),
    zone(key='Outback', floor=C('#d87a4a', '#c8603a', '#e8a070', '#8a9a4a'), base=H('#a84e2e'),
         fence=lambda w, x, y: Z.fence_wall(w, x, y, C('#c8603a', '#a84e2e', '#d87a4a'), h=8, seed=10),
         gate=(H('#a84e2e'), H('#e8a070'), C('#ffd84d', '#ff7a5a')),
         climb=(C('#c8603a', '#a84e2e', '#d87a4a'), None),
         props={'Tree': lambda w, x, y: P.tree(w, x + 8, y + 8, seed=11, apples=False, height=16, rad=7),
                'Log': lambda w, x, y: Z.logp(w, x + 1, y + 6, 14, H('#b8865a')), 'Tufts': lambda w, x, y: [Z.tuft(w, x + 4 + i * 4, y + 5 + (i % 2) * 6, H('#8a9a4a'), 4) for i in range(3)],
                'Rock': rock_p(C('#d87a4a', '#c8603a', '#e8a070'), 3)}),
    zone(key='Arctic', floor=C('#f6f9fc', '#dde9f4', '#ffffff'), base=H('#bfe0f3'),
         fence=lambda w, x, y: P.ice_fence(w, x, y, 80, gate='x'),
         gate=(H('#94cde9'), H('#e3f6fd'), C('#ffffff')),
         climb=(C('#e3f6fd', '#bfe6f7', '#ffffff'), H('#ffffff')),
         props={'Pine': lambda w, x, y: P.pine(w, x + 16, y + 16, seed=4), 'Snowballs': lambda w, x, y: P.snowballs(w, x + 5, y + 5),
                'IceRocks': lambda w, x, y: [Z.rock(w, x + 4 + i * 7, y + 8, 2, C('#e3f6fd', '#bfe6f7', '#ffffff'), i) for i in range(2)]}),
    zone(key='Seashore', floor=C('#f2d58f', '#f8e5b0', '#e3c072', '#fbe9df'), base=H('#e3c072'),
         fence=every16(Z.fence_rails, post=H('#c8b8a0'), rail=H('#e0d0b0'), h=12, rails=(5, 9), cap=H('#5a8ab0')),
         gate=(H('#c8b8a0'), H('#5a8ab0'), C('#ffb0cf', '#ffd0a0')),
         climb=(C('#9a958c', '#b5b0a6', '#7a756c'), H('#86b84e')),
         props={'Palm': lambda w, x, y: Z.palm(w, x + 13, y + 15), 'Shells': lambda w, x, y: [Z.shell(w, x + 2 + i * 4, y + 4 + (i % 2) * 6, C('#ffb0cf', '#fbe9df', '#ffd0a0')[i % 3]) for i in range(3)],
                'Sign': lambda w, x, y: Z.sign(w, x + 8, y + 8, H('#5a8ab0'))}),
    zone(key='CoralReef', floor=C('#f2d58f', '#e3c072', '#f8e5b0'), base=H('#e3c072'),
         fence=lambda w, x, y: Z.fence_glass(w, x, y, H('#3f7aa8'), H('#bfe8ff'), h=20, trim=C('#ff7a8a', '#ffb03a', '#ff9ec4')),
         gate=(H('#3f7aa8'), H('#bfe8ff'), C('#ff7a8a', '#ffb03a')),
         climb=(C('#ff9a8a', '#ff7a8a', '#ffb0a0'), None),
         props={'CoralTower': lambda w, x, y: Z.coral_tower(w, x + 8, y + 8, 18, H('#ffb03a')),
                'Coral': lambda w, x, y: [Z.coral(w, x + 3 + i * 5, y + 4 + (i % 2) * 6, C('#ff7a8a', '#c060ff', '#60d0c0')[i], 7, i) for i in range(3)],
                'Shells': lambda w, x, y: [Z.shell(w, x + 2 + i * 4, y + 4 + (i % 2) * 6, H('#ffb0cf')) for i in range(3)],
                'Seaweed': lambda w, x, y: [Z.tuft(w, x + 4 + i * 5, y + 8, H('#4f9f4a'), 6) for i in range(2)]}),
    zone(key='Swamp', floor=C('#6a6a3a', '#5a5a30', '#7a7a48', '#4f9f4a'), base=H('#5a5a30'), water=C('#6a8a5a', '#8aa878'),
         fence=lambda w, x, y: Z.fence_hedge(w, x, y, C('#6b4a32', '#5a3e28', '#7a5a3a'), h=9, thick=3, seed=14),
         gate=(H('#5a3e28'), H('#7a5a3a'), C('#4f9f4a')),
         climb=(C('#7a7a48', '#6a6a3a', '#8a8a58'), H('#4f9f4a')),
         props={'Reeds': lambda w, x, y: Z.reeds(w, x + 8, y + 8, 7, 3), 'Stump': lambda w, x, y: Z.stump(w, x + 8, y + 8, 6),
                'Mushroom': lambda w, x, y: P.mushroom(w, x + 8, y + 8), 'LilyPad': lambda w, x, y: P.lilypad(w, x + 8, y + 8, True)}),
    zone(key='NightHouse', floor=C('#3f5a4a', '#2f4a3a', '#4f6a5a', '#7ae0ff'), base=H('#2f4a3a'),
         fence=lambda w, x, y: Z.fence_hedge(w, x, y, C('#2f4a3a', '#24402e', '#3f5a4a'), h=11, seed=15, dots=C('#fff27a', '#7ae0ff'), dotp=0.06),
         gate=(H('#24402e'), H('#5a4a3a'), C('#fff27a', '#7ae0ff')),
         climb=(C('#5a4a3a', '#4a3a2e', '#7a5a42'), H('#3f5a4a')),
         props={'HollowTree': lambda w, x, y: Z.hollow_tree(w, x + 16, y + 16),
                'Glowshrooms': lambda w, x, y: [Z.glowshroom(w, x + 4 + i * 4, y + 5 + (i % 2) * 6, C('#7ae0ff', '#c88aff', '#8affc0')[i]) for i in range(3)],
                'Lantern': lambda w, x, y: Z.lantern(w, x + 8, y + 8, H('#fff27a')), 'Log': lambda w, x, y: Z.logp(w, x + 2, y + 6, 12, H('#5a4a3a'))}),
    zone(key='DinoValley', floor=C('#4a6a3a', '#3a5a2e', '#5a7a44', '#7a5236'), base=H('#6b4a32'),
         fence=lambda w, x, y: Z.fence_hedge(w, x, y, C('#4f9f4a', '#3e8540', '#66b85a'), h=12, seed=16),
         gate=(H('#fff4e4'), H('#f0e4d0'), C('#7a7a48')),
         climb=(C('#c8b8a0', '#a89880', '#e0d4c0'), H('#7a7a48')),
         props={'Fern': lambda w, x, y: Z.fern(w, x + 8, y + 8), 'Bone': lambda w, x, y: Z.bone(w, x + 4, y + 8),
                'Palm': lambda w, x, y: Z.palm(w, x + 13, y + 15, 22), 'BonePost': lambda w, x, y: Z.bone_post(w, x + 7, y + 7),
                'Rock': rock_p(None, 3)}),
    zone(key='IceAge', floor=C('#dde9f4', '#c8d8e8', '#f6f9fc', '#8a9a7a'), base=H('#94a8b8'),
         fence=every16(Z.fence_rails, post=H('#8aa0b0'), rail=H('#b0c8d8'), h=12, rails=(4, 8), thick=3, cap=H('#ffffff')),
         gate=(H('#8aa0b0'), H('#ffffff'), C('#bfe6f7')),
         climb=(C('#bfe6f7', '#94cde9', '#e3f6fd'), H('#ffffff')),
         props={'TuskArch': lambda w, x, y: Z.tusk_arch(w, x + 15, y + 8), 'Pine': lambda w, x, y: P.pine(w, x + 16, y + 16, seed=5),
                'Rocks': lambda w, x, y: [Z.rock(w, x + 4 + i * 5, y + 8, 2, C('#8a9a7a', '#a7a59d', '#dde9f4'), i) for i in range(2)],
                'Snowballs': lambda w, x, y: P.snowballs(w, x + 5, y + 5)}),
    zone(key='FairyGlade', floor=C('#98dc72', '#7ccb5c', '#b8e890', '#ffb0cf'),
         fence=lambda w, x, y: Z.fairy_fence(w, x, y),
         gate=(H('#f6e7cf'), H('#ff9ec4'), C('#ffffff', '#c88aff', '#fff27a')),
         climb=(C('#a8744a', '#8f6040', '#bf8c5e'), H('#98dc72')),
         props={'Toadstool': lambda w, x, y: Z.toadstool(w, x + 16, y + 16, 14, H('#ef5b4f')),
                'TallToadstool': lambda w, x, y: Z.toadstool(w, x + 16, y + 16, 24, H('#c88aff')),
                'Glowshroom': lambda w, x, y: Z.glowshroom(w, x + 8, y + 8, H('#c88aff')),
                'Flowers': flowers_patch(C('#ff9ec4', '#c88aff', '#fff27a', '#7ae0ff'), 7)}),
    zone(key='Volcano', floor=C('#4a4048', '#3a3238', '#5a5058', '#ff7a3a'), base=H('#2a2428'), water=C('#ff7a3a', '#ffd84d'),
         fence=lambda w, x, y: Z.fence_wall(w, x, y, C('#3a3238', '#2a2428', '#4a4048'), h=9, seed=19, cap=H('#ff7a3a'), capn=0.7),
         gate=(H('#2a2428'), H('#ff7a3a'), C('#ffb03a')),
         climb=(C('#3a3238', '#2a2428', '#4a4048'), H('#5a5058')),
         props={'Crystals': lambda w, x, y: [Z.crystal(w, x + 4 + i * 4, y + 5 + (i % 2) * 5, C('#ff7a3a', '#ffb03a'), 6 + i) for i in range(3)],
                'Rock': rock_p(C('#3a3238', '#ff7a3a', '#2a2428'), 3)}),
    zone(key='SkyIslands', floor=C('#a8e890', '#98dc72', '#c0f0a8', '#fff27a'), base=H('#a8744a'),
         fence=lambda w, x, y: Z.fence_puffs(w, x, y, C('#ffffff', '#eef4ff'), H('#ffd84d'), H('#ffe880')),
         gate=(H('#ffd84d'), H('#ffe880'), C('#ffffff', '#8fb8ff')),
         climb=(C('#ffffff', '#eef4ff', '#ffffff'), None),
         props={'Cloud': lambda w, x, y: Z.cloud(w, x + 8, y + 8, TOP + 8, 7), 'Crystal': lambda w, x, y: Z.crystal(w, x + 8, y + 8, C('#fff27a', '#ffd84d'), 8),
                'Flowers': flowers_patch(C('#c8b8f0', '#ffffff', '#fff27a'), 11)}),
]

# Puffs fences draw posts with pens20.corners at a fixed spot; keep the gate posts out of it.
_old_gate_skip = Z.gate_skip
Z.gate_skip = lambda side, t, gate='f': False


# --------------------------------------------------------------------------------------------
# Pieces
# --------------------------------------------------------------------------------------------

def floor_block(z, seed, accent=False):
    """A full block (16 x 16 x 16): patterned top 3 layers on the zone's soil."""
    cols = z['floor']
    v = Vox()
    for x in range(N):
        for y in range(N):
            n = noise(x, y, 0, 5, seed)
            c = Z.pick(cols, n)
            if len(cols) > 3 and lib._h(x, y, 1, seed) > (0.82 if accent else 0.93):
                c = cols[3]
            for zz in range(N):
                if zz >= N - 3:
                    v.d[(x, y, zz)] = c
                else:
                    d = noise(x + y, zz * 2, x - y, 4, seed + 5)
                    b = z['base']
                    v.d[(x, y, zz)] = tuple(ch * (0.88 if d < 0.35 else (1.08 if d > 0.7 else 1.0)) for ch in b[:3]) + (1,)
    return v


def water_block(z, seed):
    """Full block with a pool on top (water surface 2 voxels below the floor top), so a row of
    them makes a pond and the floor blocks around it form a little bank."""
    v = floor_block(z, seed)
    wc, wl = z['water']
    for x in range(N):
        for y in range(N):
            v.d.pop((x, y, N - 1), None)
            ripple = (x + 2 * y) % 9 == 0 or (3 * x + y) % 13 == 0
            v.d[(x, y, N - 2)] = wl if ripple else wc
            v.d[(x, y, N - 3)] = wc
    return v


def fence_run(z, corner=False):
    w = Vox()
    with Fence(corner):
        z['fence'](w, 0, 0)
    return crop(w, 0, 0, N, N)


def gate(z):
    """Two posts and an arch, with an open middle for the animals' keeper."""
    post, trim, dots = z['gate']
    w = Vox()
    for px in (1, 13):
        w.box(px, 1, 0, px + 2, 4, 20, lambda a, b, c: trim if c in (0, 19) else post)
    for xx in range(1, 15):
        lift = 2 if 4 <= xx < 12 else (1 if 2 <= xx < 14 else 0)
        for zz in range(19, 20 + lift):
            w.box(xx, 1, zz, xx + 1, 4, zz + 1, post if zz < 19 + lift else trim)
        if xx % 2 == 0:
            w.set(xx, 0, 20 + lift, dots[(xx // 2) % len(dots)])
    # low half doors, slightly open
    for xx in list(range(3, 7)) + list(range(9, 13)):
        for zz in range(0, 9):
            if xx % 2 == 1 or zz in (2, 7):
                w.set(xx, 2, zz, trim if zz in (2, 7) else post)
    return w


def climb_block(z, seed, h=16):
    cols, top = z['climb']
    w = Vox()
    Z.cblock(w, 0, 0, 0, cols, seed, top=top, h=h)
    return w


def prop(fn, seed=0):
    random.seed(seed)
    w = Vox()
    fn(w, 0, 0)
    # keep only what is above ground, then fit it in whole cells
    pts = [p for p in w.d if p[2] >= TOP]
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    nx = max(1, math.ceil((max(xs) - min(xs) + 1) / N))
    ny = max(1, math.ceil((max(ys) - min(ys) + 1) / N))
    ox = min(xs) - ((nx * N) - (max(xs) - min(xs) + 1)) // 2
    oy = min(ys) - ((ny * N) - (max(ys) - min(ys) + 1)) // 2
    return crop(w, ox, oy, ox + nx * N, oy + ny * N), (nx, ny)


class KitPiece(RX.Piece):
    """A piece plus the cells it fills. kind: Floor | Water | Fence | Gate | Climb | Prop | Decor."""

    def __init__(self, zone_key, short, vox, kind, cells=(1, 1), join_to=None, **kw):
        super().__init__('%s_%s' % (zone_key, short), vox, folder='PenKit', **kw)
        self.zone = zone_key
        self.short = short
        self.kind = kind
        self.join_to = join_to  # another piece's name: this mesh goes inside that piece's Model
        zs = max(p[2] for p in self.d) + 1
        self.cells = (cells[0], cells[1], cells[2] if len(cells) > 2 else max(1, math.ceil(zs / N)))
        assert min(p[0] for p in self.d) >= 0 and max(p[0] for p in self.d) < cells[0] * N, self.name
        assert min(p[1] for p in self.d) >= 0 and max(p[1] for p in self.d) < cells[1] * N, self.name
        assert min(p[2] for p in self.d) >= 0, self.name

    def cell_size(self):
        """Roblox Size (X, Y, Z) of the cell box, in studs."""
        cx, cy, cz = self.cells
        return (cx * CELL_STUDS, cz * CELL_STUDS, cy * CELL_STUDS)

    def mesh_offset(self):
        """Mesh centre relative to the cell box centre, in Roblox studs."""
        V = RX.VOXEL_STUDS
        mc = self.centre
        cc = (self.cells[0] * N / 2, self.cells[1] * N / 2, self.cells[2] * N / 2)
        dx, dy, dz = ((a - b) * V for a, b in zip(mc, cc))
        return (dx, dz, -dy)


SMALL = {'Flowers', 'Carrots', 'Pebbles', 'Tufts', 'Shells', 'LilyPad', 'LeafPile', 'Bone', 'Seaweed', 'FeedBowl',
         'FoodBowl', 'WaterBowl', 'IceRocks', 'Rocks', 'Glowshrooms', 'Glowshroom'}


def premium():
    """Clear glass walls for any zone: a gold frame Model with a see-through pane inside it."""
    out = []
    for short, (frame, pane) in (('GlassWall', D.glass_wall()), ('GlassCorner', D.glass_wall(corner=True)),
                                 ('GlassGate', D.glass_gate())):
        f = KitPiece('Premium', short, frame, 'Gate' if short == 'GlassGate' else 'Fence', collide='box')
        out.append(f)
        out.append(KitPiece('Premium', short + 'Pane', pane, 'Pane', f.cells, join_to=f.name, collide='box', transparency=0.6))
    return out


def kit():
    pieces = []
    den_vox = D.dens()
    for zi, z in enumerate(ZONES):
        k = z['key']
        s = (zi + 1) * 1000
        pieces.append(KitPiece(k, 'Floor', floor_block(z, s + 1), 'Floor', collide='box'))
        pieces.append(KitPiece(k, 'Floor2', floor_block(z, s + 2, accent=True), 'Floor', collide='box'))
        pieces.append(KitPiece(k, 'Water', water_block(z, s + 3), 'Water', collide='box'))
        pieces.append(KitPiece(k, 'Fence', fence_run(z), 'Fence', collide='box'))
        pieces.append(KitPiece(k, 'FenceCorner', fence_run(z, corner=True), 'Fence', collide='box'))
        pieces.append(KitPiece(k, 'Gate', gate(z), 'Gate', collide='none'))
        pieces.append(KitPiece(k, 'Climb', climb_block(z, s + 4), 'Climb', collide='box'))
        pieces.append(KitPiece(k, 'ClimbHalf', climb_block(z, s + 5, h=8), 'Climb', collide='box'))
        pieces.append(KitPiece(k, 'Den', den_vox[k], 'Den', collide='box'))
        for i, (name, fn) in enumerate(z['props'].items()):
            vox, cells = prop(fn, s + 10 + i)
            kind = 'Decor' if name in SMALL else 'Prop'
            pieces.append(KitPiece(k, name, vox, kind, cells, collide='none'))
    pieces += premium()
    return pieces


# --------------------------------------------------------------------------------------------
# Example pen (the Garden "Cosy" design from pass 4, built only from kit pieces)
# --------------------------------------------------------------------------------------------
# Cells are (column, row) inside the 5 x 5 plot. Column 0 is the west side (-X), row 0 the north
# side (-Z). The visitors' path runs along the east side (+X), so the gate goes there.
# Turn = how many 90 degree turns (anticlockwise seen from above) from the piece's default.
# Default: a fence runs along the cell's +Z side; a corner covers +Z and -X.

def example_pen():
    items = []
    for c in range(5):
        for r in range(5):
            items.append(('Garden_Floor2' if (c + r * 3) % 5 == 0 else 'Garden_Floor', c, r, 0, 0))
    # fences on the outer edge of the edge cells
    for i in range(1, 4):
        items.append(('Garden_Fence', i, 0, 1, 2))   # north edge (-Z)
        items.append(('Garden_Fence', i, 4, 1, 0))   # south edge (+Z)
        items.append(('Garden_Fence', 0, i, 1, 3))   # west edge (-X)
        if i != 2:
            items.append(('Garden_Fence', 4, i, 1, 1))  # east edge (+X), gate in the middle
    items.append(('Garden_Gate', 4, 2, 1, 1))
    items.append(('Garden_FenceCorner', 0, 4, 1, 0))  # south-west
    items.append(('Garden_FenceCorner', 4, 4, 1, 1))  # south-east
    items.append(('Garden_FenceCorner', 4, 0, 1, 2))  # north-east
    items.append(('Garden_FenceCorner', 0, 0, 1, 3))  # north-west
    # climbing steps along the back (west) wall
    for r, h in ((0, 1), (1, 2), (2, 1), (3, 1)):
        for lvl in range(h):
            items.append(('Garden_Climb', 0, r, 1 + lvl, 0))
    items.append(('Garden_Hutch', 2, 0, 1, 0))
    items.append(('Garden_Flowers', 2, 3, 1, 0))
    items.append(('Garden_Carrots', 3, 2, 1, 0))
    items.append(('Garden_Pebbles', 1, 4, 1, 0))
    return items


# --------------------------------------------------------------------------------------------
# Studio scripts
# --------------------------------------------------------------------------------------------

def lua_vec(v):
    return 'Vector3.new(%s)' % ', '.join(('%.4f' % x).rstrip('0').rstrip('.') or '0' for x in v)


def write_setup(pieces, path):
    zone_order = [z['key'] for z in ZONES] + ['Premium']
    lines = [
        '-- Tiny Zoo PEN KIT setup. GENERATED by blender/build_penkit.py.',
        '-- 1. Import PenKit_All.fbx with Import 3D (Merge Meshes unticked).',
        '-- 2. Select the imported model in the Explorer.',
        '-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.',
        '-- Puts every piece in ReplicatedStorage > Assets > PenKit and builds Workspace > PenWorkshop',
        '-- (a palette of every piece plus build plots). Your build plots are kept if they already exist.',
        'local CELL = %d' % CELL_STUDS,
        'local ZONES = { %s }' % ', '.join('"%s"' % k for k in zone_order),
        'local SPECS = {',
    ]
    for p in pieces:
        lines.append('\t["%s"] = { Zone = "%s", Short = "%s", Kind = "%s", Size = %s, Cell = %s, Offset = %s, Collide = %s, Transparency = %s%s },' % (
            p.name, p.zone, p.short, p.kind, lua_vec(p.size_studs()), lua_vec(p.cell_size()), lua_vec(p.mesh_offset()),
            'true' if p.collide != 'none' else 'false', p.transparency, (', JoinTo = "%s"' % p.join_to) if p.join_to else ''))
    lines.append('}')
    lines.append('local ORDER = { %s }' % ', '.join('"%s"' % p.name for p in pieces))
    lines.append('local EXAMPLE = {')
    for name, c, r, lvl, turn in example_pen():
        lines.append('\t{ "%s", %d, %d, %d, %d },' % (name, c, r, lvl, turn))
    lines.append('}')
    lines.append(SETUP_BODY)
    with open(path, 'w', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')


SETUP_BODY = r'''
local Selection = game:GetService("Selection")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local imported = Selection:Get()[1]
assert(imported, "Select the imported PenKit_All model in the Explorer first")

local function folder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

-- 1. Turn every mesh into a kit piece: a Model whose PrimaryPart "Cell" is an invisible box
--    exactly the size of the cells it fills, so pieces snap together on a 5 stud grid.
local meshes = {}
for _, part in imported:GetDescendants() do
	if part:IsA("MeshPart") and SPECS[part.Name] and not meshes[part.Name] then
		meshes[part.Name] = part
	end
end
local kit = Instance.new("Folder")
kit.Name = "PenKit"
local missing = {}
local count = 0
for _, name in ORDER do
	local spec = SPECS[name]
	local mesh = meshes[name]
	if not mesh then
		table.insert(missing, name)
		continue
	end
	count += 1
	if spec.JoinTo then
		-- a second mesh (like a glass pane) that lives inside another piece's Model
		local parentSpec = SPECS[spec.JoinTo]
		local owner = parentSpec and kit:FindFirstChild(parentSpec.Zone) and kit[parentSpec.Zone]:FindFirstChild(spec.JoinTo)
		if owner then
			mesh.Size = spec.Size
			mesh.Anchored = true
			mesh.CanCollide = spec.Collide
			mesh.CanQuery = true
			mesh.CanTouch = false
			mesh.CastShadow = false
			mesh.Transparency = spec.Transparency
			mesh.Material = Enum.Material.Glass
			mesh.CollisionFidelity = Enum.CollisionFidelity.Box
			mesh.CFrame = owner.PrimaryPart.CFrame * CFrame.new(spec.Offset)
			mesh.Parent = owner
		end
		continue
	end
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("PenKit", true)
	model:SetAttribute("Zone", spec.Zone)
	model:SetAttribute("Kind", spec.Kind)
	local cell = Instance.new("Part")
	cell.Name = "Cell"
	cell.Size = spec.Cell
	cell.Transparency = 1
	cell.Anchored = true
	cell.CanCollide = false
	cell.CanTouch = false
	-- Floor, water and climb blocks are solid boxes: anything dragged onto them lands on the grid.
	cell.CanQuery = spec.Kind == "Floor" or spec.Kind == "Water" or spec.Kind == "Climb"
	cell.CFrame = CFrame.new(0, spec.Cell.Y / 2, 0)
	cell.Parent = model
	mesh.Size = spec.Size
	mesh.Anchored = true
	mesh.CanCollide = spec.Collide
	mesh.CanQuery = true
	mesh.CanTouch = false
	mesh.CollisionFidelity = Enum.CollisionFidelity.Box
	mesh.Material = Enum.Material.SmoothPlastic
	mesh.CFrame = cell.CFrame * CFrame.new(spec.Offset)
	mesh.Parent = model
	model.PrimaryPart = cell
	model.Parent = folder(kit, spec.Zone)
end
local assets = folder(ReplicatedStorage, "Assets")
local old = assets:FindFirstChild("PenKit")
if old then
	old:Destroy()
end
kit.Parent = assets
imported:Destroy()

-- 2. The workshop: a palette with one row of pieces per zone, and build plots.
local WORKSHOP_ORIGIN = Vector3.new(-400, 0, 0) -- far west of the zoo, never in the game
local workshop = Workspace:FindFirstChild("PenWorkshop")
if not workshop then
	workshop = Instance.new("Model")
	workshop.Name = "PenWorkshop"
	workshop.Parent = Workspace
end

local function slab(name, size, pos, color, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = pos
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function label(part, text, face)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Top
	gui.PixelsPerStud = 20
	gui.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = Color3.fromRGB(90, 60, 40)
	t.Parent = gui
end

-- piece origin = the cell's bottom-west-north corner (min X, min Y, min Z)
local function place(template, corner, turn)
	local m = template:Clone()
	local size = template.PrimaryPart.Size
	local sx, sz = size.X, size.Z
	if turn % 2 == 1 then
		sx, sz = sz, sx
	end
	m:PivotTo(CFrame.new(corner + Vector3.new(sx / 2, size.Y / 2, sz / 2)) * CFrame.Angles(0, math.rad(90 * turn), 0))
	return m
end

local oldPalette = workshop:FindFirstChild("Palette")
if oldPalette then
	oldPalette:Destroy()
end
local palette = Instance.new("Model")
palette.Name = "Palette"
local ROW = 4 * CELL -- each zone row is 4 cells deep
local rows = #ZONES
local width = 28 * 2 * CELL
local paletteOrigin = WORKSHOP_ORIGIN + Vector3.new(0, 0, 0)
slab("PaletteFloor", Vector3.new(width, 1, rows * ROW), paletteOrigin + Vector3.new(width / 2, -0.5, rows * ROW / 2),
	Color3.fromRGB(235, 225, 205), palette)
for zi, zoneKey in ZONES do
	local zoneFolder = kit:FindFirstChild(zoneKey)
	local row = Instance.new("Model")
	row.Name = string.format("%02d_%s", zi, zoneKey)
	local z0 = (zi - 1) * ROW + CELL
	local sign = slab("Sign", Vector3.new(4 * CELL, 0.2, 2 * CELL), paletteOrigin + Vector3.new(-2 * CELL - 2, 0.1, z0 + CELL),
		Color3.fromRGB(255, 236, 200), row)
	label(sign, string.format("%d. %s", zi, zoneKey))
	local x = CELL
	for _, name in ORDER do
		local spec = SPECS[name]
		local template = zoneFolder and zoneFolder:FindFirstChild(name)
		if spec.Zone == zoneKey and template and not spec.JoinTo then
			local m = place(template, paletteOrigin + Vector3.new(x, 0, z0), 0)
			m.Name = spec.Short
			m.Parent = row
			x += template.PrimaryPart.Size.X + CELL
		end
	end
	row.Parent = palette
end
palette.Parent = workshop

-- Build plots: each is a Model holding a 5 x 5 base. Build on the base, keep every piece inside
-- the plot's Model, then select the plot and run SavePen.lua. Existing plots are never replaced.
local plots = workshop:FindFirstChild("Plots")
if not plots then
	plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = workshop
end
local PLOT_NAMES = { "Example", "Garden", "Spare1", "Spare2" }
for i, plotName in PLOT_NAMES do
	if plots:FindFirstChild(plotName) then
		continue
	end
	local plot = Instance.new("Model")
	plot.Name = plotName
	-- plots sit side by side, south of the palette, 3 cells apart
	local corner = WORKSHOP_ORIGIN + Vector3.new((i - 1) * 8 * CELL, 0, -10 * CELL)
	local base = slab("PenBase", Vector3.new(5 * CELL, 1, 5 * CELL), corner + Vector3.new(2.5 * CELL, -0.5, 2.5 * CELL),
		Color3.fromRGB(170, 120, 80), plot)
	base.Transparency = 0.3
	plot.PrimaryPart = base
	-- the visitors' path runs along the east side (+X), as on the Garden plot in the zoo
	local path = slab("PathSide", Vector3.new(CELL, 0.2, 5 * CELL), corner + Vector3.new(5.5 * CELL, 0.1, 2.5 * CELL),
		Color3.fromRGB(240, 200, 130), plot)
	path.CanQuery = false
	path.CanCollide = false
	label(path, "Visitors' path", Enum.NormalId.Top)
	local name = slab("NameSign", Vector3.new(5 * CELL, 0.2, CELL), corner + Vector3.new(2.5 * CELL, 0.1, 5.5 * CELL),
		Color3.fromRGB(255, 236, 200), plot)
	name.CanQuery = false
	name.CanCollide = false
	label(name, plotName)
	if plotName == "Example" then
		for _, item in EXAMPLE do
			local pieceName, c, r, lvl, turn = item[1], item[2], item[3], item[4], item[5]
			local spec = SPECS[pieceName]
			local template = spec and kit:FindFirstChild(spec.Zone) and kit[spec.Zone]:FindFirstChild(pieceName)
			if template then
				local m = place(template, corner + Vector3.new(c * CELL, lvl * CELL, r * CELL), turn)
				m.Parent = plot
			end
		end
	end
	plot.Parent = plots
end

ChangeHistoryService:SetWaypoint("Tiny Zoo pen kit")
Selection:Set({ plots })
print(("[TinyZoo] Pen kit ready: %d pieces in ReplicatedStorage > Assets > PenKit, palette and plots in Workspace > PenWorkshop. Missing: %s"):format(
	count, #missing > 0 and table.concat(missing, ", ") or "none"))
'''

SAVE_PEN = r'''-- Tiny Zoo: SAVE A PEN. Select your plot (Workspace > PenWorkshop > Plots > <name>), paste this
-- whole file into the Command Bar and press Ctrl+Enter. It copies the pen into
-- ReplicatedStorage > Assets > PenDesigns > <name>. A design named "Garden" replaces the Garden
-- pen in the zoo next time you press Play. Press Ctrl+S afterwards to keep it.
local Selection = game:GetService("Selection")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CELL = 5

local plot = Selection:Get()[1]
if plot and not plot:FindFirstChild("PenBase") then
	plot = plot:FindFirstAncestorWhichIsA("Model")
	while plot and not plot:FindFirstChild("PenBase") do
		plot = plot.Parent and plot.Parent:FindFirstAncestorWhichIsA("Model")
	end
end
assert(plot and plot:FindFirstChild("PenBase"), "Select your plot (the Model with a PenBase inside) first")
local base = plot.PenBase

local copy = Instance.new("Model")
copy.Name = plot.Name
local baseCopy = base:Clone()
baseCopy.Parent = copy
copy.PrimaryPart = baseCopy
local pieces, outside, offGrid = 0, 0, 0
for _, child in plot:GetChildren() do
	if child:IsA("Model") and child.PrimaryPart then
		pieces += 1
		local rel = base.CFrame:PointToObjectSpace(child.PrimaryPart.Position)
		if math.abs(rel.X) > 2.5 * CELL or math.abs(rel.Z) > 2.5 * CELL then
			outside += 1
		end
		local s = child.PrimaryPart.Size
		local function bad(v, size)
			local edge = v - size / 2
			return math.abs(edge / CELL - math.round(edge / CELL)) > 0.05
		end
		local sx, sz = s.X, s.Z
		local _, yaw = child.PrimaryPart.CFrame:ToOrientation()
		if math.abs(math.sin(yaw)) > 0.5 then
			sx, sz = sz, sx
		end
		if bad(rel.X + 2.5 * CELL, sx) or bad(rel.Z + 2.5 * CELL, sz) then
			offGrid += 1
		end
		child:Clone().Parent = copy
	end
end
local assets = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder", ReplicatedStorage)
assets.Name = "Assets"
local designs = assets:FindFirstChild("PenDesigns")
if not designs then
	designs = Instance.new("Folder")
	designs.Name = "PenDesigns"
	designs.Parent = assets
end
local old = designs:FindFirstChild(copy.Name)
if old then
	old:Destroy()
end
copy.Parent = designs
game:GetService("ChangeHistoryService"):SetWaypoint("Save pen " .. copy.Name)
print(("[TinyZoo] Saved pen \"%s\": %d pieces.%s%s Press Ctrl+S to keep it."):format(copy.Name, pieces,
	outside > 0 and (" WARNING: %d pieces are outside the 5 x 5 plot."):format(outside) or "",
	offGrid > 0 and (" WARNING: %d pieces are off the 5 stud grid (turn grid snap on and nudge them)."):format(offGrid) or ""))
'''


# --------------------------------------------------------------------------------------------
# Build
# --------------------------------------------------------------------------------------------

def main():
    preview = '--preview' in sys.argv
    os.makedirs(OUT, exist_ok=True)
    lib.reset()
    pieces = kit()
    palette = RX.Palette()
    for p in pieces:
        for c in p.d.values():
            palette.get(c)
    pal_path = os.path.join(OUT, 'PenKit_palette.png')
    palette.save(pal_path)
    mat = RX.make_material('TinyZooPenKit', pal_path)
    objects = {}
    rows = []
    for i, p in enumerate(pieces):
        ob, tris = RX.build_object(p, palette, mat, location=((i % 12) * 30.0, (i // 12) * 30.0, 0))
        objects[p.name] = ob
        rows.append((p, tris))
        assert tris <= 20000, '%s has %d triangles' % (p.name, tris)
    RX.export_fbx(list(objects.values()), os.path.join(OUT, 'PenKit_All.fbx'))
    write_setup(pieces, os.path.join(OUT, 'PenKit_setup.lua'))
    with open(os.path.join(OUT, 'SavePen.lua'), 'w', newline='\r\n') as f:
        f.write(SAVE_PEN)
    with open(os.path.join(OUT, 'pieces.md'), 'w') as f:
        f.write('| Zone | Piece | Kind | Cells (W x D x H) | Triangles |\n| --- | --- | --- | --- | --- |\n')
        for p, t in rows:
            if p.join_to:
                continue
            f.write('| %s | %s | %s | %d x %d x %d | %d |\n' % (p.zone, p.short, p.kind, p.cells[0], p.cells[1], p.cells[2], t))
    print('pieces:', len(pieces), 'colours:', len(palette.colours), 'triangles:', sum(t for _, t in rows))
    if preview:
        render_previews(pieces, objects)


def render_previews(pieces, objects):
    s = bpy.context.scene
    for ob in objects.values():
        ob.hide_render = True
    V = RX.VOXEL_STUDS
    CS = CELL_STUDS
    by = {p.name: p for p in pieces}

    def put(p, cx, cy, cz, turn=0):
        """cx, cy, cz: cell corner (Blender axes, in cells); turn: 90 degree turns about the cell centre"""
        src = objects[p.name]
        ob = bpy.data.objects.new(p.name + '_i', src.data)
        w, d, h = p.cells
        if turn % 2:
            w, d = d, w
        centre = ((cx + w / 2) * CS, (cy + d / 2) * CS, (cz + h / 2) * CS)
        # mesh offset from cell centre, in Blender axes, turned
        mc = p.centre
        off = [(mc[0] - p.cells[0] * N / 2) * V, (mc[1] - p.cells[1] * N / 2) * V, (mc[2] - p.cells[2] * N / 2) * V]
        a = turn * math.pi / 2
        ox = off[0] * math.cos(a) - off[1] * math.sin(a)
        oy = off[0] * math.sin(a) + off[1] * math.cos(a)
        ob.location = (centre[0] + ox, centre[1] + oy, centre[2] + off[2])
        ob.rotation_euler = (0, 0, a)
        s.collection.objects.link(ob)
        return ob

    s.render.engine = 'CYCLES'
    s.cycles.samples = 16
    s.cycles.use_denoising = True
    s.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('W'); s.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = hexc('#f6efe0')
    sd = bpy.data.lights.new('Sun', 'SUN'); sd.energy = 3.2; sd.angle = math.radians(12)
    so = bpy.data.objects.new('Sun', sd); so.rotation_euler = [math.radians(a) for a in (50, 0, 32)]
    s.collection.objects.link(so)

    placed = []
    # Sheet: every piece, one zone per row (Blender y goes up the sheet)
    zone_keys = [z['key'] for z in ZONES]
    for zi, k in enumerate(zone_keys):
        x = 0
        for p in pieces:
            if p.zone == k:
                placed.append(put(p, x, -zi * 4, 0))
                x += p.cells[0] + 1
    # Example pen next to the sheet, using the same layout the setup script builds.
    # Studio cell (c, r) with r growing to +Z maps to Blender (c, -r); turn sign flips too.
    ex0 = (40, -6)
    for name, c, r, lvl, turn in example_pen():
        p = by[name]
        w_, d_ = p.cells[0], p.cells[1]
        if turn % 2:
            w_, d_ = d_, w_
        # Studio corner (c, r) is min X, min Z = Blender min x, max y
        bx = ex0[0] + c
        byy = ex0[1] - r - d_
        placed.append(put(p, bx, byy, lvl, turn % 4))

    only = os.environ.get('PENKIT_ONLY')  # e.g. PENKIT_ONLY=dens,glass renders just those previews

    def shot(path, target, ortho, elev=40, azim=-35, res=(2000, 1300)):
        if only and not any(o in os.path.basename(path) for o in only.split(',')):
            return
        s.render.resolution_x, s.render.resolution_y = res
        lib.camera(target, dist=600, elev=elev, azim=azim, ortho=ortho)
        s.render.filepath = path
        bpy.ops.render.render(write_still=True)

    shot(os.path.join(OUT, 'preview_example_pen.png'), ((ex0[0] + 2.5) * CS, (ex0[1] - 1.5) * CS, 3), 42, elev=38, azim=-55, res=(1600, 1200))
    # zone sheets, 5 zone rows each, looking straight along the rows
    for g in range(4):
        cy = -(g * 5 + 2) * 4 * CS + CS
        shot(os.path.join(OUT, 'preview_kit_%d.png' % (g + 1)), (15 * CS, cy, 4), 160, elev=42, azim=0, res=(2200, 1250))

    # --- sleeping dens: one per zone, each on its zone's floor block, 5 per row
    glass_mat = bpy.data.materials.new('PreviewGlass')
    glass_mat.use_nodes = True
    bs = glass_mat.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value = hexc('#d8f2ff')
    bs.inputs['Alpha'].default_value = 0.3
    for ob in placed:
        ob.hide_render = True
    shown = []
    D0 = (80, 0)
    labels = []
    for zi, k in enumerate(zone_keys):
        c, r = zi % 5, zi // 5
        bx, byy = D0[0] + c * 3, D0[1] - r * 4
        shown.append(put(by[k + '_Floor'], bx, byy, -1))
        shown.append(put(by[k + '_Den'], bx, byy, 0))
        labels.append((k, ((bx + 0.5) * CS, (byy - 0.05) * CS, -CS)))
    path = os.path.join(OUT, 'preview_dens.png')
    if not only or 'dens' in only:
        tiles = []
        for zi, k in enumerate(zone_keys):
            for ob in shown:
                ob.hide_render = not ob.name.startswith(k + '_')
            c, r = zi % 5, zi // 5
            bx, byy = D0[0] + c * 3, D0[1] - r * 4
            tile = os.path.join(OUT, '_tile.png')
            shot(tile, ((bx + 0.5) * CS, (byy + 0.5) * CS, 1.5), 13, elev=30, azim=-30, res=(520, 560))
            from PIL import Image
            tiles.append((k, Image.open(tile).convert('RGB')))
        os.remove(os.path.join(OUT, '_tile.png'))
        make_sheet(path, tiles)
    for ob in shown:
        ob.hide_render = True

    # --- premium glass walls on the example Garden pen
    G0 = (120, -6)
    swap = {'Garden_Fence': 'Premium_GlassWall', 'Garden_FenceCorner': 'Premium_GlassCorner', 'Garden_Gate': 'Premium_GlassGate'}
    for name, c, r, lvl, turn in example_pen():
        names_ = [swap.get(name, name)]
        if names_[0].startswith('Premium_'):
            names_.append(names_[0] + 'Pane')
        for nm in names_:
            p = by[nm]
            w_, d_ = p.cells[0], p.cells[1]
            if turn % 2:
                w_, d_ = d_, w_
            ob = put(p, G0[0] + c, G0[1] - r - d_, lvl, turn % 4)
            if nm.endswith('Pane'):
                ob.material_slots[0].link = 'OBJECT'
                ob.material_slots[0].material = glass_mat
    shot(os.path.join(OUT, 'preview_glass_pen.png'), ((G0[0] + 2.5) * CS, (G0[1] - 1.5) * CS, 3), 42, elev=38, azim=-55, res=(1600, 1200))


def make_sheet(path, tiles, cols=5):
    from PIL import Image, ImageDraw, ImageFont
    tw, th = tiles[0][1].size
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new('RGB', (tw * cols, (th + 50) * rows + 90), (246, 239, 224))
    dr = ImageDraw.Draw(sheet)
    font = big = ImageFont.load_default()
    for f in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'):
        if os.path.exists(f):
            font, big = ImageFont.truetype(f, 30), ImageFont.truetype(f, 44)
            break
    dr.text((30, 22), 'Sleeping dens: one per zone (1 block, doorway on the front)', fill=(90, 60, 40), font=big)
    pretty = {'BambooForest': 'Bamboo Forest', 'CoralReef': 'Coral Reef', 'NightHouse': 'Night House',
              'DinoValley': 'Dino Valley', 'IceAge': 'Ice Age', 'FairyGlade': 'Fairy Glade', 'SkyIslands': 'Sky Islands'}
    for i, (k, im) in enumerate(tiles):
        x, y = (i % cols) * tw, 90 + (i // cols) * (th + 50)
        sheet.paste(im, (x, y))
        t = '%d. %s' % (i + 1, pretty.get(k, k))
        dr.text((x + (tw - dr.textlength(t, font=font)) / 2, y + th + 4), t, fill=(90, 60, 40), font=font)
    sheet.save(path)


def add_labels(path, names):
    from PIL import Image, ImageDraw, ImageFont
    im = Image.open(path).convert('RGB')
    dr = ImageDraw.Draw(im)
    font = None
    for f in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'):
        if os.path.exists(f):
            font = ImageFont.truetype(f, 30)
            break
    font = font or ImageFont.load_default()
    pretty = {'BambooForest': 'Bamboo Forest', 'CoralReef': 'Coral Reef', 'NightHouse': 'Night House',
              'DinoValley': 'Dino Valley', 'IceAge': 'Ice Age', 'FairyGlade': 'Fairy Glade', 'SkyIslands': 'Sky Islands'}
    for i, (k, (x, y)) in enumerate(names):
        t = '%d. %s' % (i + 1, pretty.get(k, k))
        w = dr.textlength(t, font=font)
        dr.text((x - w / 2, y + 8), t, fill=(90, 60, 40), font=font)
    im.save(path)


if __name__ == '__main__':
    main()
