"""Bold wide store thumbnails in the style of the new game icons (Cam, 22 Dec: get the icon
and thumbnails sorted). Five clearly different 1920x1080 images so Roblox's thumbnail
personalization can test them against each other on the Home page.

Inputs: transparent cut-outs from blender/render_icon_ideas.py (heroes + --mid extras) and the
raw scene renders from blender/render_store_art.py (raw_zoo, raw_life, raw_close).

    python tools/store_bold.py CUT_DIR RAW_DIR OUT_DIR
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter  # noqa: E402
import title_sign  # noqa: E402

CUT, RAW, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
W, H = 3840, 2160  # composed at 2x, saved at 1920x1080
COCOA = (92, 52, 38)
GOLD = (255, 205, 60)


# ---------- building blocks ----------

def dilate(a, r):
    """Grow a mask by about r pixels (quarter size: MaxFilter is slow on big images)."""
    q = 4
    small = a.resize((max(1, a.width // q), max(1, a.height // q)), Image.BILINEAR)
    n = 2 * max(1, round(r / q)) + 1
    small = small.filter(ImageFilter.MaxFilter(n))
    return small.resize(a.size, Image.BILINEAR).point(lambda p: 255 if p > 100 else 0)


def sunburst(c1, c2, centre, rays=22, glow=(255, 255, 255), glow_r=0.42, vignette=0.45):
    im = Image.new('RGB', (W, H), c1)
    d = ImageDraw.Draw(im)
    cx, cy = centre
    R = W * 1.5
    for k in range(rays):
        a0 = (k / rays) * 2 * math.pi
        a1 = a0 + math.pi / rays
        d.polygon([(cx, cy), (cx + R * math.cos(a0), cy + R * math.sin(a0)), (cx + R * math.cos(a1), cy + R * math.sin(a1))], fill=c2)
    q = 4  # blurs at quarter size
    g = Image.new('L', (W // q, H // q), 0)
    r = H * glow_r / q
    ImageDraw.Draw(g).ellipse([cx / q - r * 1.3, cy / q - r, cx / q + r * 1.3, cy / q + r], fill=170)
    g = g.filter(ImageFilter.GaussianBlur(H * 0.12 / q)).resize((W, H), Image.BILINEAR)
    im = Image.composite(Image.new('RGB', (W, H), glow), im, g)
    return vignetted(im, vignette).convert('RGBA')


def vignetted(im, amount, col=(20, 20, 60)):
    q = 4
    v = Image.new('L', (W // q, H // q), 0)
    ImageDraw.Draw(v).ellipse([-W * 0.2 / q, -H * 0.25 / q, W * 1.2 / q, H * 1.25 / q], fill=255)
    v = ImageChops.invert(v.filter(ImageFilter.GaussianBlur(H * 0.1 / q))).point(lambda p: int(p * amount))
    return Image.composite(Image.new('RGB', (W, H), col), im.convert('RGB'), v.resize((W, H), Image.BILINEAR))


def cutout(name, height=None, width=None, flip=False):
    im = Image.open(os.path.join(CUT, name)).convert('RGBA')
    im = im.crop(im.getchannel('A').point(lambda a: 255 if a > 8 else 0).getbbox())
    k = min((width or 1e9) / im.width, (height or 1e9) / im.height)
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    a = im.getchannel('A')
    rgb = ImageEnhance.Contrast(ImageEnhance.Color(im.convert('RGB')).enhance(1.2)).enhance(1.08)
    rgb.putalpha(a)
    return rgb


def sticker(im, white=26, dark=12, shadow=True):
    """White sticker outline, thin dark rim and a soft drop shadow (same as the icons)."""
    pad = white + dark + 50
    base = Image.new('RGBA', (im.width + pad * 2, im.height + pad * 2), (0, 0, 0, 0))
    a = Image.new('L', base.size, 0)
    a.paste(im.getchannel('A').point(lambda p: 255 if p > 40 else 0), (pad, pad))
    w = dilate(a, white)
    dk = dilate(w, dark)
    if shadow:
        sh = dk.resize((dk.width // 4, dk.height // 4)).filter(ImageFilter.GaussianBlur(5)).resize(dk.size, Image.BILINEAR)
        layer = Image.new('RGBA', base.size, COCOA + (0,))
        layer.putalpha(sh.point(lambda p: int(p * 0.45)))
        base.alpha_composite(layer, (0, 22))
    for m, col in ((dk, COCOA), (w, (255, 255, 255))):
        layer = Image.new('RGBA', base.size, col + (0,))
        layer.putalpha(m)
        base.alpha_composite(layer)
    base.alpha_composite(im, (pad, pad))
    return base


def silhouette(name, height, col=(40, 30, 80)):
    """A mystery animal: solid dark shape with a big white question mark."""
    im = cutout(name, height=height)
    sil = Image.new('RGBA', im.size, col + (0,))
    sil.putalpha(im.getchannel('A'))
    st = sticker(sil, white=22, dark=10)
    d = ImageDraw.Draw(st)
    f = title_sign.font(int(height * 0.5))
    d.text((st.width / 2, st.height * 0.52), '?', font=f, fill=(255, 255, 255), anchor='mm',
           stroke_width=int(height * 0.02), stroke_fill=COCOA)
    return st


def title(width):
    t = title_sign.build(width, board=False)
    a = t.getchannel('A').point(lambda p: 255 if p > 60 else 0)
    pad = 32
    out = Image.new('RGBA', (t.width + pad * 2, t.height + pad * 2), (0, 0, 0, 0))
    big = Image.new('L', out.size, 0)
    big.paste(a, (pad, pad))
    big = dilate(big, 14)
    sh = Image.new('RGBA', out.size, COCOA + (0,))
    sh.putalpha(big)
    out.alpha_composite(sh, (0, 12))
    out.alpha_composite(sh)
    out.alpha_composite(t, (pad, pad))
    return out


def words(text, size, fill=(255, 255, 255), rim=COCOA, rim2=None, shade=None):
    """Chunky caption text: coloured fill, darker lower half, thick rim, optional outer rim."""
    f = title_sign.font(size)
    l, t, r, b = f.getbbox(text)
    pad = size // 2
    w, h = r - l + pad * 2, b - t + pad * 2
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).text((pad - l, pad - t), text, font=f, fill=255)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    r1 = dilate(m, size * 0.09)
    layers = []
    if rim2:
        layers.append((dilate(r1, size * 0.07), rim2))
    layers.append((r1, rim))
    for mm, col in layers:
        sh = Image.new('RGBA', (w, h), COCOA + (0,))
        sh.putalpha(mm.point(lambda p: int(p * 0.6)))
        out.alpha_composite(sh, (0, int(size * 0.07)))
    for mm, col in layers:
        lay = Image.new('RGBA', (w, h), col + (0,))
        lay.putalpha(mm)
        out.alpha_composite(lay)
    lay = Image.new('RGBA', (w, h), fill + (0,))
    lay.putalpha(m)
    out.alpha_composite(lay)
    if shade:  # lower half a touch darker: a toy-like two-tone letter
        low = Image.new('L', (w, h), 0)
        ImageDraw.Draw(low).rectangle([0, pad + (b - t) * 0.55, w, h], fill=255)
        lay = Image.new('RGBA', (w, h), shade + (0,))
        lay.putalpha(ImageChops.multiply(m, low))
        out.alpha_composite(lay)
    return out.crop(out.getchannel('A').getbbox())


def ribbon(text, size, col, fill=(255, 255, 255)):
    """Caption on a rounded banner plate."""
    t = words(text, size, fill=fill, rim=COCOA)
    pw, ph = t.width + size, t.height + int(size * 0.5)
    out = Image.new('RGBA', (pw + 40, ph + 60), (0, 0, 0, 0))
    m = Image.new('L', out.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([20, 20, 20 + pw, 20 + ph], radius=ph // 2, fill=255)
    sh = Image.new('RGBA', out.size, COCOA + (0,))
    sh.putalpha(m.point(lambda p: int(p * 0.5)))
    out.alpha_composite(sh, (0, 18))
    rim = Image.new('RGBA', out.size, COCOA + (0,))
    rim.putalpha(m)
    out.alpha_composite(rim)
    inner = Image.new('L', out.size, 0)
    ImageDraw.Draw(inner).rounded_rectangle([32, 32, 8 + pw, 8 + ph], radius=ph // 2 - 12, fill=255)
    plate = Image.new('RGBA', out.size, col + (0,))
    plate.putalpha(inner)
    out.alpha_composite(plate)
    hl = Image.new('L', out.size, 0)
    ImageDraw.Draw(hl).rounded_rectangle([60, 44, pw - 20, 44 + ph * 0.28], radius=int(ph * 0.14), fill=70)
    lay = Image.new('RGBA', out.size, (255, 255, 255, 0))
    lay.putalpha(hl)
    out.alpha_composite(lay)
    out.alpha_composite(t, ((out.width - t.width) // 2, (out.height - t.height) // 2 - 4))
    return out


def sparkles(im, spots, col=(255, 255, 255)):
    d = ImageDraw.Draw(im)
    for x, y, r in spots:
        pts = []
        for k in range(8):
            a = k * math.pi / 4
            rr = r if k % 2 == 0 else r * 0.3
            pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
        d.polygon(pts, fill=col)


def coin(r):
    """A chunky gold coin with a paw print."""
    s = int(r * 2.4)
    out = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    c = s / 2
    d.ellipse([c - r, c - r + r * 0.12, c + r, c + r + r * 0.12], fill=(200, 120, 20))
    d.ellipse([c - r, c - r, c + r, c + r], fill=COCOA)
    d.ellipse([c - r * 0.9, c - r * 0.9, c + r * 0.9, c + r * 0.9], fill=(255, 196, 40))
    d.ellipse([c - r * 0.7, c - r * 0.7, c + r * 0.7, c + r * 0.7], fill=(255, 220, 90))
    title_sign.paw(d, c, c, r * 0.55, (225, 150, 30))
    d.ellipse([c - r * 0.6, c - r * 0.75, c - r * 0.3, c - r * 0.45], fill=(255, 250, 220))
    return out.rotate(-12, resample=Image.BICUBIC)


def heart(r, col=(255, 90, 130)):
    s = int(r * 2.6)
    m = Image.new('L', (s * 2, s * 2), 0)
    d = ImageDraw.Draw(m)
    k = 2
    c = s
    d.ellipse([c - r * k, c - r * 0.8 * k, c, c + r * 0.2 * k], fill=255)
    d.ellipse([c, c - r * 0.8 * k, c + r * k, c + r * 0.2 * k], fill=255)
    d.polygon([(c - r * 0.97 * k, c - r * 0.2 * k), (c + r * 0.97 * k, c - r * 0.2 * k), (c, c + r * 1.05 * k)], fill=255)
    m = m.resize((s, s), Image.LANCZOS)
    out = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    for mm, cc in ((dilate(m, r * 0.12), COCOA), (m, col)):
        lay = Image.new('RGBA', (s, s), cc + (0,))
        lay.putalpha(mm)
        out.alpha_composite(lay)
    d = ImageDraw.Draw(out)
    d.ellipse([s / 2 - r * 0.7, s / 2 - r * 0.55, s / 2 - r * 0.35, s / 2 - r * 0.25], fill=(255, 220, 230))
    return out


def card(raw, box, crop=None, tilt=0, border=26):
    """A real game render as a rounded white-bordered card."""
    im = Image.open(os.path.join(RAW, raw)).convert('RGB')
    if crop:
        im = im.crop([int(v * s) for v, s in zip(crop, (im.width, im.height, im.width, im.height))])
    bw, bh = box
    k = max(bw / im.width, bh / im.height)
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    im = im.crop(((im.width - bw) // 2, (im.height - bh) // 2, (im.width - bw) // 2 + bw, (im.height - bh) // 2 + bh))
    im = ImageEnhance.Color(im).enhance(1.15)
    pad = border + 12 + 60
    out = Image.new('RGBA', (bw + pad * 2, bh + pad * 2), (0, 0, 0, 0))
    rad = 70
    m = Image.new('L', out.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([pad - border - 12, pad - border - 12, pad + bw + border + 12, pad + bh + border + 12], radius=rad + border, fill=255)
    sh = Image.new('RGBA', out.size, COCOA + (0,))
    sh.putalpha(m.resize((m.width // 4, m.height // 4)).filter(ImageFilter.GaussianBlur(6)).resize(m.size).point(lambda p: int(p * 0.5)))
    out.alpha_composite(sh, (0, 26))
    lay = Image.new('RGBA', out.size, COCOA + (0,))
    lay.putalpha(m)
    out.alpha_composite(lay)
    m2 = Image.new('L', out.size, 0)
    ImageDraw.Draw(m2).rounded_rectangle([pad - border, pad - border, pad + bw + border, pad + bh + border], radius=rad + border - 6, fill=255)
    lay = Image.new('RGBA', out.size, (255, 255, 255, 0))
    lay.putalpha(m2)
    out.alpha_composite(lay)
    m3 = Image.new('L', (bw, bh), 0)
    ImageDraw.Draw(m3).rounded_rectangle([0, 0, bw - 1, bh - 1], radius=rad, fill=255)
    out.paste(im, (pad, pad), m3)
    if tilt:
        out = out.rotate(tilt, resample=Image.BICUBIC, expand=True)
    return out


def place(bg, im, cx, cy):
    bg.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))


def ground_shadow(bg, cx, cy, w, h=None):
    h = h or w * 0.18
    m = Image.new('L', (int(w * 1.6), int(h * 3)), 0)
    ImageDraw.Draw(m).ellipse([w * 0.3, h, w * 1.3, h * 2], fill=110)
    m = m.filter(ImageFilter.GaussianBlur(h * 0.35))
    lay = Image.new('RGBA', m.size, (30, 20, 50, 0))
    lay.putalpha(m)
    place(bg, lay, cx, cy)


def full_scene(raw, crop=None):
    im = Image.open(os.path.join(RAW, raw)).convert('RGB')
    if crop:
        im = im.crop([int(v * s) for v, s in zip(crop, (im.width, im.height, im.width, im.height))])
    k = max(W / im.width, H / im.height)
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    im = im.crop(((im.width - W) // 2, (im.height - H) // 2, (im.width - W) // 2 + W, (im.height - H) // 2 + H))
    im = ImageEnhance.Contrast(ImageEnhance.Color(im).enhance(1.2)).enhance(1.05)
    return vignetted(im, 0.5).convert('RGBA')


# ---------- the five thumbnails ----------

def t1_collect():
    """Animal parade: a crowd of big stickered animals on a blue sunburst."""
    bg = sunburst((40, 160, 240), (95, 200, 255), (W / 2, H * 0.62))
    row = [  # (cut, height, x, ground y, flip)
        ('cut_giraffe.png', 1050, 0.12, 0.83, False),
        ('cut_elephant.png', 640, 0.255, 0.80, False),
        ('cut_unicorn.png', 900, 0.78, 0.80, True),
        ('cut_penguin.png', 700, 0.905, 0.84, True),
        ('cut_lion.png', 640, 0.335, 0.93, False),
        ('cut_koala.png', 640, 0.685, 0.93, True),
        ('cut_fox.png', 500, 0.215, 1.0, False),
        ('cut_tiger.png', 520, 0.80, 1.0, True),
        ('cut_redpanda.png', 600, 0.95, 1.02, True),
        ('cut_bunny.png', 480, 0.05, 1.01, False),
        ('cut_panda.png', 900, 0.51, 1.0, False),
    ]
    for cut, h, x, gy, flip in row:
        st = sticker(cutout(cut, height=h, flip=flip))
        bg.alpha_composite(st, (int(W * x - st.width / 2), int(H * gy - st.height + 40)))
    t = title(1800)
    place(bg, t, W / 2, 300)
    r = ribbon('Collect 200+ cute animals!', 170, (255, 120, 150))
    place(bg, r, W / 2, 640)
    sparkles(bg, [(420, 220, 70), (3400, 260, 80), (3250, 640, 40), (600, 560, 44), (1200, 120, 36), (2700, 110, 40)])
    return bg


def t2_build():
    """A real decorated zoo on a card with a big panda leaning in."""
    bg = sunburst((70, 180, 90), (130, 215, 120), (W * 0.42, H * 0.55), glow=(240, 255, 225))
    c = card('raw_zoo.png', (2450, 1500), crop=(0.04, 0.02, 0.96, 0.98), tilt=3)
    place(bg, c, W * 0.38, H * 0.56)
    st = sticker(cutout('cut_panda.png', height=1150, flip=True))
    place(bg, st, W * 0.82, H * 0.62)
    st = sticker(cutout('cut_bunny.png', height=430))
    place(bg, st, W * 0.06, H * 0.86)
    t = title(1500)
    place(bg, t, W * 0.78, 250)
    r = ribbon('Build your dream zoo!', 150, (255, 160, 60))
    place(bg, r, W * 0.36, H * 0.93)
    sparkles(bg, [(3600, 1950, 60), (3100, 560, 50), (200, 300, 60), (2200, 140, 44)])
    return bg


def t3_legendary():
    """Gacha chase: a huge golden-glow unicorn with mystery animals around it."""
    bg = sunburst((110, 60, 200), (255, 190, 60), (W / 2, H * 0.5), rays=26, glow=(255, 245, 200), glow_r=0.5)
    for cut, h, x, y in (('cut_giraffe.png', 820, 0.14, 0.55), ('cut_elephant.png', 560, 0.30, 0.78),
                         ('cut_penguin.png', 620, 0.86, 0.55), ('cut_tiger.png', 520, 0.70, 0.80)):
        place(bg, silhouette(cut, h), W * x, H * y)
    st = sticker(cutout('cut_unicorn.png', height=1400))
    place(bg, st, W / 2, H * 0.55)
    w = words('LEGENDARY!', 330, fill=(255, 226, 80), rim=COCOA, rim2=(255, 255, 255), shade=(255, 170, 30))
    place(bg, w.rotate(4, resample=Image.BICUBIC, expand=True), W / 2, 250)
    r = ribbon('Spin to find rare animals!', 140, (160, 100, 240))
    place(bg, r, W * 0.6, H * 0.92)
    t = title(1000)
    place(bg, t, 560, H - 200)
    sparkles(bg, [(700, 260, 90), (3150, 300, 100), (1200, 700, 50), (2700, 760, 60), (3500, 1300, 60), (420, 1200, 50)],
             col=(255, 250, 220))
    return bg


def t4_visitors():
    """The living zoo full-bleed, visitors cheering and coins flying."""
    bg = full_scene('raw_life.png', crop=(0.05, 0.08, 0.95, 0.92))
    for cut, h, x in (('cut_vis_camera.png', 700, 0.09), ('cut_vis_balloon.png', 640, 0.21), ('cut_vis_icecream.png', 560, 0.31)):
        st = sticker(cutout(cut, height=h))
        bg.alpha_composite(st, (int(W * x - st.width / 2), int(H - st.height + 60)))
    st = sticker(cutout('cut_lion.png', height=820, flip=True))
    bg.alpha_composite(st, (int(W * 0.82 - st.width / 2), int(H - st.height + 70)))
    st = sticker(cutout('cut_vis_ears.png', height=600, flip=True))
    bg.alpha_composite(st, (int(W * 0.63 - st.width / 2), int(H - st.height + 60)))
    for x, y, r in ((1500, 1500, 110), (1720, 1250, 90), (1950, 1480, 120), (2250, 1200, 95), (1250, 1200, 80),
                    (2450, 1560, 100), (2050, 1000, 70)):
        place(bg, coin(r), x, y)
    for x, y, r in ((600, 900, 70), (950, 780, 55), (3000, 900, 70), (2700, 760, 50)):
        place(bg, heart(r), x, y)
    t = title(1500)
    place(bg, t, W / 2, 240)
    r = ribbon('Happy visitors, more coins!', 150, (255, 180, 40))
    place(bg, r, W / 2, 600)
    return bg


def t5_enclosure():
    """Close-up of a real themed enclosure (savanna, lion on its lookout platform)."""
    bg = full_scene('raw_close.png', crop=(0.0, 0.0, 1.0, 1.0))
    st = sticker(cutout('cut_redpanda.png', height=720))
    bg.alpha_composite(st, (int(W * 0.10 - st.width / 2), int(H - st.height + 60)))
    st = sticker(cutout('cut_giraffe.png', height=1150, flip=True))
    bg.alpha_composite(st, (int(W * 0.90 - st.width / 2), int(H - st.height + 60)))
    t = title(1400)
    place(bg, t, W * 0.27, 230)
    r = ribbon('Design cosy homes!', 160, (120, 200, 90))
    place(bg, r, W / 2, H - 230)
    for x, y, r in ((2300, 380, 70), (2500, 250, 50)):
        place(bg, heart(r), x, y)
    sparkles(bg, [(3450, 220, 70), (1900, 160, 50), (600, 700, 40)])
    return bg


THUMBS = [
    ('bold_1_collect', t1_collect),
    ('bold_2_build', t2_build),
    ('bold_3_legendary', t3_legendary),
    ('bold_4_visitors', t4_visitors),
    ('bold_5_enclosure', t5_enclosure),
]

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[4:]
    done = []
    for name, fn in THUMBS:
        if only and not any(o in name for o in only):
            continue
        im = fn().convert('RGB').resize((1920, 1080), Image.LANCZOS)
        im = im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=50, threshold=2))
        im.save(os.path.join(OUT, name + '.png'))
        # Home page uploads must be under 3 MB: also save a high-quality JPEG
        im.save(os.path.join(OUT, name + '.jpg'), quality=93, subsampling=0)
        done.append(im)
        print('saved', name, flush=True)
    if len(done) > 1:
        sheet = Image.new('RGB', (2 * 970 + 30, ((len(done) + 1) // 2) * 556 + 20), (255, 248, 232))
        for i, im in enumerate(done):
            sheet.paste(im.resize((960, 540), Image.LANCZOS), (10 + (i % 2) * 980, 10 + (i // 2) * 556))
        sheet.save(os.path.join(OUT, 'bold_all.png'))
