"""Bold game icon ideas (Cam, 22 Dec: our icon looked pale next to other games).

Takes the transparent animal cut-outs from blender/render_icon_ideas.py and adds a saturated
sunburst, a sticker outline, the Tiny Zoo title and sparkles. Also builds a phone-size preview
of each one in the home page "Continue" row next to the games from Cam's screenshot.

    python tools/icon_ideas.py CUT_DIR OUT_DIR [HOME_SCREENSHOT]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter  # noqa: E402
import title_sign  # noqa: E402

CUT, OUT = sys.argv[1], sys.argv[2]
SHOT = sys.argv[3] if len(sys.argv) > 3 else None
S = 2048  # composed large, saved at 1024 (master) and 512 (upload size)
COCOA = (92, 52, 38)


def sunburst(c1, c2, centre, rays=18, glow=(255, 255, 255)):
    im = Image.new('RGB', (S, S), c1)
    d = ImageDraw.Draw(im)
    cx, cy = centre
    R = S * 1.6
    for k in range(rays):
        a0 = (k / rays) * 2 * math.pi
        a1 = a0 + math.pi / rays
        d.polygon([(cx, cy), (cx + R * math.cos(a0), cy + R * math.sin(a0)), (cx + R * math.cos(a1), cy + R * math.sin(a1))], fill=c2)
    # soft bright glow behind the subject and a darker edge, so the middle pops
    g = Image.new('L', (S, S), 0)
    ImageDraw.Draw(g).ellipse([cx - S * 0.38, cy - S * 0.38, cx + S * 0.38, cy + S * 0.38], fill=170)
    g = g.filter(ImageFilter.GaussianBlur(S * 0.12))
    im = Image.composite(Image.new('RGB', (S, S), glow), im, g)
    v = Image.new('L', (S, S), 0)
    ImageDraw.Draw(v).ellipse([-S * 0.25, -S * 0.25, S * 1.25, S * 1.25], fill=255)
    v = ImageChops.invert(v.filter(ImageFilter.GaussianBlur(S * 0.1))).point(lambda p: p * 0.45)
    im = Image.composite(Image.new('RGB', (S, S), (20, 20, 60)), im, v)
    return im.convert('RGBA')


def cutout(name, width=None, height=None):
    im = Image.open(os.path.join(CUT, name)).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda a: 255 if a > 8 else 0).getbbox())
    k = min((width or 1e9) / im.width, (height or 1e9) / im.height)
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    a = im.getchannel('A')
    rgb = ImageEnhance.Contrast(ImageEnhance.Color(im.convert('RGB')).enhance(1.2)).enhance(1.08)
    rgb.putalpha(a)
    return rgb


def dilate(a, r):
    """Grow a mask by about r pixels (done at quarter size: MaxFilter is slow on big images)."""
    q = 4
    small = a.resize((max(1, a.width // q), max(1, a.height // q)), Image.BILINEAR)
    n = 2 * max(1, round(r / q)) + 1
    small = small.filter(ImageFilter.MaxFilter(n))
    return small.resize(a.size, Image.BILINEAR).point(lambda p: 255 if p > 100 else 0)


def sticker(im, white=14 * S // 1024, dark=7 * S // 1024):
    """White sticker outline with a thin dark rim and a soft drop shadow."""
    pad = white + dark + 30 * S // 1024
    base = Image.new('RGBA', (im.width + pad * 2, im.height + pad * 2), (0, 0, 0, 0))
    a = Image.new('L', base.size, 0)
    a.paste(im.getchannel('A').point(lambda p: 255 if p > 40 else 0), (pad, pad))
    w = dilate(a, white)
    dk = dilate(w, dark)
    sh = dk.filter(ImageFilter.GaussianBlur(10 * S // 1024)).point(lambda p: int(p * 0.45))
    shadow = Image.new('RGBA', base.size, COCOA + (0,))
    shadow.putalpha(sh)
    base.alpha_composite(shadow, (0, 12 * S // 1024))
    layer = Image.new('RGBA', base.size, COCOA + (0,))
    layer.putalpha(dk)
    base.alpha_composite(layer)
    layer = Image.new('RGBA', base.size, (255, 255, 255, 0))
    layer.putalpha(w)
    base.alpha_composite(layer)
    base.alpha_composite(im, (pad, pad))
    return base


def title(width):
    t = title_sign.build(width, board=False)
    # thick dark outline so it reads on any background at thumbnail size
    a = t.getchannel('A').point(lambda p: 255 if p > 60 else 0)
    pad = 16 * S // 1024
    out = Image.new('RGBA', (t.width + pad * 2, t.height + pad * 2), (0, 0, 0, 0))
    big = Image.new('L', out.size, 0)
    big.paste(a, (pad, pad))
    big = dilate(big, 7 * S // 1024)
    sh = Image.new('RGBA', out.size, COCOA + (0,))
    sh.putalpha(big.filter(ImageFilter.GaussianBlur(3)))
    out.alpha_composite(sh, (0, 6 * S // 1024))
    out.alpha_composite(sh)
    out.alpha_composite(t, (pad, pad))
    return out


def sparkles(im, spots):
    d = ImageDraw.Draw(im)
    for x, y, r in spots:
        pts = []
        for k in range(8):
            a = k * math.pi / 4
            rr = r if k % 2 == 0 else r * 0.3
            pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
        d.polygon([(px * S / 1024, py * S / 1024) for px, py in pts], fill=(255, 255, 255))


def place(bg, im, cx, cy):
    bg.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))


def hero(cut, c1, c2, glow, spots, height=0.66):
    """One big animal with a sticker outline on a two-tone sunburst, title along the bottom."""
    bg = sunburst(c1, c2, (S / 2, S * 0.42), glow=glow)
    place(bg, sticker(cutout(cut, height=S * height)), S / 2, S * 0.41)
    t = title(int(S * 0.9))
    place(bg, t, S / 2, S - t.height / 2 - 10 * S // 1024)
    sparkles(bg, spots)
    return bg


SPARKS = [(150, 170, 40), (880, 230, 32), (830, 120, 18), (120, 560, 22), (900, 560, 20)]
ICONS = [
    ('icon_1_panda', 'Panda', 'cut_panda.png', (40, 170, 245), (95, 200, 255), (255, 255, 255)),
    ('icon_2_unicorn', 'Unicorn', 'cut_unicorn.png', (120, 70, 200), (255, 196, 70), (255, 240, 190)),
    ('icon_3_redpanda', 'Red panda', 'cut_redpanda.png', (20, 170, 140), (80, 210, 170), (235, 255, 240)),
    ('icon_4_lion', 'Lion', 'cut_lion.png', (235, 60, 60), (255, 140, 60), (255, 235, 190)),
    ('icon_5_koala', 'Koala', 'cut_koala.png', (240, 80, 160), (255, 140, 200), (255, 235, 245)),
]


def rounded(im, size, radius):
    im = im.convert('RGB').resize((size, size), Image.LANCZOS)
    m = Image.new('L', (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(im, (0, 0), m)
    return out


def phone_row(icons, labels, path):
    """Each icon in the home page Continue row, at the size it shows on a phone, beside the
    neighbouring games cropped from Cam's screenshot."""
    shot = Image.open(SHOT).convert('RGB')
    k = shot.width / 923
    tile = int(228 * k)
    xs = [47, 301, 556]
    y0 = int(758 * k)
    neighbours = [shot.crop((int(x * k), y0, int(x * k) + tile, y0 + tile)) for x in xs]
    rows = []
    for ic, lab in zip(icons, labels):
        row = Image.new('RGB', (int(860 * k), tile + 70), (255, 255, 255))
        d = ImageDraw.Draw(row)
        f = title_sign.font(40)
        d.text((10, 4), lab, font=f, fill=(40, 40, 40))
        items = [ic] + neighbours[1:]
        for i, it in enumerate(items):
            row.paste(rounded(it, tile, 28), (10 + i * int(254 * k), 60), rounded(it, tile, 28))
        rows.append(row)
    out = Image.new('RGB', (rows[0].width, sum(r.height for r in rows)), (255, 255, 255))
    y = 0
    for r in rows:
        out.paste(r, (0, y))
        y += r.height
    out.save(path)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    done = []
    for name, label, cut, c1, c2, glow in ICONS:
        if not os.path.exists(os.path.join(CUT, cut)):
            continue
        im = hero(cut, c1, c2, glow, SPARKS).convert('RGB')
        im.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, name + '_1024.png'))
        im.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, name + '.png'))
        done.append((name, label, im))
    sheet = Image.new('RGB', (len(done) * 520 + 10, 530), (255, 248, 232))
    for i, (_, _, im) in enumerate(done):
        r = rounded(im, 512, 60)
        sheet.paste(r.convert('RGB'), (10 + i * 520, 9), r)
    sheet.save(os.path.join(OUT, 'icons_all.png'))
    if SHOT:
        cur = Image.open(SHOT).convert('RGB')
        k = cur.width / 923
        current = cur.crop((int(47 * k), int(758 * k), int(47 * k) + int(228 * k), int(758 * k) + int(228 * k)))
        phone_row([current] + [im for _, _, im in done], ['Now'] + ['%d. %s' % (i + 1, l) for i, (_, l, _) in enumerate(done)],
                  os.path.join(OUT, 'icons_phone.png'))
