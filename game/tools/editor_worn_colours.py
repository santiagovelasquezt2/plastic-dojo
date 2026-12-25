"""Median colour of worn parts in the case, reference against ours.
Plain vinyl uses a 14 px sample away from glints. Folded or dyed cloth uses the whole garment.
usage: editor_worn_colours.py <reference frames dir> <captures dir>   prints a markdown table
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

ref, ours = map(Path, sys.argv[1:3])
R, C, F = "rACwTMDssIE", "cOZJkHw1MEw", "4FBm7_KmQbI"
# part: reference point, our point (from 870,190). The figures stand a few pixels apart.
FIGURES = {
    (f"{C}_567", "pins_tang"): {"top 3 dark chest": ((122, 170), (135, 172)), "legs 8 breeches": ((120, 235), (118, 245)),
        "hands 1 pale": ((74, 235), (72, 240)), "legs 8 shin": ((112, 305), (113, 310)), "feet 7 pale": ((104, 356), (106, 368))},
    (f"{R}_269", "frog"): {"top 18 shell": ((98, 172), (98, 172)), "legs 14 crops": ((108, 255), (112, 250)),
        "hair 13 hat": ((118, 48), (118, 46)), "feet 7 pale": ((88, 355), (106, 368))},
    (f"{R}_294", "bear"): {"hands 5 brown": ((58, 240), (76, 238)),
        "feet 8 tan bare": ((86, 352), (102, 366))},
    (f"{F}_660", "hero"): {"top 0 coat": ((112, 170), (108, 165)), "legs 0 trousers": ((112, 262), (112, 262)),
        "hands 0 tan": ((74, 238), (72, 240))},
}

# part: reference box, our box (full frame), and the cloth's own colours inside them
GARMENTS = {
    (f"{R}_294", "bear", "legs 5 trousers"): ((945, 385, 1030, 520), (960, 385, 1050, 525),
        lambda r, g, b: (abs(r-b) < 30) & (r > 80) & (b-r < 14)),
    (f"{C}_532", "ochre", "top 8 jacket"): ((945, 300, 1070, 385), (945, 310, 1080, 385),
        lambda r, g, b: (r-b > 45) & (g > .62*r) & (r > 60)),
}


def garment(path, box, cloth):
    a = np.asarray(Image.open(path).convert("RGB").crop(box)).reshape(-1, 3).astype(int)
    return np.median(a[cloth(*a.T)], 0)


def row(name, p, q):
    code = ["#" + "".join(f"{int(v):02x}" for v in c) for c in (p, q)]
    print(f"| {name} | `{code[0]}` | `{code[1]}` | {', '.join(f'{int(d):+d}' for d in q-p)} |")


def sample(path, x, y):
    im = Image.open(path).convert("RGB").crop((863+x, 183+y, 877+x, 197+y))
    return np.median(np.asarray(im).reshape(-1, 3), 0)


print("| Worn part | Reference | Ours | Per-channel difference |\n|---|---|---|---|")
for (frame, label), parts in FIGURES.items():
    for name, (a, b) in parts.items():
        row(name, sample(ref / f"{frame}.jpg", *a), sample(ours / f"{label}_y0.png", *b))
for (frame, label, name), (a, b, cloth) in GARMENTS.items():
    row(name, garment(ref / f"{frame}.jpg", a, cloth), garment(ours / f"{label}_y0.png", b, cloth))
