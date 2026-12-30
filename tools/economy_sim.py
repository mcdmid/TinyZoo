"""Tiny Zoo economy simulator.

Plays a simple player minute by minute with the numbers from src/shared/Config.luau
(copied below; keep them in step) and prints when each zone and each land area is reached.

    python tools/economy_sim.py                 # old prices (before 30 Dec) against the current ones
    python tools/economy_sim.py --hours 10
    python tools/economy_sim.py --happiness 0.6 # a zoo that neglects toilets/food/drink

The player: fills every enclosure to 4 animals with gacha spins, builds the next zone's
enclosure on a free plot, and buys the next land area when every plot is used. While
saving up, they also spend small change (under a fifth of what they're saving for) on
gacha luck and on re-spinning full enclosures to swap their weakest animal for a rarer one,
like Cam did in the 16 Dec play-test.

Visitors arrive at the zoo rating per minute (times word of mouth), but no more than the
visitor cap allows (cap / time one visitor takes to walk round). Walking time is calibrated
on Cam's 16 Dec log: cap 15, rating 76, ~16 visitors a minute, ~2,600 coins a minute at 29 min.
"""
import argparse, math, random

# ---- copied from Config.luau ------------------------------------------------------------
STARTING_COINS = 100
TICKET_OFFICE = 50
ENTRY_FEE, ENTRY_PER_ANIMAL = 5, 0.5
WEIGHTS = {"Common": 50, "Uncommon": 30, "Rare": 14, "Epic": 5, "Legendary": 1}
LUCK_SHIFT = {"Common": -5, "Uncommon": 1.5, "Rare": 2, "Epic": 1, "Legendary": 0.5}
LUCK_IN_SPINS = [2, 5, 10, 20, 40]
VIEW_FEE = {"Common": 2, "Uncommon": 3, "Rare": 5, "Epic": 8, "Legendary": 15}
RATING_PER_ENCLOSURE = 2
RATING_PER_ANIMAL = {"Common": 1, "Uncommon": 2, "Rare": 4, "Epic": 7, "Legendary": 12}
RANK = {"Common": 0, "Uncommon": 1, "Rare": 2, "Epic": 3, "Legendary": 4}
ENCLOSURE_FIRST, ENCLOSURE_SECOND, ENCLOSURE_GROWTH = 10, 300, 1.9
ENCLOSURE_LATE_FROM, ENCLOSURE_LATE_GROWTH = 11, 2.4
# 30 Dec: zones from ENCLOSURE_TIMES_FROM on cost FIRST times that curve, rising evenly to LAST.
ENCLOSURE_TIMES_FROM, ENCLOSURE_TIMES_UNTIL = 3, 4
ENCLOSURE_TIMES_FIRST, ENCLOSURE_TIMES_LAST = 2, 3
ENCLOSURE_ROUND_UP_TO = 100  # not zone 1
SPIN_FIRST, SPIN_SECOND, SPIN_GROWTH = 60, 150, 1.6
VIEW_GROWTH = 1.5
RELEASE = {"Common": 15, "Uncommon": 25, "Rare": 50, "Epic": 100, "Legendary": 200}
CAP_BASE, CAP_PER_AREA, CAP_MAX = 15, 6, 60
EXTRA_AREAS_PER_VISITOR = 2
WALK_SPEED, LOOK_SECONDS = 6, 3
PAY_AT_ZERO, PAY_AT_FULL = 0.75, 1.1
SNACK_FEES, DRINK_FEES = 2, 1.5
# Round 3: word of mouth
RATE_AT_ZERO, RATE_AT_FULL, CAP_AT_ZERO = 0.5, 1.15, 0.6
# Land areas in buying order: (name, plots, extra walking studs out and back, price)
AREAS = [
    ("Starter", 4, 0, 0),
    ("North Meadow", 4, 150, 10_000),
    ("West Field", 4, 240, 200_000),
    ("East Field", 4, 240, 1_000_000),
    ("Orchard", 4, 240, 12_400_000),
    ("Sunny Slope", 4, 240, 60_000_000),
    ("Far West Woods", 4, 170, 80_000_000),
    ("Far East Woods", 4, 170, 100_000_000),
    ("Bluebell Wood", 4, 170, 130_000_000),
    ("Hilltop", 4, 170, 160_000_000),
]
STARTER_STUDS = 200      # car park -> ticket office -> round the starter plots -> out
WALK_FACTOR = 1.3        # queueing, turning and slowing (16 Dec log: ~16 visitors/min at cap 15)
STALL_SECONDS = 6        # round 3: walking over to a stall and buying
ZONES = 20
# -----------------------------------------------------------------------------------------


