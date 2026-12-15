"""Export the hand-edited master animals back to Roblox-ready files.

Run it INSIDE Blender with Animals_Master.blend open:
    Scripting tab > Open > blender/master/export_master.py > Run Script (the triangle button)
or from a command line:
    blender art/master/Animals_Master.blend --background --python blender/master/export_master.py

It writes, in art/export/animals/:
    Animals_<NN>_<Zone>.fbx   one per zone collection (same names as before, so the same import steps work)
    AnimalPalette.png         every face colour used, one cell each
    Animals_setup.lua         the Command Bar script, with each animal's new size
and updates the sizes in src/shared/AnimalCatalog.luau.

What it reads from the master file: in every "Zone_..." collection, each animal is an Empty named with the
animal's game id, and all MESH objects parented under it are joined into one model (modifiers, rotation and
scale applied; where the animal stands in the file is ignored). A plain mesh with no parent also counts as
one animal. Colours come from the face colour attribute "Col", or any other colour
attribute if a block has no "Col" (blocks with no colour attribute export white).
Don't rename the animal Empties: the name is how the game finds the model.
The master file itself is not changed.
"""
import os
import re

import bpy

TRI_LIMIT = 20000  # Roblox MeshPart limit
CELL, GRID = 16, 32  # palette: 32 x 32 cells of 16 px


def lin_to_srgb8(c):
    def f(x):
        x = max(0.0, min(1.0, x))
        s = x * 12.92 if x <= 0.0031308 else 1.055 * (x ** (1 / 2.4)) - 0.055
        return int(round(s * 255))
    return (f(c[0]), f(c[1]), f(c[2]))


class Palette:
    def __init__(self):
        self.index, self.colours = {}, []

    def get(self, key):
        i = self.index.get(key)
        if i is None:
            if len(self.colours) >= GRID * GRID:
                return min(range(len(self.colours)), key=lambda j: sum((a - b) ** 2 for a, b in zip(self.colours[j], key)))
            i = len(self.colours)
            self.index[key] = i
            self.colours.append(key)
        return i

    @staticmethod
    def uv(i):
        cx, cy = i % GRID, i // GRID
        return ((cx + 0.5) / GRID, 1.0 - (cy + 0.5) / GRID)

    def save(self, path):
        size = GRID * CELL
        img = bpy.data.images.new('AnimalPalette_export', size, size, alpha=False)
        px = [1.0, 0.0, 1.0, 1.0] * (size * size)
        for i, c in enumerate(self.colours):
            cx, cy = i % GRID, i // GRID
            r, g, b = (v / 255.0 for v in c)
            for y in range(cy * CELL, cy * CELL + CELL):
                row = size - 1 - y  # Blender images start at the bottom
                for x in range(cx * CELL, cx * CELL + CELL):
                    k = (row * size + x) * 4
                    px[k:k + 4] = (r, g, b, 1.0)
        img.pixels = px
        img.filepath_raw = path
        img.file_format = 'PNG'
        img.save()
        return img


def face_colours(me):
    """sRGB8 colour of every polygon, from the 'Col' attribute (white if missing).

    Blocks Cam paints in Vertex Paint mode get a new attribute (usually
    "Color"), so fall back to the active or first colour attribute."""
    ca = me.color_attributes
    attr = ca.get('Col') or ca.active_color or (ca[0] if len(ca) else None)
    out = []
    for poly in me.polygons:
        if attr is None:
            out.append((255, 255, 255))
            continue
        if attr.domain == 'CORNER':
            cs = [attr.data[li].color for li in poly.loop_indices]
        elif attr.domain == 'POINT':
            cs = [attr.data[me.loops[li].vertex_index].color for li in poly.loop_indices]
        else:  # FACE
            cs = [attr.data[poly.index].color]
        avg = [sum(c[k] for c in cs) / len(cs) for k in range(3)]
        out.append(lin_to_srgb8(avg))
    return out


def lua_vec(v):
    return 'Vector3.new(%s)' % ', '.join(('%.4f' % x).rstrip('0').rstrip('.') for x in v)


