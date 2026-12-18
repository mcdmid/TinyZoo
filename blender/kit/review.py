"""Contact sheets for reviewing exported pieces: one framed render per piece, labelled, in a grid.

    import review
    review.sheet([('Lily pad', piece), ...], 'Pond pen decor', 'out.png')

Pieces are roblox_export.Piece objects, rendered with the same greedy mesh and palette texture
the game gets, so what the sheet shows is what Studio shows.
"""
import math
import os

import bpy
from mathutils import Vector

import lib
import roblox_export as RX

BG = (246, 239, 224)
INK = (90, 60, 40)
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'


def _font(size):
    from PIL import ImageFont
    for f in (FONT, '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def _scene(tile, samples):
    lib.reset()
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 3
    s.render.resolution_x = s.render.resolution_y = tile
    s.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('W')
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = lib.hexc('#f6efe0')
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = 0.85
    sd = bpy.data.lights.new('Sun', 'SUN')
    sd.energy = 3.0
    sd.angle = math.radians(14)
    sd.color = (1.0, 0.96, 0.88)
    so = bpy.data.objects.new('Sun', sd)
    so.rotation_euler = [math.radians(a) for a in (48, 0, 30)]
    s.collection.objects.link(so)
    cd = bpy.data.cameras.new('Cam')
    cd.type = 'ORTHO'
    co = bpy.data.objects.new('Cam', cd)
    s.collection.objects.link(co)
    s.camera = co
    return s, co


def render_tiles(items, folder, tile=380, samples=14, elev=28, azim=-32, floor=True):
    """items: [(label, Piece)]. Renders <folder>/tile_NNN.png for each and returns their paths."""
    os.makedirs(folder, exist_ok=True)
    s, cam = _scene(tile, samples)
    palette = RX.Palette()
    for _, p in items:
        for c in p.d.values():
            palette.get(c)
    pal = os.path.join(folder, '_palette.png')
    palette.save(pal)
    mat = RX.make_material('Review', pal)
    fl = None
    if floor:
        bpy.ops.mesh.primitive_plane_add(size=2000, location=(0, 0, 0))
        fl = bpy.context.active_object
        fm = bpy.data.materials.new('Floor')
        fm.use_nodes = True
        fm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = lib.hexc('#efe4cc')
        fm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
        fl.data.materials.append(fm)
    obs = []
    for i, (_, p) in enumerate(items):
        ob, _t = RX.build_object(p, palette, mat)
        ob.hide_render = True
        obs.append(ob)
    paths = []
    e, a = math.radians(elev), math.radians(azim)
    view = Vector((math.cos(e) * math.sin(a), -math.cos(e) * math.cos(a), math.sin(e)))
    for i, ((label, p), ob) in enumerate(zip(items, obs)):
        ob.hide_render = False
        sx, sy, sz = ((b - lo) * RX.VOXEL_STUDS for lo, b in zip(p.mlo, p.mhi))
        ob.location = (0, 0, sz / 2)  # sit it on the floor (mesh is centred on its box)
        if fl:
            fl.location = (0, 0, 0)
        bpy.context.view_layer.update()
        # fit: project the 8 box corners onto the camera plane
        right = Vector((math.cos(a), math.sin(a), 0))
        up = view.cross(right).normalized()
        if up.z < 0:
            up = -up
        xs, ys = [], []
        for cx in (-sx / 2, sx / 2):
            for cy in (-sy / 2, sy / 2):
                for cz in (0, sz):
                    v = Vector((cx, cy, cz))
                    xs.append(v.dot(right))
                    ys.append(v.dot(up))
        span = max(max(xs) - min(xs), max(ys) - min(ys)) * 1.18 + 0.4
        mid = right * ((max(xs) + min(xs)) / 2) + up * ((max(ys) + min(ys)) / 2)
        cam.data.ortho_scale = span
        cam.location = mid + view * 400
        cam.rotation_euler = (-view).to_track_quat('-Z', 'Y').to_euler()
        cam.data.clip_end = 2000
        out = os.path.join(folder, 'tile_%03d.png' % i)
        s.render.filepath = out
        bpy.ops.render.render(write_still=True)
        ob.hide_render = True
        paths.append(out)
    return paths


def compose(tiles, labels, title, path, cols=6, subtitle=None):
    from PIL import Image, ImageDraw
    ims = [Image.open(t).convert('RGB') for t in tiles]
    tw, th = ims[0].size
    rows = (len(ims) + cols - 1) // cols
    head = 110 if subtitle else 80
    sheet = Image.new('RGB', (tw * cols, head + rows * (th + 44)), BG)
    dr = ImageDraw.Draw(sheet)
    dr.text((24, 18), title, fill=INK, font=_font(40))
    if subtitle:
        dr.text((26, 68), subtitle, fill=(140, 110, 90), font=_font(22))
    f = _font(20)
    for i, (im, lab) in enumerate(zip(ims, labels)):
        x, y = (i % cols) * tw, head + (i // cols) * (th + 44)
        sheet.paste(im, (x, y))
        t = '%d. %s' % (i + 1, lab)
        while dr.textlength(t, font=f) > tw - 8 and len(t) > 4:
            t = t[:-2]
        dr.text((x + (tw - dr.textlength(t, font=f)) / 2, y + th + 8), t, fill=INK, font=f)
    sheet.save(path)
    return path
