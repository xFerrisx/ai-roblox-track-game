# Crop the Studio Play viewport from a full Studio window screenshot and save
# (1) a full-quality cropped PNG for the screenshots folder, (2) a small JPEG for quick viewing.
import sys
from PIL import Image
src, out_png, out_jpg = sys.argv[1], sys.argv[2], sys.argv[3]
im = Image.open(src).convert("RGB")
w, h = im.size
# Play viewport inside the 1534x836 Studio window (below the ribbon, left of Explorer)
box = (0, 154, min(w, 1375), min(h, 770))
crop = im.crop(box)
crop.save(out_png)
small = crop.copy()
small.thumbnail((1100, 1100))
small.save(out_jpg, quality=80)
print("cropped", crop.size, "->", out_png, "| view", small.size, "->", out_jpg)
