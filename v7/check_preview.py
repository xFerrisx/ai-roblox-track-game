# Phase 4 preview checks: place untouched vs backup, preview scripts pack + parse, spec colours/fonts present,
# full-loop track decoration present, mock HUD buttons wired to actions.
import sys, os, re, hashlib
BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(BASE, "..")
sys.path.insert(0, os.path.join(ROOT, "v5"))
import rbxl
from luaparser import ast

fails = []
def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + ((" -- " + detail) if detail else ""))
    if not ok:
        fails.append(name)

def sha(p): return hashlib.sha256(open(p, "rb").read()).hexdigest()

place = os.path.join(ROOT, "Place1.rbxl")
preview = os.path.join(ROOT, "TurboArcadePreview.rbxl")
backup = os.path.join(ROOT, "RacingTycoon.v4-phase3.backup.rbxl")
check("backup RacingTycoon.v4-phase3.backup.rbxl exists and equals Place1.rbxl", os.path.exists(backup) and sha(place) == sha(backup))
check("Place1.rbxl is untouched (161,508 bytes)", os.path.getsize(place) == 161508, str(os.path.getsize(place)))
check("TurboArcadePreview.rbxl exists", os.path.exists(preview), str(os.path.getsize(preview)))

h1, c1 = rbxl.read_chunks(place)
h2, c2 = rbxl.read_chunks(preview)
check("preview has same chunk count as Place1", len(c1) == len(c2), "%d vs %d" % (len(c1), len(c2)))
diff = [i for i, (x, y) in enumerate(zip(c1, c2)) if (x[1], x[2], x[3], x[4]) != (y[1], y[2], y[3], y[4])]
check("only the 2 script chunks differ in the preview", diff == [817, 1173], str(diff))

def script_text(chunk_index, chunks):
    name, clen, ulen, res, blob = chunks[chunk_index]
    raw = rbxl.get_blob(blob, ulen, clen)
    start = 0
    while True:
        i = raw.find(b"Source", start)
        if i < 0: return None
        if i + 11 <= len(raw) and raw[i + 6] == 0x01:
            ln = int.from_bytes(raw[i + 7:i + 11], "little")
            cand = raw[i + 11:i + 11 + ln]
            if b"Racing Tycoon v3" in cand:
                return cand.decode("utf-8")
        start = i + 1

client = script_text(817, c2)
server = script_text(1173, c2)
shared = script_text(927, c2)
for label, text in (("client", client), ("server", server), ("shared", shared)):
    try:
        ast.parse(text)
        check("preview " + label + " parses", True, "%d lines" % text.count("\n"))
    except Exception as exc:
        check("preview " + label + " parses", False, str(exc))

check("preview client has mock HUD code", "TurboArcadeHUD" in client and "PHASE 4 PREVIEW ONLY" in client)
check("preview server has full track decoration + station code", "TurboArcadeTrack" in server and "TurboUpgradeStation" in server and "PHASE 4 PREVIEW ONLY" in server)
check("preview code is appended at the end only (old headers intact)",
      client.startswith("-- Racing Tycoon v3 client") and server.startswith("-- Racing Tycoon v3 server"))

# base (non-preview) part of the scripts must equal Place1: no gameplay change
base_client = client.split("\n-- PHASE 4 PREVIEW ONLY")[0]
base_server = server.split("\n-- PHASE 4 PREVIEW ONLY")[0]
base_client = base_client[:base_client.rfind("\n-- ====")].rstrip("\n")
base_server = base_server[:base_server.rfind("\n-- ====")].rstrip("\n")
orig_client = script_text(817, c1).rstrip("\n")
orig_server = script_text(1173, c1).rstrip("\n")
check("preview client base = Place1 client (no gameplay change)", base_client == orig_client)
check("preview server base = Place1 server (no gameplay change)", base_server == orig_server)

srv = server.split("-- PHASE 4 PREVIEW ONLY")[1]
cli = client.split("-- PHASE 4 PREVIEW ONLY")[1]

# spec colours (exact RGB)
want_colors = {
    "panel navy #182241": (24, 34, 65), "inner card #27365F": (39, 54, 95), "white #FFFFFF": (255, 255, 255),
    "green #35D45A": (53, 212, 90), "blue #24A8FF": (36, 168, 255), "yellow #FFD43B": (255, 212, 59),
    "red #FF4757": (255, 71, 87), "asphalt #3A3F4B": (58, 63, 75), "grass #5CCB5F": (92, 203, 95),
    "Basic body #C3CAD6": (195, 202, 214), "Basic trim #5B6475": (91, 100, 117),
    "Epic body #9B4DFF": (155, 77, 255), "Epic trim #2B1055": (43, 16, 85),
    "Legendary body #FFC21A": (255, 194, 26), "Legendary trim #1A1A1A": (26, 26, 26),
}
all_src = client + server + shared
for label, (r, g, b) in want_colors.items():
    pat = "Color3.fromRGB(%d, %d, %d)" % (r, g, b)
    check("colour " + label, pat in all_src)

check("fonts limited to LuckiestGuy and GothamBold in mock UI",
      set(re.findall(r"Enum\.Font\.(\w+)", cli)) <= {"LuckiestGuy", "GothamBold"},
      str(set(re.findall(r"Enum\.Font\.(\w+)", cli))))
check("mock UI has cash top left, 4 menu buttons, close, buy, garage cards, scroll content",
      all(s in cli for s in ["TurboCash", "TurboBtn_", "TurboClose", "TurboBuy", "TurboCarCard_", "TurboPanelContent", "UITextSizeConstraint", "UIGradient", "UICorner"]))
