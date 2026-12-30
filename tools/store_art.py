"""Tiny Zoo store page art: frames the Blender renders (blender/render_store_art.py)
into the 512x512 game icon and 1920x1080 thumbnails, in the cosy UI style.

python tools/store_art.py RAW_DIR OUT_DIR
"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW, OUT = sys.argv[1], sys.argv[2]
FONT = '/tmp/fonts/Fredoka.ttf'
CREAM = (255, 248, 232)
COCOA = (92, 64, 51)
LEAF = (110, 190, 92)
SUN = (255, 214, 92)
BERRY = (240, 130, 160)
SKY = (110, 190, 230)
LILAC = (170, 140, 226)


def font(size):
    f = ImageFont.truetype(FONT, size)
    try:
        f.set_variation_by_name('Bold')
    except Exception:
        pass
    return f


def soft_shadow(size, box, radius, blur, alpha=90, dy=10):
    m = Image.new('L', size, 0)
    ImageDraw.Draw(m).rounded_rectangle([box[0], box[1] + dy, box[2], box[3] + dy], radius=radius, fill=alpha)
    m = m.filter(ImageFilter.GaussianBlur(blur))
    sh = Image.new('RGBA', size, COCOA + (0,))
    sh.putalpha(m)
    return sh


def chip(im, text, cx, cy, size, fill, emoji_dot=None):
    """Cream pill with a coloured inner pill and white bold text, centred at (cx, cy)."""
    f = font(size)
    d = ImageDraw.Draw(im)
    l, t, r, b = d.textbbox((0, 0), text, font=f)
    tw, th = r - l, b - t
    padx, pady = int(size * 0.7), int(size * 0.42)
    w, h = tw + padx * 2, th + pady * 2
    box = [cx - w // 2, cy - h // 2, cx + w // 2, cy + h // 2]
    outer = [box[0] - size // 6, box[1] - size // 6, box[2] + size // 6, box[3] + size // 6]
    im.alpha_composite(soft_shadow(im.size, outer, h, size // 4, 110, size // 7))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle(outer, radius=h, fill=CREAM)
    d.rounded_rectangle(box, radius=h, fill=fill)
    # lighter top half for a soft, puffy look
    hl = Image.new('L', im.size, 0)
    ImageDraw.Draw(hl).rounded_rectangle([box[0] + 8, box[1] + 6, box[2] - 8, (box[1] + box[3]) // 2], radius=h, fill=40)
    white = Image.new('RGBA', im.size, (255, 255, 255, 0))
    white.putalpha(hl)
    im.alpha_composite(white)
    d = ImageDraw.Draw(im)
    tx, ty = cx - tw // 2 - l, cy - th // 2 - t
    for ox, oy in ((0, size // 14),):
        d.text((tx + ox, ty + oy), text, font=f, fill=tuple(int(c * 0.7) for c in fill))
    d.text((tx, ty), text, font=f, fill=(255, 255, 255))
    return box


def sparkle(d, x, y, r, col=(255, 255, 255)):
    import math
    pts = []
    for k in range(8):
        a = k * math.pi / 4
        rr = r if k % 2 == 0 else r * 0.32
        pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
    d.polygon(pts, fill=col)


def frame(im, border=26, radius=60):
    """Cream rounded frame around a 1920x1080 picture."""
    W, H = im.size
    base = Image.new('RGBA', (W, H), CREAM + (255,))
    mask = Image.new('L', (W, H), 0)
    ImageDraw.Draw(mask).rounded_rectangle([border, border, W - border, H - border], radius=radius, fill=255)
    base.paste(im, (0, 0), mask)
    return base


def thumb(raw, name, caption, fill, sub=None):
    # renders come in larger than 1920x1080; shrinking them with Lanczos and a light sharpen keeps
    # the voxel edges crisp after Roblox recompresses the upload
    im = Image.open(f'{RAW}/{raw}').convert('RGB').resize((1920, 1080), Image.LANCZOS)
    im = im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=60, threshold=2)).convert('RGBA')
    im = frame(im)
    chip(im, caption, 960, 140, 92, fill)
    if sub:
        chip(im, sub, 960, 980, 52, COCOA)
    im.convert('RGB').save(f'{OUT}/{name}.png')
    return name


def icon():
    S = 1200
    im = Image.open(f'{RAW}/raw_icon.png').convert('RGBA').resize((S, S), Image.LANCZOS)
    # title on top, over the open grass, in the shop/HUD style
    import title_sign
    t = title_sign.build(1000, board=True)
    t = t.resize((760, int(t.height * 760 / t.width)), Image.LANCZOS)
    im.alpha_composite(t, ((S - t.width) // 2, 20))
    d = ImageDraw.Draw(im)
    for x, y, r in ((90, 330, 30), (1110, 260, 26), (1040, 380, 16)):
        sparkle(d, x, y, r, (255, 255, 255))
    im = im.resize((512, 512), Image.LANCZOS)
    im.convert('RGB').save(f'{OUT}/icon_512.png')


if __name__ == '__main__':
    import os
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[3:]
    if only:  # e.g. thumb_5_life: frame just that one
        names = {'thumb_1_zoo': ('raw_zoo.png', 'Build your dream zoo!', LEAF),
                 'thumb_2_animals': ('raw_lineup.png', 'Collect over 200 cute animals!', BERRY),
                 'thumb_3_visitors': ('raw_close.png', 'Happy visitors, more coins!', SUN),
                 'thumb_4_island': ('raw_island.png', "Fly to your friends' zoos!", SKY),
                 'thumb_5_life': ('raw_life.png', 'A zoo full of life!', LILAC)}
        for n in only:
            r, cap, col = names[n]
            thumb(r, n, cap, col)
        sys.exit()
    icon()
    thumb('raw_zoo.png', 'thumb_1_zoo', 'Build your dream zoo!', LEAF)
    thumb('raw_lineup.png', 'thumb_2_animals', 'Collect over 200 cute animals!', BERRY)
    thumb('raw_close.png', 'thumb_3_visitors', 'Happy visitors, more coins!', SUN)
    thumb('raw_island.png', 'thumb_4_island', "Fly to your friends' zoos!", SKY)
    if os.path.exists(f'{RAW}/raw_life.png'):
        thumb('raw_life.png', 'thumb_5_life', 'A zoo full of life!', LILAC)
