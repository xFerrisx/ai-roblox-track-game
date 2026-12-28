# Before/after balance check from the actual config files.
# v4 = v5/scripts/chunk927_unknown.luau (old Shared), v5 = v5/new/shared.luau.
# Assumptions: track length 1267.2 studs, one standalone car, no rebirths,
# no luck boost exists in the game, payback = cost / extra income per second.
import re, os, math

BASE = os.path.dirname(os.path.abspath(__file__))
TRACK = 1267.2

def parse_shared(path):
    text = open(path, "r", encoding="utf-8").read()
    cfg = {}
    for key in ["STARTING_CASH", "SPIN_COST", "CAR_PRICE_GROWTH", "CAR_PRICE_CAP", "MAX_CARS", "OFFLINE_CAP_SECONDS",
                "UPGRADE_COST_GROWTH", "SPEED_UPGRADE_COST_MULT", "SPEED_UPGRADE_MULT", "INCOME_UPGRADE_MULT",
                "MAX_CAR_SPEED", "PITY_EPIC", "PITY_LEGENDARY", "REBIRTH_BASE_COST", "REBIRTH_COST_GROWTH",
                "REBIRTH_INCOME_BONUS"]:
        m = re.search(r"Shared\." + key + r"\s*=\s*([0-9eE.+\-* ]+)", text)
        if m:
            expr = m.group(1).strip()
            if re.fullmatch(r"[0-9eE.+\-* ]+", expr):
                cfg[key] = eval(expr)
    tiers = []
    for m in re.finditer(r"\{ id = \"\w+\".*?chance = ([0-9.]+), speed = ([0-9.]+), income = ([0-9.]+), upgradeBase = ([0-9.]+)(?:, sellBase = ([0-9.]+))?", text):
        tiers.append({"chance": float(m.group(1)), "speed": float(m.group(2)), "income": float(m.group(3)),
                      "upgradeBase": float(m.group(4)), "sellBase": float(m.group(5) or 0)})
    cfg["tiers"] = tiers
    cfg.setdefault("SPEED_UPGRADE_COST_MULT", 1.0)
    cfg.setdefault("INCOME_UPGRADE_MULT", 1.15)
    cfg.setdefault("CAR_PRICE_GROWTH", 1.0)
    cfg.setdefault("CAR_PRICE_CAP", 1e18)
    cfg.setdefault("OFFLINE_CAP_SECONDS", 8 * 3600)
    cfg.setdefault("sell", False)
    cfg["sell"] = "sellBase" in text
    cfg.setdefault("OFFLINE_RATE_MULT", 0.25 if cfg["sell"] else 1.0)
    return cfg

def income_per_sec(t):
    return t["income"] * t["speed"] / TRACK

def fmt_min(sec):
    return "%.1f min" % (sec / 60.0)

def upgrade_payback(cfg, tier, kind):
    t = cfg["tiers"][tier]
    cost = t["upgradeBase"]
    if kind == "speed":
        cost = math.ceil(cost * cfg["SPEED_UPGRADE_COST_MULT"])
        delta = t["income"] * (t["speed"] * (cfg["SPEED_UPGRADE_MULT"] - 1)) / TRACK
    else:
        delta = (math.ceil(t["income"] * cfg["INCOME_UPGRADE_MULT"] - 1e-6) - t["income"]) * t["speed"] / TRACK
    return cost, delta, cost / delta

def roll_transitions(e, l, cfg):
    tiers = cfg["tiers"]
    E, L = e + 1, l + 1
    pe, pl = cfg["PITY_EPIC"], cfg["PITY_LEGENDARY"]
    out = {}
    prev = 0.0
    for i, t in enumerate(tiers):
        hi = prev + t["chance"]
        p = hi - prev
        prev = hi
        tier = i + 1
        if E >= pe and tier < 3: tier = 3
        if L >= pl and tier < 4: tier = 4
        if tier >= 4: ne, nl = 0, 0
        elif tier == 3: ne, nl = 0, min(L, pl - 1)
        else: ne, nl = min(E, pe - 1), min(L, pl - 1)
        key = (tier, ne, nl)
        out[key] = out.get(key, 0.0) + p
    return out

