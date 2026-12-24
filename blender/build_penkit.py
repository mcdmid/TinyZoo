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
import props_v3 as V3  # noqa: E402
import platforms as PL  # noqa: E402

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


def lily_pads(w, x, y, swamp=False):
    """Little decor for pools (Cam, 18 Dec: the old one was a lone 1-voxel flower, its pad sat
    below the ground and was cropped off). A big round pad with a notch and leaf veins, a small
    pad beside it, and a layered water-lily flower: white-pink outer petals, rosy inner petals
    and a sunny middle. Everything sits on the ground/water top (z = TOP)."""
    leaf, leaf_d, leaf_l, vein = ((H('#6fa84a'), H('#5a8f3c'), H('#8cc45e'), H('#4f7f35')) if swamp else
                                  (H('#68c25a'), H('#4fa547'), H('#8ad872'), H('#3f8f3d')))

    def pad(cx, cy, r, notch_dir, top=TOP):
        for dx in range(-int(r) - 1, int(r) + 2):
            for dy in range(-int(r) - 1, int(r) + 2):
                d = math.hypot(dx, dy)
                if d > r:
                    continue
                ang = math.atan2(dy, dx)
                diff = abs((ang - notch_dir + math.pi) % (2 * math.pi) - math.pi)
                if diff < 0.32 and d > 0.8:
                    continue  # the classic notch, a slim wedge to the middle
                rim = d > r - 1.1
                # radial veins every ~45 degrees
                rel = (ang - notch_dir) % (math.pi / 3)
                on_vein = d > 1.5 and not rim and min(rel, math.pi / 3 - rel) * d < 0.5
                col = leaf_d if rim else (vein if on_vein else (leaf_l if (dx + dy) % 5 == 0 and d < r - 2 else leaf))
                w.d[(cx + dx, cy + dy, top)] = col
                if rim and (dx * 3 + dy * 5) % 7 == 0:
                    w.d[(cx + dx, cy + dy, top + 1)] = leaf_d  # a gently curled edge here and there

    pad(x - 1, y - 1, 6.3, 0.9)
    pad(x + 5, y + 5, 3.3, 3.6)
    # the flower on the big pad
    fx, fy, z = x - 3, y - 3, TOP + 1
    outer, outer_d, inner, middle, middle_d = H('#fff3f7'), H('#ffc4d8'), H('#ff7eaa'), H('#ffd84d'), H('#f2b632')
    # four outer petals in a plus, four between them one step up, then a rosy cup and a sunny middle
    for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
        w.d[(fx + dx, fy + dy, z)] = outer_d
        w.d[(fx + dx + (dx > 0) - (dx < 0), fy + dy + (dy > 0) - (dy < 0), z)] = outer_d
        w.d[(fx + dx, fy + dy, z + 1)] = outer
    for dx, dy in ((-1, -1), (1, 1), (-1, 1), (1, -1)):
        w.d[(fx + dx, fy + dy, z)] = outer
        w.d[(fx + dx, fy + dy, z + 1)] = outer
        w.d[(fx + 2 * dx, fy + 2 * dy, z + 1)] = outer_d
    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (0, 0)):
        for zz in (z, z + 1, z + 2):
            w.d[(fx + dx, fy + dy, zz)] = inner
    w.d[(fx, fy, z + 2)] = middle_d
    w.d[(fx, fy, z + 3)] = middle
    # a closed bud on the small pad
    for zz in range(TOP + 1, TOP + 3):
        w.d[(x + 5, y + 5, zz)] = inner
    w.d[(x + 5, y + 5, TOP + 3)] = outer


def rock_p(cols=None, s=4, seed=1):
    return lambda w, x, y: Z.rock(w, x + 8, y + 8, s, cols, seed)


