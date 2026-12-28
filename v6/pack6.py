# Packs v6 scripts into Place1.rbxl and replaces 3 GUI text strings, then verifies the result.
import sys, os, struct, compression.zstd

BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(BASE, "..", "v5"))
import rbxl

PLACE = os.path.join(BASE, "..", "Place1.rbxl")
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

TEXT_CHUNK = 1789
TEXT_REPLACEMENTS = [
    (b"CASH ONLY - NO ROBUX - 10 CAR GARAGE MAX", b"SHOP FOR CASH PACKS AND PASSES"),
    (b"PERFORMANCE CARS  -  CASH ONLY", b"PERFORMANCE CARS  -  DEALERSHIP"),
    (b"SALES COUNTER  -  RANDOM CAR DRAW  -  CASH ONLY", b"SALES COUNTER  -  RANDOM CAR DRAW  -  SEE ODDS"),
]

def replace_string(raw, old, new):
    needle = struct.pack("<I", len(old)) + old
    idx = raw.find(needle)
    if idx < 0:
        if struct.pack("<I", len(new)) + new in raw:
            return raw
        raise SystemExit("text not found: %r" % old)
    if raw.find(needle, idx + 1) >= 0:
        raise SystemExit("text found more than once: %r" % old)
    return raw[:idx] + struct.pack("<I", len(new)) + new + raw[idx + len(needle):]

def main():
    header, chunks = rbxl.read_chunks(PLACE)
    new_files = {
        b"-- Racing Tycoon v3 shared rules": load_new("shared.luau"),
        b"-- Racing Tycoon v3 client": load_new("client.luau"),
        b"-- Racing Tycoon v3 server": load_new("server.luau"),
    }
    changed = []
    out_chunks = []
    for index, (name, clen, ulen, res, blob) in enumerate(chunks):
        if name != b"PROP":
            out_chunks.append((name, clen, ulen, res, blob))
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        if index == TEXT_CHUNK:
            new_raw = raw
            for old, new in TEXT_REPLACEMENTS:
                new_raw = replace_string(new_raw, old, new)
            new_blob = compression.zstd.compress(new_raw, 6)
            if compression.zstd.decompress(new_blob) != new_raw:
                raise SystemExit("zstd roundtrip failed for text chunk")
            out_chunks.append((name, len(new_blob), len(new_raw), res, new_blob))
            changed.append((index, "gui texts", ulen, len(new_raw)))
            continue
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
    if len(changed) != 4:
        raise SystemExit("expected 4 changed chunks, got %r" % (changed,))
    tmp = PLACE + ".tmp"
    rbxl.write_file(tmp, header, out_chunks)
    os.replace(tmp, PLACE)
    print("packed", PLACE, "size", os.path.getsize(PLACE))
    for item in changed:
        print("  chunk %d %s: %d -> %d bytes" % item)

if __name__ == "__main__":
    main()
