"""Turn Vox pieces into Roblox-ready meshes.

Reusable for any voxel game: greedy-meshes each piece, maps every colour into one
shared palette texture, and exports FBX sets plus a Studio setup script.

Units: 1 Blender unit = 1 Roblox stud. VOXEL_STUDS sets the voxel size.
Axes: Blender (x, y, z) with z up -> Roblox (X, Y, Z) = (x, z, -y).
"""
import math
import os

import bpy
from PIL import Image

VOXEL_STUDS = 5.0 / 16.0  # 1 block (16 voxels) = 5 studs, so a 1-block visitor is player sized

CELL = 16          # palette cell size in pixels
GRID = 32          # palette is GRID x GRID cells (1024 colours)


def lin_to_srgb8(c):
    def f(x):
        x = max(0.0, min(1.0, x))
        s = x * 12.92 if x <= 0.0031308 else 1.055 * (x ** (1 / 2.4)) - 0.055
        return int(round(s * 255))
    return (f(c[0]), f(c[1]), f(c[2]))


class Palette:
    def __init__(self):
        self.index = {}
        self.colours = []

    def get(self, lin):
        key = lin_to_srgb8(lin)
        i = self.index.get(key)
        if i is None:
            if len(self.colours) >= GRID * GRID:
                # out of cells: reuse the nearest existing colour
                return min(range(len(self.colours)),
                           key=lambda j: sum((a - b) ** 2 for a, b in zip(self.colours[j], key)))
            i = len(self.colours)
            self.index[key] = i
            self.colours.append(key)
        return i

    def uv(self, i):
        cx, cy = i % GRID, i // GRID
        return ((cx + 0.5) / GRID, 1.0 - (cy + 0.5) / GRID)

    def save(self, path):
        img = Image.new('RGB', (GRID * CELL, GRID * CELL), (255, 0, 255))
        px = img.load()
        for i, c in enumerate(self.colours):
            cx, cy = i % GRID, i // GRID
            for x in range(cx * CELL, cx * CELL + CELL):
                for y in range(cy * CELL, cy * CELL + CELL):
                    px[x, y] = c
        img.save(path)


# direction -> (axis index, sign)
DIRS = [(0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)]


def greedy_quads(d, skip=None):
    """d: {(x,y,z): colour}. Returns (axis, sign, slice, u0, v0, u1, v1, colour) for visible faces,
    merging same-colour neighbours into rectangles. skip(p, axis, sign) -> True drops that face."""
    out = []
    for axis, sign in DIRS:
        ua, va = [a for a in range(3) if a != axis]
        slices = {}
        for p, c in d.items():
            n = list(p); n[axis] += sign
            if tuple(n) in d:
                continue
            if skip and skip(p, axis, sign):
                continue
            s = p[axis] + (1 if sign > 0 else 0)
            slices.setdefault(s, {})[(p[ua], p[va])] = c
        for s, cells in slices.items():
            used = set()
            for (u, v) in sorted(cells):
                if (u, v) in used:
                    continue
                c = cells[(u, v)]
                u1 = u + 1
                while (u1, v) in cells and (u1, v) not in used and cells[(u1, v)] == c:
                    u1 += 1
                v1 = v + 1
                while all((uu, v1) in cells and (uu, v1) not in used and cells[(uu, v1)] == c for uu in range(u, u1)):
                    v1 += 1
                for uu in range(u, u1):
                    for vv in range(v, v1):
                        used.add((uu, vv))
                out.append((axis, sign, s, u, v, u1, v1, c))
    return out


def bbox(d):
    xs = [p[0] for p in d]; ys = [p[1] for p in d]; zs = [p[2] for p in d]
    return (min(xs), min(ys), min(zs)), (max(xs) + 1, max(ys) + 1, max(zs) + 1)


class Piece:
    """One modular model. vox: Vox. collide: 'box' | 'precise' | 'none'. top_only: no bottom faces (flat decals).
    slab: drop bottom and side faces (ground tiles that sit edge to edge). transparency: 0..1."""

    def __init__(self, name, vox, collide='box', top_only=False, slab=False, transparency=0.0, folder=None):
        self.name = name
        self.d = dict(vox.d)
        self.collide = collide
        self.top_only = top_only
        self.slab = slab
        self.transparency = transparency
        self.folder = folder
        (self.lo, self.hi) = bbox(self.d)
        self._quads = greedy_quads(self.d, self.skip)
        # Roblox centres a mesh on the box around its vertices, so measure that, not the voxels
        lo, hi = [1e9] * 3, [-1e9] * 3
        for axis, sign, s, u0, v0, u1, v1, col in self._quads:
            ua, va = [a for a in range(3) if a != axis]
            for k, (a, b) in ((axis, (s, s)), (ua, (u0, u1)), (va, (v0, v1))):
                lo[k] = min(lo[k], a); hi[k] = max(hi[k], b)
        self.mlo, self.mhi = tuple(lo), tuple(hi)

    @property
    def centre(self):
        return tuple((a + b) / 2 for a, b in zip(self.mlo, self.mhi))

    def size_studs(self):
        """Roblox Size (X, Y, Z) of the mesh bounding box, times the piece's optional `scale`
        (Roblox X, Y, Z), which the setup script applies when it sizes the part."""
        sx, sy, sz = ((b - a) * VOXEL_STUDS for a, b in zip(self.mlo, self.mhi))
        k = getattr(self, 'scale', (1, 1, 1))
        return (sx * k[0], sz * k[1], sy * k[2])

    def skip(self, p, axis, sign):
        if self.top_only:
            return axis == 2 and sign < 0  # painted decals: nothing underneath to see
        if self.slab:
            # ground tiles sit on nothing: drop the bottom. Sides stay so every tile is a solid slab.
            return axis == 2 and sign < 0
        return False

    def quads(self):
        return self._quads