def main():
    root = os.path.dirname(os.path.dirname(bpy.path.abspath('//').rstrip('/\\')))
    out_dir = os.path.join(root, 'art', 'export', 'animals')
    catalog = os.path.join(root, 'src', 'shared', 'AnimalCatalog.luau')
    assert os.path.isdir(out_dir), 'Open art/master/Animals_Master.blend from the TinyZoo folder first'
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')

    depsgraph = bpy.context.evaluated_depsgraph_get()
    zones = sorted((c for c in bpy.data.collections if c.name.startswith('Zone_')), key=lambda c: c.name)

    # 1. one joined, centred mesh per animal, with its face colours
    items = []  # (zone id, name, mesh, colours, size, tris)
    palette = Palette()
    for zc in zones:
        zid = zc.name[5:]
        roots = [o for o in zc.objects if o.parent is None and (o.type == 'EMPTY' or o.type == 'MESH')]
        for root in sorted(roots, key=lambda o: o.location.x):
            parts = [root] if root.type == 'MESH' else []
            parts += [o for o in root.children_recursive if o.type == 'MESH']
            if not parts:
                continue
            origin = root.matrix_world.to_translation()
            verts, faces, cols = [], [], []
            for ob in parts:
                ev = ob.evaluated_get(depsgraph)
                me = bpy.data.meshes.new_from_object(ev, depsgraph=depsgraph)
                m = ob.matrix_world.copy()
                m.translation -= origin
                me.transform(m)
                base = len(verts)
                verts += [tuple(v.co) for v in me.vertices]
                faces += [tuple(base + i for i in p.vertices) for p in me.polygons]
                cols += face_colours(me)
                bpy.data.meshes.remove(me)
            lo = [min(v[k] for v in verts) for k in range(3)]
            hi = [max(v[k] for v in verts) for k in range(3)]
            centre = [(a + b) / 2 for a, b in zip(lo, hi)]
            verts = [(v[0] - centre[0], v[1] - centre[1], v[2] - centre[2]) for v in verts]
            me = bpy.data.meshes.new(root.name + '__export')
            me.from_pydata(verts, [], faces)
            me.update()
            for c in cols:
                palette.get(c)
            size = (hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1])  # Roblox X, Y, Z
            tris = sum(len(p.vertices) - 2 for p in me.polygons)
            assert tris <= TRI_LIMIT, '%s has %d triangles (Roblox limit %d)' % (root.name, tris, TRI_LIMIT)
            items.append((zid, root.name, me, cols, size, tris))

    # 2. palette texture and material
    pal_path = os.path.join(out_dir, 'AnimalPalette.png')
    img = palette.save(pal_path)
    mat = bpy.data.materials.new('TinyZooAnimals_export')
    mat.use_nodes = True
    nt = mat.node_tree
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = img
    tex.interpolation = 'Closest'
    nt.links.new(tex.outputs['Color'], nt.nodes['Principled BSDF'].inputs['Base Color'])

    # 3. palette UVs, then one FBX per zone (temporary objects carry the real names)
    renamed = {}
    for ob in bpy.data.objects:
        if any(ob.name == it[1] for it in items):
            renamed[ob.name] = ob
    for name, ob in renamed.items():
        ob.name = name + '__master'
    temp = []
    by_zone = {}
    try:
        for zid, name, me, cols, size, tris in items:
            for k in list(me.uv_layers):
                me.uv_layers.remove(k)
            me.uv_layers.new(name='UVMap')
            uv = me.uv_layers['UVMap'].data
            for poly, c in zip(me.polygons, cols):
                u, v = Palette.uv(palette.get(c))
                for li in poly.loop_indices:
                    uv[li].uv = (u, v)
            for k in [a.name for a in me.color_attributes]:
                me.color_attributes.remove(me.color_attributes[k])
            me.materials.clear()
            me.materials.append(mat)
            tob = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(tob)
            temp.append(tob)
            by_zone.setdefault(zid, []).append(tob)
        for zid, obs in by_zone.items():
            bpy.ops.object.select_all(action='DESELECT')
            for o in obs:
                o.select_set(True)
            bpy.ops.export_scene.fbx(
                filepath=os.path.join(out_dir, 'Animals_%s.fbx' % zid), use_selection=True, object_types={'MESH'},
                apply_unit_scale=True, apply_scale_options='FBX_SCALE_UNITS', global_scale=1.0,
                axis_forward='-Z', axis_up='Y', mesh_smooth_type='FACE',
                path_mode='COPY', embed_textures=True, bake_space_transform=False)
            print('exported', zid, len(obs), 'animals')
    finally:
        for o in temp:
            me = o.data
            bpy.data.objects.remove(o)
            bpy.data.meshes.remove(me)
        for name, ob in renamed.items():
            ob.name = name
        bpy.data.materials.remove(mat)
        bpy.data.images.remove(img)

    # 4. setup script and catalogue sizes
    sizes = {it[1]: it[4] for it in items}
    zone_of = {it[1]: it[0] for it in items}
    lines = [
        '-- Tiny Zoo animals setup. Works for every Animals_<NN>_<Zone>.fbx file.',
        '-- Generated by blender/master/export_master.py from art/master/Animals_Master.blend.',
        '-- 1. Home > Import 3D, pick one Animals_..._.fbx, untick Merge Meshes, Import.',
        '-- 2. Click the imported model in the Explorer.',
        '-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.',
        '-- Each animal goes to ReplicatedStorage > Assets > Animals > <zone>. Other zones are left alone.',
        'local SPECS = {',
    ]
    for it in items:
        lines.append('\t["%s"] = { Zone = "%s", Size = %s },' % (it[1], it[0], lua_vec(it[4])))
    lines += [
        '}',
        'local Selection = game:GetService("Selection")',
        'local model = Selection:Get()[1]',
        'assert(model, "Select the imported animals model first")',
        'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
        'local function folder(parent, name)',
        '\tlocal f = parent:FindFirstChild(name)',
        '\tif not f then',
        '\t\tf = Instance.new("Folder")',
        '\t\tf.Name = name',
        '\t\tf.Parent = parent',
        '\tend',
        '\treturn f',
        'end',
        'local animals = folder(folder(ReplicatedStorage, "Assets"), "Animals")',
        'local found, zones = 0, {}',
        'for _, part in model:GetDescendants() do',
        '\tlocal spec = part:IsA("MeshPart") and SPECS[part.Name]',
        '\tif spec then',
        '\t\tlocal zoneFolder = folder(animals, spec.Zone)',
        '\t\tlocal old = zoneFolder:FindFirstChild(part.Name)',
        '\t\tif old then old:Destroy() end',
        '\t\tlocal pivot = part.Position',
        '\t\tpart.Size = spec.Size',
        '\t\tpart.Position = pivot',
        '\t\tpart.Anchored = true',
        '\t\tpart.CanCollide = false',
        '\t\tpart.CanQuery = true',
        '\t\tpart.CanTouch = false',
        '\t\tpart.CollisionFidelity = Enum.CollisionFidelity.Box',
        '\t\tpart.Material = Enum.Material.SmoothPlastic',
        '\t\tpart.Parent = zoneFolder',
        '\t\tfound += 1',
        '\t\tzones[spec.Zone] = true',
        '\tend',
        'end',
        'model:Destroy()',
        'local names = {}',
        'for z in zones do table.insert(names, z) end',
        'table.sort(names)',
        'print(("[TinyZoo] %d animals ready in ReplicatedStorage > Assets > Animals (%s)"):format(found, table.concat(names, ", ")))',
    ]
    with open(os.path.join(out_dir, 'Animals_setup.lua'), 'w', newline='\r\n') as f:
        f.write('\n'.join(lines) + '\n')

    with open(catalog) as f:
        text = f.read()

    def fix(m):
        aid = m.group(1)
        return m.group(0) if aid not in sizes else m.group(0)[:m.start(2) - m.start(0)] + lua_vec(sizes[aid]) + m.group(0)[m.end(2) - m.start(0):]
    text = re.sub(r'\{ Id = "(\w+)".*?Size = (Vector3\.new\([^)]*\))', fix, text)
    text = text.replace('-- Generated by blender/build_animals.py. Do not edit by hand: change blender/kit/zoo200.py and rebuild.',
                        '-- Sizes are written by blender/master/export_master.py from art/master/Animals_Master.blend.')
    with open(catalog, 'w') as f:
        f.write(text)

    print('[TinyZoo] Exported %d animals in %d zones, %d colours, max %d triangles.' % (
        len(items), len(by_zone), len(palette.colours), max(it[5] for it in items)))


main()
