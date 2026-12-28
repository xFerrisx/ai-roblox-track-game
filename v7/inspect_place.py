# Read-only dump of Place1.rbxl parts (names, size, position, colour) to plan track decoration.
import sys, os, struct, collections, math
BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(BASE, "..", "v5"))
import rbxl

h, ch = rbxl.read_chunks(os.path.join(BASE, "..", "Place1.rbxl"))
inst = {}; class_insts = {}; raws = []
for i, (name, clen, ulen, res, blob) in enumerate(ch):
    raw = rbxl.get_blob(blob, ulen, clen) if name != b"END\x00" else blob
    raws.append(raw)
    if name == b"INST":
        classId = struct.unpack("<I", raw[:4])[0]
        sl = struct.unpack("<I", raw[4:8])[0]
        cn = raw[8:8 + sl].decode(); p = 8 + sl
        fmt = raw[p]; cnt = struct.unpack("<I", raw[p + 1:p + 5])[0]
        rest = raw[p + 5:]; refs = []
        for k in range(cnt):
            b = rest[k * 4:k * 4 + 4]
            if fmt == 0: v = struct.unpack("<I", b)[0]
            else:
                v = int.from_bytes(b, "big"); v = ((v & 0xFFFFFF) << 8) | (v >> 24)
            refs.append(v)
        inst[classId] = cn; class_insts[classId] = refs
ref2cls = {}
for cid, refs in class_insts.items():
    for r in refs: ref2cls[r] = inst[cid]

PART_ID = None
for cid, cn in inst.items():
    if cn == "Part": PART_ID = cid

FIXED = {0x02: 1, 0x03: 12, 0x04: 4, 0x0e: 12, 0x12: 4, 0x15: 4, 0x1a: 3, 0x1b: 8}
props = collections.defaultdict(dict)
for i, c in enumerate(ch):
    if c[0] != b"PROP": continue
    raw = raws[i]
    classId = struct.unpack("<I", raw[:4])[0]
    if classId != PART_ID: continue
    sl = struct.unpack("<I", raw[4:8])[0]
    pn = raw[8:8 + sl].decode(); p = 8 + sl
    typ = raw[p]; p += 1
    refs = class_insts[classId]
    n = len(refs)
    if typ == 0x01:
        for r in refs:
            l = struct.unpack("<I", raw[p:p + 4])[0]; p += 4
            props[r][pn] = raw[p:p + l].decode("utf8", "replace"); p += l
    elif typ in FIXED:
        sz = FIXED[typ]
        for r in refs:
            v = raw[p:p + sz]; p += sz
            if typ == 0x0e: props[r][pn] = struct.unpack("<3f", v)
            elif typ == 0x1a: props[r][pn] = tuple(v)
            elif typ == 0x02: props[r][pn] = v[0]
            elif typ == 0x15: props[r][pn] = struct.unpack("<f", v)[0]
            elif typ == 0x12: props[r][pn] = struct.unpack("<I", v)[0]
    elif typ == 0x10:  # CFrame
        for r in refs:
            o = raw[p]; p += 1
            rot = None
            if o != 0:
                rot = struct.unpack("<9f", raw[p:p + 36]); p += 36
            pos = struct.unpack("<3f", raw[p:p + 12]); p += 12
            props[r][pn] = (pos, rot)

def nm(r): return props[r].get("Name", "Part")

if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "count"
    if mode == "count":
        cnt = collections.Counter()
        for r, c in ref2cls.items():
            if c in ("Part", "Model", "Folder", "WedgePart", "MeshPart", "SpawnLocation"):
                cnt[(c, nm(r))] += 1
        for (c, n), k in sorted(cnt.items(), key=lambda x: (-x[1], x[0])):
            print(k, c, repr(n))
    elif mode == "dump":
        want = set(sys.argv[2:])
        rows = []
        for r, c in ref2cls.items():
            if c != "Part": continue
            n = nm(r)
            if n in want:
                pos, rot = props[r].get("CFrame", ((0, 0, 0), None))
                sz = props[r].get("size", (0, 0, 0))
                rows.append((n, pos, sz, props[r].get("Color3uint8"), props[r].get("Material"), props[r].get("Transparency"), props[r].get("CanCollide"), rot is not None))
        for n, pos, sz, col, mat, tr, cc, rot in sorted(rows, key=lambda x: (x[0], x[1][0], x[1][2])):
            print("%-14s pos(%7.2f,%6.2f,%7.2f) size(%5.2f,%5.2f,%5.2f) col%s mat%s tr%s cc%s rot%s" % (n, pos[0], pos[1], pos[2], sz[0], sz[1], sz[2], col, mat, tr, cc, rot))
