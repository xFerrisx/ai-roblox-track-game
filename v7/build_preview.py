# Builds TurboArcadePreview.rbxl from Place1.rbxl (Phase 3) by appending preview code to the
# client and server scripts. Place1.rbxl is NOT modified.
import sys, os, io, struct, hashlib, compression.zstd

BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(BASE, "..")
sys.path.insert(0, os.path.join(ROOT, "v5"))
import rbxl

PLACE = os.path.join(ROOT, "Place1.rbxl")
PREVIEW = os.path.join(ROOT, "TurboArcadePreview.rbxl")
NEW_DIR = os.path.join(BASE, "new")
os.makedirs(NEW_DIR, exist_ok=True)

def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()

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

def main():
    place_hash_before = sha(PLACE)
    header, chunks = rbxl.read_chunks(PLACE)
    server_old = client_old = shared_src = None
    for name, clen, ulen, res, blob in chunks:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        found = find_source(raw)
        if not found:
            continue
        s = found[2]
        if s.startswith(b"-- Racing Tycoon v3 server"):
            server_old = s
        elif s.startswith(b"-- Racing Tycoon v3 client"):
            client_old = s
        elif s.startswith(b"-- Racing Tycoon v3 shared rules"):
            shared_src = s
    if not (server_old and client_old and shared_src):
        raise SystemExit("source chunks not found in Place1.rbxl")

    preview_server = io.open(os.path.join(BASE, "preview_server.luau"), "rb").read()
    preview_client = io.open(os.path.join(BASE, "preview_client.luau"), "rb").read()
    if b"Racing Tycoon v3" in preview_server or b"Racing Tycoon v3" in preview_client:
        raise SystemExit("preview code must not contain the marker text")
    server_new = server_old + b"\n" + preview_server
    client_new = client_old + b"\n" + preview_client
    io.open(os.path.join(NEW_DIR, "server_preview.luau"), "wb").write(server_new)
    io.open(os.path.join(NEW_DIR, "client_preview.luau"), "wb").write(client_new)
    io.open(os.path.join(NEW_DIR, "shared_preview.luau"), "wb").write(shared_src)

    # syntax check all three before packing
    from luaparser import ast
    for label, data in (("server_preview", server_new), ("client_preview", client_new), ("shared_preview", shared_src)):
        try:
            ast.parse(data.decode("utf-8"))
        except Exception as exc:
            raise SystemExit("syntax error in %s: %s" % (label, exc))
        print("syntax OK", label, len(data), "bytes")

    replacements = {
        b"-- Racing Tycoon v3 server": server_new,
        b"-- Racing Tycoon v3 client": client_new,
    }
    changed = []
    out_chunks = []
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
        for key in replacements:
            if old_source.startswith(key):
                match = key
                break
        if match is None:
            out_chunks.append((name, clen, ulen, res, blob))
            continue
        new_source = replacements[match]
        new_raw = raw[:idx + 7] + struct.pack("<I", len(new_source)) + new_source + raw[idx + 11 + ln:]
        new_blob = compression.zstd.compress(new_raw, 6)
        if compression.zstd.decompress(new_blob) != new_raw:
            raise SystemExit("zstd roundtrip failed for chunk %d" % index)
        out_chunks.append((name, len(new_blob), len(new_raw), res, new_blob))
        changed.append((index, match.decode(), ln, len(new_source)))
    if len(changed) != 2:
        raise SystemExit("expected 2 changed script chunks, got %r" % (changed,))
    rbxl.write_file(PREVIEW, header, out_chunks)
    if sha(PLACE) != place_hash_before:
        raise SystemExit("Place1.rbxl changed unexpectedly")
    print("wrote", PREVIEW, os.path.getsize(PREVIEW), "bytes; Place1.rbxl unchanged")
    for item in changed:
        print("  chunk %d %s: %d -> %d bytes" % item)

if __name__ == "__main__":
    main()