def nice(n):
    if n < 20:
        return round(n)
    mag = 10 ** (len(str(int(n))) - 2)
    return round(n / mag) * mag


def zone_curve(first, second, growth, z):
    return first if z == 1 else second * growth ** (z - 2)


def zone_price(first, second, growth, z):
    return nice(zone_curve(first, second, growth, z))


def enclosure_times(z):
    if z < ENCLOSURE_TIMES_FROM:
        return 1
    t = min(1, (z - ENCLOSURE_TIMES_FROM) / (ENCLOSURE_TIMES_UNTIL - ENCLOSURE_TIMES_FROM))
    return ENCLOSURE_TIMES_FIRST + (ENCLOSURE_TIMES_LAST - ENCLOSURE_TIMES_FIRST) * t


def enclosure_cost(z, old=False):
    if z > ENCLOSURE_LATE_FROM:
        price = (ENCLOSURE_SECOND * ENCLOSURE_GROWTH ** (ENCLOSURE_LATE_FROM - 2)
                 * ENCLOSURE_LATE_GROWTH ** (z - ENCLOSURE_LATE_FROM))
    else:
        price = zone_curve(ENCLOSURE_FIRST, ENCLOSURE_SECOND, ENCLOSURE_GROWTH, z)
    if old or z == 1:
        return nice(price)
    return math.ceil(round(nice(price) * enclosure_times(z)) / ENCLOSURE_ROUND_UP_TO) * ENCLOSURE_ROUND_UP_TO


def land_cost(i, old=False):
    return AREAS[i][3] // 2 if old else AREAS[i][3]  # every area doubled on 30 Dec


def spin_cost(z):
    return zone_price(SPIN_FIRST, SPIN_SECOND, SPIN_GROWTH, z)


def luck_cost(z, level):
    return nice(LUCK_IN_SPINS[level] * spin_cost(z)) if level < len(LUCK_IN_SPINS) else None


def view_fee(r, z):
    return max(1, int(VIEW_FEE[r] * VIEW_GROWTH ** (z - 1) + 0.5))


def roll(rng, level):
    w = {r: WEIGHTS[r] + LUCK_SHIFT[r] * level for r in WEIGHTS}
    x = rng.uniform(0, sum(w.values()))
    for r, v in w.items():
        x -= v
        if x <= 0:
            return r
    return "Common"


def fmt(minutes):
    h, m = divmod(int(minutes), 60)
    return f"{h:2d}h {m:02d}m"


