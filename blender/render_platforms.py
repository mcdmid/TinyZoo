"""Preview sheet of the 20 themed climb platforms (kit/platforms.py). Each is fitted so its zone's
tallest animal clears any roof, and that animal is shown standing under the roof to prove it.

    python blender/render_platforms.py OUT_DIR
"""
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'kit'))
sys.path.insert(0, HERE)
import roblox_export as RX  # noqa: E402
import review  # noqa: E402
import kit  # noqa: E402
import zoo200  # noqa: E402
import platforms as PL  # noqa: E402

out = sys.argv[1]
items = []
for zi, (key, name, _) in enumerate(PL.PLATFORMS):
    v, stand, h = PL.fitted(key, zi)
    best = None
    for (nm, _, spec) in zoo200.ZONES[zi][1]:
        sp = dict(spec)
        sp['aquatic'] = False
        a = kit.make(sp)
        zs = [k[2] for k in a.d]
        if best is None or max(zs) - min(zs) > best[0]:
            best = (max(zs) - min(zs), nm, a)
    _, nm, a = best
    # stand it under the roof if there is one, else in the middle of the deck, never inside a post or tree
    roofxy = [(x, y) for (x, y, z) in v.d if 0 <= x < PL.W and 0 <= y < PL.W and z >= stand + h - 1]
    xs = [k[0] for k in a.d]
    ys = [k[1] for k in a.d]
    zmin = min(k[2] for k in a.d)
    wx, wy = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
    cx = sum(p[0] for p in roofxy) / len(roofxy) if roofxy else 16
    cy = sum(p[1] for p in roofxy) / len(roofxy) if roofxy else 14
    best_pos = None
    for px in range(-2, max(PL.W - wx + 1, -1)):
        for py in range(-2, max(PL.W - wy + 1, -1)):
            ax, ay = px - min(xs), py - min(ys)
            hits = sum((x + ax, y + ay, z - zmin + stand) in v.d for (x, y, z) in a.d)
            score = hits * 100 + abs(px + wx / 2 - cx) + abs(py + wy / 2 - cy)
            if best_pos is None or score < best_pos[0]:
                best_pos = (score, ax, ay)
    _, ax, ay = best_pos
    for (x, y, z), c in a.d.items():
        v.d[(x + ax, y + ay, z - zmin + stand)] = c
    items.append((name, RX.Piece('Plat_%s' % key, v)))
tiles = review.render_tiles(items, os.path.join(out, '_tiles'), samples=int(os.environ.get('SMP', 14)))
review.compose(tiles, [l for l, _ in items], 'Themed climb platforms: one per enclosure', os.path.join(out, 'platforms.png'), cols=5,
               subtitle="Each zone's tallest animal stands under the roof: roofed decks sit lower so every animal fits, all under 3 blocks")