ZONES = [
    zone(key='Garden', floor=Z.GRASS, fence=lambda w, x, y: picket(w, x, y, 80),
         gate=(H('#fffaf0'), H('#ece3d3'), C('#ff9fb3', '#ffd84d', '#ffffff', '#8fb8ff')),
         climb=(C('#a8744a', '#8f6040', '#bf8c5e'), H('#7ccb5c')),
         props={'Hutch': lambda w, x, y: P.hutch(w, x + 6, y + 9), 'Flowers': flowers_patch(),
                'Carrots': lambda w, x, y: [P.carrot(w, x + a, y + b) for a, b in ((4, 5), (9, 10), (12, 4))],
                'Tree': lambda w, x, y: P.tree(w, x + 16, y + 16, seed=2, height=26, rad=9),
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
                'Flowers': flowers_patch(seed=6), 'LilyPad': lambda w, x, y: lily_pads(w, x + 8, y + 8)}),
    zone(key='Woodland', floor=C('#8a6a3a', '#a8744a', '#6f9e3e', '#e0703a'),
         fence=every16(Z.fence_rails, post=H('#7a4b31'), rail=H('#9a6542'), h=11, rails=(3, 7), thick=3, cap=H('#86b84e')),
         gate=(H('#7a4b31'), H('#9a6542'), C('#86b84e', '#e0703a')),
         climb=(C('#9a6542', '#7a4b31', '#b5794a'), H('#e6c08a')),
         props={'Stump': lambda w, x, y: Z.big_stump(w, x + 8, y + 8, 16), 'Log': lambda w, x, y: Z.logp(w, x + 2, y + 6, 12),
                'LeafPile': lambda w, x, y: P.leaf_pile(w, x + 8, y + 8), 'Mushroom': lambda w, x, y: P.mushroom(w, x + 8, y + 8, True),
                'Tree': lambda w, x, y: P.tree(w, x + 16, y + 16, seed=7, apples=False, height=28, rad=10)}),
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
         props={'Acacia': lambda w, x, y: Z.palm_acacia(w, x + 22, y + 23, base=0), 'Tufts': lambda w, x, y: [Z.tuft(w, x + 4 + i * 4, y + 5 + (i % 2) * 5, H('#d8b050'), 4) for i in range(3)],
                'Rock': rock_p(C('#d87a4a', '#c8603a', '#e8a070'), 3)}),
    zone(key='Jungle', floor=C('#4f9f4a', '#3e8540', '#7a5236', '#66b85a'),
         fence=lambda w, x, y: Z.fence_stakes(w, x, y, C('#a8d06a', '#8ab858', '#c0e080'), 11, 14, gap=1, band=((4, 9), H('#3e8540'))),
         gate=(H('#8ab858'), H('#3e8540'), C('#ff5a8a', '#ffb03a', '#c060ff')),
         climb=(C('#7a5236', '#6b4a32', '#8d6444'), H('#4f9f4a')),
         props={'Palm': lambda w, x, y: Z.palm(w, x + 13, y + 15, 34), 'Bamboo': lambda w, x, y: Z.bamboo(w, x + 7, y + 7, 26),
                'Bush': lambda w, x, y: Z.blob(w, x + 8, y + 8, TOP + 3, 5, 4, 3, C('#3e8540', '#4f9f4a', '#66b85a'), 2, under=False),
                'Flowers': flowers_patch(C('#ff5a8a', '#ffb03a', '#c060ff'), 9)}),
    zone(key='Desert', floor=C('#f2d58f', '#e3c072', '#f8e5b0', '#d8a860'), base=H('#d8a860'),
         fence=lambda w, x, y: Z.fence_wall(w, x, y, C('#e8b878', '#d8a060', '#f0c890'), h=8, seed=8, grout=H('#c08850')),
         gate=(H('#d8a060'), H('#f0c890'), C('#ff9ec4')),
         climb=(C('#e8a868', '#d88a50', '#f0c080'), None),
         props={'Cactus': lambda w, x, y: Z.cactus(w, x + 7, y + 6, 22, arms=5), 'Bone': lambda w, x, y: Z.bone(w, x + 4, y + 8),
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
         props={'Tree': lambda w, x, y: P.tree(w, x + 8, y + 8, seed=11, apples=False, height=24, rad=7),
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
         props={'Palm': lambda w, x, y: Z.palm(w, x + 13, y + 15, 34), 'Shells': lambda w, x, y: [Z.shell(w, x + 2 + i * 4, y + 4 + (i % 2) * 6, C('#ffb0cf', '#fbe9df', '#ffd0a0')[i % 3]) for i in range(3)],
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
                'Mushroom': lambda w, x, y: P.mushroom(w, x + 8, y + 8), 'LilyPad': lambda w, x, y: lily_pads(w, x + 8, y + 8, swamp=True)}),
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
                'Palm': lambda w, x, y: Z.palm(w, x + 13, y + 15, 36), 'BonePost': lambda w, x, y: Z.bone_post(w, x + 7, y + 7),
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

# --------------------------------------------------------------------------------------------
# Second-pass props (Cam, 18 Dec model review): the first versions of these were plain boxes or
# a few loose cubes. Same names and cells, so saved pens keep working.
# --------------------------------------------------------------------------------------------

def _ball(w, cx, cy, cz, r, col):
    for x in range(int(cx - r) - 1, int(cx + r) + 2):
        for y in range(int(cy - r) - 1, int(cy + r) + 2):
            for z in range(int(cz - r) - 1, int(cz + r) + 2):
                if z >= TOP and math.hypot(math.hypot(x + 0.5 - cx, y + 0.5 - cy), z + 0.5 - cz) <= r:
                    w.d[(x, y, z)] = col(x, y, z) if callable(col) else col


def flower_clump(cols=None, seed=1):
    """A lush little bed: a soft leafy mound with flowers poking out on short stems."""
    cols = cols or [H('#ff8fb1'), H('#ffffff'), H('#ffe066'), H('#9cc4ff')]

    def draw(w, x0, y0):
        r = random.Random(seed)
        cx, cy = x0 + 8, y0 + 8
        leaves = [H('#5fae4a'), H('#6fbf5a'), H('#4f9a40'), H('#86cf6a')]
        tops = {}
        for x in range(x0 + 1, x0 + 15):
            for y in range(y0 + 1, y0 + 15):
                d = math.hypot((x + 0.5 - cx) / 6.6, (y + 0.5 - cy) / 6.0)
                if d > 1:
                    continue
                h = 1 + int((1 - d) * 3.2 + lib._h(x, y, 0, seed) * 1.2)
                for z in range(TOP, TOP + h):
                    w.d[(x, y, z)] = leaves[min(3, int(lib._h(x, y, z, seed) * 4))]
                tops[(x, y)] = TOP + h - 1
        spots = [(cx - 3, cy - 3), (cx + 2, cy - 4), (cx + 4, cy + 1), (cx - 4, cy + 2), (cx, cy + 4), (cx, cy), (cx + 3, cy + 4), (cx - 1, cy - 6)]
        r.shuffle(spots)
        for i, (fx, fy) in enumerate(spots[:7]):
            top = tops.get((fx, fy), TOP - 1)
            z = top + 1 + (i % 2)
            for zz in range(top + 1, z):
                w.d[(fx, fy, zz)] = H('#4f9a40')
            col = cols[(i + seed) % len(cols)]
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                w.d[(fx + dx, fy + dy, z)] = col
            w.d[(fx, fy, z)] = H('#ffd84d') if col != H('#ffe066') else H('#f2963b')
    return draw


def trough_v2(w, x0, y0):
    """Wooden plank water trough on little legs, with iron bands and a ripple of water."""
    wood, wood_d, wood_l, band = H('#b57a48'), H('#8f5c34'), H('#cf955e'), H('#8a8f99')
    water, water_l = H('#5bbbe9'), H('#a8e2f8')
    X0, X1, Y0, Y1 = x0 + 1, x0 + 15, y0 + 4, y0 + 12
    for x in (X0 + 1, X1 - 2):
        for y in (Y0 + 1, Y1 - 2):
            w.d[(x, y, TOP)] = wood_d
            w.d[(x, y, TOP + 1)] = wood_d
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            for z in range(TOP + 2, TOP + 7):
                wall = x in (X0, X1 - 1) or y in (Y0, Y1 - 1) or z == TOP + 2
                if wall:
                    c = band if x in (X0 + 2, X1 - 3) and y in (Y0, Y1 - 1) else (wood_l if z == TOP + 6 else (wood_d if (z - TOP) % 2 else wood))
                    w.d[(x, y, z)] = c
                elif z == TOP + 5:
                    w.d[(x, y, z)] = water_l if (x * 3 + y) % 7 == 0 else water
                elif z < TOP + 5:
                    w.d[(x, y, z)] = water


def sign_v2(colour):
    """Wooden sign: chunky post, framed cream board with a paw print in the zone's colour."""
    def draw(w, x0, y0):
        wood, wood_d, board = H('#b57a48'), H('#8f5c34'), H('#fff4e0')
        cx, cy = x0 + 8, y0 + 8
        for z in range(TOP, TOP + 9):
            for x in (cx - 1, cx):
                w.d[(x, cy, z)] = wood if x == cx - 1 else wood_d
                w.d[(x, cy + 1, z)] = wood_d
        for x in range(cx - 7, cx + 7):
            for z in range(TOP + 8, TOP + 17):
                frame = x in (cx - 7, cx + 6) or z in (TOP + 8, TOP + 16)
                w.d[(x, cy, z)] = wood_d if frame else board
                w.d[(x, cy + 1, z)] = wood_d
        paw = ['.#.#.', '#.#.#', '.....', '.###.', '#####', '.###.']
        for i, row in enumerate(paw):
            for j, ch in enumerate(row):
                if ch == '#':
                    w.d[(cx - 3 + j, cy - 1, TOP + 15 - i)] = colour
        for x in range(cx - 8, cx + 8):  # a little roof
            w.d[(x, cy, TOP + 17)] = colour
            w.d[(x, cy + 1, TOP + 17)] = colour
    return draw


def bowl_v2(content):
    """A round pet bowl with a white-striped rim; content: 'grain', 'water' or 'leaves'."""
    def draw(w, x0, y0):
        cx, cy = x0 + 8, y0 + 8
        body = {'grain': H('#e8735a'), 'water': H('#5a8ab0'), 'leaves': H('#e8735a')}[content]
        stripe = H('#fff4e0')
        for x in range(x0 + 2, x0 + 14):
            for y in range(y0 + 2, y0 + 14):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                for z in range(TOP, TOP + 4):
                    rr = 4.6 + (z - TOP) * 0.45
                    if d <= rr and (d > rr - 1.2 or z == TOP):
                        w.d[(x, y, z)] = stripe if z == TOP + 2 else body
                if d <= 5.0 and content == 'water':
                    w.d[(x, y, TOP + 2)] = H('#a8e2f8') if (x + 2 * y) % 9 == 0 else H('#5bbbe9')
                elif d <= 4.4 and content == 'grain':
                    h = 3 if d < 2.2 else 2
                    for z in range(TOP + 1, TOP + 1 + h):
                        w.d[(x, y, z)] = H('#f6cf5a') if (x + y + z) % 3 else H('#e0a83a')
                elif d <= 4.4 and content == 'leaves':
                    for z in range(TOP + 1, TOP + 3):
                        w.d[(x, y, z)] = H('#86cf6a') if (x * 2 + y) % 3 else H('#5fae4a')
        if content == 'leaves':  # a few bamboo shoots poking out
            for i, (dx, dy) in enumerate(((-1, -1), (1, 1), (2, -2))):
                for z in range(TOP + 3, TOP + 7 + i):
                    w.d[(cx + dx, cy + dy, z)] = H('#b9e07a') if z % 3 else H('#8fc45a')
    return draw


def bone_v2(w, x0, y0):
    """A chunky cartoon bone lying on the ground, knobbly ends."""
    ivory, shade = H('#fbf3e2'), H('#e2d6bf')
    cy = y0 + 8
    for x in range(x0 + 4, x0 + 12):
        for y in (cy - 1, cy):
            for z in range(TOP, TOP + 2):
                w.d[(x, y, z)] = shade if z == TOP else ivory
    for ex in (x0 + 3, x0 + 12):
        for dy in (-2, 1):
            _ball(w, ex + 0.5, cy + dy + 0.5, TOP + 1.3, 1.9, lambda x, y, z: shade if z == TOP else ivory)


def shells_v2(cols):
    """Three scallop shells with ridges and a little starfish."""
    def draw(w, x0, y0):
        spots = [(x0 + 4, y0 + 4), (x0 + 11, y0 + 6), (x0 + 6, y0 + 11)]
        for i, (sx, sy) in enumerate(spots[:2] if len(cols) == 1 else spots):
            col = cols[i % len(cols)]
            for dx in range(-3, 4):
                for dy in range(0, 4):
                    if math.hypot(dx, dy) <= 3.4:
                        ridge = dx % 2 == 0
                        w.d[(sx + dx, sy + dy - 1, TOP)] = col
                        if dy < 3 and abs(dx) < 3:
                            w.d[(sx + dx, sy + dy - 1, TOP + 1)] = H('#ffffff') if ridge else col
            w.d[(sx, sy - 2, TOP)] = col
        star = H('#ff9a5a')
        fx, fy = (x0 + 11, y0 + 12) if len(cols) > 1 else (x0 + 8, y0 + 11)
        for dx, dy in ((0, 0), (1, 0), (2, 0), (-1, 0), (-2, 0), (0, 1), (0, 2), (1, -1), (-1, -1), (2, -2), (-2, -2)):
            w.d[(fx + dx, fy + dy, TOP)] = star
        w.d[(fx, fy, TOP + 1)] = H('#ffb57a')
    return draw


def snowballs_v2(w, x0, y0):
    """A little pyramid of round snowballs: three at the bottom, one on top."""
    snow = lambda x, y, z: H('#cfe6f5') if z <= TOP + 2 else (H('#ffffff') if (x + y + z) % 5 else H('#e6f3fb'))
    for cx, cy in ((x0 + 5, y0 + 5.5), (x0 + 11, y0 + 5.5), (x0 + 8, y0 + 10.5)):
        _ball(w, cx, cy, TOP + 3, 3.2, snow)
    _ball(w, x0 + 8, y0 + 7.2, TOP + 7.6, 3.0, snow)


def glowshroom_v2(colour, r=4.2, stem=6):
    """A round glowing mushroom: soft dome cap with pale dots on a cream stem."""
    def draw(w, x, y):
        for z in range(TOP, TOP + stem):
            for dx in (0, 1):
                for dy in (0, 1):
                    w.d[(x + dx, y + dy, z)] = H('#fff1d6')
        cz = TOP + stem
        for dx in range(-int(r) - 1, int(r) + 3):
            for dy in range(-int(r) - 1, int(r) + 3):
                d = math.hypot(dx - 0.5, dy - 0.5)
                if d > r:
                    continue
                h = max(1, int(math.sqrt(max(0, r * r - d * d)) * 0.75))
                for z in range(cz, cz + h):
                    dot = z == cz + h - 1 and (dx * 3 + dy * 5) % 7 == 0 and d < r - 1
                    w.d[(x + dx, y + dy, z)] = H('#ffffff') if dot else colour
    return draw


def lantern_v2(w, x0, y0):
    """An iron lamp post with a warm glowing lantern hanging from a curled arm."""
    iron, iron_l, glow, glow_l = H('#4a3b45'), H('#6a5a66'), H('#ffd84d'), H('#fff4a8')
    px, py = x0 + 5, y0 + 8
    for z in range(TOP, TOP + 22):
        w.d[(px, py, z)] = iron
        w.d[(px + 1, py, z)] = iron_l if z % 4 else iron
    for x in range(px - 1, px + 3):  # foot
        for y in (py - 1, py, py + 1):
            w.d[(x, y, TOP)] = iron
    for x in range(px + 2, px + 7):  # arm
        w.d[(x, py, TOP + 21)] = iron
    w.d[(px + 7, py, TOP + 20)] = iron
    lx, ly = px + 7, py
    for x in range(lx - 2, lx + 3):
        for y in range(ly - 2, ly + 3):
            for z in range(TOP + 13, TOP + 19):
                edge_x, edge_y = x in (lx - 2, lx + 2), y in (ly - 2, ly + 2)
                if z in (TOP + 13, TOP + 18):
                    w.d[(x, y, z)] = iron
                elif edge_x and edge_y:
                    w.d[(x, y, z)] = iron
                else:
                    w.d[(x, y, z)] = glow_l if z in (TOP + 15, TOP + 16) and not (edge_x or edge_y) else glow
    for x in range(lx - 1, lx + 2):
        for y in range(ly - 1, ly + 2):
            w.d[(x, y, TOP + 19)] = iron


# Bamboo Forest theme (Cam, 18 Dec: "this looks cheap. Make a better themed enclosure"):
# a lashed bamboo fence in aged gold-green, leafy bamboo clumps, a mossy rock and a stone lantern.
BAMBOO = [H('#c9c46a'), H('#b8b35a'), H('#d6d07a')]
BAMBOO_NODE = H('#8f8a40')
BAMBOO_GREEN = [H('#8fcf6a'), H('#7ab85a'), H('#a8dc7a')]
BAMBOO_LEAF = [H('#5fae4a'), H('#4f9a40'), H('#7cc95f')]
ROPE = H('#7a4b31')


def bamboo_fence(w, x0, y0, every=16, **_):
    """Thick posts every block, two bamboo rails with rope lashings, and slim poles between."""
    for x, y, side, t in P.perimeter(x0, y0, Z.S, inset=1, thick=2):
        tt = t % every
        if tt < 3 or t >= Z.S - 5:
            c = BAMBOO[(t // every) % 3]
            for z in range(TOP, TOP + 15):
                w.d[(x, y, z)] = BAMBOO_NODE if (z - TOP) in (5, 10) else c
            w.d[(x, y, TOP + 15)] = H('#e6e0a0')  # cut top
            continue
        for r in (4, 10):
            lash = tt in (3, 15)
            for z in (TOP + r, TOP + r + 1):
                w.d[(x, y, z)] = ROPE if lash else BAMBOO_GREEN[0]
        if tt % 3 == 0 and 4 < tt < 15:
            h = 12 + (tt // 3) % 2
            for z in range(TOP, TOP + h):
                if (x, y, z) not in w.d:
                    w.d[(x, y, z)] = BAMBOO_NODE if (z - TOP) == 6 else BAMBOO_GREEN[(tt // 3) % 3]


def bamboo_stalk(w, x, y, h, lean=0, seed=0):
    r = random.Random(seed)
    for i in range(h):
        px = x + (i * lean) // 12
        c = BAMBOO_NODE if i % 6 == 5 else BAMBOO_GREEN[(i // 6) % 3]
        for dx in (0, 1):
            for dy in (0, 1):
                w.d[(px + dx, y + dy, TOP + i)] = c
        if i % 6 == 5 and i > 6:
            # a leafy spray off each upper joint
            sx, sy = r.choice(((1, 0), (-1, 0), (0, 1), (0, -1)))
            for k in range(0, 5):  # from the stalk outwards
                lx, ly, lz = px + (2 if sx > 0 else -1 if sx < 0 else 0) + sx * k, y + (2 if sy > 0 else -1 if sy < 0 else 0) + sy * k, TOP + i + k // 2
                if k in (2, 4):  # a step under each rise keeps the leaf in one piece
                    w.d[(lx, ly, lz - 1)] = BAMBOO_LEAF[k % 3]
                w.d[(lx, ly, lz)] = BAMBOO_LEAF[k % 3]
                w.d[(lx + sy, ly + sx, lz)] = BAMBOO_LEAF[(k + 1) % 3]
    top = x + (h * lean) // 12
    for k, (dx, dy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (2, 1))):
        w.d[(top + dx, y + dy, TOP + h + (1 if k < 4 else 0))] = BAMBOO_LEAF[k % 3]


def bamboo_clump(w, x0, y0):
    for i, (dx, dy, h, lean) in enumerate(((4, 5, 30, -2), (8, 9, 36, 0), (11, 4, 26, 3), (5, 11, 22, -1), (12, 11, 32, 2))):
        bamboo_stalk(w, x0 + dx, y0 + dy, h, lean, seed=i)
    for x in range(x0 + 2, x0 + 15):
        for y in range(y0 + 2, y0 + 15):
            if math.hypot(x - x0 - 8, y - y0 - 8) < 6.5 and (x * 3 + y) % 4 == 0 and (x, y, TOP) not in w.d:
                w.d[(x, y, TOP)] = BAMBOO_LEAF[(x + y) % 3]


def stone_lantern(w, x0, y0):
    """A little stone lantern with a warm glowing light box."""
    cx, cy = x0 + 8, y0 + 8
    st, sd, glow = H('#c9c3b8'), H('#a9a296'), H('#ffd77a')

    def slab(z, r, col):
        for x in range(cx - r, cx + r):
            for y in range(cy - r, cy + r):
                w.d[(x, y, TOP + z)] = col
    for z, r in ((0, 5), (1, 4)):
        slab(z, r, sd)
    for z in range(2, 9):
        slab(z, 2, st if z % 3 else sd)
    slab(9, 4, sd)
    for z in range(10, 15):
        for x in range(cx - 3, cx + 3):
            for y in range(cy - 3, cy + 3):
                corner = x in (cx - 3, cx + 2) and y in (cy - 3, cy + 2)
                w.d[(x, y, TOP + z)] = st if corner or z in (10, 14) else glow
    for z, r in ((15, 6), (16, 5), (17, 3), (18, 1)):
        slab(z, r, st if z < 17 else sd)
    for x, y in ((cx - 6, cy - 6), (cx + 5, cy - 6), (cx - 6, cy + 5), (cx + 5, cy + 5)):
        w.d[(x, y, TOP + 16)] = st
    w.d[(cx, cy, TOP + 19)] = sd
    # moss on the base
    for x, y in ((cx - 5, cy - 2), (cx - 4, cy - 5), (cx + 4, cy + 3), (cx + 2, cy - 5)):
        w.d[(x, y, TOP + 1)] = H('#86b84e')


def mossy_rock(w, x0, y0):
    """A rounded grey boulder with a mossy cap and a few ferns at its foot."""
    Z.rock(w, x0 + 8, y0 + 8, 6, C('#b5b0a6', '#9a958c', '#cfcac0'), 3)
    tops = {}
    for (x, y, z) in list(w.d):
        if z >= TOP:
            tops[(x, y)] = max(tops.get((x, y), 0), z)
    peak = max(tops.values())
    for (x, y), z in tops.items():
        if z >= peak - 1 or (x * 5 + y * 3) % 11 == 0:
            w.d[(x, y, z)] = H('#86b84e') if (x + y) % 3 else H('#a8d06a')


# Second redo of the weakest props (Cam, 21 Dec: yes, redo them, professional and cosy).

def _tube(w, pts, r0, r1, col):
    """A tapered round tube through a list of points (x, y, z), radius r0 -> r1."""
    n = len(pts) - 1
    for i in range(n * 4 + 1):
        t = i / (n * 4)
        k = min(int(t * n), n - 1)
        u = t * n - k
        a, b = pts[k], pts[k + 1]
        cx, cy, cz = (a[j] + (b[j] - a[j]) * u for j in range(3))
        r = r0 + (r1 - r0) * t
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            for y in range(int(cy - r) - 1, int(cy + r) + 2):
                for z in range(int(cz - r) - 1, int(cz + r) + 2):
                    if z >= TOP and (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 + (z + 0.5 - cz) ** 2 <= r * r:
                        w.d[(x, y, z)] = col(x, y, z, t) if callable(col) else col


def coral_tower_v2(w, x0, y0):
    """A reef cluster: branching orange staghorn coral over a round pink brain coral, a purple
    sea fan and a little anemone, on a sandy rock."""
    cx, cy = x0 + 8, y0 + 8
    orange, orange_d, orange_l = H('#ff9a3a'), H('#e8782a'), H('#ffc070')
    _ball(w, cx, cy, TOP + 0.5, 6.5, lambda x, y, z: H('#e8d4a0') if (x + y) % 3 else H('#d8c088'))
    _ball(w, cx - 3, cy - 3, TOP + 3, 3.6, lambda x, y, z: H('#ff9ec4') if (x + z) % 2 else H('#f27aa8'))
    trunk = [(cx + 1, cy + 1, TOP + 1), (cx + 1, cy + 1, TOP + 8)]
    _tube(w, trunk, 2.2, 1.8, orange_d)
    branches = [[(cx + 1, cy + 1, TOP + 8), (cx - 3, cy + 2, TOP + 13), (cx - 4, cy + 1, TOP + 19)],
                [(cx + 1, cy + 1, TOP + 8), (cx + 5, cy, TOP + 13), (cx + 6, cy - 1, TOP + 17)],
                [(cx + 1, cy + 1, TOP + 9), (cx + 1, cy + 4, TOP + 15), (cx + 2, cy + 5, TOP + 22)],
                [(cx - 3, cy + 2, TOP + 13), (cx - 6, cy + 4, TOP + 15)]]
    for br in branches:
        _tube(w, br, 1.5, 1.0, lambda x, y, z, t: orange_l if t > 0.8 else (orange if (z // 2) % 2 else orange_d))
    for br in branches:
        ex, ey, ez = br[-1]
        w.d[(int(ex), int(ey), int(ez) + 1)] = H('#fff0c8')
    # purple sea fan at the back
    for x in range(cx - 6, cx + 1):
        for z in range(TOP + 2, TOP + 12):
            if math.hypot(x + 0.5 - (cx - 3), (z - TOP - 2) * 0.75) <= 4.5 and (x + z) % 2 == 0:
                w.d[(x, cy + 6, z)] = H('#b58aff')
    for z in range(TOP + 1, TOP + 4):
        w.d[(cx - 3, cy + 6, z)] = H('#9a6ad8')
    # anemone: a teal tuft with pink tips
    ax, ay = cx + 5, cy - 4
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            w.d[(ax + dx, ay + dy, TOP + 1)] = H('#5cc2b8')
            if (dx + dy) % 2 == 0:
                w.d[(ax + dx, ay + dy, TOP + 2)] = H('#ff9ec4')


def crystal_cluster(cols, seed, specs, base=None):
    """Faceted crystals: hexagonal-ish prisms with pointed tips, each leaning a little, lit face /
    shaded face, poking out of a rock (or a cloud). specs: (dx, dy, height, radius, lean_x, lean_y)."""
    lit, mid, dark, tip = cols

    def draw(w, x0, y0):
        cx, cy = x0 + 8, y0 + 8
        if base:
            base(w, cx, cy)
        for (dx, dy, h, r, lx, ly) in specs:
            bx, by = cx + dx, cy + dy
            for k in range(h):
                t = k / h
                rr = r if t < 0.72 else r * (1 - (t - 0.72) / 0.28) + 0.35
                ax, ay = bx + lx * k, by + ly * k
                for x in range(int(ax - r) - 1, int(ax + r) + 2):
                    for y in range(int(ay - r) - 1, int(ay + r) + 2):
                        ux, uy = x + 0.5 - ax, y + 0.5 - ay
                        # hexagon: max of three projections
                        d = max(abs(ux), abs(ux * 0.5 + uy * 0.866), abs(-ux * 0.5 + uy * 0.866))
                        if d <= rr:
                            face = lit if ux < -0.2 and uy < 0.6 else (dark if ux > 0.6 else mid)
                            if t > 0.9:
                                face = tip
                            w.d[(x, y, TOP + 1 + k)] = face
    return draw


def _rock_base(w, cx, cy):
    _ball(w, cx, cy, TOP - 0.5, 6.2, lambda x, y, z: H('#3a3238') if (x + y + z) % 3 else H('#5a5058'))
    for (x, y) in ((cx - 5, cy + 1), (cx + 4, cy - 4), (cx + 1, cy + 5)):
        w.d[(x, y, TOP)] = H('#ff7a3a')  # little lava glints


def _cloud_base(w, cx, cy):
    for (dx, dy, dz, r) in ((0, 0, 1.5, 5.6), (-4, 2, 1.0, 3.8), (4, -2, 1.0, 4.0), (2, 4, 1.2, 3.4)):
        _ball(w, cx + dx, cy + dy, TOP + dz, r, lambda x, y, z: H('#ffffff') if z > TOP + 1 else H('#e4ecff'))


volcano_crystals = crystal_cluster((H('#ffd27a'), H('#ff9a3a'), H('#e0602a'), H('#fff0b0')), 1,
                                   [(0, 0, 18, 2.6, -0.06, 0.04), (-4, 2, 12, 2.0, -0.16, 0.08), (4, -1, 13, 2.1, 0.17, -0.05),
                                    (1, 4, 9, 1.6, 0.05, 0.2), (-2, -4, 8, 1.5, -0.08, -0.2)], base=_rock_base)
sky_crystal = crystal_cluster((H('#fffbd0'), H('#fff27a'), H('#e8c84a'), H('#ffffff')), 2,
                              [(0, 0, 20, 2.8, 0.0, 0.0), (-4, 1, 11, 1.8, -0.15, 0.05), (4, -1, 12, 1.9, 0.15, -0.04),
                               (1, 4, 8, 1.4, 0.04, 0.18)], base=_cloud_base)


def dino_bone_post(w, x0, y0):
    """A fossil totem: a stack of chunky vertebrae on a mossy rock, topped by a cute horned
    dino skull with a frill, looking out the front."""
    cx, cy = x0 + 8, y0 + 8
    bone, bone_d, bone_l = H('#fff1d8'), H('#e8d4b0'), H('#fffaf0')
    _ball(w, cx, cy, TOP - 0.5, 5.6, lambda x, y, z: H('#8a8478') if (x + z) % 3 else H('#a49e90'))
    for (x, y) in ((cx - 4, cy - 2), (cx + 3, cy + 3), (cx - 1, cy + 4), (cx + 4, cy - 3)):
        w.d[(x, y, TOP + 1)] = H('#6fa04a')
    z = TOP + 3
    for i in range(5):
        r = 2.9 - i * 0.15
        for x in range(cx - 4, cx + 5):
            for y in range(cy - 4, cy + 5):
                if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= r:
                    w.d[(x, y, z)] = bone_d
                    w.d[(x, y, z + 1)] = bone
                    w.d[(x, y, z + 2)] = bone_l
        for sx in (-1, 1):  # little side wings on each vertebra
            for k in range(1, 5):  # from inside the bone, so they always join
                w.d[(cx + sx * k - (1 if sx < 0 else 0), cy, z + 1)] = bone
        for y in (cy + 1, cy + 2, cy + 3):
            w.d[(cx, y, z + 2)] = bone  # spine nub at the back
        z += 3
    # skull: rounded box with a big frill behind, two brow horns and a nose horn
    sz = z
    for x in range(cx - 4, cx + 4):
        for y in range(cy - 5, cy + 3):
            for zz in range(sz, sz + 6):
                ex = abs(x + 0.5 - cx) / 4.2; ey = abs(y + 1.5 - cy) / 4.5; ez = abs(zz + 0.5 - sz - 3) / 3.3
                if ex ** 2 + ey ** 2 + ez ** 2 <= 1.1:
                    w.d[(x, y, zz)] = bone if zz > sz + 1 else bone_d
    for x in range(cx - 7, cx + 7):
        for zz in range(sz + 1, sz + 12):
            if math.hypot(x + 0.5 - cx, (zz - sz - 3) * 1.1) <= 7.2 and zz >= sz + 2:
                rim = math.hypot(x + 0.5 - cx, (zz - sz - 3) * 1.1) > 6.0
                w.d[(x, y0 + 8 + 3, zz)] = H('#ffb07a') if rim else H('#ffd8a8')
    for sx in (-3, 2):
        for k in range(4):
            w.d[(cx + sx, cy - 3 - k // 2, sz + 6 + k)] = bone_l
    for k in range(2):
        w.d[(cx - 1, cy - 6 - k, sz + 2 + k)] = bone_l
        w.d[(cx, cy - 6 - k, sz + 2 + k)] = bone_l
    # eye holes (dark) and a cheeky grin line, on the front face
    for (ex, ez) in ((cx - 3, sz + 4), (cx + 1, sz + 4)):
        for dx in (0, 1):
            for dz in (0, -1):
                front = min(y for (xx, y, zzz) in w.d if xx == ex + dx and zzz == ez + dz and y < cy)
                w.d[(ex + dx, front, ez + dz)] = H('#4a3b45')
    for x in range(cx - 2, cx + 2):
        front = min(y for (xx, y, zzz) in w.d if xx == x and zzz == sz + 1 and y < cy)
        w.d[(x, front, sz + 1)] = H('#c8b08a')


def tusk_arch_v2(w, x0, y0):
    """Two great curved mammoth tusks rising from snowy rocks and meeting in an arch, with
    icicles and a little carved wooden plaque hung between them."""
    ivory, ivory_d, ivory_l = H('#fff3dc'), H('#e8d6b4'), H('#fffbf0')
    cx, cy = x0 + 16, y0 + 8
    for side in (-1, 1):
        bx = cx + side * 11
        _ball(w, bx, cy, TOP - 0.5, 5.2, lambda x, y, z: H('#9aaebe') if (x + z) % 3 else H('#b8c8d6'))
        for x in range(bx - 4, bx + 5):
            for y in range(cy - 4, cy + 5):
                tz = max([zz for (xx, yy, zz) in w.d if xx == x and yy == y] or [None]) if (x, y, TOP) in w.d else None
                if tz is not None:
                    w.d[(x, y, tz + 1)] = H('#ffffff')
        pts = []
        for i in range(17):
            u = i / 16
            px = bx + side * 3.2 * math.sin(math.pi * u * 0.8) - side * 11 * u ** 2.2
            pz = TOP + 3 + 25 * math.sin(math.pi / 2 * u) ** 0.85
            pts.append((px, cy, pz))
        _tube(w, pts, 2.4, 0.8, lambda x, y, z, t: ivory_l if t > 0.88 else (ivory if (x + y + z) % 5 else ivory_d))
    # icicles hanging from the underside of the tusks
    for dx in (-7, -4, 4, 7):
        col = [z for (x, y, z) in w.d if x == cx + dx and y == cy and z > TOP + 12]
        if col:
            low = min(col)
            for k in range(1, 3 + (dx % 2)):
                w.d[(cx + dx, cy, low - k)] = H('#d8f2ff')
    # plaque on ropes
    for x in range(cx - 4, cx + 4):
        for z in range(TOP + 15, TOP + 19):
            w.d[(x, cy - 1, z)] = H('#a8744a') if z in (TOP + 15, TOP + 18) or x in (cx - 4, cx + 3) else H('#c98a52')
    w.d[(cx - 1, cy - 2, TOP + 16)] = H('#fff3dc')
    w.d[(cx, cy - 2, TOP + 17)] = H('#fff3dc')
    for x in (cx - 3, cx + 2):
        for z in range(TOP + 19, TOP + 34):
            if any((x, yy, z) in w.d for yy in range(cy - 3, cy + 3)):
                break
            w.d[(x, cy - 1, z)] = H('#7a4b31')


def woodland_oak(w, x0, y0):
    """Woodland tree (Cam, 18 Dec: make it look different to the Garden tree): a stout old oak
    with flared roots, a forked trunk, an owl hole, and a wide, lumpy canopy of three clumps in
    deep greens with a few autumn-orange leaves and acorns."""
    r = random.Random(77)
    cx, cy = x0 + 16, y0 + 16
    bark, bark_d, bark_l = H('#7a4b31'), H('#5e3a26'), H('#946042')

    def barkc(x, y, z):
        return bark_d if (x * 3 + z) % 5 == 0 else (bark_l if (y + z) % 7 == 0 else bark)
    # roots: four flares that run out low along the ground
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1)):
        n = 6 if abs(dx) + abs(dy) == 1 else 4
        for k in range(n):
            hz = max(0, 3 - k // 2)
            for z in range(TOP, TOP + hz + 1):
                for s in (0, 1):
                    px = cx + dx * (3 + k) + (s if dy else 0) - 1
                    py = cy + dy * (3 + k) + (s if dx else 0) - 1
                    w.d[(px, py, z)] = bark
    # trunk: 6 wide at the base, 4 wide higher up
    for z in range(TOP, TOP + 15):
        rad = 3.4 if z < TOP + 4 else 2.6
        for x in range(cx - 4, cx + 4):
            for y in range(cy - 4, cy + 4):
                if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= rad:
                    w.d[(x, y, z)] = barkc(x, y, z)
    # owl hole on the front (-y) face
    for x in (cx - 1, cx):
        for z in (TOP + 8, TOP + 9, TOP + 10):
            w.d[(x, cy - 3, z)] = H('#2e2018')
    # two forked branches up into the canopy
    for sx in (-1, 1):
        for k in range(8):
            bx, bz = cx + sx * (1 + k * 0.8), TOP + 14 + k
            for x in range(int(bx) - 1, int(bx) + 1):
                for y in (cy - 1, cy):
                    w.d[(x, y, bz)] = barkc(x, y, bz)
    # canopy: three overlapping lumpy clumps, wider than tall
    greens = [H('#3f7f3a'), H('#4f8f3e'), H('#5a9e44'), H('#2f6b33')]
    autumn = [H('#e0703a'), H('#f2a03a')]
    clumps = [(cx - 7, cy + 1, TOP + 24, 8.0), (cx + 7, cy - 1, TOP + 25, 8.0), (cx, cy + 2, TOP + 30, 8.5)]
    leaves = []
    for (ax, ay, az, rr) in clumps:
        for x in range(int(ax - rr) - 1, int(ax + rr) + 2):
            for y in range(int(ay - rr) - 1, int(ay + rr) + 2):
                for z in range(int(az - rr) - 1, int(az + rr) + 2):
                    d = math.sqrt(((x + 0.5 - ax) / rr) ** 2 + ((y + 0.5 - ay) / rr) ** 2 + ((z + 0.5 - az) / (rr * 0.8)) ** 2)
                    n = noise(x, y, z, 3, 41)
                    if d < 0.82 + 0.3 * n and x0 <= x < x0 + 32 and y0 <= y < y0 + 32:
                        hi = z > az + rr * 0.35
                        c = greens[2] if hi and n > 0.45 else (greens[3] if n < 0.3 else greens[1] if n < 0.6 else greens[0])
                        w.d[(x, y, z)] = c
                        leaves.append((x, y, z))
    # a few autumn leaves and acorns on the outside of the canopy
    outer = [p for p in leaves if (p[0], p[1], p[2] + 1) not in w.d or (p[0], p[1] - 1, p[2]) not in w.d]
    for p in r.sample(outer, 26):
        w.d[p] = r.choice(autumn)
    for p in r.sample([q for q in outer if q[2] < TOP + 26], 6):
        w.d[(p[0], p[1], p[2] - 1)] = H('#a8744a')
        w.d[(p[0], p[1], p[2] - 2)] = H('#c98a52')


def polish_props():
    """Swap in the second-pass props (same piece names and kinds)."""
    for z in ZONES:
        pr = z['props']
        k = z['key']
        if 'Flowers' in pr:
            cols = {'Garden': None, 'Pond': [H('#ffb0cf'), H('#ffffff'), H('#c9a8ff')],
                    'Mountain': [H('#c9a8ff'), H('#ffffff'), H('#9cc4ff')],
                    'Jungle': [H('#ff5fa0'), H('#ffb03a'), H('#c060ff')],
                    'BambooForest': [H('#ffb0cf'), H('#ffffff')],
                    'FairyGlade': [H('#ff9ec4'), H('#7ae0ff'), H('#ffe066'), H('#c88aff')],
                    'SkyIslands': [H('#fff27a'), H('#ffffff'), H('#e4c8ff')]}.get(k)
            pr['Flowers'] = flower_clump(cols, seed=len(k))
        if 'Trough' in pr:
            pr['Trough'] = trough_v2
        if 'Sign' in pr:
            pr['Sign'] = sign_v2(H('#ef6b62') if k == 'Farm' else H('#5a8ab0'))
        for name, content in (('FeedBowl', 'grain'), ('WaterBowl', 'water'), ('FoodBowl', 'leaves')):
            if name in pr:
                pr[name] = bowl_v2(content)
        if 'Bone' in pr:
            pr['Bone'] = bone_v2
        if 'Shells' in pr:
            pr['Shells'] = shells_v2([H('#ffb0cf'), H('#fbe9df'), H('#ffd0a0')] if k == 'Seashore' else [H('#ffb0cf'), H('#ffd6e6')])
        if 'Snowballs' in pr:
            pr['Snowballs'] = snowballs_v2
        if 'Glowshroom' in pr:
            pr['Glowshroom'] = lambda w, x, y: glowshroom_v2(H('#c88aff'))(w, x + 7, y + 7)
        if 'Glowshrooms' in pr:
            pr['Glowshrooms'] = lambda w, x, y: [glowshroom_v2(c, 2.6, 3 + i)(w, x + 3 + i * 5, y + 4 + (i % 2) * 6)
                                                 for i, c in enumerate((H('#7ae0ff'), H('#c88aff'), H('#8affc0')))]
        if 'Lantern' in pr:
            pr['Lantern'] = lantern_v2
        if k == 'Woodland':
            pr['Tree'] = woodland_oak
        # third pass (Cam, 21 Dec): the rest of the weaker props and the plain wall fences
        if 'Carrots' in pr:
            pr['Carrots'] = V3.carrots
        if 'Pebbles' in pr:
            pr['Pebbles'] = V3.pebbles
        if 'Tufts' in pr:
            pr['Tufts'] = {'Farm': V3.tufts([H('#e8c060'), H('#d8b050'), H('#f2d27a')], 2, heads=H('#f8e08a')),
                           'Savanna': V3.tufts([H('#d8b050'), H('#c8a040'), H('#e8c870')], 5, h=8, heads=H('#f2dc9a')),
                           'Outback': V3.tufts([H('#8a9a4a'), H('#a0a860'), H('#7a8a40')], 7, h=6)}.get(k, pr['Tufts'])
        if 'Reeds' in pr:
            pr['Reeds'] = V3.reeds(H('#6a9a4a'), H('#7a5232'), [H('#7ccb5c'), H('#6fbf5a')] if k == 'Pond' else [H('#6b7a3a'), H('#5a6a32')], seed=len(k))
        if 'Mushroom' in pr:
            pr['Mushroom'] = V3.toadstools(*({'Swamp': (H('#c87a4a'), H('#a8603a'))}.get(k, (H('#ef6b62'), H('#d85a5a')))), seed=len(k))
        if 'Log' in pr:
            pr['Log'] = {'Woodland': V3.log(H('#9a6542'), H('#7a4b31'), H('#e6c08a'), H('#c89a62'), H('#86b84e'), 4),
                         'Outback': V3.log(H('#c9a88a'), H('#a8876a'), H('#efe0c8'), H('#d8c0a0'), None, 10, shrooms=False),
                         'NightHouse': V3.log(H('#5a4a3a'), H('#4a3a2e'), H('#c8a878'), H('#a88a62'), H('#3f6a4a'), 15)}.get(k, pr['Log'])
        if k == 'Savanna':
            pr['Acacia'] = V3.acacia
        if k == 'Outback':
            pr['Tree'] = V3.eucalyptus
        if 'Palm' in pr:
            pr['Palm'] = {'Jungle': V3.palm(H('#b5794a'), H('#9a6542'), 3, h=30),
                          'Seashore': V3.palm(H('#d8b080'), H('#c09868'), 5, h=32, lean=(7, 3)),
                          'DinoValley': V3.palm(H('#8a6a48'), H('#6b4a32'), 8, h=34, lean=(-3, 4), nuts=False)}[k]
        if k == 'Jungle':
            pr['Bamboo'] = bamboo_clump
            pr['Bush'] = V3.tropical_bush
        if k == 'Swamp':
            pr['Stump'] = V3.broken_stump(H('#6b4a32'), H('#5a3e28'), H('#c8a878'), H('#86b84e'), 14)
        if k == 'Arctic':
            pr['IceRocks'] = V3.rock_cluster([H('#d8f0ff'), H('#bfe6fa'), H('#eaf8ff')], H('#ffffff'), 11)
        if k == 'IceAge':
            pr['Rocks'] = V3.rock_cluster([H('#8a9a7a'), H('#9aaa8a'), H('#7a8a6a')], H('#ffffff'), 17)
        if k == 'SkyIslands':
            pr['Cloud'] = V3.cloud
        if k == 'CoralReef':
            pr['Seaweed'] = V3.kelp
            pr['Coral'] = V3.corals
        if k == 'DinoValley':
            pr['Fern'] = V3.fern
        fences = {'Mountain': V3.fence_drystone, 'Desert': V3.fence_adobe, 'Outback': V3.fence_outback,
                  'Swamp': V3.fence_swamp, 'NightHouse': V3.fence_night, 'DinoValley': V3.fence_dino,
                  'Volcano': V3.fence_basalt, 'SkyIslands': V3.fence_cloud}
        if k in fences:
            z['fence'] = fences[k]
        if 'CoralTower' in pr:
            pr['CoralTower'] = coral_tower_v2
        if k == 'Volcano' and 'Crystals' in pr:
            pr['Crystals'] = volcano_crystals
        if k == 'SkyIslands' and 'Crystal' in pr:
            pr['Crystal'] = sky_crystal
        if 'BonePost' in pr:
            pr['BonePost'] = dino_bone_post
        if 'TuskArch' in pr:
            pr['TuskArch'] = tusk_arch_v2
        if k == 'BambooForest':
            z['fence'] = bamboo_fence
            z['floor'] = C('#7cb05a', '#5f9a48', '#e6dfca', '#a8d06a')
            pr['Bamboo'] = bamboo_clump
            pr['Rock'] = mossy_rock
            pr['StoneLantern'] = stone_lantern


polish_props()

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
    return lib.drop_loose(crop(w, ox, oy, ox + nx * N, oy + ny * N), 4), (nx, ny)


class KitPiece(RX.Piece):
    """A piece plus the cells it fills. kind: Floor | Water | Fence | Gate | Climb | Prop | Decor."""

    def __init__(self, zone_key, short, vox, kind, cells=(1, 1), join_to=None, **kw):
        super().__init__('%s_%s' % (zone_key, short), vox, folder='PenKit', **kw)
        self.zone = zone_key
        self.short = short
        self.kind = kind
        self.join_to = join_to  # another piece's name: this mesh goes inside that piece's Model
        self.deck = None  # platforms: stud height animals stand at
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
        # themed lookout platform, 2x2 cells (Cam, 18 Dec); deck lowered under roofs so the
        # zone's tallest animal fits (kit/platforms.py)
        pv, stand, _ = PL.fitted(k, zi)
        plat = KitPiece(k, 'Platform', pv, 'Platform', (2, 2), collide='box')
        plat.deck = stand * RX.VOXEL_STUDS
        pieces.append(plat)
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


def write_studio_tool(setup_path):
    """StudioTools.PenKitSetup: the set-up script WITHOUT the workshop part, so re-importing the
    kit only refreshes Assets.PenKit (Cam removed Workspace.PenWorkshop on 15 Dec)."""
    body = open(setup_path).read()
    body = body[:body.index('-- 2. The workshop')].rstrip('\n')
    body += ('\nChangeHistoryService:SetWaypoint("Tiny Zoo pen kit")\n'
             'print(("[TinyZoo] Pen kit ready: %d pieces in ReplicatedStorage > Assets > PenKit. Missing: %s"):format(\n'
             '\tcount, #missing > 0 and table.concat(missing, ", ") or "none"))')
    lines = body.split('\n')
    with open(os.path.join(ROOT, 'src', 'server', 'StudioTools', 'PenKitSetup.luau'), 'w') as f:
        f.write('--!nocheck\n-- Studio helper (not part of the game): refreshes ReplicatedStorage.Assets.PenKit after\n'
                '-- importing PenKit_All.fbx (no workshop). Run from the Command Bar:\n'
                '--     require(game.ServerScriptService.Server.StudioTools.PenKitSetup)()\n'
                '-- Select the imported PenKit_All model first. GENERATED by blender/build_penkit.py.\n'
                'return function()\n' + '\n'.join(('\t' + l) if l else l for l in lines) + '\nend\n')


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
            'true' if p.collide != 'none' else 'false', p.transparency,
            ((', JoinTo = "%s"' % p.join_to) if p.join_to else '') + ((', Deck = %.4f' % p.deck) if p.deck else '')))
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
	if spec.Deck then
		model:SetAttribute("Deck", spec.Deck) -- platforms: animals stand this many studs up
	end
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
    write_studio_tool(os.path.join(OUT, 'PenKit_setup.lua'))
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
