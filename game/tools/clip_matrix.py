#!/usr/bin/env python3
"""Fighter x action clipping matrix from clip_audit.py CSVs, and reference-left / ours-right pair sheets.
  clip_matrix.py matrix <out_prefix> <audit.csv>...          -> <out_prefix>.csv, .md
  clip_matrix.py pairs <out.jpg> <reference.png> <ours.png> <label> [<reference> <ours> <label> ...]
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


def pairs(out, args):
    from PIL import Image, ImageDraw
    H, tiles = 420, []
    for i in range(0, len(args), 3):
        both = []
        for p in args[i:i + 2]:
            im = Image.open(p).convert("RGB")
            both.append(im.resize((round(im.width * H / im.height), H)))
        t = Image.new("RGB", (both[0].width + both[1].width + 6, H + 24), "black")
        t.paste(both[0], (0, 24)); t.paste(both[1], (both[0].width + 6, 24))
        d = ImageDraw.Draw(t)
        d.text((4, 6), "REFERENCE  " + args[i + 2], fill="yellow"); d.text((both[0].width + 10, 6), "OURS", fill="yellow")
        tiles.append(t)
    sheet = Image.new("RGB", (max(t.width for t in tiles), sum(t.height for t in tiles)), "black")
    y = 0
    for t in tiles:
        sheet.paste(t, (0, y)); y += t.height
    sheet.save(out, quality=90); print(out, sheet.size)


if __name__ == "__main__":
    matrix(sys.argv[2], sys.argv[3:]) if sys.argv[1] == "matrix" else pairs(sys.argv[2], sys.argv[3:])
