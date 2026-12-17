"""Tiny Zoo title logo: bubbly, bouncy letters in warm colours with thick cream
outlines, a sprouting leaf for the i's dot and a paw print, in the game's cosy style.

python tools/title_sign.py OUT.png [WIDTH]
Writes a transparent PNG.
"""
import math
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONT = '/tmp/fonts/Fredoka.ttf'
SS = 2  # supersample

CREAM = (255, 249, 233)
COCOA = (104, 70, 52)
# letter colours: warm, playful, soft
COLS = {
    'T': (122, 196, 92),    # leaf green
    'i': (255, 196, 70),    # sunflower
    'n': (255, 146, 96),    # peach
    'y': (240, 128, 160),   # berry
    'Z': (102, 182, 232),   # sky
    'o1': (150, 206, 96),   # meadow
    'o2': (178, 140, 226),  # lilac
}


def font(size):
    f = ImageFont.truetype(FONT, size)
    try:
        f.set_variation_by_name('Bold')
    except Exception:
        pass
    return f


def glyph(ch, size, fill, angle, dot=True):
    """One letter as a sticker: colour fill, lighter top, cream outline, cocoa rim."""
    f = font(size)
    pad = size // 2
    l, t, r, b = f.getbbox(ch)
    W, H = r - l + pad * 2, b - t + pad * 2
    m = Image.new('L', (W, H), 0)
    ImageDraw.Draw(m).text((pad - l, pad - t), ch, font=f, fill=255)
    if not dot and ch == 'i':
        # remove the dot: keep only the stem (lower 70% of the glyph box)
        cut = Image.new('L', (W, H), 0)
        ImageDraw.Draw(cut).rectangle([0, pad + int((b - t) * 0.36), W, H], fill=255)
        m = Image.composite(m, Image.new('L', (W, H), 0), cut)
    m = m.filter(ImageFilter.MaxFilter(2 * 5 * SS + 1)).filter(ImageFilter.GaussianBlur(2 * SS)).point(lambda v: 255 if v > 100 else 0)
    m = m.rotate(angle, resample=Image.BICUBIC, expand=False)
    return m


def layer_from(mask, col):
    im = Image.new('RGBA', mask.size, col + (0,))
    im.putalpha(mask)
    return im


def grow(mask, r):
    return mask.filter(ImageFilter.MaxFilter(r * 2 + 1)) if r < 20 else mask.filter(ImageFilter.GaussianBlur(r / 2)).point(lambda v: 255 if v > 40 else 0)


