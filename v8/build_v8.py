# Phase 4b build: makes v8/new/{shared,server,client}.luau from the Phase 3 sources
# (v6/new) plus the v8 snippets, syntax-checks them, and packs them into Place1.rbxl.
# Run with --pack to write Place1.rbxl. Without it only the new scripts are built.
import os, io, sys, struct, shutil, hashlib, compression.zstd

BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(BASE, "..")
V6 = os.path.join(ROOT, "v6", "new")
OUT = os.path.join(BASE, "new")
os.makedirs(OUT, exist_ok=True)
sys.path.insert(0, os.path.join(ROOT, "v5"))
import rbxl

PLACE = os.path.join(ROOT, "Place1.rbxl")
BACKUP = os.path.join(ROOT, "RacingTycoon.v4-phase3b.backup.rbxl")


def read(path):
    return io.open(path, "r", encoding="utf-8").read()


def snippet(name):
    return read(os.path.join(BASE, name))


def replace_once(text, old, new, label):
    n = text.count(old)
    if n != 1:
        raise SystemExit("%s: expected 1 match, found %d for %r" % (label, n, old[:80]))
    return text.replace(old, new)


def replace_between(text, start, end, new, label, keep_end=True):
    i = text.find(start)
    if i < 0:
        raise SystemExit("%s: start marker not found: %r" % (label, start[:80]))
    if text.find(start, i + 1) >= 0:
        raise SystemExit("%s: start marker found more than once" % label)
    j = text.find(end, i + len(start))
    if j < 0:
        raise SystemExit("%s: end marker not found: %r" % (label, end[:80]))
    return text[:i] + new + (end if keep_end else "") + text[j + len(end):]


# ================================================================== SHARED
shared = read(os.path.join(V6, "shared.luau"))
TIER_COLOR_CHANGES = [
    ('color = Color3.fromRGB(176, 184, 199), accent = Color3.fromRGB(92, 102, 122), effect = "plain"',
     'color = Color3.fromRGB(195, 202, 214), accent = Color3.fromRGB(91, 100, 117), effect = "plain"'),
    ('color = Color3.fromRGB(42, 126, 255), accent = Color3.fromRGB(156, 216, 255), effect = "glow"',
     'color = Color3.fromRGB(30, 144, 255), accent = Color3.fromRGB(255, 255, 255), effect = "glow"'),
    ('color = Color3.fromRGB(151, 86, 255), accent = Color3.fromRGB(231, 197, 255), effect = "trail"',
     'color = Color3.fromRGB(155, 77, 255), accent = Color3.fromRGB(43, 16, 85), effect = "trail"'),
    ('color = Color3.fromRGB(255, 187, 38), accent = Color3.fromRGB(255, 247, 182), effect = "sparkle"',
     'color = Color3.fromRGB(255, 194, 26), accent = Color3.fromRGB(26, 26, 26), effect = "sparkle"'),
    ('color = Color3.fromRGB(255, 82, 204), accent = Color3.fromRGB(107, 246, 255), effect = "rainbow"',
     'color = Color3.fromRGB(255, 62, 165), accent = Color3.fromRGB(39, 232, 242), effect = "rainbow"'),
    ('color = Color3.fromRGB(255, 72, 42), accent = Color3.fromRGB(255, 220, 80), effect = "storm"',
     'color = Color3.fromRGB(229, 20, 43), accent = Color3.fromRGB(17, 17, 17), effect = "storm"'),
]
for old, new in TIER_COLOR_CHANGES:
    shared = replace_once(shared, old, new, "shared tier colour")
shared = replace_once(shared,
    "-- Phase 2: all balance numbers live here. Phase 3: all Robux IDs and prices live here too.",
    "-- Phase 2: all balance numbers live here. Phase 3: all Robux IDs and prices live here too. Phase 4b: Turbo Arcade tier colours.",
    "shared header")
io.open(os.path.join(OUT, "shared.luau"), "w", encoding="utf-8", newline="\n").write(shared)

# ================================================================== SERVER
server = read(os.path.join(V6, "server.luau"))
server = replace_once(server, "local states = {}\nlocal tryClaim\n",
                      "local states = {}\nlocal tryClaim\nlocal attachLotStation\n", "server forward decl")
server = replace_once(server,
    '\tlocal interior = template:Clone(); interior.Name = "Interior"; translateModel(interior, lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0); interior.Parent = lot\n',
    '\tlocal interior = template:Clone(); interior.Name = "Interior"; translateModel(interior, lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0); interior.Parent = lot\n'
    '\tif attachLotStation then attachLotStation(state, lot, interior) end\n', "server tryClaim station attach")
server = replace_once(server,
    "local function rejectRequest(state, message)\n\tstate.notice = message; publishState(state, message)\nend",
    "local function rejectRequest(state, message)\n\t-- Phase 4b: rejected requests flash the garage station status light red for 1.6 s.\n\tstate.stationErrorUntil = os.clock() + 1.6\n\tstate.notice = message; publishState(state, message)\nend", "server rejectRequest error light")
server = replace_between(server,
    "\tif car.tier >= 2 then\n\t\tlocal highlight = Instance.new(\"Highlight\"); highlight.Name = \"TierGlow\"",
    "\tlocal interior = state.lot and state.lot:FindFirstChild(\"Interior\")",
    snippet("car_fx_server.luau"), "server car effects")