def make_material(name, palette_path):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(palette_path)
    tex.interpolation = 'Closest'
    nt.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.8
    return m


def build_object(piece, palette, material, location=(0, 0, 0)):
    """Mesh centred on its bounding box (Roblox recentres meshes the same way)."""
    c = piece.centre
    V = VOXEL_STUDS
    verts, faces, uvs = [], [], []
    for axis, sign, s, u0, v0, u1, v1, col in piece.quads():
        ua, va = [a for a in range(3) if a != axis]
        corners = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        quad = []
        for (uu, vv) in corners:
            p = [0, 0, 0]
            p[axis] = s; p[ua] = uu; p[va] = vv
            quad.append(tuple((p[k] - c[k]) * V for k in range(3)))
        # winding: normal must point along sign * axis
        e1 = [quad[1][k] - quad[0][k] for k in range(3)]
        e2 = [quad[2][k] - quad[0][k] for k in range(3)]
        n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]]
        if (n[axis] > 0) != (sign > 0):
            quad.reverse()
        i = len(verts)
        verts.extend(quad)
        faces.append((i, i + 1, i + 2, i + 3))
        uvs.append(palette.uv(palette.get(col)))
    me = bpy.data.meshes.new(piece.name)
    me.from_pydata(verts, [], faces)
    me.update()
    uv = me.uv_layers.new(name='UVMap')
    for fi, poly in enumerate(me.polygons):
        for li in poly.loop_indices:
            uv.data[li].uv = uvs[fi]
    me.materials.append(material)
    ob = bpy.data.objects.new(piece.name, me)
    ob.location = location
    bpy.context.scene.collection.objects.link(ob)
    return ob, len(faces) * 2


def export_fbx(objects, path):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in objects:
        ob.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={'MESH'},
        apply_unit_scale=True, apply_scale_options='FBX_SCALE_UNITS', global_scale=1.0,
        axis_forward='-Z', axis_up='Y', mesh_smooth_type='FACE',
        path_mode='COPY', embed_textures=True, bake_space_transform=False)


def lua_vec(v):
    return 'Vector3.new(%s)' % ', '.join(('%.4f' % x).rstrip('0').rstrip('.') for x in v)


def write_setup_lua(set_name, pieces, path):
    """Studio Command Bar script: select the imported model, paste, press Enter."""
    lines = [
        '-- Tiny Zoo asset setup for the "%s" set.' % set_name,
        '-- 1. Import %s_All.fbx with Import 3D (Merge Meshes unticked).' % set_name,
        '-- 2. Select the imported model in the Explorer.',
        '-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.',
        '-- It tidies the pieces and moves them to ReplicatedStorage > Assets > %s, then press Ctrl+S.' % set_name,
        'local SPECS = {',
    ]
    for p in pieces:
        lines.append('\t["%s"] = { Size = %s, Collide = %s, Precise = %s, Transparency = %s },' % (
            p.name, lua_vec(p.size_studs()), 'false' if p.collide == 'none' else 'true',
            'true' if p.collide == 'precise' else 'false', p.transparency))
    lines += [
        '}',
        'local Selection = game:GetService("Selection")',
        'local model = Selection:Get()[1]',
        'assert(model, "Select the imported %s model first")' % set_name,
        'local out = Instance.new("Model")',
        'out.Name = "%s"' % set_name,
        'local found, missing = 0, {}',
        'local seen = {}',
        'for _, part in model:GetDescendants() do',
        '\tlocal spec = part:IsA("MeshPart") and SPECS[part.Name]',
        '\tif spec and not seen[part.Name] then',
        '\t\tseen[part.Name] = true',
        '\t\tfound += 1',
        '\t\tlocal pivot = part.Position',
        '\t\tpart.Size = spec.Size',
        '\t\tpart.Position = pivot',
        '\t\tpart.Anchored = true',
        '\t\tpart.CanCollide = spec.Collide',
        '\t\tpart.CanQuery = spec.Collide',
        '\t\tpart.CanTouch = false',
        '\t\tpart.CollisionFidelity = if spec.Precise then Enum.CollisionFidelity.PreciseConvexDecomposition else Enum.CollisionFidelity.Box',
        '\t\tpart.Transparency = spec.Transparency',
        '\t\tpart.CastShadow = spec.Transparency == 0',
        '\t\tpart.Material = Enum.Material.SmoothPlastic',
        '\t\tpart.Parent = out',
        '\tend',
        'end',
        'for name in SPECS do',
        '\tif not seen[name] then table.insert(missing, name) end',
        'end',
        'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
        'local assets = ReplicatedStorage:FindFirstChild("Assets")',
        'if not assets then',
        '\tassets = Instance.new("Folder")',
        '\tassets.Name = "Assets"',
        '\tassets.Parent = ReplicatedStorage',
        'end',
        'local folder = assets:FindFirstChild("%s")' % set_name,
        'if not folder then',
        '\tfolder = Instance.new("Folder")',
        '\tfolder.Name = "%s"' % set_name,
        '\tfolder.Parent = assets',
        'end',
        'folder:ClearAllChildren()',
        'out.Parent = folder',
        'model:Destroy()',
        'Selection:Set({ out })',
        'print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))',
    ]
    with open(path, 'w', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')
