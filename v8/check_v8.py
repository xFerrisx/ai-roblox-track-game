import hashlib, os, re, sys

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
v8 = os.path.join(root, "v8")
errors = []

def read(p):
    with open(p, "r", encoding="utf-8", errors="replace") as f:
        return f.read()

def fail(msg):
    errors.append(msg)

# 1. backup + game files
backup = os.path.join(root, "RacingTycoon.v4-phase3b.backup.rbxl")
place = os.path.join(root, "Place1.rbxl")
testplace = os.path.join(root, "test_v8.rbxl")
for p in (backup, place, testplace):
    if not os.path.exists(p):
        fail("missing file: " + os.path.basename(p))

# 2. shared version stays 6
shared = read(os.path.join(v8, "new", "shared.luau"))
if "VERSION = 12" not in shared and "VERSION=12" not in shared:
    # looser check
    if not re.search(r"VERSION\s*=\s*12", shared):
        fail("Shared.VERSION is not 12")

# 3. tier colours present in shared (as RGB)
tier_rgb = ["195, 202, 214", "30, 144, 255", "155, 77, 255", "255, 194, 26", "255, 62, 165", "229, 20, 43"]
for rgb in tier_rgb:
    if rgb not in shared:
        fail("tier colour missing in shared: " + rgb)

# 4. fonts present in client
client = read(os.path.join(v8, "new", "client.luau"))
if "LuckiestGuy" not in client:
    fail("LuckiestGuy font missing in client")
if "GothamBold" not in client and "Gotham" not in client:
    fail("GothamBold font missing in client")

# 5. colours present in client (as RGB)
ui_rgb = ["24, 34, 65", "39, 54, 95", "53, 212, 90", "36, 168, 255", "255, 212, 59", "255, 71, 87", "124, 132, 156"]
for rgb in ui_rgb:
    if rgb not in client:
        fail("UI colour missing in client: " + rgb)

# 6. decor/station wiring in server
server = read(os.path.join(v8, "new", "server.luau"))
for token in ("decor", "Upgrade Station", "attachLotStation", "TurboStations"):
    if token not in server:
        fail("server wiring missing: " + token)

# 7. all Robux pass/product ids still 0
# look for PASSES/PRODUCTS blocks with id 0
if re.search(r"pass\w*\s*=\s*[1-9]", server + shared + client):
    fail("non-zero pass/product id found")

# 8. client panels
for panel in ("GARAGE", "DRIVERS", "SHOP", "REWARDS", "SELL", "DAILY", "QUESTS", "INDEX", "RANKS", "REBIRTH", "SETTINGS"):
    if panel not in client:
        fail("panel name missing in client: " + panel)

# 9. station animation timing 1.15
if "1.15" not in (server + client):
    fail("1.15 station animation timing missing")

# 10. UIScale responsive
if "UIScale" not in client:
    fail("UIScale missing in client")

print("ERRORS:", len(errors))
for e in errors:
    print(" -", e)
sys.exit(1 if errors else 0)
