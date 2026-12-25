#!/usr/bin/env python3
"""Fighter x action clipping matrix from clip_audit.py CSVs, and reference-left / ours-right pair sheets.
  clip_matrix.py matrix <out_prefix> <audit.csv>...          -> <out_prefix>.csv, .md
  clip_matrix.py pairs <out.jpg> <listing.txt>               -> see pairs()
"""
import csv, sys
from collections import defaultdict

HAT = ("hat", "brim", "crown", "cone", "straw")


def zone(actor, part, shell):
    if actor == "prop": return "prop"
    limb = part.rstrip("LR") if part[-1] in "LR" else part
    if limb == "Head": return "hat" if any(h in shell.lower() for h in HAT) else "head"
    return {"UpperArm": "arm", "LowerArm": "arm", "Hand": "hand", "Thigh": "leg", "Shin": "leg", "Foot": "leg",
            "Pelvis": "torso", "Torso": "torso"}[limb]


def matrix(out, paths):
    worst, ticks, seen = {}, defaultdict(set), []
    for path in paths:
        for r in csv.DictReader(open(path)):
            a, b = (zone(r[f"actor{k}"], r[f"part{k}"], r[f"shell{k}"]) for k in "AB")
            rival = "rival:" if {r["actorA"], r["actorB"]} == {"p1", "p2"} else ""
            pair = rival + "/".join(sorted((a, b)))
            key = (r["who"], r["take"], pair)
            d = float(r["depth_cm"])
            if key not in worst or d > float(worst[key]["depth_cm"]): worst[key] = r
            if float(r["through"]) >= .5: ticks[key].add(r["tick"])
    rows = sorted(((*k, v["depth_cm"], v["through"], v["tick"], len(ticks[k]), f"{v['partA']}.{v['shellA']}",
                    f"{v['partB']}.{v['shellB']}") for k, v in worst.items()), key=lambda r: (r[2], r[1], r[0]))
    head = "who take pair worst_cm through worst_tick ticks_half_buried shellA shellB".split()
    with open(out + ".csv", "w", newline="") as f:
        csv.writer(f).writerows([head, *rows])
    whos = sorted({r[0] for r in rows})
    cell = {(r[0], r[1], r[2]): f"{float(r[3]):.1f} ({r[6]})" for r in rows}
    with open(out + ".md", "w") as f:
        f.write("Worst depth in cm (ticks at least half buried), one column per fighter.\n\n")
        f.write("| Pair | Action | " + " | ".join(whos) + " |\n|" + "---|" * (len(whos) + 2) + "\n")
        for pair, take in sorted({(r[2], r[1]) for r in rows}):
            f.write(f"| {pair} | {take} | " + " | ".join(cell.get((w, take, pair), "-") for w in whos) + " |\n")
    print(len(rows), "rows")


def pairs(out, listing):
    """Listing lines: label | reference.png [crop] | ours.png [crop] | ours.png [crop] ...   crop = x0,y0,x1,y1 in 0..1"""
    from PIL import Image, ImageDraw
    H, strips = 380, []
    for line in filter(str.strip, open(listing)):
        label, *cells = [c.strip() for c in line.split("|")]
        images = []
        for cell in cells:
            path, *crop = cell.split()
            im = Image.open(path).convert("RGB")
            if crop:
                x0, y0, x1, y1 = map(float, crop[0].split(","))
                im = im.crop((int(x0 * im.width), int(y0 * im.height), int(x1 * im.width), int(y1 * im.height)))
            images.append(im.resize((round(im.width * H / im.height), H)))
        t = Image.new("RGB", (sum(i.width + 6 for i in images), H + 20), "black")
        d, x = ImageDraw.Draw(t), 0
        for name, im in zip(["REFERENCE  " + label, "OURS main", "OURS with arm clearance"], images):
            t.paste(im, (x, 20)); d.text((x + 4, 4), name, fill="yellow"); x += im.width + 6
        strips.append(t)
    sheet = Image.new("RGB", (max(t.width for t in strips), sum(t.height for t in strips)), "black")
    y = 0
    for t in strips:
        sheet.paste(t, (0, y)); y += t.height
    sheet.save(out, quality=90); print(out, sheet.size)


if __name__ == "__main__":
    matrix(sys.argv[2], sys.argv[3:]) if sys.argv[1] == "matrix" else pairs(sys.argv[2], sys.argv[3])
