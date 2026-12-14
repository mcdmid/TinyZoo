"""Make art/master/Animals_Master.blend: the hand-editable master copy of all 200 animals, in parts.

Run once from the repo root (needs `pip install bpy pillow`):
    python blender/master/make_master.py

Every animal is rebuilt from its recipe (blender/kit/zoo200.py, same code as build_animals.py), but each
block the recipe draws becomes its own object, so an eye, ear, leg or spot can be clicked and moved:
  * one collection per zone (Zone_01_Garden ...)
  * one Empty per animal, named exactly as the game knows it (e.g. GardenFrog), with its parts as children
    (GardenFrog_Eye_1, GardenFrog_Leg_3, ...)
  * colours live in a per-face colour attribute called "Col" (recolour by painting faces)
  * Name, Rarity and Zone stored as custom properties on each animal's Empty

After editing, export with blender/master/export_master.py, which joins each animal's parts back into one
mesh. The master file is then the source of truth for the animal models: don't re-run build_animals.py.
"""
import collections
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'blender', 'kit'))
sys.path.insert(0, os.path.join(ROOT, 'blender'))

import bpy  # noqa: E402
import lib  # noqa: E402

# ---- remember which line of the recipe drew each voxel ------------------------------------------------
_orig_box, _orig_set = lib.Vox.box, lib.Vox.set
_orig_merge, _orig_mirror = lib.Vox.merge, lib.Vox.mirror_x


def _labels(v):
    if not hasattr(v, 'lab'):
        v.lab = {}
    return v.lab


def _caller(depth=2):
    f = sys._getframe(depth)
    return (f.f_code.co_name, f.f_lineno, f.f_code.co_filename)


def _box(self, x0, y0, z0, x1, y1, z1, c, jit=0.0, rng=None):
    who = _caller()
    before = dict(self.d)
    if rng is None:
        _orig_box(self, x0, y0, z0, x1, y1, z1, c, jit)
    else:
        _orig_box(self, x0, y0, z0, x1, y1, z1, c, jit, rng)
    lab = _labels(self)
    for p, col in self.d.items():
        if before.get(p) is not col:
            lab[p] = who


def _set(self, x, y, z, c):
    _orig_set(self, x, y, z, c)
    _labels(self)[(x, y, z)] = _caller()


def _merge(self, other, ox=0, oy=0, oz=0):
    _orig_merge(self, other, ox, oy, oz)
    lab, olab = _labels(self), _labels(other)
    for (x, y, z) in other.d:
        lab[(x + ox, y + oy, z + oz)] = olab.get((x, y, z), ('merge', 0, ''))


def _mirror(self, cx2):
    lab = _labels(self)
    for (x, y, z) in list(self.d):
        lab[(cx2 - x, y, z)] = lab.get((x, y, z), ('mirror', 0, ''))
    _orig_mirror(self, cx2)


lib.Vox.box, lib.Vox.set, lib.Vox.merge, lib.Vox.mirror_x = _box, _set, _merge, _mirror

import kit  # noqa: E402
import roblox_export as RX  # noqa: E402
import build_animals as BA  # noqa: E402

OUT_DIR = os.path.join(ROOT, 'art', 'master')
OUT = os.path.join(OUT_DIR, 'Animals_Master.blend')
STEP_X = 13.0   # studs between animals in a row
STEP_Y = 16.0   # studs between zone rows
V = RX.VOXEL_STUDS

FEATURE_NAMES = {'ears': 'Ear', 'horns': 'Horn', 'tail': 'Tail', 'wings': 'Wing', 'accessory': 'Accessory',
                 'wreath': 'FlowerCrown', 'mole': 'Paw'}
