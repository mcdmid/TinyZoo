"""Tiny Zoo voxel animal kit: parametric body plans so all 200 animals share one cosy look.
Conventions: 16 voxels = 1 block. Animal faces -y; the face plane is painted one voxel proud.
Every spec is a dict: arch, c=[main, second, belly/accent], plus optional features."""
from lib import Vox, hexc
import lib

H = hexc
EYE, WHITE, BLUSH = H('#2b2330'), H('#ffffff'), H('#f59a8e')

def shade(c, f):
    return (min(c[0] * f, 1), min(c[1] * f, 1), min(c[2] * f, 1), 1.0)

def h01(x, y, z, s=0):
    return lib._h(x, y, z, s)

def pattern_fn(kind, main, sec, belly, z0, z1, seed=0):
    def f(x, y, z):
        if kind == 'spots' and h01(x // 3, y // 3, z // 3, seed) > 0.72:
            return sec
        if kind == 'dots' and (x % 3 == (z // 3) % 3) and (y + z) % 3 == 0 and z > z0 + 1:
            return sec
        if kind == 'bigspots' and h01(x // 4, y // 4, z // 4, seed) > 0.62:
            return sec
        if kind == 'stripes' and ((y + z // 2) // 2) % 2 == 0:
            return sec
        if kind == 'clown' and y % 6 in (2, 3):  # orange body, thin white bands
            return sec
        if kind == 'bands' and (y // 3) % 2 == 0:
            return sec
        if kind == 'rings' and (z // 2) % 2 == 0:
            return sec
        if kind == 'saddle' and z >= z1 - 3:
            return sec
        if kind == 'half' and y >= (y + 0) and z >= (z0 + z1) // 2:
            return sec
        if kind == 'back' and z >= z1 - 2:
            return sec
        if belly is not None and z <= z0 + 1:
            return belly
        return main
    return f

def soften_box(v, x0, y0, z0, x1, y1, z1):
    for x in (x0, x1 - 1):
        for y in (y0, y1 - 1):
            v.d.pop((x, y, z1 - 1), None)
            v.d.pop((x, y, z0), None)

def face(v, cx, y, ze, spread=3, eye=EYE, blush=True, size=2, nose=None, nose_z=None, mouth=None):
    for sgn in (-1, 1):
        ex = cx + sgn * spread - (size if sgn < 0 else 0)
        v.box(ex, y, ze, ex + size, y + 1, ze + size, eye)
        hx = ex if sgn < 0 else ex + size - 1
        if size >= 2:
            v.set(hx, y, ze + size - 1, WHITE)
        if blush:
            bx = ex - 1 if sgn < 0 else ex + size
            v.set(bx, y, ze - 1, BLUSH)
            v.set(bx + (-1 if sgn < 0 else 1), y, ze - 1, BLUSH)
    if nose is not None:
        nz = nose_z if nose_z is not None else ze - 1
        v.box(cx - 1, y, nz, cx + 1, y + 1, nz + 1, nose)
    if mouth is not None:
        v.box(cx - 1, y, (nose_z or ze - 1) - 1, cx + 1, y + 1, (nose_z or ze - 1), mouth)

# ---------------- features ----------------

def ears(v, kind, cx, y0, ztop, col, inner, hw=6, depth=2):
    if not kind:
        return
    for sgn in (-1, 1):
        if kind == 'bunny':
            ex = cx + sgn * 3 - (2 if sgn < 0 else 0) - (1 if sgn > 0 else 0)
            ex = cx - 5 if sgn < 0 else cx + 2
            v.box(ex, y0 + 2, ztop, ex + 3, y0 + 4, ztop + 7, col)
            v.box(ex + 1, y0 + 1, ztop + 1, ex + 2, y0 + 2, ztop + 6, inner)
        elif kind == 'round':
            ex = cx - hw + 1 if sgn < 0 else cx + hw - 4
            v.box(ex, y0 + 2, ztop, ex + 3, y0 + 2 + depth, ztop + 3, col)
            v.set(ex + 1, y0 + 1, ztop + 1, inner)
            v.d.pop((ex if sgn < 0 else ex + 2, y0 + 2, ztop + 2), None)
        elif kind == 'pointy':
            ex = cx - hw + 1 if sgn < 0 else cx + hw - 4
            v.box(ex, y0 + 2, ztop, ex + 3, y0 + 2 + depth, ztop + 2, col)
            v.box(ex + (0 if sgn < 0 else 1), y0 + 2, ztop + 2, ex + (2 if sgn < 0 else 3), y0 + 2 + depth, ztop + 3, col)
            v.set(ex + (0 if sgn < 0 else 2), y0 + 2, ztop + 3, col)
            v.set(ex + 1, y0 + 1, ztop, inner)
        elif kind == 'tall':   # fox / fennec / sand cat big ears
            ex = cx - hw + 1 if sgn < 0 else cx + hw - 4
            v.box(ex, y0 + 2, ztop, ex + 3, y0 + 4, ztop + 4, col)
            v.box(ex + (0 if sgn < 0 else 1), y0 + 2, ztop + 4, ex + (2 if sgn < 0 else 3), y0 + 4, ztop + 6, col)
            v.box(ex + 1, y0 + 1, ztop, ex + 2, y0 + 2, ztop + 4, inner)
        elif kind == 'floppy':
            ex = cx - hw - 1 if sgn < 0 else cx + hw - 1
            v.box(ex, y0 + 2, ztop - 6, ex + 2, y0 + 5, ztop + 1, col)
        elif kind == 'side':   # cow / goat / horse ears sticking sideways
            ex = cx - hw - 2 if sgn < 0 else cx + hw
            v.box(ex, y0 + 2, ztop - 3, ex + 2, y0 + 4, ztop - 1, col)
            v.set(ex + (0 if sgn < 0 else 1), y0 + 1, ztop - 2, inner)
        elif kind == 'tufts':  # owl / lynx tufts
            ex = cx - hw + 1 if sgn < 0 else cx + hw - 3
            v.box(ex, y0 + 2, ztop, ex + 2, y0 + 3, ztop + 3, col)
            v.set(ex + (0 if sgn < 0 else 1), y0 + 2, ztop + 3, inner)
        elif kind == 'tiny':
            ex = cx - hw + 2 if sgn < 0 else cx + hw - 4
            v.box(ex, y0 + 3, ztop, ex + 2, y0 + 4, ztop + 2, col)
        elif kind == 'big':    # elephant
            ex = cx - hw - 4 if sgn < 0 else cx + hw
            v.box(ex, y0 + 3, ztop - 9, ex + 4, y0 + 5, ztop - 1, col)
            v.box(ex + (1 if sgn < 0 else 0), y0 + 2, ztop - 8, ex + (4 if sgn < 0 else 3), y0 + 3, ztop - 2, inner)

def horns(v, kind, cx, y0, ztop, col, hw=6):
    if not kind:
        return
    if kind == 'goat':
        for sgn in (-1, 1):
            x = cx - 3 if sgn < 0 else cx + 2
            for i in range(5):
                v.box(x, y0 + 3 + i, ztop + min(i, 3), x + 1 + (0), y0 + 4 + i, ztop + min(i, 3) + 1, col)
                v.set(x, y0 + 3 + i, ztop + min(i, 3) - (0), col)
    elif kind == 'cow':
        for sgn in (-1, 1):
            x = cx - hw - 1 if sgn < 0 else cx + hw - 1
            v.box(x, y0 + 3, ztop, x + 2, y0 + 5, ztop + 2, col)
            v.box(x + (-1 if sgn < 0 else 1), y0 + 3, ztop + 2, x + (1 if sgn < 0 else 3), y0 + 5, ztop + 3, col)
    elif kind == 'antlers':
        for sgn in (-1, 1):
            x = cx - 3 if sgn < 0 else cx + 2
            v.box(x, y0 + 4, ztop, x + 1, y0 + 5, ztop + 6, col)
            v.box(x + sgn * 1, y0 + 4, ztop + 3, x + sgn * 3 + 1, y0 + 5, ztop + 4, col)
            v.box(x + sgn * 3, y0 + 4, ztop + 4, x + sgn * 3 + 1, y0 + 5, ztop + 7, col)
            v.box(x - sgn * 1, y0 + 4, ztop + 5, x - sgn * 1 + 1, y0 + 5, ztop + 7, col)
    elif kind == 'uni':
        for i in range(6):
            w = 2 if i < 3 else 1
            v.box(cx - 1, y0 + 2, ztop + i, cx - 1 + w, y0 + 2 + w, ztop + i + 1, col if i % 2 == 0 else shade(col, 0.85))
    elif kind == 'ossicones':
        for sgn in (-1, 1):
            x = cx - 3 if sgn < 0 else cx + 2
            v.box(x, y0 + 3, ztop, x + 1, y0 + 4, ztop + 3, col)
            v.box(x, y0 + 3, ztop + 3, x + 2 if sgn > 0 else x + 1, y0 + 5, ztop + 4, shade(col, 0.7))
    elif kind == 'crystal':
        for sgn in (-1, 1):
            x = cx - 3 if sgn < 0 else cx + 2
            for i in range(6):
                v.box(x + (sgn * (i // 2)), y0 + 3 + i // 3, ztop + i, x + (sgn * (i // 2)) + 1, y0 + 4 + i // 3, ztop + i + 1, col)
    elif kind == 'bighorn':
        for sgn in (-1, 1):
            x = cx - hw if sgn < 0 else cx + hw - 3
            v.box(x, y0 + 3, ztop - 1, x + 3, y0 + 7, ztop + 1, col)
            v.box(x + (-1 if sgn < 0 else 2), y0 + 5, ztop - 5, x + (1 if sgn < 0 else 4), y0 + 7, ztop - 1, col)

def tail(v, kind, cx, y1, z, col, tip=None):
    if not kind:
        return
    if kind == 'puff':
        v.box(cx - 2, y1, z, cx + 2, y1 + 3, z + 4, tip or col)
    elif kind == 'thin':
        v.box(cx, y1, z, cx + 1, y1 + 5, z + 1, col)
        v.box(cx, y1 + 4, z + 1, cx + 1, y1 + 5, z + 3, tip or col)
    elif kind == 'curly':
        for p in ((0, 0, 0), (0, 1, 0), (0, 1, 1), (0, 2, 1), (0, 2, 2), (-1, 2, 2)):
            v.set(cx + p[0], y1 + p[1], z + p[2], col)
    elif kind == 'bushy':  # long, thick tail curling up at the end
        v.box(cx - 3, y1, z - 3, cx + 3, y1 + 10, z + 3, col)
        v.box(cx - 3, y1 + 6, z + 3, cx + 3, y1 + 10, z + 7, col)
        v.box(cx - 3, y1 + 6, z + 7, cx + 3, y1 + 10, z + 9, tip or col)
        if tip:
            v.box(cx - 3, y1 + 3, z - 3, cx + 3, y1 + 4, z + 3, tip)
            v.box(cx - 3, y1 + 6, z + 3, cx + 3, y1 + 10, z + 4, tip)
        soften_box(v, cx - 3, y1, z - 3, cx + 3, y1 + 10, z + 3)
    elif kind == 'fluffy':
        v.box(cx - 2, y1, z - 2, cx + 2, y1 + 7, z + 2, col)
        v.box(cx - 2, y1 + 5, z - 2, cx + 2, y1 + 8, z + 2, tip or col)
    elif kind == 'long':
        for i in range(10):
            w = 3 if i < 4 else (2 if i < 8 else 1)
            zz = z - min(i // 2, 3)
            v.box(cx - w // 2, y1 + i, zz, cx - w // 2 + w, y1 + i + 1, zz + w, tip if (tip and i >= 8) else col)
    elif kind == 'ringed':
        for i in range(9):
            v.box(cx - 1, y1 + i, z + i // 3, cx + 1, y1 + i + 1, z + i // 3 + 2, (tip if (i // 2) % 2 else col))
    elif kind == 'flat':  # fat, flat beaver tail lying flat on the floor, 3 voxels long
        dk = shade(col, 0.82)
        v.box(cx - 6, y1, 0, cx + 6, y1 + 3, 2, lambda x, y, zz: dk if zz == 1 and (x + y) % 3 == 0 else col)
    elif kind == 'paddle':
        v.box(cx - 3, y1, z - 2, cx + 3, y1 + 5, z, col)
    elif kind == 'tuft':
        v.box(cx, y1, z, cx + 1, y1 + 4, z + 1, col)
        v.box(cx - 1, y1 + 4, z - 1, cx + 2, y1 + 6, z + 2, tip or col)
    elif kind == 'stub':
        v.box(cx - 1, y1, z, cx + 1, y1 + 2, z + 2, col)
    elif kind == 'roo':
        for i in range(9):
            v.box(cx - 2 + i // 4, y1 + i, z - i // 2, cx + 2 - i // 4, y1 + i + 1, z - i // 2 + 3, col)

def wreath(v, xa, xb, ya, yb, z):
    cols = [H('#ff9ec4'), H('#ffd84d'), H('#ffffff'), H('#8fb8ff')]
    ring = [(x, ya) for x in range(xa, xb + 1)] + [(xb, y) for y in range(ya + 1, yb + 1)] + \
           [(x, yb) for x in range(xb - 1, xa - 1, -1)] + [(xa, y) for y in range(yb - 1, ya, -1)]
    n = 0
    for i, (x, y) in enumerate(ring):
        if (x, y, z) in v.d:
            continue
        if i % 2 == 0:
            v.set(x, y, z, cols[n % 4]); v.set(x, y, z + 1, cols[n % 4]); n += 1
        else:
            v.set(x, y, z, H('#6cc65a'))

def accessory(v, kind, cx, y0, ztop, extra=None):
    if not kind:
        return
    if kind == 'flowers':
        cols = [H('#ff9ec4'), H('#ffd84d'), H('#ffffff'), H('#8fb8ff')]
        for i, x in enumerate(range(cx - 5, cx + 6, 2)):
            v.set(x, y0 + 2, ztop, H('#6cc65a'))
            v.set(x, y0 + 2, ztop + 1, cols[i % 4])
    elif kind == 'sprout':
        v.box(cx, y0 + 4, ztop, cx + 1, y0 + 5, ztop + 2, H('#4e9a3d'))
        v.box(cx - 2, y0 + 4, ztop + 2, cx, y0 + 6, ztop + 3, H('#6cc65a'))
        v.box(cx + 1, y0 + 3, ztop + 2, cx + 3, y0 + 5, ztop + 3, H('#6cc65a'))
    elif kind == 'flower':
        c = extra or H('#ffd84d')
        v.box(cx - 2, y0 + 3, ztop, cx + 3, y0 + 4, ztop + 1, c)
        v.box(cx, y0 + 1, ztop, cx + 1, y0 + 6, ztop + 1, c)
        v.box(cx - 1, y0 + 2, ztop, cx + 2, y0 + 5, ztop + 1, c)
        v.set(cx, y0 + 3, ztop + 1, H('#7a4b31'))
    elif kind == 'bonnet':
        c = extra or H('#ffb0cf')
        v.box(cx - 5, y0 + 1, ztop, cx + 5, y0 + 6, ztop + 2, c)
        v.box(cx - 5, y0 + 1, ztop - 3, cx - 4, y0 + 2, ztop, c)
        v.box(cx + 4, y0 + 1, ztop - 3, cx + 5, y0 + 2, ztop, c)
    elif kind == 'lantern':
        v.box(cx, y0 + 4, ztop, cx + 1, y0 + 5, ztop + 3, H('#6b4a2e'))
        v.box(cx - 2, y0 + 3, ztop + 3, cx + 2, y0 + 7, ztop + 7, H('#ffd84d'))
        v.box(cx - 2, y0 + 3, ztop + 7, cx + 2, y0 + 7, ztop + 8, H('#e3743c'))
    elif kind == 'coral':  # little branching coral crown
        c = extra or H('#ff7a8a'); c2 = H('#ffb0a0')
        v.box(cx - 3, y0 + 1, ztop, cx + 3, y0 + 5, ztop + 1, c)
        for x, h in ((cx - 3, 3), (cx - 1, 4), (cx + 2, 3)):
            v.box(x, y0 + 2, ztop + 1, x + 1, y0 + 3, ztop + 1 + h, c)
            v.set(x + (1 if x < cx else -1), y0 + 2, ztop + h - 1, c)
            v.set(x, y0 + 2, ztop + h, c2)
    elif kind == 'crown':
        c = extra or H('#ffd84d')
        v.box(cx - 3, y0 + 2, ztop, cx + 3, y0 + 5, ztop + 1, c)
        for x in (cx - 3, cx, cx + 2):
            v.set(x, y0 + 2, ztop + 1, c)
    elif kind == 'leafcap':
        v.box(cx - 3, y0 + 2, ztop, cx + 3, y0 + 6, ztop + 1, H('#6cc65a'))
        v.box(cx - 1, y0 + 3, ztop + 1, cx + 1, y0 + 5, ztop + 2, H('#4fa846'))
    elif kind == 'clam':  # a closed clam shell sitting on the head, ridged, hinge at the back
        sc, sd, lip = H('#f6d9c4'), H('#e0b49a'), H('#fff4ea')
        v.box(cx - 3, y0 + 1, ztop, cx + 4, y0 + 6, ztop + 1, sc)          # bottom half
        v.box(cx - 3, y0 + 1, ztop + 1, cx + 4, y0 + 6, ztop + 2, lip)      # pale seam
        v.box(cx - 3, y0 + 1, ztop + 2, cx + 4, y0 + 6, ztop + 3, sc)      # top half
        v.box(cx - 2, y0 + 2, ztop + 3, cx + 3, y0 + 6, ztop + 4, sc)      # domed top
        for x in (cx - 2, cx, cx + 2):                                      # ridges fanning from the hinge
            v.box(x, y0 + 1, ztop + 2, x + 1, y0 + 6, ztop + 3, sd)
            v.box(x, y0 + 2, ztop + 3, x + 1, y0 + 6, ztop + 4, sd)
        v.box(cx - 1, y0 + 6, ztop, cx + 2, y0 + 7, ztop + 3, sd)          # hinge
    elif kind == 'shellhat':
        v.box(cx - 2, y0 + 2, ztop, cx + 2, y0 + 5, ztop + 3, H('#fbe9df'))
        v.box(cx - 1, y0 + 2, ztop + 3, cx + 1, y0 + 4, ztop + 4, H('#ffb0cf'))
    elif kind == 'glow':
        pass

def wings(v, kind, x0, x1, y0, y1, z0, z1, col, tip=None):
    if not kind:
        return
    if kind == 'bird':
        for x in (x0 - 1, x1):
            v.box(x, y0 + 2, z0 + 1, x + 1, y1 - 1, z1 - 2, col)
            v.box(x, y1 - 3, z0, x + 1, y1, z0 + 2, tip or col)
    elif kind in ('feather', 'bat', 'fairy', 'dragon'):
        span = 7 if kind != 'fairy' else 6
        for sgn in (-1, 1):
            xb = x0 - 1 if sgn < 0 else x1
            for i in range(span):
                x = xb + sgn * i
                h = (span - i) // 2 + 2
                for z in range(z1 - 1, z1 + h):
                    if kind == 'bat' and z == z1 + h - 1 and i % 2:
                        continue
                    c = tip if (tip and (i >= span - 2 or z >= z1 + h - 2)) else col
                    v.box(x, y0 + 3, z, x + 1, y1 - 2, z + 1, c)

# ---------------- body plans ----------------

def quad(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh, L = s.get('w', 12), s.get('d', 12), s.get('h', 9), s.get('leg', 2)
    cx = 8
    x0, x1 = cx - W // 2, cx - W // 2 + W
    pat = pattern_fn(s.get('pat'), main, sec, bel, L, L + Hh, s.get('seed', 1))
    v.box(x0, 0, L, x1, D, L + Hh, pat)
    soften_box(v, x0, 0, L, x1, D, L + Hh)
    legc = s.get('legc') or (shade(main, 0.85) if s.get('pat') != 'socks' else sec)
    lw = s.get('lw', 3)
    for xx in (x0 + 1, x1 - 1 - lw):
        for yy in (1, D - 1 - lw):
            v.box(xx, yy, 0, xx + lw, yy + lw, L, legc)
            if s.get('hooves'):
                v.box(xx, yy, 0, xx + lw, yy + lw, 1, s['hooves'])
    if s.get('bands'):  # white chest band + rump stripe (devil)
        wc = s['bands']
        for (x, y, z) in list(v.d):
            if (y <= 3 and L <= z <= L + 2) or (D - 4 <= y <= D - 3 and z >= L + Hh - 4):
                v.d[(x, y, z)] = wc
    # head
    neck = s.get('neck', 0)
    if s.get('head'):
        hw, hd, hh = s['head']
        hx0 = cx - hw // 2
        hz1 = L + Hh + neck + s.get('hz', 0)
        hz0 = hz1 - hh
        hy0 = -hd + s.get('hy', 3)
        if neck:
            nw = s.get('nw', 4)
            v.box(cx - nw // 2, hy0 + 1, L + Hh - 3, cx - nw // 2 + nw, hy0 + 1 + nw, hz0 + 1, pat)
        hpat = pattern_fn(s.get('hpat'), s.get('hc', main), sec, None, hz0, hz1, 3)
        v.box(hx0, hy0, hz0, hx0 + hw, hy0 + hd, hz1, hpat)
        soften_box(v, hx0, hy0, hz0, hx0 + hw, hy0 + hd, hz1)
        fy, hcx, htop, hhw = hy0 - 1, cx, hz1, hw // 2
        ez = hz0 + hh // 2
    else:
        fy, hcx, htop, hhw = -1, cx, L + Hh, W // 2
        ez = L + Hh - 4
        hy0 = 0
    if s.get('mane'):
        mc = s['mane']
        st = s.get('mstyle', 'lion')
        hbot = htop - (s['head'][2] if s.get('head') else Hh)
        if st == 'lion':
            mx0 = hcx - hhw - 2
            v.box(mx0, hy0 + 2, hbot - 1, mx0 + 2 * hhw + 4, hy0 + 6, htop + 2, mc)
        elif st == 'strip':
            hd_ = s['head'][1] if s.get('head') else 4
            v.box(hcx - 1, hy0 + 1, htop, hcx + 1, hy0 + hd_ + 2, htop + 2, mc)
            v.box(hcx - 1, hy0 + hd_, L + Hh - 2, hcx + 1, hy0 + hd_ + 3, htop + 1, mc)
            v.box(hcx - 2, fy, htop - 2, hcx + 2, fy + 1, htop + 1, mc)
        elif st == 'fringe':
            v.box(hcx - hhw, fy, ez + 2, hcx + hhw, fy + 2, htop + 1, mc)
            v.box(hcx - hhw - 1, fy + 1, hbot, hcx + hhw + 1, (hy0 + (s['head'][1] if s.get('head') else D)), htop + 1, mc)
    if s.get('mask'):
        v.box(hcx - hhw + 1, fy + 1, ez - 1, hcx + hhw - 1, fy + 2, ez + 3, s['mask'])
    if s.get('facec'):
        v.box(hcx - hhw + 2, fy + 1, ez - 4, hcx + hhw - 2, fy + 2, ez + 1, s['facec'])
    if s.get('bstripes'):  # badger: charcoal face band with white centre + cheek stripes
        wc, dk = s['bstripes'], H('#4a4450')
        zb = ez - 5
        v.box(hcx - hhw, fy + 1, zb, hcx + hhw, fy + 2, htop, dk)
        v.box(hcx - 1, fy + 1, zb, hcx + 1, fy + 2, htop, wc)        # centre stripe up the face
        v.box(hcx - 1, fy + 1, htop - 1, hcx + 1, fy + 7, htop, wc)  # ...and over the top of the head
        for xs in (hcx - hhw, hcx + hhw - 1):                          # white cheek stripes
            v.box(xs, fy + 1, zb, xs + 1, fy + 2, htop - 1, wc)
            v.box(xs, fy + 2, zb, xs + 1, fy + 5, ez + 1, wc)
    ezz = ez + s.get('ez', 0)
    face(v, hcx, fy, ezz, spread=s.get('spread', 2), size=s.get('es', 2),
         nose=s.get('nose'), nose_z=ezz - 2 if s.get('nose') else None)
    if s.get('snout'):
        sw, sh, sl = s['snout']
        sc = s.get('snoutc', shade(main, 1.08))
        v.box(hcx - sw // 2, fy - sl + 1, ezz - sh - 1, hcx - sw // 2 + sw, fy + 1, ezz - 1, sc)
        if s.get('nose'):
            v.box(hcx - 1, fy - sl, ezz - 3, hcx + 1, fy - sl + 1, ezz - 1, s['nose'])
    if s.get('trunk'):
        for i in range(8):
            v.box(hcx - 1, fy - 1 - i // 3, ezz - 2 - i, hcx + 1, fy + 1 - i // 3, ezz - 1 - i, main)
    if s.get('tusks'):
        for sgn in (-1, 1):
            v.box(hcx + sgn * 2 - (1 if sgn < 0 else 0), fy - 1, ezz - 6, hcx + sgn * 2 + (0 if sgn < 0 else 1), fy, ezz - 2, H('#fff8e8'))
    if s.get('beard'):
        v.box(hcx - 1, fy, ezz - 6, hcx + 1, fy + 2, ezz - 3, s['beard'])
    hy_front = fy + 1
    ears(v, s.get('ears'), hcx, hy_front, htop, s.get('earc', main), s.get('inner', BLUSH), hw=hhw)
    horns(v, s.get('horns'), hcx, hy_front, htop, s.get('hornc', H('#fff4e4')), hw=hhw)
    if s.get('nosehorn'):
        v.box(hcx - 1, fy - 2, ezz - 2, hcx + 1, fy, ezz + 2, H('#f6ead2'))
        v.box(hcx - 1, fy - 2, ezz + 2, hcx, fy - 1, ezz + 4, H('#f6ead2'))
    if s.get('frill'):
        v.box(hcx - hhw - 3, hy0 + s['head'][1] - 1, htop - 6, hcx + hhw + 3, hy0 + s['head'][1] + 1, htop + 4, s['frill'])
    if s.get('plates'):
        for i, yy in enumerate(range(2, D - 2, 3)):
            v.box(cx - 1, yy, L + Hh, cx + 1, yy + 2, L + Hh + 3 + (i % 2), s['plates'])
    if s.get('hump'):
        v.box(cx - 3, D // 2 - 2, L + Hh, cx + 3, D // 2 + 3, L + Hh + 4, s.get('humpc', main))
    if s.get('spikes'):
        for (x, y, z), c in list(v.d.items()):
            if z >= L + Hh - 1 and (x + y) % 3 == 0 and y > 1:
                v.d[(x, y, z + 1)] = s['spikes']
    tail(v, s.get('tail'), cx, D, L + Hh - 3 if s.get('tail') not in ('long', 'roo') else L + 2, s.get('tailc', main), s.get('tailtip'))
    wings(v, s.get('wings'), x0, x1, 0, D, L, L + Hh, s.get('wingc', WHITE), s.get('wingtip'))
    if s.get('acc') == 'wreath':  # flower ring around the head
        if s.get('head'):
            xa, xb, ya, yb, zr = hcx - hhw - 1, hcx + hhw, hy0 - 1, hy0 + s['head'][1], htop - 1
        else:
            xa, xb, ya, yb, zr = hcx - 4, hcx + 3, 0, 6, htop
        wreath(v, xa, xb, ya, yb, zr)
    else:
        accessory(v, s.get('acc'), hcx, hy_front - 1, htop + (3 if s.get('horns') or s.get('ears') in ('bunny',) else 0), s.get('accc'))
    return v

def bird(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh, L = s.get('w', 10), s.get('d', 10), s.get('h', 10), s.get('leg', 1)
    cx = 8
    x0, x1 = cx - W // 2, cx - W // 2 + W
    pat = pattern_fn(s.get('pat'), main, sec, None, L, L + Hh)
    v.box(x0, 0, L, x1, D, L + Hh, pat)
    soften_box(v, x0, 0, L, x1, D, L + Hh)
    if bel:
        v.box(x0 + 2, -1, L, x1 - 2, 0, L + Hh // 2 + 1, bel)
    legc = s.get('legc', H('#ffb052'))
    for xx in (cx - 3, cx + 2):
        v.box(xx, 3, 0, xx + 1, 4, L, legc)
        v.box(xx - 1, 1, 0, xx + 2, 4, 1, legc)
    fy, htop, hw = -1, L + Hh, W // 2
    ez = L + Hh - 4
    hy0 = 0
    if s.get('neck'):
        nk = s['neck']
        hw2, hd2, hh2 = s.get('head', (8, 7, 7))
        v.box(cx - 1, 0, L + Hh - 3, cx + 2, 3, L + Hh + nk, s.get('neckc', main))
        hz0 = L + Hh + nk - 2
        v.box(cx - hw2 // 2, -3, hz0, cx - hw2 // 2 + hw2, -3 + hd2, hz0 + hh2, s.get('hc', main))
        soften_box(v, cx - hw2 // 2, -3, hz0, cx - hw2 // 2 + hw2, -3 + hd2, hz0 + hh2)
        fy, htop, hw, ez, hy0 = -4, hz0 + hh2, hw2 // 2, hz0 + hh2 // 2, -3
    if s.get('disk'):
        v.box(cx - hw + 1, fy + 1, ez - 2, cx + hw - 1, fy + 2, ez + 4, s['disk'])
    face(v, cx, fy, ez, spread=s.get('spread', 2), blush=True)
    bk = s.get('beak', (2, 2, 2))
    bc = s.get('beakc', H('#ffb052'))
    bw, bh, bl = bk
    v.box(cx - bw // 2, fy - bl + 1, ez - bh, cx - bw // 2 + bw, fy + 1, ez, bc)
    if s.get('beakbands'):  # multi-coloured beak, back to tip
        bands = s['beakbands']
        for yy in range(fy - bl + 1, fy + 1):
            t = (fy - yy) * len(bands) // bl
            for xx in range(cx - bw // 2, cx - bw // 2 + bw):
                for zz in range(ez - bh, ez):
                    v.d[(xx, yy, zz)] = bands[min(t, len(bands) - 1)]
        v.box(cx - bw // 2, fy - bl + 1, ez - 1, cx - bw // 2 + bw, fy + 1, ez, bands[0])  # stripe along the top
    if s.get('pouch'):
        v.box(cx - bw // 2, fy - bl + 2, ez - bh - 2, cx - bw // 2 + bw, fy + 1, ez - bh, s['pouch'])
    if s.get('crest'):
        cc = s.get('crestc', sec)
        for i in range(s.get('crest', 3)):
            v.box(cx - 1 + (i % 2), hy0 + 2 + i, htop + i // 2, cx + (i % 2), hy0 + 3 + i, htop + i // 2 + 2, cc)
    if s.get('tufts'):
        ears(v, 'tufts', cx, fy + 1, htop, main, sec, hw=hw)
    wings(v, s.get('wingk', 'bird'), x0, x1, 0, D, L, L + Hh, s.get('wingc', shade(main, 0.85)), s.get('wingtip'))
    tk = s.get('tail', 'short')
    tc = s.get('tailc', sec)
    if tk == 'short':
        v.box(cx - 2, D, L + 2, cx + 2, D + 3, L + 4, tc)
    elif tk == 'long':
        v.box(cx - 1, D, L + 1, cx + 1, D + 8, L + 3, tc)
    elif tk == 'fan':
        cols = s.get('fanc', [H('#3fae8f'), H('#2f7fd0'), H('#f2c84b')])
        for x in range(cx - 10, cx + 10):
            for z in range(L, L + 22):
                dx, dz = abs(x - cx + 0.5), z - L
                if dx * dx / 100 + (dz - 2) ** 2 / 400 < 1 and dz > 2:
                    eye = ((dx - 3) ** 2 + (dz - 14) ** 2 < 4) or ((dx - 7) ** 2 + (dz - 8) ** 2 < 3) or (dx < 1.5 and abs(dz - 17) < 2)
                    v.d[(x, D + 1, z)] = cols[2] if eye else (cols[0] if (int(dx) + dz // 3) % 2 else cols[1])
    elif tk == 'kite':
        for i in range(8):
            v.box(cx - 1, D + i, L + 3 + i // 2, cx + 1, D + i + 1, L + 4 + i // 2, [H('#ff7b6b'), H('#ffd84d'), H('#7fd6b9'), H('#8fb8ff')][i % 4])
    if s.get('acc'):
        accessory(v, s['acc'], cx, fy, htop, s.get('accc'))
    return v

def fish(s):
    """aquatic swimmer floating over a water tile"""
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh = s.get('w', 8), s.get('d', 12), s.get('h', 10)
    zf = s.get('float', 4)
    cx = 8
    x0 = cx - W // 2
    pat = pattern_fn(s.get('pat'), main, sec, bel, zf, zf + Hh)
    v.box(x0, 0, zf, x0 + W, D, zf + Hh, pat)
    soften_box(v, x0, 0, zf, x0 + W, D, zf + Hh)
    for z in (zf, zf + Hh - 1):
        for y in (0, D - 1):
            for x in range(x0, x0 + W):
                v.d.pop((x, y, z), None)
    face(v, cx, -1, zf + Hh // 2, spread=2)
    fc = s.get('finc', sec)
    tk = s.get('tail', 'fork')
    if tk == 'fork':
        v.box(cx - 1, D, zf + 1, cx + 1, D + 2, zf + Hh - 1, fc)
        v.box(cx - 1, D + 2, zf - 1, cx + 1, D + 4, zf + 3, fc)
        v.box(cx - 1, D + 2, zf + Hh - 3, cx + 1, D + 4, zf + Hh + 1, fc)
    elif tk == 'fluke':
        v.box(cx - 6, D, zf + 2, cx + 6, D + 3, zf + 4, fc)
    elif tk == 'whip':
        v.box(cx, D, zf + 2, cx + 1, D + 10, zf + 3, fc)
    elif tk == 'shark':
        v.box(cx - 1, D, zf + 2, cx + 1, D + 3, zf + Hh, fc)
        v.box(cx - 1, D + 2, zf + Hh - 2, cx + 1, D + 4, zf + Hh + 3, fc)
    if s.get('dorsal', True):
        v.box(cx - 1, D // 2 - 2, zf + Hh, cx + 1, D // 2 + 2, zf + Hh + 3, fc)
    for sgn in (-1, 1):
        xx = x0 - 1 if sgn < 0 else x0 + W
        v.box(xx, 3, zf + 2, xx + 1, 6, zf + 4, fc)
        if s.get('wide'):
            v.box(xx + sgn * 1, 1, zf + 3, xx + sgn * 1 + 1, D - 1, zf + 4, fc)
            v.box(xx + sgn * 2, 2, zf + 3, xx + sgn * 2 + 1, D - 2, zf + 4, fc)
    if s.get('spines'):
        for (x, y, z), c in list(v.d.items()):
            if (x + y + z) % 4 == 0 and (x in (x0, x0 + W - 1) or z == zf + Hh - 1):
                v.d[(x + (1 if x == x0 + W - 1 else (-1 if x == x0 else 0)), y, z + (1 if z == zf + Hh - 1 else 0))] = s['spines']
    if s.get('puffs'):
        import random as _r
        rr = _r.Random(3)
        for _ in range(9):
            px, py = rr.randint(x0, x0 + W - 3), rr.randint(1, D - 3)
            v.box(px - 1, py, zf + Hh, px + 3, py + 3, zf + Hh + 2, WHITE)
            v.box(px, py + 1, zf + Hh + 2, px + 2, py + 2, zf + Hh + 3, WHITE)
        for sgn in (-1, 1):
            v.box(cx + sgn * 4 - 1, -1, zf + 2, cx + sgn * 4 + 1, 0, zf + 3, H('#ffb0cf'))
    if s.get('horn'):
        for i in range(10):
            v.set(cx, -1 - i, zf + Hh // 2 - 2, H('#fff4e4') if i % 2 else H('#efe2c8'))
    if s.get('acc'):
        accessory(v, s['acc'], cx, -1, zf + Hh, s.get('accc'))
    return v

def marine(s):
    """seal / walrus / manatee / otter / dolphin-on-ground: long body, flippers"""
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh = s.get('w', 10), s.get('d', 16), s.get('h', 8)
    zf = s.get('float', 0)
    cx = 8
    x0 = cx - W // 2
    v.box(x0, 0, zf, x0 + W, D, zf + Hh, main)
    v.box(x0 + 1, 2, zf + Hh, x0 + W - 1, 7, zf + Hh + 3, main)   # raised head/chest
    soften_box(v, x0, 0, zf, x0 + W, D, zf + Hh)
    if bel:
        v.box(x0 + 2, -1, zf, x0 + W - 2, 0, zf + Hh - 1, bel)
    face(v, cx, -1, zf + Hh - 1, spread=2)
    v.box(cx - 1, -2, zf + Hh - 4, cx + 1, -1, zf + Hh - 2, s.get('nose', EYE))
    if s.get('whiskers'):  # pale muzzle pad with thin dark whiskers fanning out sideways
        zb = zf + Hh - 5
        v.box(cx - 3, -2, zb, cx + 3, -1, zb + 3, shade(main, 1.15))
        v.box(cx - 1, -3, zb + 1, cx + 1, -2, zb + 3, s.get('nose', EYE))
        wk = H('#4a5058')
        for zz in (zb, zb + 2):
            v.box(cx - 6, -2, zz, cx - 3, -1, zz + 1, wk)
            v.box(cx + 3, -2, zz, cx + 6, -1, zz + 1, wk)
    if s.get('tusks'):
        v.box(cx - 3, -2, zf + Hh - 9, cx - 2, -1, zf + Hh - 3, H('#fff8e8'))
        v.box(cx + 2, -2, zf + Hh - 9, cx + 3, -1, zf + Hh - 3, H('#fff8e8'))
    for sgn in (-1, 1):
        xx = x0 - 2 if sgn < 0 else x0 + W
        v.box(xx, 3, zf, xx + 2, 7, zf + 2, sec)
    v.box(cx - 5, D, zf, cx + 5, D + 3, zf + 2, sec)
    if s.get('dorsal'):
        v.box(cx - 1, D // 2, zf + Hh, cx + 1, D // 2 + 4, zf + Hh + 4, sec)
    if s.get('acc'):
        accessory(v, s['acc'], cx, 0, zf + Hh + 3, s.get('accc'))
    return v

def reptile(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh, L = s.get('w', 8), s.get('d', 12), s.get('h', 5), s.get('leg', 2)
    cx = 8
    x0 = cx - W // 2
    pat = pattern_fn(s.get('pat'), main, sec, bel, L, L + Hh, 5)
    v.box(x0, 0, L, x0 + W, D, L + Hh, pat)
    hw, hd, hh = s.get('head', (8, 6, 6))
    v.box(cx - hw // 2, -hd + 1, L, cx - hw // 2 + hw, 1, L + hh, s.get('hc', main))
    if s.get('snout'):
        v.box(cx - hw // 2 + 1, -hd - s['snout'] + 1, L, cx + hw // 2 - 1, -hd + 1, L + 3, s.get('hc', main))
        # mouth line one voxel above the bottom jaw, with teeth poking up from the bottom jaw
        ytip, xa, xb = -hd - s['snout'] + 1, cx - hw // 2 + 1, cx + hw // 2 - 2
        mouth = H('#3a2a2a')
        for x in range(xa, xb + 1):
            v.set(x, ytip, L + 1, WHITE if (x - xa) % 2 == 0 else mouth)
        for y in range(ytip + 1, -hd + 1):
            for x in (xa, xb):
                v.set(x, y, L + 1, WHITE if (y - ytip) % 2 == 0 else mouth)
    face(v, cx, -hd, L + hh - 3, spread=2, size=2)
    if s.get('bigeyes'):
        for sgn in (-1, 1):
            ex = cx - hw // 2 if sgn < 0 else cx + hw // 2 - 3
            v.box(ex, -hd + 2, L + hh, ex + 3, -hd + 5, L + hh + 2, s.get('hc', main))
    for xx in (x0 - 2, x0 + W):
        for yy in (1, D - 4):
            v.box(xx, yy, 0, xx + 2, yy + 3, L + 1, shade(main, 0.85))
    tail(v, 'long', cx, D, L + 1, main, s.get('tailtip'))
    if s.get('crest'):
        for y in range(-hd + 2, D, 2):
            v.set(cx, y, L + Hh + (2 if y < 1 else 0), s['crest'])
            v.set(cx - 1, y, L + Hh + (2 if y < 1 else 0), s['crest'])
    if s.get('spikes'):
        for y in range(0, D, 2):
            for x in (x0, x0 + W - 1, cx):
                v.set(x, y, L + Hh, s['spikes'])
    if s.get('frill'):
        v.box(cx - hw // 2 - 2, 0, L + 1, cx + hw // 2 + 2, 1, L + hh + 2, s['frill'])
    if s.get('glow'):
        for y in range(1, D, 3):
            v.set(x0, y, L + Hh - 1, s['glow']); v.set(x0 + W - 1, y + 1, L + Hh - 1, s['glow'])
    if s.get('wings'):
        wings(v, s['wings'], x0, x0 + W, 0, D, L, L + Hh, s.get('wingc', sec), s.get('wingtip'))
    return v

def turtle(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh, L = s.get('w', 12), s.get('d', 13), s.get('h', 7), s.get('leg', 2)
    cx = 8
    x0 = cx - W // 2
    skin = s.get('skin', H('#9ccf7a'))
    for xx in (x0, x0 + W - 3):
        for yy in (1, D - 4):
            v.box(xx, yy, 0, xx + 3, yy + 3, L + 1, skin)
    rim = s.get('rim', shade(main, 0.85))
    for z in range(L, L + Hh):
        ins = max(0, z - L - Hh + 3)
        def shell(x, y, zz):
            if zz == L:
                return rim
            if s.get('pat') == 'plates' and ((x - x0) % 4 == 0 or (y % 4 == 0)):
                return sec
            if s.get('pat') == 'bands' and (y // 2) % 2 == 0:
                return sec
            if s.get('pat') == 'gem' and lib._h(x // 2, y // 2, zz // 2, 9) > 0.75:
                return sec
            return main
        v.box(x0 + ins, ins, z, x0 + W - ins, D - ins, z + 1, shell)
    hw = s.get('hw', 6)
    v.box(cx - hw // 2, -4, L, cx - hw // 2 + hw, 2, L + 6, s.get('hc', skin))
    face(v, cx, -5, L + 3, spread=1, size=2)
    v.box(cx - 1, D, L, cx + 1, D + 2, L + 2, skin)
    if s.get('spikes'):
        for (x, y, z), c in list(v.d.items()):
            if z == L + Hh - 1 and (x + y) % 4 == 0:
                v.set(x, y, z + 1, s['spikes'])
    if s.get('club'):
        v.box(cx - 2, D + 2, L, cx + 2, D + 5, L + 3, sec)
    if s.get('acc') and s.get('headacc'):
        accessory(v, s['acc'], cx, -5, L + 6, s.get('accc'))
    elif s.get('acc'):
        accessory(v, s['acc'], cx, 2, L + Hh, s.get('accc'))
    return v

def upright(s):
    """primates, meerkat, koala, kangaroo, penguin-ish mammals: taller than wide, arms"""
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh = s.get('w', 10), s.get('d', 8), s.get('h', 13)
    cx = 8
    x0 = cx - W // 2
    feet = s.get('feet', 2)
    fc = s.get('feetc', shade(main, 0.85))
    for xx in (cx - 4, cx + 1):
        v.box(xx, 0 - (2 if s.get('bigfeet') else 0), 0, xx + 3, 5, feet, fc)
    v.box(x0, 1, feet, x0 + W, 1 + D, feet + Hh, main)
    soften_box(v, x0, 1, feet, x0 + W, 1 + D, feet + Hh)
    if bel:
        v.box(x0 + 2, 0, feet, x0 + W - 2, 1, feet + Hh - 6, bel)
    # face area on the top part
    if s.get('facec'):
        v.box(x0 + 1, 0, feet + Hh - 7, x0 + W - 1, 1, feet + Hh - 1, s['facec'])
    ez = feet + Hh - 4
    if s.get('mask'):
        v.box(x0 + 1, -1, ez - 1, x0 + W - 1, 0, ez + 2, s['mask'])
    face(v, cx, -1, ez, spread=2, size=s.get('es', 2), nose=None if s.get('snout') else s.get('nose'), nose_z=ez - 2)
    if s.get('snout'):
        v.box(cx - 2, -2, ez - 3, cx + 2, -1, ez - 1, s.get('snoutc', bel or main))
        if s.get('nose'):
            v.box(cx - 1, -3, ez - 2, cx + 1, -2, ez - 1, s['nose'])
    ac = s.get('armc', shade(main, 0.9))
    for xx in (x0 - 2, x0 + W):
        if s.get('longarms'):  # long arms reaching the floor, knuckles down
            v.box(xx, 3, 2, xx + 2, 6, feet + Hh - 3, ac)
            v.box(xx - (1 if xx < x0 else 0), 2, 0, xx + 2 + (1 if xx > x0 else 0), 6, 2, s.get('handc', shade(ac, 0.85)))
        else:
            v.box(xx, 3, feet + Hh - 9, xx + 2, 6, feet + Hh - 4, ac)
    ears(v, s.get('ears'), cx, 0, feet + Hh, s.get('earc', main), s.get('inner', BLUSH), hw=W // 2)
    tail(v, s.get('tail'), cx, 1 + D, feet + 3 if s.get('tail') in ('roo',) else feet + 4, s.get('tailc', main), s.get('tailtip'))
    if s.get('hair'):
        v.box(x0, 1, feet + Hh, x0 + W, 1 + D, feet + Hh + 2, s['hair'])
        v.box(x0 - 1, 2, feet + Hh - 6, x0, 1 + D, feet + Hh, s['hair'])
        v.box(x0 + W, 2, feet + Hh - 6, x0 + W + 1, 1 + D, feet + Hh, s['hair'])
    if s.get('pouch'):
        v.box(cx - 2, -1, feet + 1, cx + 2, 0, feet + 4, shade(bel or main, 0.9))
        v.set(cx, -2, feet + 4, s.get('joey', main))
    if s.get('wingk'):
        wings(v, s['wingk'], x0, x0 + W, 1, 1 + D, feet + 2, feet + Hh - 3, s.get('wingc', sec), s.get('wingtip'))
    if s.get('acc'):
        accessory(v, s['acc'], cx, 0, feet + Hh + (2 if s.get('hair') else 0), s.get('accc'))
    return v

def biped(s):
    """dinosaurs that stand on two legs"""
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh, L = s.get('w', 10), s.get('d', 12), s.get('h', 9), s.get('leg', 5)
    cx = 8
    x0 = cx - W // 2
    for xx in (x0, x0 + W - 4):
        v.box(xx, 4, 0, xx + 4, 9, L, shade(main, 0.88))
        v.box(xx, 2, 0, xx + 4, 4, 1, shade(main, 0.88))
    pat = pattern_fn(s.get('pat'), main, sec, bel, L, L + Hh, 7)
    v.box(x0, 2, L, x0 + W, 2 + D, L + Hh, pat)
    hw, hd, hh = s.get('head', (10, 10, 9))
    hz0 = L + Hh - 3
    v.box(cx - hw // 2, -hd + 4, hz0, cx - hw // 2 + hw, 4, hz0 + hh, main)
    soften_box(v, cx - hw // 2, -hd + 4, hz0, cx - hw // 2 + hw, 4, hz0 + hh)
    fy = -hd + 3
    face(v, cx, fy, hz0 + hh - 4, spread=2)
    v.box(cx - hw // 2 + 1, fy, hz0 + 1, cx + hw // 2 - 1, fy + 1, hz0 + 2, WHITE)  # toothy smile
    for xx in (x0 - 1, x0 + W):
        v.box(xx, 1, L + Hh - 5, xx + 1, 3, L + Hh - 3, shade(main, 0.88))
    tail(v, 'long', cx, 2 + D, L + 2, main, s.get('tailtip'))
    if s.get('sail'):
        for y in range(3, 2 + D):
            hgt = 6 - abs(y - (2 + D // 2)) // 2
            v.box(cx - 1, y, L + Hh, cx + 1, y + 1, L + Hh + max(hgt, 1), s['sail'])
    if s.get('crest'):
        v.box(cx - 1, -hd + 6, hz0 + hh, cx + 1, 6, hz0 + hh + 2, s['crest'])
        v.box(cx - 1, 4, hz0 + hh - 2, cx + 1, 10, hz0 + hh + 1, s['crest'])
    if s.get('feathers'):
        for y in range(2, 2 + D, 2):
            v.set(cx, y, L + Hh, s['feathers'])
    return v

def bug(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh = s.get('w', 10), s.get('d', 10), s.get('h', 7)
    zf = s.get('float', 1)
    cx = 8
    x0 = cx - W // 2
    pat = pattern_fn(s.get('pat'), main, sec, None, zf, zf + Hh, 11)
    v.box(x0, 0, zf, x0 + W, D, zf + Hh, pat)
    soften_box(v, x0, 0, zf, x0 + W, D, zf + Hh)
    hc = s.get('hc', H('#2b2330'))
    v.box(cx - 3, -3, zf, cx + 3, 1, zf + 5, hc)
    face(v, cx, -4, zf + 2, spread=1, size=1, eye=WHITE if s.get('darkface', True) else EYE, blush=False)
    for sgn in (-1, 1):
        x = cx - 2 if sgn < 0 else cx + 1
        v.box(x, -2, zf + 5, x + 1, -1, zf + 8, hc)
        v.set(x + sgn, -2, zf + 8, s.get('antc', hc))
    for xx in (x0 - 1, x0 + W):
        for yy in (2, 5, 8):
            if yy < D:
                v.set(xx, yy, max(zf - 1, 0), hc)
    if s.get('wingk'):
        wings(v, s['wingk'], x0 + 2, x0 + W - 2, 0, D, zf + 2, zf + Hh, s.get('wingc', H('#e8f6ff')), s.get('wingtip'))
    if s.get('glowtail'):
        v.box(x0 + 2, D, zf + 1, x0 + W - 2, D + 3, zf + Hh - 1, s['glowtail'])
    if s.get('segments'):
        for i in range(1, s['segments']):
            v.box(x0 + 1, D + (i - 1) * 6, zf, x0 + W - 1, D + i * 6, zf + Hh - 1, main if i % 2 else sec)
    if s.get('stinger'):
        v.set(cx, D, zf + 3, hc)
    return v

def blob(s):
    """octopus / jellyfish / sprites: dome head, little tentacles"""
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, Hh = s.get('w', 12), s.get('h', 10)
    zf = s.get('float', 4)
    cx = 8
    x0 = cx - W // 2
    for z in range(zf + 3, zf + 3 + Hh):
        ins = max(0, z - (zf + Hh)) + (1 if z == zf + 3 + Hh - 1 else 0)
        v.box(x0 + ins, ins, z, x0 + W - ins, W - ins, z + 1, main)
    if s.get('pat') == 'spots':
        for (x, y, z), c in list(v.d.items()):
            if lib._h(x // 2, y // 2, z // 2, 4) > 0.78:
                v.d[(x, y, z)] = sec
    face(v, cx, -1, zf + 6, spread=2)
    n = s.get('tentacles', 6)
    for i in range(n):
        tx = x0 + 1 + (i * (W - 2)) // max(n - 1, 1)
        ty = 2 + (i % 2) * 6
        for k in range(s.get('tlen', 4)):
            v.set(tx, ty + (k % 2), zf + 2 - k, sec if k % 2 else main)
    if s.get('glow'):
        for (x, y, z), c in list(v.d.items()):
            if (x + y + z) % 6 == 0 and c is main:
                v.d[(x, y, z)] = s['glow']
    if s.get('acc'):
        accessory(v, s['acc'], cx, 0, zf + 3 + Hh, s.get('accc'))
    if s.get('wingk'):
        wings(v, s['wingk'], x0, x0 + W, 0, W, zf + 3, zf + 3 + Hh - 3, s.get('wingc', H('#e8f6ff')), s.get('wingtip'))
    return v

def crab(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh = s.get('w', 14), s.get('d', 9), s.get('h', 5)
    cx = 8
    x0 = cx - W // 2
    v.box(x0, 1, 2, x0 + W, 1 + D, 2 + Hh, main)
    soften_box(v, x0, 1, 2, x0 + W, 1 + D, 2 + Hh)
    for sgn in (-1, 1):
        x = cx - 3 if sgn < 0 else cx + 2
        v.box(x, 2, 2 + Hh, x + 1, 3, 2 + Hh + 3, main)
        v.box(x - (1 if sgn < 0 else 0), 1, 2 + Hh + 3, x + (1 if sgn < 0 else 2), 3, 2 + Hh + 5, WHITE)
        v.set(x, 0, 2 + Hh + 4, EYE)
        cxw = x0 - 4 if sgn < 0 else x0 + W + 1
        v.box(cxw, -2, 2, cxw + 3, 2, 6, sec)
        v.box(cxw + (2 if sgn < 0 else 0), 0, 6, cxw + (3 if sgn < 0 else 1), 2, 8, sec)
        for yy in (3, 6, 9):
            if yy < 1 + D:
                v.box(x0 - 1 if sgn < 0 else x0 + W, yy, 0, (x0 if sgn < 0 else x0 + W + 1), yy + 1, 3, sec)
    v.box(cx - 3, 0, 3, cx - 1, 1, 4, BLUSH); v.box(cx + 1, 0, 3, cx + 3, 1, 4, BLUSH)
    if s.get('shell'):
        sc = s['shell']
        for z in range(2 + Hh, 2 + Hh + 8):
            ins = (z - 2 - Hh) // 2
            v.box(cx - 5 + ins, 3 + ins, z, cx + 5 - ins, 1 + D + 3 - ins, z + 1, sc[0] if (z % 3) else sc[1])
        if len(sc) > 2:
            v.box(cx - 1, 5, 2 + Hh + 8, cx + 1, 7, 2 + Hh + 10, sc[2])
    return v

def star(s):
    v = Vox()
    main, sec = s['c'][0], s['c'][1]
    cx, cy = 8, 6
    for x in range(-1, 18):
        for y in range(-3, 16):
            import math
            dx, dy = x - cx + 0.5, y - cy + 0.5
            r = (dx * dx + dy * dy) ** 0.5
            a = math.atan2(dy, dx)
            arm = (math.cos(5 * (a - math.pi / 2)) + 1) / 2
            if r < 3 + 6 * arm:
                v.set(x, y, 0, main); v.set(x, y, 1, main)
                if r < 2 + 3 * arm and (x + y) % 3 == 0:
                    v.set(x, y, 2, sec)
                elif r < 4:
                    v.set(x, y, 2, main)
    face(v, cx, 5, 3, spread=2) if False else None
    v.box(cx - 3, cy - 1, 3, cx - 1, cy + 1, 4, EYE); v.box(cx + 1, cy - 1, 3, cx + 3, cy + 1, 4, EYE)
    v.set(cx - 3, cy, 4, WHITE) if False else None
    v.box(cx - 1, cy - 3, 3, cx + 1, cy - 2, 4, BLUSH)
    return v

def frog(s):
    v = Vox()
    main, sec, bel = s['c'][0], s['c'][1], (s['c'][2] if len(s['c']) > 2 else None)
    W, D, Hh = s.get('w', 12), s.get('d', 10), s.get('h', 7)
    cx = 8
    x0 = cx - W // 2
    pat = pattern_fn(s.get('pat'), main, sec, None, 1, 1 + Hh, 13)
    v.box(x0, 0, 1, x0 + W, D, 1 + Hh, pat)
    soften_box(v, x0, 0, 1, x0 + W, D, 1 + Hh)
    if bel:
        v.box(x0 + 2, -1, 1, x0 + W - 2, 0, 4, bel)
    for sgn in (-1, 1):
        ex = x0 + 1 if sgn < 0 else x0 + W - 5
        v.box(ex, 1, 1 + Hh, ex + 4, 5, 1 + Hh + 3, main)
        v.box(ex + 1, 0, 1 + Hh + 1, ex + 3, 1, 1 + Hh + 3, EYE)
        v.set(ex + (1 if sgn < 0 else 2), 0, 1 + Hh + 2, WHITE)
    v.box(cx - 3, -1, 4, cx + 3, 0, 5, shade(main, 0.6))
    v.box(x0 + 1, -1, 5, x0 + 3, 0, 6, BLUSH); v.box(x0 + W - 3, -1, 5, x0 + W - 1, 0, 6, BLUSH)
    for xx in (x0 - 2, x0 + W):
        v.box(xx, D - 6, 0, xx + 2, D - 1, 3, shade(main, 0.85))
    for xx in (x0 + 1, x0 + W - 3):
        v.box(xx, -1, 0, xx + 2, 2, 1, shade(main, 0.85))
    if s.get('glow'):
        for (x, y, z), c in list(v.d.items()):
            if c is main and (x * 3 + y + z) % 7 == 0:
                v.d[(x, y, z)] = s['glow']
    if s.get('acc'):
        accessory(v, s['acc'], cx, 0, 1 + Hh + 3, s.get('accc'))
    if s.get('can'):  # watering-can hat
        v.box(cx - 3, 3, 1 + Hh + 3, cx + 3, 8, 1 + Hh + 8, H('#7fb0d8'))
        v.box(cx + 3, 4, 1 + Hh + 6, cx + 7, 5, 1 + Hh + 7, H('#7fb0d8'))
        v.box(cx - 1, 4, 1 + Hh + 8, cx + 1, 8, 1 + Hh + 9, H('#5f93c0'))
    return v

def snailish(s):
    import animals as A
    return {'puffbun': A.puffbun, 'bristle': A.bristle, 'pottle': A.pottle}[s['ref']]()

def mole(s):
    s = dict(s)
    s.setdefault('w', 12); s.setdefault('d', 12); s.setdefault('h', 7); s.setdefault('leg', 1)
    v = quad(s)
    for sgn in (-1, 1):
        x = 2 if sgn < 0 else 12
        v.box(x, -2, 0, x + 3, 1, 2, s.get('pawc', H('#ffb0cf')))
    return v

ARCH = dict(quad=quad, bird=bird, fish=fish, marine=marine, reptile=reptile, turtle=turtle, upright=upright,
            biped=biped, bug=bug, blob=blob, crab=crab, star=star, frog=frog, ref=snailish, mole=mole)

def make(spec):
    v = ARCH[spec['arch']](spec)
    if spec.get('aquatic'):
        for x in range(-1, 18):
            for y in range(-4, 18):
                if ((x - 8) ** 2 + (y - 6) ** 2) < 100:
                    v.d.setdefault((x, y, 0), H('#7cc8ef') if (x + 2 * y) % 7 else H('#b5e4f8'))
    if spec.get('scale', 1) != 1:
        k = spec['scale']
        out = Vox()
        for (x, y, z), c in v.d.items():
            for dx in range(k):
                for dy in range(k):
                    for dz in range(k):
                        out.d[(x * k + dx - 8 * (k - 1), y * k + dy, z * k + dz)] = c
        v = out
    return v