def run(hours, seed, round3, happiness, old=False):
    rng = random.Random(seed)
    coins = STARTING_COINS
    ticket = False
    pens = []           # [zone, [rarities]]
    luck = {}
    areas = 1
    log = []
    marks = {}
    next_zone = 1
    t = 0.0
    step = 0.25         # minutes
    due = 0.0
    samples = {}
    pay_mult = PAY_AT_ZERO + (PAY_AT_FULL - PAY_AT_ZERO) * happiness

    def mark(name):
        if name not in marks:
            marks[name] = t
            log.append((t, name))

    while t < hours * 60:
        # Spend.
        for _ in range(50):
            plots = sum(a[1] for a in AREAS[:areas])
            open_pen = next((p for p in pens if len(p[1]) < 4), None)
            if open_pen:
                c = spin_cost(open_pen[0])
                if coins < c:
                    break
                coins -= c
                open_pen[1].append(roll(rng, luck.get(open_pen[0], 0)))
                if len(open_pen[1]) == 4:
                    mark(f"Zone {open_pen[0]:2d} enclosure full")
                continue
            target = None
            if len(pens) < plots:
                # Extra plots after zone 20: players pick a cheaper zone they like.
                zone = 15 if next_zone > ZONES else next_zone
                target = enclosure_cost(zone, old)
                if coins >= target:
                    coins -= target
                    pens.append([zone, []])
                    mark(f"Zone {zone:2d} enclosure built ({target:,})")
                    next_zone += 1
                    continue
            elif areas < len(AREAS):
                name, target = AREAS[areas][0], land_cost(areas, old)
                if coins >= target:
                    coins -= target
                    areas += 1
                    mark(f"Bought land: {name} ({target:,})")
                    continue
            # Small change: luck, then re-spins that might upgrade the weakest animal.
            if target is None:
                break
            budget = target / 5
            best = None
            for p in pens:
                lc = luck_cost(p[0], luck.get(p[0], 0))
                if lc and lc <= budget and coins >= lc and (best is None or lc < best[0]):
                    best = (lc, "luck", p)
                sc = spin_cost(p[0])
                weakest = min(RANK[r] for r in p[1])
                if weakest < 2 and sc <= budget and coins >= sc and (best is None or sc < best[0]):
                    best = (sc, "spin", p)
            if not best:
                break
            c, kind, p = best
            coins -= c
            if kind == "luck":
                luck[p[0]] = luck.get(p[0], 0) + 1
            else:
                r = roll(rng, luck.get(p[0], 0))
                weakest = min(p[1], key=lambda x: RANK[x])
                if RANK[r] > RANK[weakest]:
                    p[1].remove(weakest)
                    p[1].append(r)
                    coins += RELEASE[weakest]
                else:
                    coins += RELEASE[r]
        if not ticket and pens and pens[0][1]:
            coins = max(0, coins - TICKET_OFFICE)
            ticket = True
        if not ticket:
            t += step
            continue
        # Earn.
        rating = sum(RATING_PER_ENCLOSURE + sum(RATING_PER_ANIMAL[r] for r in p[1]) for p in pens)
        extra = areas - 1
        share = min(1, EXTRA_AREAS_PER_VISITOR / extra) if extra else 0
        studs = STARTER_STUDS + share * sum(a[2] for a in AREAS[1:areas])
        starter_pens = pens[:AREAS[0][1]]
        other_pens = pens[AREAS[0][1]:]
        viewing = sum(1 for p in starter_pens if p[1]) + share * sum(1 for p in other_pens if p[1])
        food = drink = 0
        if round3:
            # Assume the player keeps up stalls in line with happiness.
            food = drink = happiness
        stall_time = (food + drink) * STALL_SECONDS if round3 else 0
        tour_min = (studs / WALK_SPEED * WALK_FACTOR + viewing * LOOK_SECONDS + 1.2 + stall_time) / 60
        cap = min(CAP_MAX, CAP_BASE + CAP_PER_AREA * (areas - 1))
        rate = rating
        if round3:
            rate *= RATE_AT_ZERO + (RATE_AT_FULL - RATE_AT_ZERO) * happiness
            cap = max(4, round(cap * (CAP_AT_ZERO + (1 - CAP_AT_ZERO) * happiness)))
        per_min = min(rate, cap / tour_min)
        animals = sum(len(p[1]) for p in pens)
        top = max(p[0] for p in pens)
        snack_price = nice(SNACK_FEES * view_fee("Common", top))
        drink_price = nice(DRINK_FEES * view_fee("Common", top))
        fees = (sum(view_fee(r, p[0]) for p in starter_pens for r in p[1])
                + share * sum(view_fee(r, p[0]) for p in other_pens for r in p[1]))
        pay = (ENTRY_FEE + int(ENTRY_PER_ANIMAL * animals) + fees) * pay_mult
        if round3:
            pay += food * snack_price + drink * drink_price
        else:
            pay += happiness * snack_price  # old: snack on the way out
        due += per_min * step
        while due >= 1:
            due -= 1
            coins += pay
        for m in (10, 20, 30, 60, 120):
            if m not in samples and t >= m:
                samples[m] = (rating, per_min, pay * per_min, cap)
        t += step
    return log, marks, samples


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--hours", type=float, default=6)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--happiness", type=float, default=0.95)
    a = ap.parse_args()
    print("Prices: zone, old, new")
    for z in range(1, ZONES + 1):
        print(f"  {z:2d}  {enclosure_cost(z, True):>13,}  {enclosure_cost(z):>13,}")
    print()
    runs = [("Old prices", True, a.happiness, True), ("Current prices", True, a.happiness, False)]
    for title, r3, h, old in runs:
        log, marks, samples = run(a.hours, a.seed, r3, h, old)
        print(f"== {title} ==")
        for m, (rating, vpm, income, cap) in sorted(samples.items()):
            print(f"  at {m:3d} min: rating {rating:3d}, cap {cap:2d}, {vpm:4.1f} visitors/min, ~{income:,.0f} coins/min")
        for t, what in log:
            if "built" in what or "land" in what:
                print(f"  {fmt(t)}  {what}")
        print()
