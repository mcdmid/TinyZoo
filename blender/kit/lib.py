"""Tiny Zoo voxel helpers for Blender (bpy). 16 voxels = 1 block = 1 unit."""
import bpy, math, random
from mathutils import Vector

V = 1.0 / 16.0  # voxel size in blocks

def hexc(h):
    h = h.lstrip('#')
    r, g, b = (int(h[i:i+2], 16) / 255 for i in (0, 2, 4))
    lin = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b), 1.0)

def jitter(col, amt=0.06, rng=random):
    f = 1 + rng.uniform(-amt, amt)
    return (min(col[0]*f, 1), min(col[1]*f, 1), min(col[2]*f, 1), 1.0)

class Vox:
    """Sparse voxel grid: (x,y,z) int -> rgba (linear). z is up."""
    zmin = -999
    def __init__(self):
        self.d = {}
    def set(self, x, y, z, c):
        self.d[(x, y, z)] = c
    def box(self, x0, y0, z0, x1, y1, z1, c, jit=0.0, rng=random):
        """inclusive-exclusive box; c may be a color or callable(x,y,z)->color|None"""
        for x in range(x0, x1):
            for y in range(y0, y1):
                for z in range(max(z0, Vox.zmin), z1):
                    col = c(x, y, z) if callable(c) else c
                    if col is None:
                        continue
                    self.d[(x, y, z)] = jitter(col, jit, rng) if jit else col
    def erase(self, x0, y0, z0, x1, y1, z1):
        for x in range(x0, x1):
            for y in range(y0, y1):
                for z in range(z0, z1):
                    self.d.pop((x, y, z), None)
    def merge(self, other, ox=0, oy=0, oz=0):
        for (x, y, z), c in other.d.items():
            self.d[(x+ox, y+oy, z+oz)] = c
    def mirror_x(self, cx2):
        """mirror all voxels across x = cx2/2 (cx2 = x0+x1-1)"""
        for (x, y, z), c in list(self.d.items()):
            self.d[(cx2 - x, y, z)] = c

def loose(v, most=6):
    """Tiny clumps (up to `most` voxels) that touch nothing else, not even at a corner."""
    left, out = set(v.d), []
    near = [(a, b, c) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1) if (a, b, c) != (0, 0, 0)]
    while left:
        clump, todo = [], [left.pop()]
        while todo:
            p = todo.pop()
            clump.append(p)
            for (a, b, c) in near:
                q = (p[0] + a, p[1] + b, p[2] + c)
                if q in left:
                    left.remove(q)
                    todo.append(q)
        if len(clump) <= most:
            out.append(clump)
    return out


def drop_loose(v, most=6):
    """Remove stray specks that float beside a piece (anything lying on the ground stays)."""
    for clump in loose(v, most):
        if min(p[2] for p in clump) <= 0:
            continue
        for p in clump:
            del v.d[p]
    return v


def settle(v, most=6):
    """Lower small floating bits (a flower, a stalk) straight down until they rest on something."""
    for clump in loose(v, most):
        cols = {p: v.d.pop(p) for p in clump}
        n = 0
        while min(p[2] for p in clump) - n > 0 and not any((x, y, z - n - 1) in v.d for (x, y, z) in clump):
            n += 1
        for (x, y, z), c in cols.items():
            v.d[(x, y, z - n)] = c
    return v


FACES = [
    ((1, 0, 0), [(1,0,0),(1,1,0),(1,1,1),(1,0,1)]),
    ((-1, 0, 0), [(0,1,0),(0,0,0),(0,0,1),(0,1,1)]),
    ((0, 1, 0), [(1,1,0),(0,1,0),(0,1,1),(1,1,1)]),
    ((0, -1, 0), [(0,0,0),(1,0,0),(1,0,1),(0,0,1)]),
    ((0, 0, 1), [(0,0,1),(1,0,1),(1,1,1),(0,1,1)]),
    ((0, 0, -1), [(0,1,0),(1,1,0),(1,0,0),(0,0,0)]),
]

_mat = None
def vox_material():
    global _mat
    if _mat:
        return _mat
    m = bpy.data.materials.new('VoxMat')
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    attr = nt.nodes.new('ShaderNodeVertexColor')
    attr.layer_name = 'Col'
    nt.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
    nt.links.new(attr.outputs['Alpha'], bsdf.inputs['Alpha'])
    bsdf.inputs['Roughness'].default_value = 0.75
    _mat = m
    return m

