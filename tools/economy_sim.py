"""Tiny Zoo economy simulator.

Plays a simple, greedy player minute by minute with the numbers from src/shared/Config.luau
(copied below; keep them in step) and prints when each zone and each land area is reached.

    python tools/economy_sim.py            # the default player
    python tools/economy_sim.py --hours 80 # simulate longer

The player: fills every enclosure to 4 animals with gacha spins, then builds the next
zone's enclosure on a free plot, and buys the next land area when every plot is used.
Visitors arrive at the zoo rating per minute, but no more than the visitor cap allows
(cap / time one visitor takes to walk round). Walking time is calibrated on the first
play-test log (15 Dec 2026: ~80 s per visitor round the starter area).
"""
import argparse, random

# ---- copied from Config.luau ------------------------------------------------------------
STARTING_COINS = 100
TICKET_OFFICE = 50
ENTRY_FEE = 5
WEIGHTS = {"Common": 50, "Uncommon": 30, "Rare": 14, "Epic": 5, "Legendary": 1}
VIEW_FEE = {"Common": 2, "Uncommon": 3, "Rare": 5, "Epic": 8, "Legendary": 15}
RATING_PER_ENCLOSURE = 2
RATING_PER_ANIMAL = {"Common": 1, "Uncommon": 2, "Rare": 4, "Epic": 7, "Legendary": 12}
# Zone prices: zone 1 (Garden) costs First, zone 2 costs Second, then x Growth per zone.
ENCLOSURE_FIRST, ENCLOSURE_SECOND, ENCLOSURE_GROWTH = 10, 2500, 1.75
SPIN_FIRST, SPIN_SECOND, SPIN_GROWTH = 60, 400, 1.6
EXTRA_AREAS_PER_VISITOR = 2  # each visitor walks the starter area plus up to this many others
VIEW_GROWTH = 1.4
CAP_BASE, CAP_PER_ENCLOSURE, CAP_PER_AREA, CAP_MAX = 8, 3, 4, 60
WALK_SPEED = 6
LOOK_SECONDS = 3
# Land areas in buying order: (name, plots, extra walking studs out and back, price)
AREAS = [
    ("Starter", 4, 0, 0),
    ("North Meadow", 4, 150, 60_000),
    ("West Field", 4, 240, 600_000),
    ("East Field", 4, 240, 6_000_000),
    ("Far West", 4, 170, 25_000_000),
    ("Far East", 4, 170, 250_000_000),
]
STARTER_STUDS = 220      # car park -> ticket office -> round the starter plots -> out
WALK_FACTOR = 1.7        # queueing, turning and slowing (from the first log)
ZONES = 20
# -----------------------------------------------------------------------------------------

def nice(n):
    if n < 20:
        return round(n)
    mag = 10 ** (len(str(int(n))) - 2)
    return round(n / mag) * mag

def zone_price(first, second, growth, z):
    return first if z == 1 else nice(second * growth ** (z - 2))

def enclosure_cost(z):
    return zone_price(ENCLOSURE_FIRST, ENCLOSURE_SECOND, ENCLOSURE_GROWTH, z)

def spin_cost(z):
    return zone_price(SPIN_FIRST, SPIN_SECOND, SPIN_GROWTH, z)

def view_fee(r, z):
    return max(1, round(VIEW_FEE[r] * VIEW_GROWTH ** (z - 1)))

def roll(rng):
    x = rng.uniform(0, 100)
    for r, w in WEIGHTS.items():
        x -= w
        if x <= 0:
            return r
    return "Common"

def fmt(minutes):
    h, m = divmod(int(minutes), 60)
    return f"{h:3d}h {m:02d}m"

def run(hours, seed):
    rng = random.Random(seed)
    # The tutorial: enclosure, first spin, then the ticket office (the keeper pays any shortfall).
    coins = STARTING_COINS
    ticket = False
    pens = []           # [zone, [rarities]]
    areas = 1
    log = []
    next_zone = 1
    t = 0.0
    step = 0.25         # minutes
    due = 0.0
    while t < hours * 60:
        # Spend greedily.
        while True:
            plots = sum(a[1] for a in AREAS[:areas])
            open_pen = next((p for p in pens if len(p[1]) < 4), None)
            if open_pen:
                c = spin_cost(open_pen[0])
                if coins < c:
                    break
                coins -= c
                open_pen[1].append(roll(rng))
                if len(open_pen[1]) == 4:
                    log.append((t, f"Zone {open_pen[0]:2d} enclosure full"))
                continue
            if len(pens) < plots and next_zone <= ZONES:
                c = enclosure_cost(next_zone)
                if coins < c:
                    break
                coins -= c
                pens.append([next_zone, []])
                log.append((t, f"Zone {next_zone:2d} enclosure built ({c:,} coins)"))
                next_zone += 1
                continue
            if len(pens) >= plots and areas < len(AREAS) and next_zone <= ZONES:
                name, _, _, c = AREAS[areas]
                if coins < c:
                    break
                coins -= c
                areas += 1
                log.append((t, f"Bought land: {name} ({c:,} coins)"))
                continue
            break
        if not ticket and pens and pens[0][1]:
            coins = max(0, coins - TICKET_OFFICE)
            ticket = True
            log.append((t, "Ticket office open"))
        if not ticket:
            t += step
            continue
        # Earn.
        rating = sum(RATING_PER_ENCLOSURE + sum(RATING_PER_ANIMAL[r] for r in p[1]) for p in pens)
        # Each visitor sees the starter area and up to EXTRA_AREAS_PER_VISITOR others.
        extra = areas - 1
        share = min(1, EXTRA_AREAS_PER_VISITOR / extra) if extra else 0
        studs = STARTER_STUDS + share * sum(a[2] for a in AREAS[1:areas])
        starter_pens = pens[:AREAS[0][1]]
        other_pens = pens[AREAS[0][1]:]
        viewing = sum(1 for p in starter_pens if p[1]) + share * sum(1 for p in other_pens if p[1])
        tour_min = (studs / WALK_SPEED * WALK_FACTOR + viewing * LOOK_SECONDS + 1.2) / 60
        cap = min(CAP_MAX, CAP_BASE + CAP_PER_ENCLOSURE * len(pens) + CAP_PER_AREA * (areas - 1))
        per_min = min(rating, cap / tour_min)
        pay = (ENTRY_FEE + sum(view_fee(r, p[0]) for p in starter_pens for r in p[1])
               + share * sum(view_fee(r, p[0]) for p in other_pens for r in p[1]))
        due += per_min * step
        while due >= 1:
            due -= 1
            coins += pay
        t += step
    return log, coins, rating, per_min, pay * per_min

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--hours", type=float, default=60)
    ap.add_argument("--seed", type=int, default=1)
    a = ap.parse_args()
    log, coins, rating, vpm, income = run(a.hours, a.seed)
    for t, what in log:
        print(f"{fmt(t)}  {what}")
    print(f"\nAfter {a.hours:g} h: rating {rating}, {vpm:.1f} visitors/min, about {income:,.0f} coins/min")
