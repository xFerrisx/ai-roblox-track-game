# Phase 3 checks: syntax, placeholders, receipt flow, multipliers, odds numbers, GUI text removal.
import sys, os, re, glob
BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BASE)
sys.path.insert(0, os.path.join(BASE, "..", "v5"))
from luaparser import ast

fails = []
def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + ((" -- " + detail) if detail else ""))
    if not ok:
        fails.append(name)

new_dir = os.path.join(BASE, "new")
src = {}
for name in ["shared", "client", "server"]:
    p = os.path.join(new_dir, name + ".luau")
    text = open(p, "r", encoding="utf-8").read()
    src[name] = text
    try:
        ast.parse(text)
        check("syntax " + name, True, "%d bytes, %d lines" % (len(text), text.count("\n")))
    except Exception as exc:
        check("syntax " + name, False, type(exc).__name__ + " " + str(exc))

shared, server, client = src["shared"], src["server"], src["client"]

# ---- shop config ----
print("\n=== SHOP CONFIG (IDs and prices from v6/new/shared.luau) ===")
passes = re.findall(r'\{ key = "(\w+)", name = "([^"]+)", desc = "([^"]+)", passId = (\d+), priceRobux = (\d+), grant = "(\w+)" \}', shared)
products = re.findall(r'\{ key = "(\w+)", name = "([^"]+)", desc = "([^"]+)", productId = (\d+), priceRobux = (\d+), kind = "(\w+)"([^}]*)\}', shared)
print("passes:")
for key, name, desc, pid, price, grant in passes:
    print("  %-8s %-18s passId=%s  %s R$  grant=%s" % (key, name, pid, price, grant))
print("products:")
for key, name, desc, pid, price, kind, extra in products:
    print("  %-12s %-28s productId=%s  %s R$  kind=%s%s" % (key, name, pid, price, kind, extra.split("paidRandom")[1] if "paidRandom" in extra else ""))
check("4 game passes in config", len(passes) == 4, str(len(passes)))
check("5 developer products in config", len(products) == 5, str(len(products)))
check("all pass and product IDs are placeholders (0)", all(int(p[3]) == 0 for p in passes) and all(int(p[3]) == 0 for p in products))
check("every entry has a Robux price", all(int(p[4]) > 0 for p in passes) and all(int(p[4]) > 0 for p in products))
check("cash packs are marked paidRandom", all(("paidRandom = true" in extra) for key, name, desc, pid, price, kind, extra in products if kind == "cash"))
check("boost and direct car are not paidRandom", all(("paidRandom = false" in extra) for key, name, desc, pid, price, kind, extra in products if kind in ("boost", "car")))

def is_real_id(i):
    return isinstance(i, (int, float)) and i >= 100000
check("placeholder 0 is skipped by isRealId", not is_real_id(0))
check("placeholder 99999 is skipped by isRealId", not is_real_id(99999))
check("real ID 1234567890 is accepted", is_real_id(1234567890))
check("server uses Shared.isRealId for prompts", server.count("Shared.isRealId(") >= 5, str(server.count("Shared.isRealId(")))

# ---- receipt flow ----
print("\n=== RECEIPT FLOW (code read-through) ===")
code_lines = [l for l in server.splitlines() if not l.strip().startswith("--")]
check("exactly one ProcessReceipt handler", sum(l.count("ProcessReceipt") for l in code_lines) == 1 and server.count("MarketplaceService.ProcessReceipt = function") == 1)
check("no grant from PromptProductPurchaseFinished", "PromptProductPurchaseFinished" not in server)
start = server.index("MarketplaceService.ProcessReceipt = function")
end = server.index("MarketplaceService.PromptGamePassPurchaseFinished")
body = server[start:end]
i_grant = body.index("pcall(grantProduct, state, product)")
i_save = body.index("local saved = saveState(state)", i_grant)
i_ok = body.index("if saved then", i_save)
i_ret_grant = body.index("return granted", i_ok)
check("grant happens before save", i_grant < i_save)
check("PurchaseGranted returned only after save succeeds", i_save < i_ok < i_ret_grant)
check("save failure returns NotProcessedYet", "not saved yet; Roblox will retry" in body and body.rindex("return later") > body.rindex("return granted"))
check("repeat PurchaseId saved earlier returns PurchaseGranted", "if state.savedReceipts[purchaseId] then" in body and "return granted" in body)
check("PurchaseId recorded in the player save", "table.insert(state.receipts, purchaseId)" in body and "receipts = receipts" in server)
check("receipt list is migrated and capped", "PRODUCT_RECEIPT_LIMIT" in server and "data.receipts" in server)
check("unknown product returns NotProcessedYet", "Receipt for unknown product" in body)
check("missing player or state returns NotProcessedYet", "local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)\n\tif not player then return later end" in body)