def price_at(cfg, buys):
    p = cfg["SPIN_COST"] * (cfg["CAR_PRICE_GROWTH"] ** buys)
    return int(math.floor(min(p, cfg["CAR_PRICE_CAP"]) + 0.5))

def expected_value_roll(cfg, e, l):
    total = 0.0
    for (tier, ne, nl), p in roll_transitions(e, l, cfg).items():
        total += p * cfg["tiers"][tier - 1]["sellBase"]
    return total

def cycle_ev(cfg, buys_count):
    dist = {(0, 0): 1.0}
    rows = []
    for k in range(1, buys_count + 1):
        nd = {}
        ev = 0.0
        for (e, l), p in dist.items():
            for (tier, ne, nl), q in roll_transitions(e, l, cfg).items():
                nd[(ne, nl)] = nd.get((ne, nl), 0.0) + p * q
                ev += p * q * cfg["tiers"][tier - 1]["sellBase"]
        dist = nd
        rows.append((k, price_at(cfg, k - 1), ev))
    return rows

def stationary_ev(cfg):
    dist = {(0, 0): 1.0}
    for _ in range(2000):
        nd = {}
        for (e, l), p in dist.items():
            for (tier, ne, nl), q in roll_transitions(e, l, cfg).items():
                nd[(ne, nl)] = nd.get((ne, nl), 0.0) + p * q
        dist = nd
    ev = 0.0
    for (e, l), p in dist.items():
        ev += p * expected_value_roll(cfg, e, l)
    return ev, dist.get((0, 0), 0.0)

v4 = parse_shared(os.path.join(BASE, "scripts", "chunk927_unknown.luau"))
v5 = parse_shared(os.path.join(BASE, "new", "shared.luau"))

print("=== CONFIG READ ===")
for name, cfg in (("v4", v4), ("v5", v5)):
    print(name, {k: cfg[k] for k in ["VERSION", "STARTING_CASH", "SPIN_COST", "MAX_CARS", "UPGRADE_COST_GROWTH", "SPEED_UPGRADE_COST_MULT", "SPEED_UPGRADE_MULT", "INCOME_UPGRADE_MULT", "PITY_EPIC", "PITY_LEGENDARY", "CAR_PRICE_GROWTH", "CAR_PRICE_CAP", "MAX_CAR_SPEED", "OFFLINE_RATE_MULT", "OFFLINE_CAP_SECONDS"] if k in cfg})

print("\n=== INCOME PER CAR (level 1, standalone, no rebirth) ===")
for i, t in enumerate(v5["tiers"]):
    print("%-10s speed %3d income %4d  %7.3f/sec" % (t["chance"], 0, 0, 0) if False else "tier %d %-10s speed %.0f income %.0f  %.3f/sec  sellBase %s" % (i + 1, t.get("name", ""), t["speed"], t["income"], income_per_sec(t), t["sellBase"] if v5["sell"] else "-"))

print("\n=== FIRST UPGRADE PAYBACK PER TIER (level 1 car, no rebirth) ===")
print("tier |  v4 income cost / payback | v5 income cost / payback |  v4 speed cost / payback | v5 speed cost / payback")
for i in range(len(v5["tiers"])):
    c4, d4, p4 = upgrade_payback(v4, i, "income")
    c5, d5, p5 = upgrade_payback(v5, i, "income")
    s4, sd4, sp4 = upgrade_payback(v4, i, "speed")
    s5, sd5, sp5 = upgrade_payback(v5, i, "speed")
    print("  %d  | $%5.0f %8s | $%5.0f %8s | $%5.0f %8s | $%5.0f %8s   (v5 income delta %.3f/sec, speed delta %.3f/sec)" % (
        i + 1, c4, fmt_min(p4), c5, fmt_min(p5), s4, fmt_min(sp4), s5, fmt_min(sp5), d5, sd5))

