# Builds test_v8.rbxl = Place1.rbxl + TEST ONLY harness blocks appended to the client and
# server scripts. Place1.rbxl is NOT changed by this script.
import os, io, sys, struct, compression.zstd
BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(BASE, "..")
sys.path.insert(0, os.path.join(ROOT, "v5"))
import rbxl
from luaparser import ast

PLACE = os.path.join(ROOT, "Place1.rbxl")
TEST = os.path.join(ROOT, "test_v8.rbxl")
server_test = io.open(os.path.join(BASE, "test_server.luau"), "r", encoding="utf-8").read()
client_test = io.open(os.path.join(BASE, "test_client.luau"), "r", encoding="utf-8").read()

header, chunks = rbxl.read_chunks(PLACE)
out, changed = [], []
for index, (name, clen, ulen, res, blob) in enumerate(chunks):
    if name != b"PROP":
        out.append((name, clen, ulen, res, blob)); continue
    raw = rbxl.get_blob(blob, ulen, clen)
    # find script source (same trick as build_v8)
    found = None
    start = 0
    while True:
        i = raw.find(b"Source", start)
        if i < 0: break
        if i + 11 <= len(raw) and raw[i + 6] == 0x01:
            ln = struct.unpack("<I", raw[i + 7:i + 11])[0]
            if i + 11 + ln <= len(raw):
                s = raw[i + 11:i + 11 + ln]
                if b"Racing Tycoon v3" in s:
                    found = (i, ln, s); break
        start = i + 1
    if not found:
        out.append((name, clen, ulen, res, blob)); continue
    idx, ln, src = found
    extra = None
    if src.startswith(b"-- Racing Tycoon v3 server"):
        extra = server_test.encode("utf-8")
    elif src.startswith(b"-- Racing Tycoon v3 client"):
        extra = client_test.encode("utf-8")
    if extra is None:
        out.append((name, clen, ulen, res, blob)); continue
    new_src = src + extra
    ast.parse(new_src.decode("utf-8"))
    new_raw = raw[:idx + 7] + struct.pack("<I", len(new_src)) + new_src + raw[idx + 11 + ln:]
    new_blob = compression.zstd.compress(new_raw, 6)
    out.append((name, len(new_blob), len(new_raw), res, new_blob))
    changed.append(index)
if len(changed) != 2:
    raise SystemExit("expected 2 test chunks, got %r" % (changed,))
rbxl.write_file(TEST, header, out)
print("wrote", TEST, os.path.getsize(TEST), "bytes; chunks", changed, "(Place1.rbxl unchanged)")