WORDS = [('hoove', 'Hoof'), ('paw', 'Paw'), ('leg', 'Leg'), ('neck', 'Neck'), ('head', 'Head'), ('hx0', 'Head'),
         ('beak', 'Beak'), ('bill', 'Beak'), ('fin', 'Fin'), ('shell', 'Shell'), ('mane', 'Mane'), ('trunk', 'Trunk'),
         ('arm', 'Arm'), ('claw', 'Claw'), ('crest', 'Crest'), ('spot', 'Spot'), ('stripe', 'Stripe'),
         ('belly', 'Belly'), ('bel', 'Belly'), ('eye', 'Eye'), ('blush', 'Blush'), ('nose', 'Nose'),
         ('mouth', 'Mouth'), ('tooth', 'Tooth'), ('tusk', 'Tusk'), ('feather', 'Feather'), ('foot', 'Foot'),
         ('feet', 'Foot'), ('toe', 'Foot'), ('wing', 'Wing'), ('tail', 'Tail'), ('ear', 'Ear'), ('horn', 'Horn')]
_src_cache = {}


def src_line(path, n):
    if path not in _src_cache:
        try:
            with open(path) as f:
                _src_cache[path] = f.read().splitlines()
        except OSError:
            _src_cache[path] = []
    lines = _src_cache[path]
    return lines[n - 1] if 0 < n <= len(lines) else ''


def part_name(label, colour):
    func, line, path = label
    if func == 'face':
        if colour == kit.EYE:
            return 'Eye'
        if colour == kit.WHITE:
            return 'EyeShine'
        if colour == kit.BLUSH:
            return 'Blush'
        return 'Nose'
    if colour == kit.EYE and func not in ('quad', 'pattern_fn', 'f'):
        text = src_line(path, line)
        if 'EYE' in text:
            return 'Eye'
    if func in FEATURE_NAMES:
        return FEATURE_NAMES[func]
    text = src_line(path, line).lower()
    for word, name in WORDS:
        if re.search(r'\b' + word, text):
            return name
    return 'Body'


def split_parts(v):
    """Group voxels by the recipe line that drew them, then into touching clumps."""
    lab = getattr(v, 'lab', {})
    groups = collections.defaultdict(dict)
    for p, c in v.d.items():
        label = lab.get(p, ('body', 0, ''))
        name = part_name(label, c)
        groups[(name, label[:2])][p] = c
    parts = []
    for (name, _), d in groups.items():
        seen = set()
        for start in sorted(d):
            if start in seen:
                continue
            clump, stack = {}, [start]
            seen.add(start)
            while stack:
                p = stack.pop()
                clump[p] = d[p]
                x, y, z = p
                for n in ((x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z), (x, y, z + 1), (x, y, z - 1)):
                    if n in d and n not in seen:
                        seen.add(n)
                        stack.append(n)
            parts.append((name, clump))
    # biggest body first, then by name
    parts.sort(key=lambda t: (t[0] != 'Body', t[0], -len(t[1])))
    # fold tiny one-colour body crumbs (from patterns) into nothing special: keep them, they are spots
    return parts


def mesh_from_voxels(name, d, centre):
    piece = RX.Piece(name, _VoxLike(d), collide='none')
    verts, faces, cols = [], [], []
    for axis, sign, s, u0, v0, u1, v1, col in piece.quads():
        ua, va = [a for a in range(3) if a != axis]
        quad = []
        for (uu, vv) in [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]:
            p = [0, 0, 0]
            p[axis] = s; p[ua] = uu; p[va] = vv
            quad.append(tuple((p[k] - centre[k]) * V for k in range(3)))
        e1 = [quad[1][k] - quad[0][k] for k in range(3)]
        e2 = [quad[2][k] - quad[0][k] for k in range(3)]
        n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]]
        if (n[axis] > 0) != (sign > 0):
            quad.reverse()
        i = len(verts)
        verts.extend(quad)
        faces.append((i, i + 1, i + 2, i + 3))
        cols.append(col)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    attr = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
    for poly, c in zip(me.polygons, cols):
        for li in poly.loop_indices:
            attr.data[li].color = (c[0], c[1], c[2], 1.0)
    me.color_attributes.active_color = attr
    return me


