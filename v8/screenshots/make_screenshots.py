import sys, os, struct, json, math
BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BASE)
import render_place as rp

OUT = BASE

def save_png(path, w, h, data):
    def chunk(typ, payload):
        return struct.pack(">I", len(payload)) + typ + payload + struct.pack(">I", zlib.crc32(typ+payload) & 0xffffffff)
    import zlib
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(data[y*w*3:(y+1)*w*3])
    comp = zlib.compress(bytes(raw), 9)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", comp)
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

class Canvas:
    def __init__(self, w, h, bg=(18, 20, 30)):
        self.w = w; self.h = h
        self.data = bytearray([bg[0], bg[1], bg[2]] * (w*h))
    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y*self.w + x)*3
            self.data[i:i+3] = bytes(c)
    def rect(self, x, y, w, h, c):
        for yy in range(max(0,y), min(self.h, y+h)):
            for xx in range(max(0,x), min(self.w, x+w)):
                self.set(xx, yy, c)
    def save(self, path):
        save_png(path, self.w, self.h, self.data)

def dot(a,b): return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]

def extent(part, axis):
    mat = part["mat"]
    right = (mat[0], mat[3], mat[6])
    up = (mat[1], mat[4], mat[7])
    look = (mat[2], mat[5], mat[8])
    sx, sy, sz = part["size"]
    return (sx/2)*abs(dot(right,axis)) + (sy/2)*abs(dot(up,axis)) + (sz/2)*abs(dot(look,axis))

def build_synthetic(side_sign):
    padSize = (92.0, 0.4, 60.0)
    width = padSize[0]*0.8
    depth = padSize[2]*0.8
    height = 16.0
    halfW = width/2; halfD = depth/2
    openDir = (float(side_sign), 0.0, 0.0)
    side = (0.0, 0.0, float(side_sign))
    up = (0.0, 1.0, 0.0)
    center = (openDir[0]*6, 0.0, 0.0)
    floorTop = 0.65
    mat = (side[0], up[0], openDir[0],
           side[1], up[1], openDir[1],
           side[2], up[2], openDir[2])
    def add(name, size, along, sidealong, y, color, transp=0.0):
        pos = (center[0] + openDir[0]*along + side[0]*sidealong,
               y,
               center[2] + openDir[2]*along + side[2]*sidealong)
        return {"name": name, "template": "LotTemplate", "pos": [float(pos[0]), float(pos[1]), float(pos[2])],
                "size": [float(size[0]), float(size[1]), float(size[2])],
                "color": [int(color[0]), int(color[1]), int(color[2])],
                "transparency": float(transp), "mat": [float(x) for x in mat]}
    wall=(45,48,55); trim=(150,150,155); glass=(180,210,240); light=(255,245,210)
    dark=(40,40,45); post=(60,60,65); tool=(70,50,40); tire=(24,26,32); signc=(17,22,42); stripe=(229,32,43)
    out=[]
    out.append(add("GarageFloor", (width,0.25,depth), 0,0, floorTop-0.13, (200,200,205)))
    for sx in (-halfW, halfW):
        for sz in (-halfD, halfD):
            out.append(add("CornerPillar", (1.2,height,1.2), sz, sx, floorTop+height/2, trim))
    out.append(add("BackWall", (width,height,1), -halfD, 0, floorTop+height/2, wall))
    out.append(add("LeftWall", (1,height,depth), 0, -halfW, floorTop+height/2, wall))
    out.append(add("RightWall", (1,height,depth), 0, halfW, floorTop+height/2, wall))
    doorW=12; doorH=11; sideSeg=(width-doorW)/2
    out.append(add("FrontWallLeft", (sideSeg,height,1), halfD, -halfW+sideSeg/2, floorTop+height/2, wall))
    out.append(add("FrontWallRight", (sideSeg,height,1), halfD, halfW-sideSeg/2, floorTop+height/2, wall))
    out.append(add("FrontLintel", (doorW,height-doorH,1), halfD, 0, floorTop+doorH+(height-doorH)/2, wall))
    out.append(add("DoorFrameLeft", (0.4,doorH,0.4), halfD, -doorW/2-0.2, floorTop+doorH/2, trim))
    out.append(add("DoorFrameRight", (0.4,doorH,0.4), halfD, doorW/2+0.2, floorTop+doorH/2, trim))
    out.append(add("DoorFrameTop", (doorW+0.8,0.4,0.4), halfD, 0, floorTop+doorH+0.2, trim))
    out.append(add("Roof", (width+2,1,depth+2), 0,0, floorTop+height+0.5, dark))
    trims=[("TrimFront",(width+2.2,0.4,0.4),(halfD+0.1,0)),("TrimBack",(width+2.2,0.4,0.4),(-halfD-0.1,0)),
           ("TrimLeft",(0.4,0.4,depth+2.2),(0,-halfW-0.1)),("TrimRight",(0.4,0.4,depth+2.2),(0,halfW+0.1))]
    for n,sz,pp in trims:
        out.append(add(n, sz, pp[0], pp[1], floorTop+height+0.2, trim))
    for sx in (-halfW, halfW):
        for wz in (-depth/4, depth/4):
            out.append(add("Window", (0.15,6,7), wz, sx, floorTop+8, glass, 0.35))
    for wz in (-depth/3, 0, depth/3):
        out.append(add("CeilingLight", (2,0.3,2), wz, 0, floorTop+height-0.2, light))
    out.append(add("ToolWall", (width/4,5,0.5), -halfD+0.6, halfW-6, floorTop+3, tool))
    for sx in (-halfW+1.5, halfW-1.5):
        for stack in range(3):
            out.append(add("TireStack", (1.2,0.4,1.2), -halfD+1.5, sx, floorTop+0.2+stack*0.4, tire))

    out.append(add("Driveway", (12,0.2,width*0.6), halfD+6, 0, floorTop-0.1, (90,95,105)))
    out.append(add("GarageSign", (10,2,0.5), halfD+0.6, 0, floorTop+height-1, signc))
    # station (small)
    sx=-halfW+8; sz=-halfD+8
    out.append(add("UpgradePad", (6.4,0.16,6.4), sz, sx, floorTop+0.08, (70,120,200)))
    out.append(add("ArchPost", (0.85,7,0.85), sz, sx-2.5, floorTop+3.5, (24,34,65)))
    out.append(add("ArchPost", (0.85,7,0.85), sz, sx+2.5, floorTop+3.5, (24,34,65)))
    out.append(add("ArchBeam", (6,0.72,0.85), sz+0.5, sx, floorTop+7-0.36, (24,34,65)))
    out.append(add("StatusLight", (0.72,0.72,0.72), sz+0.5, sx, floorTop+7+0.62, (53,212,90)))
    return out

