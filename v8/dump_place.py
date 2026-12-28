# Read-only dump of Place1.rbxl instances: class -> names, for planning Phase 4b.
import sys, os, struct, collections
BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(BASE, "..", "v5"))
import rbxl

path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(BASE, "..", "Place1.rbxl")
h, ch = rbxl.read_chunks(path)
inst = {}; class_insts = {}
for i, (name, clen, ulen, res, blob) in enumerate(ch):
    if name != b"INST":
        continue
    raw = rbxl.get_blob(blob, ulen, clen)
    classId = struct.unpack("<I", raw[:4])[0]
    sl = struct.unpack("<I", raw[4:8])[0]
    cn = raw[8:8 + sl].decode(); p = 8 + sl
    fmt = raw[p]; cnt = struct.unpack("<I", raw[p + 1:p + 5])[0]
    rest = raw[p + 5:]; refs = []
    for k in range(cnt):
        b = rest[k * 4:k * 4 + 4]
        if fmt == 0:
            v = struct.unpack("<I", b)[0]
        else:
            v = int.from_bytes(b, "big"); v = ((v & 0xFFFFFF) << 8) | (v >> 24)
        refs.append(v)
    inst[classId] = cn; class_insts[classId] = refs
ref2cls = {}
for cid, refs in class_insts.items():
    for r in refs:
        ref2cls[r] = inst[cid]
names = collections.defaultdict(dict)
for i, (name, clen, ulen, res, blob) in enumerate(ch):
    if name != b"PROP":
        continue
    raw = rbxl.get_blob(blob, ulen, clen)
    try:
        classId = struct.unpack("<I", raw[:4])[0]
        if classId not in inst:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8 + sl].decode(); p = 8 + sl
        typ = raw[p]; p += 1
        if pn != "Name" or typ != 0x01:
            continue
        for r in class_insts.get(classId, []):
            l = struct.unpack("<I", raw[p:p + 4])[0]; p += 4
            names[inst[classId]][r] = raw[p:p + l].decode("utf8", "replace"); p += l
    except Exception:
        continue
# children: Source chunk for scripts
print("INSTANCES:", len(ref2cls))
cnt = collections.Counter()
for r, c in ref2cls.items():
    cnt[(c, names[c].get(r, "?"))] += 1
mode = sys.argv[2] if len(sys.argv) > 2 else "count"
if mode == "count":
    for (c, n), k in sorted(cnt.items(), key=lambda x: (x[0][0], -x[1], x[0][1])):
        print(k, c, repr(n))
elif mode == "grep":
    import re
    pat = re.compile(sys.argv[3], re.I)
    for (c, n), k in sorted(cnt.items()):
        if pat.search(n) or pat.search(c):
            print(k, c, repr(n))
elif mode == "sounds":
    for i, (name, clen, ulen, res, blob) in enumerate(ch):
        if name == b"PROP":
            raw = rbxl.get_blob(blob, ulen, clen)
            classId = struct.unpack("<I", raw[:4])[0]
            sl = struct.unpack("<I", raw[4:8])[0]
            pn = raw[8:8 + sl].decode()
            if inst[classId] == "Sound" or "SoundId" in pn:
                print(inst[classId], pn)