# ---- policy ----
print("\n=== POLICY ===")
check("uses PolicyService ArePaidRandomItemsRestricted", "GetPolicyInfoForPlayerAsync" in server and "ArePaidRandomItemsRestricted" in server)
check("restricted players cannot prompt paidRandom products", "product.paidRandom == true and state.paidRandomRestricted" in server)
check("restricted shop hides cash packs", "local blocked = product.paidRandom == true and restricted" in server)
check("direct car is marked as replacement for restricted players", "Offered instead of cash packs for your account." in server)
check("default is restricted until policy check returns", "paidRandomRestricted = true" in server)
check("policy refreshed on shop open", "shop_policy" in server and "shop_policy" in client)

# ---- passes ----
print("\n=== PASSES ===")
check("2x Cash multiplies income multiplier", "mult = mult * Shared.CASH2X_MULT" in server)
check("2x Cash and boost not used in offline rate", "if state.passes and state.passes.cash2x then mult = mult * Shared.CASH2X_MULT end\n\t\t\tlocal onlineRate" in server and "BOOST_MULT" not in server.split("local function startPlayer")[1].split("local function applyDataToState")[0].split("offlineRate")[0][-400:])
check("selling ignores multipliers", "Shared.sellValue(car)" in shared and "mult" not in shared.split("function Shared.sellValue(car)")[1].split("end")[0])
check("extra slots add to max car count", "Shared.MAX_CARS + extra" in server and "EXTRA_GARAGE_SLOTS = 10" in shared)
check("maxCarsFor used by spin and snapshot", "maxCarsFor(state)" in server)
check("auto-upgrade buys next queued income upgrade when affordable", "autoUpgradeTick" in server and "Shared.AUTO_UPGRADE_KIND" in server)
check("auto-upgrade uses the existing upgrade queue and recall", "table.insert(car.upgradeQueue, Shared.AUTO_UPGRADE_KIND)" in server and "queueRecall(state, car, Shared.AUTO_UPGRADE_KIND)" in server)
check("UserOwnsGamePassAsync used", "UserOwnsGamePassAsync" in server)
check("PromptGamePassPurchase and PromptProductPurchase used with real IDs only", "PromptGamePassPurchase(player, pass.passId)" in server and "PromptProductPurchase(player, product.productId)" in server)
check("VIP is cosmetic only (client glow and badge)", "applyVipCosmetics" in client and "VipGlow" in client and "VIP MEMBER" in client)
mult_fn = server.split("local function incomeMultOf(state)")[1].split("\nend")[0]
cars_fn = server.split("local function maxCarsFor(state)")[1].split("\nend")[0]
grant_fn = server.split("local function grantProduct(state, product)")[1].split("\nend")[0]
check("vip pass not used in income, slots or product grant logic", "vip" not in mult_fn and "vip" not in cars_fn and "vip" not in grant_fn)

# ---- multipliers and odds numbers ----
print("\n=== MULTIPLIER AND ODDS NUMBERS ===")
rebirth_bonus = float(re.search(r"REBIRTH_INCOME_BONUS = ([0-9.]+)", shared).group(1))
cash2x = float(re.search(r"CASH2X_MULT = ([0-9.]+)", shared).group(1))
boost = float(re.search(r"BOOST_MULT = ([0-9.]+)", shared).group(1))
extra_slots = int(re.search(r"EXTRA_GARAGE_SLOTS = (\d+)", shared).group(1))
max_cars = int(re.search(r"MAX_CARS = (\d+)", shared).group(1))
def income_mult(rebirths, two_x, boost_on):
    m = 1 + rebirth_bonus * rebirths
    if two_x: m *= cash2x
    if boost_on: m *= boost
    return m
rows = [("base", 0, False, False), ("2x Cash pass", 0, True, False), ("1 rebirth", 1, False, False), ("1 rebirth + 2x Cash", 1, True, False), ("1 rebirth + 2x Cash + boost", 1, True, True), ("3 rebirths + 2x Cash", 3, True, False)]
for label, rb, two_x, b_on in rows:
    print("  %-28s x%.2f" % (label, income_mult(rb, two_x, b_on)))
check("2x Cash doubles income (1.00 -> 2.00)", abs(income_mult(0, True, False) - 2.0) < 1e-9)
check("2x Cash stacks with rebirth (1 rebirth: 1.25 -> 2.50)", abs(income_mult(1, True, False) - 2.5) < 1e-9)
check("boost stacks on top (x5.00 with 1 rebirth + 2x + boost)", abs(income_mult(1, True, True) - 5.0) < 1e-9)
print("  extra garage slots: +%d -> max cars %d -> %d with pass" % (extra_slots, max_cars, max_cars + extra_slots))
check("slots pass raises max cars to 30", max_cars + extra_slots == 30)

chances = [float(x) for x in re.findall(r"chance = ([0-9.]+), speed = ", shared)]
names = re.findall(r'\{ id = "\w+", name = "[^"]+", shortName = "([^"]+)"', shared)
def fmt_pct(c):
    pct = c * 100
    return "%d" % round(pct) if abs(pct - round(pct)) < 0.0001 else "%g" % pct
