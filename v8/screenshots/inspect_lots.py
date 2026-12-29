import sys, struct
sys.path.insert(0, "v8/screenshots")
import render_place as rp

h,ch=rp.read_chunks("Place1.rbxl")
inst,ci=rp.parse_inst(ch)
part_cid=[cid for cid,cn in inst.items() if cn=="Part"][0]
part_refs=ci[part_cid]
names={}
for name,clen,ulen,res,blob in ch:
    if name!=b"PROP": continue
    raw=rp.rbxl.get_blob(blob,ulen,clen)
    classId=struct.unpack("<I",raw[:4])[0]
    if classId!=part_cid: continue
    sl=struct.unpack("<I",raw[4:8])[0]
    pn=raw[8:8+sl].decode(); p=8+sl
    typ=raw[p]; p+=1
    if pn!="Name" or typ!=0x01: continue
    for r in part_refs:
        l=struct.unpack("<I",raw[p:p+4])[0]; p+=4
        names[r]=raw[p:p+l].decode("utf8","replace"); p+=l

# size/cframe
size={}
cframe={}
for name,clen,ulen,res,blob in ch:
    if name!=b"PROP": continue
    raw=rp.rbxl.get_blob(blob,ulen,clen)
    classId=struct.unpack("<I",raw[:4])[0]
    if classId!=part_cid: continue
    sl=struct.unpack("<I",raw[4:8])[0]
    pn=raw[8:8+sl].decode(); p=8+sl
    typ=raw[p]; p+=1
    if pn=="size" and typ==0x0E:
        xs=rp.read_interleaved_f32(raw,len(part_refs),p); p+=len(part_refs)*4
        ys=rp.read_interleaved_f32(raw,len(part_refs),p); p+=len(part_refs)*4
        zs=rp.read_interleaved_f32(raw,len(part_refs),p); p+=len(part_refs)*4
        for i,r in enumerate(part_refs):
            size[r]=(xs[i],ys[i],zs[i])
    if pn=="CFrame" and typ==0x05:
        for i,r in enumerate(part_refs):
            # read 12 floats per instance? render_place parse_cframe handles whole chunk differently; use simple: parse via rp? We'll skip rotation
            pass

prnt=rp.parse_prnt(rp.rbxl.get_blob([b for b in ch if b[0]==b'PRNT'][0][4],[b for b in ch if b[0]==b'PRNT'][0][2],[b for b in ch if b[0]==b'PRNT'][0][1]))
children={}
for c,p in prnt.items(): children.setdefault(p,[]).append(c)
model_cid=[cid for cid,cn in inst.items() if cn=="Model"][0]
model_refs=ci[model_cid]
model_names={}
for name,clen,ulen,res,blob in ch:
    if name!=b"PROP": continue
    raw=rp.rbxl.get_blob(blob,ulen,clen)
    classId=struct.unpack("<I",raw[:4])[0]
    if classId!=model_cid: continue
    sl=struct.unpack("<I",raw[4:8])[0]
    pn=raw[8:8+sl].decode(); p=8+sl
    typ=raw[p]; p+=1
    if pn!="Name" or typ!=0x01: continue
    for r in model_refs:
        l=struct.unpack("<I",raw[p:p+4])[0]; p+=4
        model_names[r]=raw[p:p+l].decode("utf8","replace"); p+=l

# cframe positions via rp.parse_cframe
# render_place has parse_cframe? Let's inspect
print("has parse_cframe", hasattr(rp,"parse_cframe"))
# map part -> ancestor lot model
def ancestor_lot(ref):
    cur=ref
    seen=set()
    while True:
        if cur in seen: return None
        seen.add(cur)
        # find parent
        parent=None
        for c,p in prnt.items():
            if c==cur: parent=p; break
        if parent is None or parent==0: return None
        if parent in model_names and model_names[parent].startswith("Lot") and not model_names[parent].startswith("LotTemplate"):
            return model_names[parent]
        cur=parent

for r in part_refs:
    n=names.get(r)
    if n in ("Pad","Base","UpgradePad","GarageFloor"):
        lot=ancestor_lot(r)
        print(lot, n, "size", size.get(r), "ref", r)
