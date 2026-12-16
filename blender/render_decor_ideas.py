"""Render the zoo decoration ideas (blender/kit/decor_ideas.py) as one labelled sheet.

    python blender/render_decor_ideas.py OUT_DIR [FONT_DIR]

Writes OUT_DIR/decor_ideas.png (and one tile per idea in OUT_DIR/tiles/). FONT_DIR may hold
Fredoka.ttf and Nunito.ttf for the labels (falls back to DejaVu).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))

import lib  # noqa: E402
import decor_ideas as D  # noqa: E402
from roblox_export import bbox  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

TILE = 420


def render_tiles(out):
    tiles = os.path.join(out, 'tiles')
    os.makedirs(tiles, exist_ok=True)
    paths = []
    for i, (title, fn, _, _) in enumerate(D.IDEAS):
        v = fn()
        lo, hi = bbox(v.d)
        cx, cy = (lo[0] + hi[0]) / 2 / 16, (lo[1] + hi[1]) / 2 / 16
        h = hi[2] / 16
        size = max((hi[0] - lo[0]), (hi[1] - lo[1]), hi[2]) / 16
        lib.reset()
        lib.setup_scene(res=(TILE, TILE), samples=20, bg='#fff6e6', floor='#f3e6c8')
        lib.build(v, 'Idea', loc=(-cx, -cy, 0))
        lib.camera((0, 0, h * 0.42), dist=40, elev=26, azim=-32, ortho=size * 1.45 + 0.6)
        path = os.path.join(tiles, '%02d.png' % i)
        lib.render(path)
        paths.append(path)
    return paths


def font(dirs, name, size, fallback):
    for d in dirs:
        p = os.path.join(d, name)
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.truetype(fallback, size)


def sheet(out, paths, font_dir):
    cols = 7
    rows = (len(paths) + cols - 1) // cols
    pad, head, label = 26, 150, 74
    W = cols * TILE + (cols + 1) * pad
    Hh = head + rows * (TILE + label) + (rows + 1) * pad
    img = Image.new('RGB', (W, Hh), (255, 250, 236))
    d = ImageDraw.Draw(img)
    dirs = [font_dir] if font_dir else []
    big = font(dirs, 'Fredoka.ttf', 72, '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
    mid = font(dirs, 'Fredoka.ttf', 34, '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
    small = font(dirs, 'Nunito.ttf', 24, '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
    d.text((pad + 10, 30), 'Tiny Zoo · decoration ideas', font=big, fill=(110, 82, 60))
    d.text((pad + 14, 112), '28 new pieces for paths and grass. Prices are first guesses (coins).', font=small, fill=(158, 128, 100))
    groups = {'Nature': (132, 206, 112), 'Seats': (255, 214, 92), 'Signs & fun': (240, 130, 160),
              'Water & lights': (140, 206, 238), 'Garden': (190, 160, 236)}
    for i, p in enumerate(paths):
        title, _, price, group = D.IDEAS[i]
        r, c = divmod(i, cols)
        x = pad + c * (TILE + pad)
        y = head + pad + r * (TILE + label + pad)
        card = Image.new('RGB', (TILE, TILE + label), (255, 255, 255))
        tile = Image.open(p).convert('RGB')
        card.paste(tile, (0, 0))
        mask = Image.new('L', card.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, card.size[0] - 1, card.size[1] - 1], 28, fill=255)
        img.paste(card, (x, y), mask)
        d.rounded_rectangle([x, y, x + TILE - 1, y + TILE + label - 1], 28, outline=(226, 204, 166), width=4)
        d.text((x + 20, y + TILE + 12), title, font=mid, fill=(110, 82, 60))
        tag = '%d' % price
        tw = d.textlength(tag, font=small)
        d.rounded_rectangle([x + TILE - tw - 76, y + TILE + 16, x + TILE - 18, y + TILE + 54], 19, fill=(255, 214, 92))
        d.ellipse([x + TILE - tw - 66, y + TILE + 24, x + TILE - tw - 44, y + TILE + 46], fill=(255, 200, 64), outline=(230, 160, 40), width=2)
        d.text((x + TILE - tw - 34, y + TILE + 20), tag, font=small, fill=(110, 82, 60))
        col = groups[group]
        gw = d.textlength(group, font=small)
        d.rounded_rectangle([x + 16, y + 16, x + 40 + gw, y + 52], 18, fill=col)
        d.text((x + 28, y + 19), group, font=small, fill=(255, 255, 255))
    img.save(os.path.join(out, 'decor_ideas.png'))


if __name__ == '__main__':
    out = sys.argv[1]
    font_dir = sys.argv[2] if len(sys.argv) > 2 else None
    os.makedirs(out, exist_ok=True)
    sheet(out, render_tiles(out), font_dir)
