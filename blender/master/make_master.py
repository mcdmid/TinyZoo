"""Make art/master/Animals_Master.blend: the hand-editable master copy of all 200 animals.

Run once from the repo root (needs `pip install bpy`):
    python blender/master/make_master.py

It starts from art/export/animals/Animals.blend (the generated models) and makes them easy to edit by hand:
  * one collection per zone (Zone_01_Garden ...), each animal named exactly as the game knows it
  * animals spread out in rows with their names shown in the viewport, zone titles on the left
  * colours moved from the palette texture into a per-face colour attribute called "Col",
    so a face can be recoloured by painting it (Vertex Paint, face selection) instead of moving UVs
  * Name, Rarity and Zone stored as custom properties on each animal

After editing, export with blender/master/export_master.py (see its header). The master file is then
the source of truth for the animal models: build_animals.py no longer needs to be re-run for them.
"""
import os
import re
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, 'art', 'export', 'animals', 'Animals.blend')
OUT_DIR = os.path.join(ROOT, 'art', 'master')
OUT = os.path.join(OUT_DIR, 'Animals_Master.blend')
CATALOG = os.path.join(ROOT, 'src', 'shared', 'AnimalCatalog.luau')

STEP_X = 13.0   # studs between animals in a row
STEP_Y = 16.0   # studs between zone rows


def read_catalog():
    info = {}
    pat = re.compile(r'Id = "(\w+)", Name = "([^"]+)", Zone = "(\w+)", ZoneNumber = (\d+), Rarity = "(\w+)"')
    with open(CATALOG) as f:
        for line in f:
            m = pat.search(line)
            if m:
                info[m.group(1)] = dict(Name=m.group(2), Zone=m.group(3), ZoneNumber=int(m.group(4)), Rarity=m.group(5))
    return info


def palette_lookup(image):
    w, h = image.size
    px = list(image.pixels)  # linear floats, RGBA

    def at(u, v):
        x = min(w - 1, max(0, int(u * w)))
        y = min(h - 1, max(0, int(v * h)))
        i = (y * w + x) * 4
        return (srgb_to_lin(px[i]), srgb_to_lin(px[i + 1]), srgb_to_lin(px[i + 2]), 1.0)
    return at


def srgb_to_lin(s):
    # the palette PNG holds sRGB values; colour attributes are linear
    return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4


def colour_material():
    m = bpy.data.materials.new('TinyZooPaint')
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    attr = nt.nodes.new('ShaderNodeAttribute')
    attr.attribute_name = 'Col'
    attr.location = (-300, 200)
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
    collection.objects.link(ob)
    ob.hide_select = True
    return ob


def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    info = read_catalog()
    mat = colour_material()
    labels = bpy.data.collections.new('Labels (not exported)')
    bpy.context.scene.collection.children.link(labels)

    zones = sorted((c for c in bpy.data.collections if c.name.startswith('Zone_')), key=lambda c: c.name)
    done = 0
    for zi, zc in enumerate(zones):
        obs = sorted((o for o in zc.objects if o.type == 'MESH'), key=lambda o: o.location.x)
        y = -zi * STEP_Y
        add_label(zc.name[5:].replace('_', ' '), (-8.0, y - 1.0, 0.0), 3.0, labels)
        for i, ob in enumerate(obs):
            me = ob.data
            old = me.materials[0]
            tex = next(n for n in old.node_tree.nodes if n.type == 'TEX_IMAGE')
            look = palette_lookup(tex.image)
            uv = me.uv_layers.active.data
            face_uv = [tuple(uv[poly.loop_indices[0]].uv) for poly in me.polygons]  # read before adding layers
            col = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER')
            for poly, (u, v) in zip(me.polygons, face_uv):
                c = look(u, v)
                for li in poly.loop_indices:
                    col.data[li].color = c
            me.color_attributes.active_color = col
            me.color_attributes.render_color_index = me.color_attributes.find('Col')
            me.materials[0] = mat
            # stand on the ground, in a row
            lo = min(v.co.z for v in me.vertices)
            ob.location = (i * STEP_X, y, -lo)
            ob.show_name = True
            meta = info.get(ob.name, {})
            for k in ('Name', 'Rarity', 'Zone'):
                if k in meta:
                    ob[k] = meta[k]
            done += 1

    # tidy: drop the old palette materials and images
    for m in list(bpy.data.materials):
        if m != mat and m.users == 0:
            bpy.data.materials.remove(m)
    for img in list(bpy.data.images):
        if img.users == 0:
            bpy.data.images.remove(img)

    # a ground plane to stand on, not exported
    bpy.ops.mesh.primitive_plane_add(size=1, location=(STEP_X * 4.5, -STEP_Y * (len(zones) - 1) / 2, 0))
    g = bpy.context.active_object
    g.name = 'Ground (not exported)'
    g.scale = (STEP_X * 10 + 30, STEP_Y * len(zones) + 10, 1)
    g.hide_select = True
    for c in list(g.users_collection):
        c.objects.unlink(g)
    labels.objects.link(g)
    gm = bpy.data.materials.new('Ground')
    gm.diffuse_color = (0.45, 0.62, 0.38, 1)
    gm.use_nodes = True
    gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.45, 0.62, 0.38, 1)
    g.data.materials.append(gm)

    # viewport: solid mode showing the face colours
    bpy.context.scene.unit_settings.system = 'NONE'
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
                        space.overlay.show_extras = True

    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT, compress=True)
    print('master animals:', done, '->', OUT)


if __name__ == '__main__':
    main()
