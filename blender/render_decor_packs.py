"""Render the Robux decor pack ideas (blender/kit/decor_packs.py): one sheet per pack.

    python blender/render_decor_packs.py OUT_DIR [FONT_DIR] [--fast]

Writes OUT_DIR/pack_<n>.png (6 pieces each, with the pack's name and suggested price).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))

import lib  # noqa: E402
import decor_packs as D  # noqa: E402
from roblox_export import bbox  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

TILE = 460
FAST = '--fast' in sys.argv


def tile(v, path, bg):
    lo, hi = bbox(v.d)
    cx, cy = (lo[0] + hi[0]) / 2 / 16, (lo[1] + hi[1]) / 2 / 16
    h = hi[2] / 16
    size = max((hi[0] - lo[0]), (hi[1] - lo[1]), hi[2]) / 16
    lib.reset()
    lib.setup_scene(res=(TILE, TILE), samples=8 if FAST else 24, bg=bg, floor=bg)
    lib.build(v, 'Piece', loc=(-cx, -cy, 0))
    lib.camera((0, 0, h * 0.45), dist=40, elev=22, azim=-28, ortho=size * 1.4 + 0.6)
    lib.render(path)


def font(dirs, name, size):
    for d in dirs:
        p = os.path.join(d, name)
        if os.path.exists(p):
            f = ImageFont.truetype(p, size)
            try:
                f.set_variation_by_name('Bold')
            except Exception:
                pass
            return f
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', size)


def sheet(out, n, pack, paths, dirs):
    name, blurb, price, col, items = pack
    cols, pad, head, label = 3, 30, 190, 70
    W = cols * TILE + (cols + 1) * pad
    rows = -(-len(items) // cols)
    Hh = head + rows * (TILE + label) + (rows + 1) * pad
    img = Image.new('RGB', (W, Hh), (255, 250, 236))
    d = ImageDraw.Draw(img)
    big, mid, small = font(dirs, 'Fredoka.ttf', 76), font(dirs, 'Fredoka.ttf', 36), font(dirs, 'Nunito.ttf', 28)
    d.rounded_rectangle([pad, 26, W - pad, head - 14], 40, fill=col)
    d.text((pad + 34, 40), name, font=big, fill=(255, 255, 255))
    d.text((pad + 38, 128), blurb, font=small, fill=(255, 255, 255))
    tag = 'R$ %d' % price
    tw = d.textlength(tag, font=mid)
    d.rounded_rectangle([W - pad - tw - 70, 56, W - pad - 26, 112], 28, fill=(255, 250, 236))
    d.text((W - pad - tw - 48, 62), tag, font=mid, fill=(110, 82, 60))
    for i, p in enumerate(paths):
        r, c = divmod(i, cols)
        x = pad + c * (TILE + pad)
        y = head + pad + r * (TILE + label + pad)
        card = Image.new('RGB', (TILE, TILE + label), (255, 255, 255))
        card.paste(Image.open(p).convert('RGB'), (0, 0))
        mask = Image.new('L', card.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, card.size[0] - 1, card.size[1] - 1], 30, fill=255)
        img.paste(card, (x, y), mask)
        d.rounded_rectangle([x, y, x + TILE - 1, y + TILE + label - 1], 30, outline=(226, 204, 166), width=4)
        d.text((x + 22, y + TILE + 12), items[i][0], font=mid, fill=(110, 82, 60))
    img.save(os.path.join(out, 'pack_%d.png' % (n + 1)))


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    out = args[0]
    dirs = [args[1]] if len(args) > 1 else []
    os.makedirs(os.path.join(out, 'tiles'), exist_ok=True)
    only = os.environ.get('PACK')
    for n, pack in enumerate(D.PACKS):
        if only and str(n + 1) != only:
            continue
        bg = '#%02x%02x%02x' % tuple(int(c * 0.25 + 255 * 0.75) for c in pack[3])
        paths = []
        for i, (title, fn) in enumerate(pack[4]):
            path = os.path.join(out, 'tiles', '%d_%d.png' % (n + 1, i))
            tile(fn(), path, bg)
            paths.append(path)
        sheet(out, n, pack, paths, dirs)
