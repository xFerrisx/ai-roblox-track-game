# Packs the three v5 scripts into a copy of Place1.rbxl, then verifies the result.
import sys, os, struct, compression.zstd

BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BASE)
import rbxl

SRC_PLACE = os.path.join(BASE, "..", "Place1.rbxl")
OUT_PLACE = os.path.join(BASE, "..", "Place1.rbxl")
NEW_DIR = os.path.join(BASE, "new")

def load_new(name):
    return open(os.path.join(NEW_DIR, name), "rb").read()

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
    header, chunks = rbxl.read_chunks(SRC_PLACE)
    replacements = {
        b"-- Racing Tycoon v3 shared rules": ("shared.luau", "shared rules"),
        b"-- Racing Tycoon v3 client": ("client.luau", "client"),
        b"-- Racing Tycoon v3 server": ("server.luau", "server"),
    }
    new_files = {key: load_new(fname) for key, (fname, _) in replacements.items()}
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
        for key in new_files:
            if old_source.startswith(key):
                match = key
                break
        if match is None:
            out_chunks.append((name, clen, ulen, res, blob))
            continue
        new_source = new_files[match]
        new_raw = raw[:idx + 7] + struct.pack("<I", len(new_source)) + new_source + raw[idx + 11 + ln:]
        new_blob = compression.zstd.compress(new_raw, 6)
        if compression.zstd.decompress(new_blob) != new_raw:
            raise SystemExit("zstd roundtrip failed for chunk %d" % index)
        out_chunks.append((name, len(new_blob), len(new_raw), res, new_blob))
        changed.append((index, match.decode(), ln, len(new_source)))
    if len(changed) != 3:
        raise SystemExit("expected 3 script chunks, changed %d: %r" % (len(changed), changed))
    tmp = OUT_PLACE + ".tmp"
    rbxl.write_file(tmp, header, out_chunks)
    os.replace(tmp, OUT_PLACE)
    print("packed", OUT_PLACE, "size", os.path.getsize(OUT_PLACE))
    for item in changed:
        print("  chunk %d %s: %d -> %d bytes" % item)

if __name__ == "__main__":
    main()