check("mock UI shows tier names as text too", "BASIC" in cli and "EPIC" in cli and "LEGENDARY" in cli)

# 1) mock buttons actually do something
check("menu buttons open panels (openPanel wired to TurboBtn_ clicks)",
      "b.Activated:Connect(function() openPanel(tabName) end)" in cli and "openPanel = function(tabName)" in cli)
check("close X closes the panel", "close.Activated:Connect(function() closePanel() end)" in cli and "panel.Visible = false" in cli)
check("panel switches content per tab (GARAGE, DRIVERS, SHOP, REWARDS builders)",
      all(s in cli for s in ["buildGarage", "buildDrivers", "buildShop", "buildRewards"]) and
      all(s in cli for s in ['openTab == "GARAGE"', 'openTab == "DRIVERS"', 'openTab == "SHOP"', 'openTab == "REWARDS"']))
check("upgrade, buy random car, driver toggle, shop buy, reward claim buttons are wired",
      all(s in cli for s in ["upBtn.Activated:Connect(function() upgradeCar(car) end)",
                             "buy.Activated:Connect(function() buyRandomCar() end)",
                             "act.Activated:Connect(function() toggleCar(car) end)",
                             "b.Activated:Connect(function() buyShopItem(item) end)",
                             "b.Activated:Connect(function() claimReward(item) end)"]))
check("mock actions change sample values and show feedback",
      all(s in cli for s in ["state.cash = state.cash - cost", "state.cash = state.cash + item.amount", "showToast", "cashLabel.Text = money(state.cash)", "car.level = car.level + 1"]))
check("real gameplay data not touched by mock buttons (no actionRequest in mock actions except preview_state)",
      cli.count("actionRequest:FireServer") == 1 and 'actionRequest:FireServer("preview_state", key)' in cli)

# 2) full-loop track decoration
check("asphalt recolour covers all road pieces and corner pads",
      'nm == "RoadSegment" or nm == "CornerPad"' in srv and 'd.Color = C.asphalt' in srv)
check("old flat curbs, corner squares and dashes are hidden",
      'nm == "Curb" or nm == "CurbCorner" or nm == "Dash"' in srv and "hideParts" in srv and "d.Transparency = 1" in srv)
check("decoration is built along the whole waypoint loop (no single fixed corner)",
      "buildTrackDecor" in srv and "buildTrackCorner" not in srv and srv.count("for i = 1, n do") >= 3 and "trackPoints" in srv)
check("decoration has kerbs, edge lines, dashes, arrows, grass, flags, banners, grandstands, tyres, trees",
      all(s in srv for s in ["TurboCurb", "TurboEdgeLine", "TurboDash", "TurboArrow", "TurboGrass", "TurboFlagPole", "TurboFlagCloth",
                             "TurboBannerPole", "TurboBannerCloth", "TurboGrandstand", "TurboStandStep", "TurboTire", "TurboTreeTrunk", "TurboTreeLeaf"]))
check("new decoration never collides and never blocks queries (anchored, CanCollide/CanTouch/CanQuery false)",
      "p.Anchored = true" in srv and "p.CanCollide = opts.collide == true" in srv and "p.CanTouch = false" in srv and "p.CanQuery = opts.query == true" in srv
      and "collide = true" not in srv and "query = true" not in srv)
check("decoration skips driveways (merge points), walkways, lots and finish gantry zone",
      all(s in srv for s in ["mergePoints", "blockers", "lotCenters", "finishList", "blockedAt", "nearPoint", "freeSpot"]))
check("preview keeps waypoints/lap code out of new code (no waypoint or FinishPlane writes)",
      "FinishPlane" not in srv and ".Position =" not in srv and "trackPoints[" not in srv.replace("trackPoints[((i - 1) % n) + 1]", ""))
check("station keeps required names (only old UpgradeStation removed)",
      'FindFirstChild("UpgradeStation")' in srv and 'FindFirstChild("UpgradePad", true)' in srv and 'old:Destroy()' in srv and "GarageFloor" in srv and "ActiveCars" not in srv)
check("only Lot 1 gets a station in the preview", '"LotIndex") or 0) == 1' in srv)
check("station has turntable, hazard rim, light ring, lift rails, arch, sign, arms, chest, tires, console, status light",
      all(s in srv for s in ["Turntable", "HazardRim", "LightRing", "LiftRail", "ArchPost", "ArchBeam", "UpgradeStationSign", "UPGRADE STATION", "ArmUpper", "ArmFore", "ToolChest", "StationTire", "ControlConsole", "ConsoleScreen", "StatusLight"]))
check("station prompt says Upgrade Cars and is owner only", 'ObjectText = "Upgrade Cars"' in srv and 'who.UserId == lot:GetAttribute("OwnerUserId")' in srv)
check("preview state trigger present (attribute, bindable, HUD buttons)",
      all(s in srv for s in ['"TurboPreviewState"', "BindableFunction", 'action == "preview_state"']) and all(s in cli for s in ["TurboState_", '"preview_state"']))
check("track camera views present (loop, start, bend, straight, station + UI)",
      all(s in srv for s in ["TurboLoopCam", "TurboLoopLook", "TurboLotsCam", "TurboLotsLook", "TurboStartCam", "TurboStartLook", "TurboCornerCam", "TurboCornerLook", "TurboStraightCam", "TurboStraightLook", "TurboStationCam", "TurboStationLook"])
      and all(s in cli for s in ['"LOOP"', '"START"', '"BEND"', '"STRAIGHT"', '"LOTS"', '"STATION"', '"UI"']))

print("\nFAILED: %d" % len(fails))
for f in fails:
    print("  -", f)
sys.exit(1 if fails else 0)