_water = None
def water_material():
    global _water
    if _water:
        return _water
    m = bpy.data.materials.new('Water')
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    attr = nt.nodes.new('ShaderNodeVertexColor'); attr.layer_name = 'Col'
    nt.links.new(attr.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.15
    bsdf.inputs['Alpha'].default_value = 0.72
    _water = m
    return m

def build(vox, name, loc=(0, 0, 0), water=None):
    """water: optional set of colors (tuples) to render with the translucent water material."""
    d = vox.d
    verts, faces, cols, mats = [], [], [], []
    for (x, y, z), c in d.items():
        isw = water is not None and c in water
        for n, quad in FACES:
            nb = (x+n[0], y+n[1], z+n[2])
            if nb in d:
                nbw = water is not None and d[nb] in water
                if not (nbw and not isw):  # draw solid faces behind water
                    continue
            i = len(verts)
            for q in quad:
                verts.append(((x+q[0])*V, (y+q[1])*V, (z+q[2])*V))
            faces.append((i, i+1, i+2, i+3))
            cols.append(c)
            mats.append(1 if isw else 0)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
    for fi, p in enumerate(me.polygons):
        for li in p.loop_indices:
            ca.data[li].color = cols[fi]
    me.materials.append(vox_material())
    me.materials.append(water_material())
    for fi, p in enumerate(me.polygons):
        p.material_index = mats[fi]
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    bpy.context.scene.collection.objects.link(ob)
    return ob

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    global _mat, _water
    _mat = None; _water = None

def setup_scene(res=(2400, 1500), samples=96, bg='#f6efe0', floor='#efe4cc', sun_rot=(52, 0, 35)):
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 4
    s.render.resolution_x, s.render.resolution_y = res
    s.render.film_transparent = False
    s.view_settings.view_transform = 'Standard'
    s.view_settings.look = 'None'
    s.view_settings.exposure = 0.0
    w = bpy.data.worlds.new('W'); s.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = hexc('#cfe6f5')
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.9
    # sun
    sd = bpy.data.lights.new('Sun', 'SUN'); sd.energy = 3.2; sd.angle = math.radians(12)
    sd.color = (1.0, 0.95, 0.86)
    so = bpy.data.objects.new('Sun', sd)
    so.rotation_euler = [math.radians(a) for a in sun_rot]
    s.collection.objects.link(so)
    # floor
    bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
    fl = bpy.context.active_object
    fm = bpy.data.materials.new('Floor'); fm.use_nodes = True
    fm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = hexc(floor)
    fm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    fl.data.materials.append(fm)
    return s

def camera(target, dist=20, elev=30, azim=-45, ortho=None, lens=50):
    s = bpy.context.scene
    cd = bpy.data.cameras.new('Cam')
    if ortho:
        cd.type = 'ORTHO'; cd.ortho_scale = ortho
    else:
        cd.lens = lens
    co = bpy.data.objects.new('Cam', cd)
    s.collection.objects.link(co)
    t = Vector(target)
    e, a = math.radians(elev), math.radians(azim)
    off = Vector((math.cos(e)*math.sin(a), -math.cos(e)*math.cos(a), math.sin(e))) * dist
    co.location = t + off
    d = t - co.location
    co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    s.camera = co
    bpy.context.view_layer.update()
    return co

def project(pt):
    from bpy_extras.object_utils import world_to_camera_view
    s = bpy.context.scene
    p = world_to_camera_view(s, s.camera, Vector(pt))
    return (p.x * s.render.resolution_x, (1 - p.y) * s.render.resolution_y)

def render(path):
    import os
    if os.environ.get('NORENDER'):
        return
    s = bpy.context.scene
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)

def _h(x, y, z, s):
    n = (x * 374761393 + y * 668265263 + z * 2147483647 + s * 1442695041) & 0xffffffff
    n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff) / 65535.0

def noise(x, y, z, scale=4.0, seed=0):
    """smooth value noise 0..1"""
    fx, fy, fz = x / scale, y / scale, z / scale
    ix, iy, iz = int(math.floor(fx)), int(math.floor(fy)), int(math.floor(fz))
    tx, ty, tz = fx - ix, fy - iy, fz - iz
    sm = lambda t: t * t * (3 - 2 * t)
    tx, ty, tz = sm(tx), sm(ty), sm(tz)
    acc = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (tx if dx else 1 - tx) * (ty if dy else 1 - ty) * (tz if dz else 1 - tz)
                acc += w * _h(ix + dx, iy + dy, iz + dz, seed)
    return acc

def soften(vox, x0, y0, z0, n=16, top=True, bottom=False):
    """chip the vertical + top edge voxels of an n-cube at origin for a rounded toy look"""
    x1, y1, z1 = x0 + n - 1, y0 + n - 1, z0 + n - 1
    for z in range(z0, z0 + n):
        for x in (x0, x1):
            for y in (y0, y1):
                vox.d.pop((x, y, z), None)
    for zz, on in ((z1, top), (z0, bottom)):
        if not on:
            continue
        for i in range(n):
            for p in ((x0 + i, y0, zz), (x0 + i, y1, zz), (x0, y0 + i, zz), (x1, y0 + i, zz)):
                vox.d.pop(p, None)

def rot(vox, k, size=16):
    """rotate a character vox k*90 deg about z within a size x size footprint"""
    out = Vox()
    for (x, y, z), c in vox.d.items():
        for _ in range(k % 4):
            x, y = size - 1 - y, x
        out.d[(x, y, z)] = c
    return out