server = replace_between(server,
    "beginUpgrade = function(state, car, kind)",
    "local function crossedFinish(previousPosition, currentPosition, lot)",
    snippet("begin_upgrade.luau"), "server beginUpgrade")
old_adv = ('\telseif car.status == "upgrading" then\n'
    '\t\tlocal tr = car.transition; tr.t = tr.t + dt / tr.duration; local p = math.max(0, math.min(1, tr.t)); local lift = 0.3 * math.sin(math.pi * p); local spin = p * math.pi * 4\n'
    '\t\tsetCarCF(car, tr.padCF * CFrame.new(0, lift, 0) * CFrame.Angles(0, spin, 0))\n'
    '\t\tif tr.t >= 1 then\n'
    '\t\t\tcar.pendingUpgrade = nil\n'
    '\t\t\tif car.upgradeQueue and #car.upgradeQueue > 0 then\n'
    '\t\t\t\tbeginUpgrade(state, car, car.upgradeQueue[1])\n'
    '\t\t\telse\n'
    '\t\t\t\tplayLaunchTransition(state, car, 0); if state and state.padBusy == car then state.padBusy = car end; syncSoon(state, 0.9)\n'
    '\t\t\tend\n'
    '\t\tend\n'
    '\t\treturn 0\n')
server = replace_once(server, old_adv, snippet("advance_upgrade.luau"), "server advanceCar upgrading")
server = replace_once(server, 'print(string.format("[Racing Tycoon v6] Server ready', 'print(string.format("[Racing Tycoon v4b] Server ready', "server ready tag")
server = server.rstrip("\n") + "\n\n" + snippet("station.luau") + "\n" + snippet("decor.luau")
io.open(os.path.join(OUT, "server.luau"), "w", encoding="utf-8", newline="\n").write(server)

# ================================================================== CLIENT
client = snippet("client.luau")
io.open(os.path.join(OUT, "client.luau"), "w", encoding="utf-8", newline="\n").write(client)

# ================================================================== syntax check
from luaparser import ast
for label, data in (("shared", shared), ("server", server), ("client", client)):
    try:
        ast.parse(data)
    except Exception as exc:
        raise SystemExit("syntax error in %s: %s" % (label, exc))
    print("syntax OK %s: %d bytes, %d lines" % (label, len(data.encode("utf-8")), data.count("\n")))

if "--pack" not in sys.argv:
    print("scripts written to v8/new (not packed)")
    raise SystemExit(0)

# ================================================================== pack into Place1.rbxl
if not os.path.exists(BACKUP):
    raise SystemExit("backup missing: " + BACKUP)
if hashlib.sha256(open(PLACE, "rb").read()).hexdigest() != hashlib.sha256(open(BACKUP, "rb").read()).hexdigest():
    # re-building from the Phase 3 backup: restore first so the pack always starts from Place1 (Phase 3)
    if "--rebuild" in sys.argv:
        shutil.copyfile(BACKUP, PLACE)
        print("restored Place1.rbxl from", BACKUP)
    else:
        raise SystemExit("Place1.rbxl differs from backup %s; refusing to pack (use --rebuild to restore first)" % BACKUP)

new_sources = {
    b"-- Racing Tycoon v3 shared rules": shared.encode("utf-8"),
    b"-- Racing Tycoon v3 client": client.encode("utf-8"),
    b"-- Racing Tycoon v3 server": server.encode("utf-8"),
}


def find_source(raw):
    start = 0
    while True:
        i = raw.find(b"Source", start)
        if i < 0:
            return None
        if i + 11 <= len(raw) and raw[i + 6] == 0x01:
            ln = struct.unpack("<I", raw[i + 7:i + 11])[0]
            if i + 11 + ln <= len(raw):
                s = raw[i + 11:i + 11 + ln]
                if b"Racing Tycoon v3" in s:
                    return i, ln, s
        start = i + 1


header, chunks = rbxl.read_chunks(PLACE)
out_chunks, changed = [], []
for index, (name, clen, ulen, res, blob) in enumerate(chunks):
    if name != b"PROP":
        out_chunks.append((name, clen, ulen, res, blob))
        continue
    raw = rbxl.get_blob(blob, ulen, clen)
    found = find_source(raw)
    if not found:
        out_chunks.append((name, clen, ulen, res, blob))
        continue
    idx, ln, old_source = found
    match = None
    for key in new_sources:
        if old_source.startswith(key):
            match = key
            break
    if match is None:
        out_chunks.append((name, clen, ulen, res, blob))
        continue
    new_source = new_sources[match]
    new_raw = raw[:idx + 7] + struct.pack("<I", len(new_source)) + new_source + raw[idx + 11 + ln:]
    new_blob = compression.zstd.compress(new_raw, 6)
    if compression.zstd.decompress(new_blob) != new_raw:
        raise SystemExit("zstd roundtrip failed for chunk %d" % index)
    out_chunks.append((name, len(new_blob), len(new_raw), res, new_blob))
    changed.append((index, match.decode(), ln, len(new_source)))
if len(changed) != 3:
    raise SystemExit("expected 3 changed script chunks, got %r" % (changed,))
tmp = PLACE + ".tmp"
rbxl.write_file(tmp, header, out_chunks)
os.replace(tmp, PLACE)
print("packed", PLACE, os.path.getsize(PLACE), "bytes")
for item in changed:
    print("  chunk %d %s: %d -> %d bytes" % item)