def leaf(d, cx, cy, s, ang, col=(122, 196, 92), vein=(92, 160, 70)):
    """A rounded leaf shape pointing at angle ang (degrees)."""
    a = math.radians(ang)
    pts = []
    for k in range(41):
        u = k / 40
        x = u * s
        y = math.sin(u * math.pi) * s * 0.36
        pts.append((x, y))
    pts += [(x, -y) for (x, y) in reversed(pts)]
    rot = [(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for (x, y) in pts]
    d.polygon(rot, fill=col)
    d.line([(cx, cy), (cx + s * 0.8 * math.cos(a), cy + s * 0.8 * math.sin(a))], fill=vein, width=max(2, int(s / 14)))


def paw(d, cx, cy, s, col):
    d.ellipse([cx - s * 0.42, cy - s * 0.12, cx + s * 0.42, cy + s * 0.5], fill=col)
    for dx, dy in ((-0.46, -0.32), (-0.16, -0.56), (0.16, -0.56), (0.46, -0.32)):
        r = s * 0.17
        d.ellipse([cx + dx * s - r, cy + dy * s - r, cx + dx * s + r, cy + dy * s + r], fill=col)


def plaque(logo):
    """Wooden zoo sign behind the title: rounded plank board with bear ears,
    a cocoa rim and leafy sprigs at two corners."""
    lh0 = logo.size[1]
    # letters 20% larger than the board was sized for (Cam, 17 Dec)
    logo = logo.resize((int(logo.size[0] * 1.2), int(lh0 * 1.2)), Image.LANCZOS)
    lw, lh = logo.size
    padx, pady = int(lh0 * 0.2), int(lh0 * 0.07) - int(lh0 * 0.1)
    ear = int(lh0 * 0.36)
    W, H = lw + padx * 2 + ear, lh + pady * 2 + ear * 2
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    x0, y0 = ear // 2, ear
    x1, y1 = W - ear // 2, H - ear // 2
    rad = int((y1 - y0) * 0.42)
    wood, wood_d, wood_l = (196, 140, 92), (168, 112, 70), (214, 164, 112)
    ear_pos = [(x0 + rad * 0.9, y0 + ear * 0.15), (x1 - rad * 0.9, y0 + ear * 0.15)]

    def shape(grow_by):
        m = Image.new('L', (W, H), 0)
        d = ImageDraw.Draw(m)
        g = grow_by
        d.rounded_rectangle([x0 - g, y0 - g, x1 + g, y1 + g], radius=rad + g, fill=255)
        for ex, ey in ear_pos:
            d.ellipse([ex - ear * 0.62 - g, ey - ear * 0.62 - g, ex + ear * 0.62 + g, ey + ear * 0.62 + g], fill=255)
        return m

    rim = shape(10 * SS)
    sh = rim.filter(ImageFilter.GaussianBlur(14 * SS)).point(lambda v: int(v * 0.45))
    out.alpha_composite(layer_from(sh, COCOA), (0, 0))
    out.alpha_composite(layer_from(rim, COCOA))
    body = shape(0)
    out.alpha_composite(layer_from(body, wood))
    # planks: horizontal grooves and soft grain
    d = ImageDraw.Draw(out)
    planks = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    pd = ImageDraw.Draw(planks)
    n = 3
    for i in range(1, n):
        y = y0 + (y1 - y0) * i // n
        pd.line([(0, y), (W, y)], fill=wood_d + (255,), width=5 * SS)
        pd.line([(0, y + 5 * SS), (W, y + 5 * SS)], fill=wood_l + (255,), width=2 * SS)
    import random
    rnd = random.Random(4)
    for k in range(26):
        y = rnd.randint(y0, y1)
        x = rnd.randint(x0, x1)
        pd.rounded_rectangle([x, y, x + rnd.randint(60, 220) * SS // 2, y + 3 * SS], radius=2 * SS, fill=wood_d + (140,))
    # top highlight band
    pd.rounded_rectangle([x0 + rad // 2, y0 + 34 * SS, x1 - rad // 2, y0 + 46 * SS], radius=8 * SS, fill=(255, 230, 190, 90))
    pm = Image.composite(planks.split()[3], Image.new('L', (W, H), 0), body)
    planks.putalpha(pm)
    out.alpha_composite(planks)
    # inner ears
    d = ImageDraw.Draw(out)
    for ex, ey in ear_pos:
        r = ear * 0.34
        d.ellipse([ex - r, ey - r - ear * 0.06, ex + r, ey + r - ear * 0.06], fill=(240, 170, 150))
    # nails
    for nx, ny in ((x0 + rad * 0.45, (y0 + y1) / 2), (x1 - rad * 0.45, (y0 + y1) / 2)):
        r = 9 * SS
        d.ellipse([nx - r, ny - r, nx + r, ny + r], fill=(150, 98, 62))
        d.ellipse([nx - r * 0.5, ny - r * 0.6, nx + r * 0.2, ny - r * 0.1], fill=wood_l)
    # leafy sprigs at bottom-left and top-right
    for (cx, cy, angs) in ((x0 + rad * 0.35, y1 - rad * 0.05, (150, 200, 245)), (x1 - rad * 0.3, y0 + rad * 0.12, (-30, 20, -75))):
        for a in angs:
            leaf(d, cx, cy, int(lh0 * 0.3) + 10 * SS, a, COCOA, COCOA)
        for a in angs:
            leaf(d, cx, cy, int(lh0 * 0.3) + 5 * SS, a, CREAM, CREAM)
        for i, a in enumerate(angs):
            c = (122, 196, 92) if i % 2 == 0 else (92, 170, 72)
            leaf(d, cx, cy, int(lh0 * 0.3), a, c, tuple(int(v * 0.8) for v in c))
    out.alpha_composite(logo, ((W - lw) // 2 + 0, y0 + (y1 - y0 - lh) // 2))
    return out


def build(WIDTH=1600, board=False):
    size = 300 * SS
    word1 = [('T', 'T', -6, 0), ('i', 'i', 4, -14), ('n', 'n', -3, 8), ('y', 'y', 6, -4)]
    word2 = [('Z', 'Z', -5, 2), ('o', 'o1', 5, -10), ('o', 'o2', -4, 6)]
    letters = []
    x = 0
    gap = int(size * 0.0)
    for word in (word1, word2):
        for ch, key, ang, dy in word:
            m = glyph(ch, size, COLS[key], ang, dot=(ch != 'i'))
            letters.append((m, key, x, dy * SS, ch))
            bbox = m.getbbox()
            x += (bbox[2] - bbox[0]) + gap
        x += int(size * 0.22)
    W = x + size
    H = int(size * 2.1)
    base_y = int(size * 0.35)
    fill_mask = {}
    full = Image.new('L', (W, H), 0)
    placed = []
    for m, key, lx, dy, ch in letters:
        bb = m.getbbox()
        px = lx + size // 2 - bb[0]
        py = base_y + dy
        placed.append((m, key, px, py, ch))
        full.paste(Image.new('L', m.size, 255), (px, py), m)

    # outlines, from the outside in: shadow, cocoa rim, cream border
    cream = full.filter(ImageFilter.MaxFilter(1 + 2 * 15 * SS // 2 * 2 // 2 * 2 + 1)) if False else full
    cream = full
    for _ in range(3):
        cream = cream.filter(ImageFilter.MaxFilter(2 * 6 * SS + 1))
    cream = cream.filter(ImageFilter.GaussianBlur(3 * SS)).point(lambda v: 255 if v > 110 else 0)
    rim = cream.filter(ImageFilter.MaxFilter(2 * 4 * SS + 1)).filter(ImageFilter.GaussianBlur(2 * SS)).point(lambda v: 255 if v > 110 else 0)
    shadow = rim.filter(ImageFilter.GaussianBlur(10 * SS)).point(lambda v: int(v * 0.45))

    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    sh = layer_from(shadow, COCOA)
    out.alpha_composite(sh, (0, 14 * SS))
    out.alpha_composite(layer_from(rim, COCOA))
    out.alpha_composite(layer_from(cream, CREAM))

    for m, key, px, py, ch in placed:
        col = COLS[key]
        L = Image.new('L', (W, H), 0)
        L.paste(m, (px, py))
        # darker bottom edge for a puffy, 3D look
        dark = tuple(int(c * 0.78) for c in col)
        out.alpha_composite(layer_from(L, dark))
        body = L.filter(ImageFilter.MinFilter(2 * 3 * SS + 1))
        body = Image.new('L', (W, H), 0)
        body.paste(m, (px, py - 7 * SS))
        body = Image.composite(body, Image.new('L', (W, H), 0), L)
        out.alpha_composite(layer_from(body, col))
        # glossy highlight on the top of each letter
        hl = body.filter(ImageFilter.MinFilter(2 * 8 * SS + 1))
        shift = Image.new('L', (W, H), 0)
        shift.paste(hl, (-4 * SS, -12 * SS))
        hl = Image.composite(shift, Image.new('L', (W, H), 0), hl).filter(ImageFilter.GaussianBlur(4 * SS)).point(lambda v: int(v * 0.38))
        out.alpha_composite(layer_from(hl, (255, 255, 255)))

    d = ImageDraw.Draw(out)
    # sprouting leaves for the i's dot
    m, key, px, py, ch = placed[1]
    bb = m.getbbox()
    ix = px + (bb[0] + bb[2]) // 2
    iy = py + bb[1] - int(size * 0.02)
    LEAVES = ((int(size * 0.24), -140, (92, 170, 72)), (int(size * 0.27), -45, (122, 196, 92)))
    for s, a, c in LEAVES:
        leaf(d, ix, iy, s + 14 * SS, a, COCOA, COCOA)
    for s, a, c in LEAVES:
        leaf(d, ix, iy, s + 9 * SS, a, CREAM, CREAM)
    for s, a, c in LEAVES:
        leaf(d, ix, iy, s, a, c, tuple(int(v * 0.8) for v in c))

    # paw print inside the last o
    m, key, px, py, ch = placed[-1]
    bb = m.getbbox()
    cx, cy = px + (bb[0] + bb[2]) // 2, py + (bb[1] + bb[3]) // 2 - 4 * SS
    paw(d, cx, cy, size * 0.2, CREAM)

    # little sparkles
    def sparkle(x, y, r):
        pts = []
        for k in range(8):
            a = k * math.pi / 4
            rr = r if k % 2 == 0 else r * 0.3
            pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
        d.polygon(pts, fill=(255, 220, 110))
    sparkle(int(size * 0.62), int(size * 0.5), 26 * SS)
    sparkle(W - int(size * 0.9), int(size * 0.5), 22 * SS)
    sparkle(W - int(size * 0.75), H - int(size * 0.62), 15 * SS)

    out = out.crop(out.getbbox())
    if board:
        out = plaque(out)
        out = out.crop(out.getbbox())
    w = WIDTH
    h = int(out.height * w / out.width)
    return out.resize((w, h), Image.LANCZOS)


if __name__ == '__main__':
    build(int(sys.argv[2]) if len(sys.argv) > 2 else 1600, '--board' in sys.argv).save(sys.argv[1])