class _VoxLike:
    def __init__(self, d):
        self.d = d


def colour_material():
    m = bpy.data.materials.new('TinyZooPaint')
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    attr = nt.nodes.new('ShaderNodeAttribute')
    attr.attribute_name = 'Col'
    nt.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.8
    return m


def add_label(text, location, size, collection):
    cu = bpy.data.curves.new('Label_' + text, 'FONT')
    cu.body = text
    cu.size = size
    cu.align_x = 'RIGHT'
    ob = bpy.data.objects.new('Label_' + text, cu)
    ob.location = location
    ob.rotation_euler = (1.5708, 0, 0)  # stand up, readable from the front
    collection.objects.link(ob)
    ob.hide_select = True


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cat = BA.catalogue()
    mat = colour_material()
    labels = bpy.data.collections.new('Labels (not exported)')
    bpy.context.scene.collection.children.link(labels)
    zone_cols, column, total_parts = {}, collections.Counter(), 0
    for zi, zone, aid, name, rarity, spec in cat:
        zid = BA.zone_id(zi, zone)
        if zid not in zone_cols:
            zc = bpy.data.collections.new('Zone_' + zid)
            bpy.context.scene.collection.children.link(zc)
            zone_cols[zid] = zc
            add_label(zid.replace('_', ' '), (-8.0, -zi * STEP_Y, 1.0), 3.0, labels)
        zc = zone_cols[zid]
        v = kit.make(BA.game_spec(spec))
        whole = RX.Piece(aid, v, collide='none')
        centre = whole.centre
        root = bpy.data.objects.new(aid, None)
        root.empty_display_type = 'CUBE'
        sx, sy, sz = ((b - a) * V / 2 for a, b in zip(whole.mlo, whole.mhi))
        root.empty_display_size = 0.5
        root.show_name = True
        root.location = (column[zid] * STEP_X, -zi * STEP_Y, sz)
        root['Name'], root['Rarity'], root['Zone'] = name, rarity, zid
        zc.objects.link(root)
        column[zid] += 1
        counts = collections.Counter()
        for pname, d in split_parts(v):
            counts[pname] += 1
            ob_name = '%s_%s_%d' % (aid, pname, counts[pname])
            me = mesh_from_voxels(ob_name, d, centre)
            me.materials.append(mat)
            ob = bpy.data.objects.new(ob_name, me)
            zc.objects.link(ob)
            ob.parent = root
            total_parts += 1
    # ground
    bpy.ops.mesh.primitive_plane_add(size=1, location=(STEP_X * 4.5, -STEP_Y * (len(zone_cols) - 1) / 2, 0))
    g = bpy.context.active_object
    g.name = 'Ground (not exported)'
    g.scale = (STEP_X * 10 + 30, STEP_Y * len(zone_cols) + 10, 1)
    g.hide_select = True
    for c in list(g.users_collection):
        c.objects.unlink(g)
    labels.objects.link(g)
    gm = bpy.data.materials.new('Ground')
    gm.diffuse_color = (0.45, 0.62, 0.38, 1)
    g.data.materials.append(gm)
    # light + camera so a render works if wanted
    sun = bpy.data.objects.new('Sun', bpy.data.lights.new('Sun', 'SUN'))
    sun.rotation_euler = (0.8, 0, 0.5)
    labels.objects.link(sun)
    with open(os.path.join(HERE, 'README_master.txt')) as f:
        t = bpy.data.texts.new('READ ME')
        t.write(f.read())
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == 'VIEW_3D':
                for space in area.spaces:
                    if space.type == 'VIEW_3D':
                        space.shading.type = 'SOLID'
                        space.shading.color_type = 'VERTEX'
                        space.clip_end = 5000
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    print('master animals:', len(cat), 'parts:', total_parts, '->', OUT)


if __name__ == '__main__':
    main()
