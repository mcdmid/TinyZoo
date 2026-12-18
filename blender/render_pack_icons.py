"""Game pass icons for the Robux decor packs: a little scene built from the real in-game pack
models (blender/kit/decor_packs.py) with cube visitors enjoying them, framed in the shop icon style.

    python blender/render_pack_icons.py OUT_DIR FONT [--fast]

FONT = path to Fredoka.ttf. Writes OUT_DIR/icon_sweettreats.png and icon_springblossom.png (512x512)
plus the raw scene renders OUT_DIR/scene_<name>.png (1024x1024).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))

import bpy  # noqa: E402
import lib  # noqa: E402
import decor_packs as D  # noqa: E402
import visitors as VS  # noqa: E402
from roblox_export import bbox  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

FAST = '--fast' in sys.argv
RES = 1024
VIS = {name: kw for name, kw in VS.VISITORS}

# (piece fn, x, y, turn degrees) in blocks; front of a piece is -y, camera looks from the front-left.
SCENES = {
    'sweettreats': dict(
        title='Sweet Treats', col=(240, 130, 160), grass='#9fd884', path='#fff1d8',
        pieces=[
            (D.donut_arch, 0, 2.0, 0), (D.lollipop_tree, -2.7, 2.4, 0), (D.lollipop_tree, 2.8, 2.6, 25),
            (D.ice_cream_fountain, -2.4, -0.9, 0), (D.cupcake_seat, 2.9, 0.2, -20),
            (D.candy_cane_lamp, 1.7, -3.3, 0), (D.gumdrop_bushes, -1.9, -3.4, 0), (D.gumdrop_bushes, 3.6, -2.6, 0)],
        visitors=[('Ice cream fan', -0.7, -1.0, -60), ('Balloon kid', 0.5, -2.0, 30)],
        cam=dict(target=(-0.5, -0.6, 1.3), ortho=8.6)),
    'springblossom': dict(
        title='Spring Blossom', col=(132, 206, 112), grass='#9fd884', path='#f3e2c6',
        pieces=[
            (D.swing_tree, -2.9, 2.4, 0), (D.blossom_arch, 0, 2.2, 0), (D.butterfly_topiary, 2.9, 2.8, 0),
            (D.tulip_planter, -2.6, -0.6, 0), (D.beehive_stand, 2.7, 0.3, 0),
            (D.picnic_blanket, 2.4, -2.4, 0), (D.blossom_lantern, -1.4, -3.4, 0)],
        visitors=[('Sunhat visitor', -0.6, -0.9, -50), ('Explorer kid', 0.7, -1.9, 40)],
        cam=dict(target=(-0.5, -0.6, 1.3), ortho=8.6)),
}


def place(v, name, x, y, turn):
    lo, hi = bbox(v.d)
    ob = lib.build(v, name)
    cx, cy = (lo[0] + hi[0]) / 2 / 16, (lo[1] + hi[1]) / 2 / 16
    # rotate about the piece's centre, then move it to (x, y)
    a = math.radians(turn)
    ob.rotation_euler = (0, 0, a)
    rx = cx * math.cos(a) - cy * math.sin(a)
    ry = cx * math.sin(a) + cy * math.cos(a)
    ob.location = (x - rx, y - ry, 0)
    return ob


def flat(name, x0, y0, x1, y1, h, col):
    bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, (y0 + y1) / 2, h / 2))
    ob = bpy.context.active_object
    ob.scale = (x1 - x0, y1 - y0, h)
    m = bpy.data.materials.new(name); m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = lib.hexc(col)
    m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    ob.data.materials.append(m)
    return ob


def scene(key, sc, path):
    lib.reset()
    lib.setup_scene(res=(RES, RES), samples=16 if FAST else 64, bg=sc['grass'], floor=sc['grass'])
    # stepping-stone path down the middle, through the arch towards the camera
    for i in range(-7, 7):
        flat('Path%d' % i, -0.8, i + 0.06, 0.8, i + 0.94, 0.04, sc['path'])
    for i, (fn, x, y, turn) in enumerate(sc['pieces']):
        place(fn(), 'P%d' % i, x, y, turn)
    for i, (who, x, y, turn) in enumerate(sc['visitors']):
        place(VS.visitor(**VIS[who]), 'V%d' % i, x, y, turn)
    c = sc['cam']
    lib.camera(c['target'], dist=60, elev=30, azim=-30, ortho=c['ortho'])
    lib.render(path)


def font(path, size):
    f = ImageFont.truetype(path, size)
    try:
        f.set_variation_by_name('Bold')
    except Exception:
        pass
    return f


def frame(scene_png, out_png, col, title, font_path):
    S = 1024
    cream, cocoa = (255, 248, 232), (92, 64, 51)
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([20, 20, S - 20, S - 20], radius=210, fill=cream)
    d.rounded_rectangle([56, 56, S - 56, S - 56], radius=180, fill=col)
    inner = 88
    w = S - 2 * inner
    pic = Image.open(scene_png).convert('RGB').resize((w, w), Image.LANCZOS)
    mask = Image.new('L', (w, w), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, w - 1], radius=150, fill=255)
    im.paste(pic, (inner, inner), mask)
    f = font(font_path, 88)
    tw = d.textlength(title, font=f)
    py = S - 214
    d.rounded_rectangle([(S - tw) / 2 - 46, py, (S + tw) / 2 + 46, py + 124], radius=62, fill=cream, outline=cocoa, width=8)
    d.text((S / 2, py + 61), title, font=f, fill=cocoa, anchor='mm')
    im.resize((512, 512), Image.LANCZOS).save(out_png)


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    out, font_path = args[0], args[1]
    os.makedirs(out, exist_ok=True)
    only = os.environ.get('ICON')
    for key, sc in SCENES.items():
        if only and only != key:
            continue
        raw = os.path.join(out, 'scene_%s.png' % key)
        scene(key, sc, raw)
        frame(raw, os.path.join(out, 'icon_%s.png' % key), sc['col'], sc['title'], font_path)
