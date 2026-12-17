"""Game pass icons for the Robux decor packs (512x512), in the shop icon style.

    python tools/pack_icons.py TILES_DIR OUT_DIR

TILES_DIR = the tiles folder blender/render_decor_packs.py writes (pack_tile <pack>_<piece>.png).
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 1024
CREAM = (255, 248, 232)
COCOA = (92, 64, 51)
ICONS = [  # (file, colour, title, tiles)
    ('icon_sweettreats', (240, 130, 160), 'Sweet Treats', ['1_0', '1_4', '1_1', '1_5']),
    ('icon_springblossom', (132, 206, 112), 'Spring Blossom', ['3_0', '3_3', '3_9', '3_4']),
]


def font(size):
    f = ImageFont.truetype('/tmp/fonts/Fredoka.ttf', size)
    try:
        f.set_variation_by_name('Bold')
    except Exception:
        pass
    return f


def make(tiles_dir, out_dir, name, col, title, tiles):
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([20, 20, S - 20, S - 20], radius=210, fill=CREAM)
    d.rounded_rectangle([64, 64, S - 64, S - 64], radius=170, fill=col)
    # 2x2 window of the pack's pieces
    cell, gap, top = 360, 24, 110
    x0 = (S - 2 * cell - gap) // 2
    for i, t in enumerate(tiles):
        tile = Image.open(os.path.join(tiles_dir, t + '.png')).convert('RGB')
        w = tile.size[0]
        tile = tile.crop((int(w * 0.1), int(w * 0.06), int(w * 0.9), int(w * 0.86))).resize((cell, cell), Image.LANCZOS)
        x = x0 + (i % 2) * (cell + gap)
        y = top + (i // 2) * (cell + gap)
        mask = Image.new('L', (cell, cell), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, cell - 1, cell - 1], radius=60, fill=255)
        d.rounded_rectangle([x - 10, y - 10, x + cell + 9, y + cell + 9], radius=68, fill=CREAM)
        im.paste(tile, (x, y), mask)
    # name pill
    f = font(84)
    tw = d.textlength(title, font=f)
    py = S - 200
    d.rounded_rectangle([(S - tw) / 2 - 44, py, (S + tw) / 2 + 44, py + 118], radius=59, fill=CREAM, outline=COCOA, width=8)
    d.text((S / 2, py + 58), title, font=f, fill=COCOA, anchor='mm')
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(out_dir, name + '.png'))


if __name__ == '__main__':
    os.makedirs(sys.argv[2], exist_ok=True)
    for name, col, title, tiles in ICONS:
        make(sys.argv[1], sys.argv[2], name, col, title, tiles)
