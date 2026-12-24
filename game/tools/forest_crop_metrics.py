"""Region metrics + side-by-side crops: reference frame vs our render (640x360 space).
usage: forest_crop_metrics.py <plate 1|2|3> <ours.png> [outdir tag]"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
REGIONS = {  # x0,y0,x1,y1 in 640x360
 1: {"left_canopy": (90,100,260,280), "red_eyes": (130,110,170,135), "face": (250,75,460,290),
     "cheek": (340,215,420,265), "beam": (230,190,380,215), "root_rocks": (440,200,640,360),
     "ribs": (150,265,520,330), "left_face": (150,150,260,260), "right_clearing": (460,120,600,230)},
}
# F2 has its own regions (effect/HUD-free areas of the reference frame; same box for both images).
REGIONS[2] = {"tilted_head": (160,165,250,275), "cheek": (335,225,420,275), "steps": (170,285,470,325),
              "left_trunks": (60,150,150,260), "clearing": (440,200,500,260)}
# F3 is a tighter camera: (reference box, our box) per region, 640x360 space.
REGIONS[3] = {"left_face": ((20,30,150,160),(46,50,186,150)), "stone_face": ((190,10,410,190),(215,10,420,170)),
              "right_clearing": ((500,30,570,110),(505,25,600,100)), "ribs": ((150,180,520,225),(170,165,560,215)),
              "left_canopy": ((20,8,150,44),(26,22,150,58))}

def load(p, size):
    return Image.open(p).convert("RGB").resize(size, Image.LANCZOS)

def stats(a, b):
    out = {}
    la = a.astype(float) @ [.299,.587,.114]; lb = b.astype(float) @ [.299,.587,.114]
    out["lumR"], out["lumO"] = la.mean(), lb.mean()
    out["stdR"], out["stdO"] = la.std(), lb.std()
    out["rgbR"] = a.reshape(-1,3).mean(0).round(0).tolist(); out["rgbO"] = b.reshape(-1,3).mean(0).round(0).tolist()
    out["mae"] = np.abs(a.astype(float)-b.astype(float)).mean() if a.shape == b.shape else float("nan")
    return out

def main():
    plate, ours = int(sys.argv[1]), sys.argv[2]
    tag = sys.argv[3] if len(sys.argv) > 3 else None
    ref = load(ROOT/f"research/spec/frames/stages/staring_forest_{plate}.jpg", (640,360))
    our = load(ours, (640,360))
    blur = lambda im: im.filter(ImageFilter.GaussianBlur(3))
    for name, box in REGIONS[plate].items():
        rbox, obox = box if isinstance(box[0], tuple) else (box, box)
        a = np.asarray(blur(ref).crop(rbox)); b = np.asarray(blur(our).crop(obox))
        s = stats(a, b)
        print(f"F{plate} {name:14s} lum R/O {s['lumR']:5.1f}/{s['lumO']:5.1f}  std R/O {s['stdR']:5.1f}/{s['stdO']:5.1f}  rgbR {s['rgbR']} rgbO {s['rgbO']}  blurMAE {s['mae']:5.1f}" + ("" if rbox == obox else "  (offset boxes: MAE n/a)"))
        if tag:
            d = Path(tag); d.mkdir(parents=True, exist_ok=True)
            k = 3
            r = ref.crop(rbox); o = our.crop(obox)
            r = r.resize((r.width*k, r.height*k), Image.LANCZOS); o = o.resize(r.size, Image.LANCZOS)
            im = Image.new("RGB", (r.width*2+6, r.height), (255,0,255)); im.paste(r,(0,0)); im.paste(o,(r.width+6,0))
            im.save(d/f"F{plate}_{name}.png")
main()
