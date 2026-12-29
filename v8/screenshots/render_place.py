import sys, os, struct, zlib, json

BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(BASE, "..", "..", "v5"))
import rbxl

PLACE = os.path.join(BASE, "..", "..", "Place1.rbxl")

ROT_IDS = {
 0x02: (1,0,0,0,1,0,0,0,1),
}

def read_chunks(path):
    return rbxl.read_chunks(path)

def decode_references(data, count, offset):
    zigzag_vals = []
    for i in range(count):
        u = (data[offset + i] << 24) | (data[offset + count + i] << 16) | (data[offset + 2*count + i] << 8) | data[offset + 3*count + i]
        n = (u >> 1) ^ -(u & 1)
        zigzag_vals.append(n)
    acc = 0
    out = []
    for n in zigzag_vals:
        acc += n
        out.append(acc)
    return out

def parse_inst(ch):
    inst = {}
    class_insts = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"INST":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        sl = struct.unpack("<I", raw[4:8])[0]
        cn = raw[8:8+sl].decode()
        p = 8 + sl
        has_service = raw[p]
        p += 1
        cnt = struct.unpack("<I", raw[p:p+4])[0]
        p += 4
        ids = decode_references(raw, cnt, p)
        p += cnt*4
        if has_service:
            p += cnt
        inst[classId] = cn
        class_insts[classId] = ids
    return inst, class_insts

def parse_prnt(raw):
    reserved = raw[0]
    length = struct.unpack("<I", raw[1:5])[0]
    children = decode_references(raw, length, 5)
    parents = decode_references(raw, length, 5 + length*4)
    mapping = {}
    for c, p in zip(children, parents):
        mapping[c] = p
    return mapping

def read_interleaved_f32(data, count, offset):
    out = []
    for i in range(count):
        u = (data[offset + i] << 24) | (data[offset + count + i] << 16) | (data[offset + 2*count + i] << 8) | data[offset + 3*count + i]
        u = (u >> 1) | (u << 31)
        u &= 0xffffffff
        f = struct.unpack("<f", struct.pack("<I", u))[0]
        out.append(f)
    return out