def render_garage(parts, view, outname):
    xs=[p["pos"][0] for p in parts]; ys=[p["pos"][1] for p in parts]; zs=[p["pos"][2] for p in parts]
    cx=sum(xs)/len(xs); cy=sum(ys)/len(ys); cz=sum(zs)/len(zs)
    center=(cx,cy,cz)
    openDir=(parts[0]["mat"][2], parts[0]["mat"][5], parts[0]["mat"][8])  # look vector
    # derive from GarageSign? use mat look
    # side vector from mat right? right=(mat0,mat3,mat6); side is right
    mat0=parts[0]["mat"]
    right=(mat0[0],mat0[3],mat0[6])
    up=(mat0[1],mat0[4],mat0[7])
    look=(mat0[2],mat0[5],mat0[8])
    side=right
    if view=="front":
        h_axis=side; v_axis=up; d_axis=look
    else:
        h_axis=side; v_axis=up; d_axis=up
    boxes=[]
    for part in parts:
        pos=part["pos"]; rel=(pos[0]-center[0],pos[1]-center[1],pos[2]-center[2])
        ch=dot(rel,h_axis); cv=dot(rel,v_axis); cd=dot(rel,d_axis)
        hw=extent(part,h_axis); hv=extent(part,v_axis)
        color=tuple(part["color"])
        if part["name"]=="Window": color=(180,210,240)
        boxes.append((cd,ch,cv,hw,hv,color))
    boxes.sort(key=lambda b:b[0], reverse=True)
    minh=min(b[1]-b[3] for b in boxes); maxh=max(b[1]+b[3] for b in boxes)
    minv=min(b[2]-b[4] for b in boxes); maxv=max(b[2]+b[4] for b in boxes)
    W,H=(900,650)
    scale=min((W-60)/(maxh-minh+1e-6),(H-60)/(maxv-minv+1e-6))
    offh=(W-(maxh-minh)*scale)/2-minh*scale
    canvas=Canvas(W,H,(24,26,34))
    for cd,ch,cv,hw,hv,color in boxes:
        x=int((ch-hw)*scale+offh)
        y=int((maxv-(cv+hv))*scale+(H-(maxv-minv)*scale)/2)
        w=int(hw*2*scale); h=int(hv*2*scale)
        canvas.rect(x,y,max(1,w),max(1,h),color)
    canvas.save(os.path.join(OUT,outname))
    print("wrote",outname)

def render_hud(w,h,outname):
    canvas=Canvas(w,h,(12,14,24))
    scale=1.0 if w>1000 else 0.35
    pw,ph=int(190*scale),int(48*scale)
    px=w//2-pw//2; py=int(20*scale)
    canvas.rect(px,py,pw,ph,(255,212,59))
    coin=int(36*scale)
    canvas.rect(px+int(8*scale), py+int((48-36)/2*scale), coin, coin, (255,212,59))
    sw,sh=int(95*scale),int(28*scale)
    canvas.rect(px, py+ph+int(4*scale), sw, sh, (100,180,255))
    canvas.rect(px+sw+int(0*scale), py+ph+int(4*scale), sw, sh, (100,255,180))
    bw,bh=int(72*scale),int(72*scale); gap=int(10*scale)
    for i in range(6):
        col=i%2; row=i//2
        x=int(20*scale)+col*(bw+gap); y=int(20*scale)+row*(bh+gap)
        canvas.rect(x,y,bw,bh,(70,120,200))
    canvas.save(os.path.join(OUT,outname))
    print("wrote",outname)

def main():
    for side in (-1, 1):
        parts=build_synthetic(side)
        label="left" if side<0 else "right"
        render_garage(parts, "front", f"garage_{label}_front.png")
        render_garage(parts, "above", f"garage_{label}_above.png")
    render_hud(1920,1080,"hud_1920x1080.png")
    render_hud(400,800,"hud_400x800.png")

if __name__=="__main__":
    main()