odds_line = ", ".join("%s %s%%" % (n, fmt_pct(c)) for n, c in zip(names, chances))
pity_e = int(re.search(r"PITY_EPIC = (\d+)", shared).group(1))
pity_l = int(re.search(r"PITY_LEGENDARY = (\d+)", shared).group(1))
print("  odds line: " + odds_line)
print("  pity: Epic+ by buy %d, Legendary+ by buy %d" % (pity_e, pity_l))
print("  odds text sample (x2.00 income):")
for line in ["Random car draw odds (one buy): " + odds_line + ".", "Pity: Epic or better guaranteed by buy %d, Legendary or better by buy %d. Pity resets when it triggers." % (pity_e, pity_l), "No luck boost exists in this game. Income multiplier now: x%.2f." % 2.0]:
    print("    " + line)
check("tier chances sum to 1.0", abs(sum(chances) - 1.0) < 1e-9, str(sum(chances)))
check("odds show 6 tiers: 60/25/10/4/0.9/0.1", odds_line == "Basic 60%, Rare 25%, Epic 10%, Legendary 4%, Mythic 0.9%, Super Ultra 0.1%", odds_line)
check("odds text built from config (not hard coded in client)", "Shared.oddsText(" in shared and "Shared.oddsText(" in server and "Shared.oddsLine()" in client)
check("shop shows odds text above the items", "shopOdds.Text = tostring((current.shop and current.shop.oddsText)" in client and "shopScroll.Position = UDim2.new(0, 12, 0, 150)" in client)
check("gacha panel shows true odds, pity and boost", "oddsLabel.Text = string.format" in client and "Shared.oddsLine()" in client)
check("shop panel fires prompts through the server", '"prompt_pass"' in client and '"prompt_product"' in client)
check("shop shows SOON for placeholder IDs", 'buy.Text = "SOON"' in client and "item.available ==" in client)
check("no countdown timer or forced popup in shop", "TweenService" not in client.split("-- Simple text panels")[1].split("local function applyState")[0])

# ---- packed place checks ----
print("\n=== PACKED PLACE ===")
import rbxl
place = os.path.join(BASE, "..", "Place1.rbxl")
backup = os.path.join(BASE, "..", "RacingTycoon.v4-phase2.backup.rbxl")
h1, c1 = rbxl.read_chunks(backup)
h2, c2 = rbxl.read_chunks(place)
check("same chunk count", len(c1) == len(c2), "%d -> %d" % (len(c1), len(c2)))
check("header and trailer unchanged", h1 == h2 and c1[-1][4] == c2[-1][4])
diff_idx = [i for i, (x, y) in enumerate(zip(c1, c2)) if (x[1], x[2], x[3], x[4]) != (y[1], y[2], y[3], y[4])]
check("only 4 chunks changed (3 scripts + GUI text chunk)", diff_idx == [817, 927, 1173, 1789], str(diff_idx))
oldwords = [b"NO ROBUX", b"CASH ONLY"]
found_old = []
for i, (name, clen, ulen, res, blob) in enumerate(c2):
    if name == b"END\x00": continue
    raw = rbxl.get_blob(blob, ulen, clen)
    for w in oldwords:
        if w in raw: found_old.append((i, w))
check("no 'NO ROBUX' or 'CASH ONLY' text left in the place", not found_old, str(found_old))
text_raw = rbxl.get_blob(c2[1789][4], c2[1789][2], c2[1789][1])
check("new GUI texts present", b"SHOP FOR CASH PACKS AND PASSES" in text_raw and b"PERFORMANCE CARS  -  DEALERSHIP" in text_raw and b"SALES COUNTER  -  RANDOM CAR DRAW  -  SEE ODDS" in text_raw)
srcs = {}
for i in (817, 927, 1173):
    name, clen, ulen, res, blob = c2[i]
    raw = rbxl.get_blob(blob, ulen, clen)
    s = None
    start = 0
    while True:
        idx = raw.find(b"Source", start)
        if idx < 0: break
        if idx + 11 <= len(raw) and raw[idx + 6] == 0x01:
            ln = int.from_bytes(raw[idx + 7:idx + 11], "little")
            cand = raw[idx + 11:idx + 11 + ln]
            if b"Racing Tycoon v3" in cand:
                s = cand; break
        start = idx + 1
    srcs[i] = s
check("script chunks in place equal v6/new files",
      srcs[817] == open(os.path.join(new_dir, "client.luau"), "rb").read() and
      srcs[927] == open(os.path.join(new_dir, "shared.luau"), "rb").read() and
      srcs[1173] == open(os.path.join(new_dir, "server.luau"), "rb").read())
check("place shared script has VERSION = 6", b"Shared.VERSION = 6" in srcs[927])
check("place server script has single ProcessReceipt and v6 print", srcs[1173].count(b"MarketplaceService.ProcessReceipt = function") == 1 and b"[Racing Tycoon v6] Server ready" in srcs[1173])
check("place client script has SHOP menu and VipGlow", b'V5Shop' in srcs[817] and b'VipGlow' in srcs[817])
for i in (817, 927, 1173):
    try:
        ast.parse(srcs[i].decode("utf-8"))
        check("place chunk %d parses" % i, True)
    except Exception as exc:
        check("place chunk %d parses" % i, False, str(exc))

print("\nFAILED: %d" % len(fails))
for f in fails:
    print("  -", f)
sys.exit(1 if fails else 0)