def parse_parts(path):
    h, ch = read_chunks(path)
    inst, class_insts = parse_inst(ch)
    part_cid = [cid for cid, cn in inst.items() if cn == "Part"][0]
    refs = class_insts[part_cid]

    # parent mapping
    prnt_raw = None
    for name, clen, ulen, res, blob in ch:
        if name == b"PRNT":
            prnt_raw = rbxl.get_blob(blob, ulen, clen)
    parent_map = parse_prnt(prnt_raw)

    # names
    names = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        if classId != part_cid:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8+sl].decode()
        p = 8 + sl
        typ = raw[p]
        p += 1
        if pn != "Name" or typ != 0x01:
            continue
        for r in refs:
            l = struct.unpack("<I", raw[p:p+4])[0]
            p += 4
            names[r] = raw[p:p+l].decode("utf8", "replace")
            p += l

    # CFrame
    cframe = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        if classId != part_cid:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8+sl].decode()
        p = 8 + sl
        typ = raw[p]
        p += 1
        if pn != "CFrame" or typ != 0x10:
            continue
        # orientations
        orient_ids = []
        matrices = []
        for i in range(len(refs)):
            oid = raw[p]
            p += 1
            orient_ids.append(oid)
            if oid == 0:
                mat = struct.unpack("<9f", raw[p:p+36])
                p += 36
                matrices.append(mat)
            else:
                matrices.append(ROT_IDS.get(oid, (1,0,0,0,1,0,0,0,1)))
        # positions (interleaved floats)
        xs = read_interleaved_f32(raw, len(refs), p)
        p += len(refs)*4
        ys = read_interleaved_f32(raw, len(refs), p)
        p += len(refs)*4
        zs = read_interleaved_f32(raw, len(refs), p)
        p += len(refs)*4
        for i, r in enumerate(refs):
            mat = matrices[i]
            # mat is 9 floats (R00..R22) row-major? store as tuple
            cframe[r] = ((xs[i], ys[i], zs[i]), mat)

    # size
    size = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        if classId != part_cid:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8+sl].decode()
        p = 8 + sl
        typ = raw[p]
        p += 1
        if pn != "size" or typ != 0x0E:
            continue
        xs = read_interleaved_f32(raw, len(refs), p)
        p += len(refs)*4
        ys = read_interleaved_f32(raw, len(refs), p)
        p += len(refs)*4
        zs = read_interleaved_f32(raw, len(refs), p)
        p += len(refs)*4
        for i, r in enumerate(refs):
            size[r] = (xs[i], ys[i], zs[i])

    # Color3uint8
    color = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        if classId != part_cid:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8+sl].decode()
        p = 8 + sl
        typ = raw[p]
        p += 1
        if pn != "Color3uint8" or typ != 0x1A:
            continue
        r_arr = raw[p:p+len(refs)]
        p += len(refs)
        g_arr = raw[p:p+len(refs)]
        p += len(refs)
        b_arr = raw[p:p+len(refs)]
        p += len(refs)
        for i, r in enumerate(refs):
            color[r] = (r_arr[i], g_arr[i], b_arr[i])

    # Transparency
    transp = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        if classId != part_cid:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8+sl].decode()
        p = 8 + sl
        typ = raw[p]
        p += 1
        if pn != "Transparency" or typ != 0x04:
            continue
        ts = read_interleaved_f32(raw, len(refs), p)
        for i, r in enumerate(refs):
            transp[r] = ts[i]

    # Build part list with parent chain
    ref2cls = {}
    for cid, rlist in class_insts.items():
        for r in rlist:
            ref2cls[r] = inst[cid]

    def ancestors(r):
        chain = []
        cur = r
        seen = set()
        while True:
            if cur in seen:
                break
            seen.add(cur)
            if cur in parent_map:
                cur = parent_map[cur]
                if cur == 0:
                    break
                chain.append(cur)
            else:
                break
        return chain

    def template_of(r):
        for a in ancestors(r):
            if a in names and names[a] in ("LotTemplateLeft", "LotTemplateRight"):
                return names[a]
            # model name may not be in names (Part names only); check ref2cls? name mapping only for parts. Need model names.
        return None

    # Model names are not in `names` (only Part). Need parse Model names too.
    model_cid = [cid for cid, cn in inst.items() if cn == "Model"][0]
    model_refs = class_insts[model_cid]
    model_names = {}
    for name, clen, ulen, res, blob in ch:
        if name != b"PROP":
            continue
        raw = rbxl.get_blob(blob, ulen, clen)
        classId = struct.unpack("<I", raw[:4])[0]
        if classId != model_cid:
            continue
        sl = struct.unpack("<I", raw[4:8])[0]
        pn = raw[8:8+sl].decode()
        p = 8 + sl
        typ = raw[p]
        p += 1
        if pn != "Name" or typ != 0x01:
            continue
        for r in model_refs:
            l = struct.unpack("<I", raw[p:p+4])[0]
            p += 4
            model_names[r] = raw[p:p+l].decode("utf8", "replace")
            p += l

    prnt_chunk = [b for b in ch if b[0] == b"PRNT"][0]
    prnt_raw = rbxl.get_blob(prnt_chunk[4], prnt_chunk[2], prnt_chunk[1])
    pm = parse_prnt(prnt_raw)
    refs_set = set(refs)

    # map each part to its template via subtree
    children_of = {}
    for c, p in pm.items():
        children_of.setdefault(p, []).append(c)
    part_template = {}
    for mid in [m for m, n in model_names.items() if n in ("LotTemplateLeft", "LotTemplateRight")]:
        stack = [mid]
        seen = set()
        while stack:
            cur = stack.pop()
            if cur in seen:
                continue
            seen.add(cur)
            for chd in children_of.get(cur, []):
                if chd in refs_set:
                    part_template[chd] = model_names[mid]
                stack.append(chd)

    parts = []
    for r in refs:
        n = names.get(r, "Part")
        tpl = part_template.get(r)
        if tpl is None:
            continue
        pos, mat = cframe.get(r, ((0,0,0), (1,0,0,0,1,0,0,0,1)))
        sz = size.get(r, (1,1,1))
        col = color.get(r, (128,128,128))
        tr = transp.get(r, 0.0)
        parts.append({
            "name": n,
            "template": tpl,
            "pos": [float(pos[0]), float(pos[1]), float(pos[2])],
            "size": [float(sz[0]), float(sz[1]), float(sz[2])],
            "color": [int(col[0]), int(col[1]), int(col[2])],
            "transparency": float(tr),
            "mat": [float(x) for x in mat],
        })
    return parts

def save_parts():
    parts = parse_parts(PLACE)
    out = os.path.join(BASE, "parts.json")
    with open(out, "w") as f:
        json.dump(parts, f, indent=2)
    print("parts:", len(parts))
    from collections import Counter
    print(Counter(p["template"] for p in parts))
    return parts

if __name__ == "__main__":
    save_parts()