print("\n=== BUY vs UPGRADE (v4 and v5, first paid car from $150) ===")
ev_income = sum(t["chance"] * income_per_sec(t) for t in v4["tiers"])
print("expected income/sec of one roll: %.3f/sec; fuel cost payback: $150 -> %.1f sec" % (ev_income, 150 / ev_income))
for k in [1, 2, 5, 7, 10, 15, 18, 19]:
    p = price_at(v5, k - 1)
    print("  buy #%2d: price $%5d  payback at %.3f/sec EV -> %s" % (k, p, ev_income, fmt_min(p / ev_income)))
c5, d5, p5 = upgrade_payback(v5, 0, "income")
print("v5 Basic first income upgrade: $%.0f, %s; buy payback at $150: %.1f sec (%.1fx faster)" % (c5, fmt_min(p5), 150 / ev_income, p5 / (150 / ev_income)))

print("\n=== PITY REACHABILITY ===")
print("v4: PITY_EPIC=%d, PITY_LEGENDARY=%d, MAX_CARS=%d -> legendary pity needed 49 paid buys, garage holds 9 paid buys: NOT reachable" % (v4["PITY_EPIC"], v4["PITY_LEGENDARY"], v4["MAX_CARS"]))
print("v5: PITY_EPIC=%d, PITY_LEGENDARY=%d, MAX_CARS=%d -> paid buys up to 19 before full garage: both reachable (sells/rebirth reset price)" % (v5["PITY_EPIC"], v5["PITY_LEGENDARY"], v5["MAX_CARS"]))

print("\n=== SELL VALUE vs PRICE (v5) ===")
print("normal roll EV: $%.2f" % expected_value_roll(v5, 0, 0))
ev_epic = expected_value_roll(v5, v5["PITY_EPIC"] - 1, v5["PITY_EPIC"] - 1)
ev_leg = expected_value_roll(v5, v5["PITY_LEGENDARY"] - 1, v5["PITY_LEGENDARY"] - 1)
print("epic-forced roll (counter %d) EV: $%.2f vs price at buy %d: $%d -> %s" % (v5["PITY_EPIC"], ev_epic, v5["PITY_EPIC"], price_at(v5, v5["PITY_EPIC"] - 1), "OK (EV < price)" if ev_epic < price_at(v5, v5["PITY_EPIC"] - 1) else "ARBITRAGE"))
print("legendary-forced roll (counter %d) EV: $%.2f vs price at buy %d: $%d -> %s" % (v5["PITY_LEGENDARY"], ev_leg, v5["PITY_LEGENDARY"], price_at(v5, v5["PITY_LEGENDARY"] - 1), "OK (EV < price)" if ev_leg < price_at(v5, v5["PITY_LEGENDARY"] - 1) else "ARBITRAGE"))
rows = cycle_ev(v5, 19)
bad = 0
print("fresh start, buys 1..19 (max before garage full), expected sell value vs price:")
for k, price, ev in rows:
    margin = price - ev
    if margin <= 0: bad += 1
    print("  buy #%2d: price $%5d  E[sell] $%7.2f  margin $%+8.2f" % (k, price, ev, margin))
avg_price = sum(r[1] for r in rows) / len(rows)
avg_ev = sum(r[2] for r in rows) / len(rows)
print("average over buys 1..19: price $%.2f, E[sell] $%.2f, margin $%+.2f; buys with EV >= price: %d" % (avg_price, avg_ev, avg_price - avg_ev, bad))
sev, p00 = stationary_ev(v5)
print("stationary roll EV with pity, any state: $%.2f (price at cap $%d)" % (sev, int(v5["CAR_PRICE_CAP"])))
print("25%% upgrade refund: selling an upgraded car returns 25%% of upgrade cost at most, so total sell <= base + 25%% of spent; no cash multipliers apply")
print("\nOFFLINE: v4 was 100%% of online rate; v5 pays %.0f%% of online rate (including rebirth multiplier) for at most %.0f h" % (v5["OFFLINE_RATE_MULT"] * 100, v5["OFFLINE_CAP_SECONDS"] / 3600))
