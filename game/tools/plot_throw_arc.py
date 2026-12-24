#!/usr/bin/env python3
"""Up-toss arc: reference fit (U 11706-11805) against our probe trace.

Reads feel_throws_probe.gd output (one line per 60 Hz frame) for the cases
toss_still (passive) and toss_tech (press at the ring) and writes a PNG with
height above the release belt, body pitch and the event ticks.

    for c in toss_still toss_tech; do ./play.sh --headless --fixed-fps 60 \
        --script res://tools/feel_throws_probe.gd -- $c | grep -E '^ *[0-9]+ x=' > /tmp/$c.log; done
    python3 game/tools/plot_throw_arc.py --still /tmp/toss_still.log --tech /tmp/toss_tech.log --output arc.png
"""
import argparse
import re

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

ROW = re.compile(r"^\s*(\d+) x=\s*(-?[\d.]+) y=\s*(-?[\d.]+) vx=\s*(-?[\d.]+) vy=\s*(-?[\d.]+) "
                 r"torso=\s*(-?[\d.]+) head-feet=\s*(-?[\d.]+) .* kd=(\d) gr=(\d) air=(\S+) .*?(\[.*\])?$")

# U 11706-11805 (qDTqTf1FLE8, 60 fps), docs/feel/throws_air_control.md
REFERENCE = {"v": 9.91, "g": 12.46, "apex": 0.80, "ring": 1.00, "head_up": 1.30, "feet": 1.65}


def load(path):
    rows = []
    for line in open(path):
        m = ROW.match(line)
        if m:
            rows.append({"f": int(m[1]), "y": float(m[3]), "torso": float(m[6]), "head_feet": float(m[7]),
                         "kd": int(m[8]), "gr": int(m[9]), "air": m[10], "cues": m[11] or ""})
    return rows


def events(rows):
    y0 = rows[0]["y"]
    apex = max(rows, key=lambda r: r["y"])["f"]
    ring = next((r["f"] for r in rows if "recovery_ring" in r["cues"]), None)
    feet = next((r["f"] for r in rows if r["f"] > apex and r["gr"] and not r["kd"]), None)
    recover = next((r["f"] for r in rows if r["air"] == "recovering"), None)
    head_up = next((r["f"] for r in rows if recover is not None and r["f"] >= recover and r["head_feet"] > 0), None)
    return y0, {"apex": apex, "ring": ring, "recover": recover, "head_up": head_up, "feet": feet}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--still", required=True)
    parser.add_argument("--tech", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    fig, (top, bottom) = plt.subplots(2, 1, figsize=(10, 7), sharex=True, gridspec_kw={"height_ratios": [3, 2]})
    ts = [i / 60 for i in range(0, 125)]
    top.plot(ts, [REFERENCE["v"] * t - .5 * REFERENCE["g"] * t * t for t in ts], "k--", lw=2,
             label="reference fit  9.91 m/s on 12.46 m/s²")
    summary = []
    for name, path, color in [("ours, passive", args.still, "tab:red"), ("ours, press at the ring", args.tech, "tab:blue")]:
        rows = load(path)
        y0, ev = events(rows)
        t = [r["f"] / 60 for r in rows]
        top.plot(t, [r["y"] - y0 for r in rows], color=color, lw=2, label=name)
        bottom.plot(t, [r["head_feet"] for r in rows], color=color, lw=2, label=name)
        summary.append((name, ev))
        for key, mark in [("apex", "^"), ("ring", "o"), ("feet", "s")]:
            if ev[key] is not None:
                top.plot(ev[key] / 60, rows[ev[key]]["y"] - y0, mark, color=color, ms=9)
    for key, mark in [("apex", "^"), ("ring", "o"), ("feet", "s")]:
        top.axvline(REFERENCE[key], color="k", ls=":", lw=1)
        top.text(REFERENCE[key] + .01, top.get_ylim()[1] * .92, "reference " + key, rotation=90, va="top", fontsize=8)
    top.set_ylim(-2.5, 4.6)
    top.axhline(0, color="gray", lw=.5)
    top.set_ylabel("belt height above release (m)")
    top.set_title("Up toss: reference fit vs ours (markers: apex ^, ring o, feet down s)")
    top.legend(loc="lower right")
    bottom.axhline(0, color="gray", lw=.5)
    bottom.axvline(REFERENCE["head_up"], color="k", ls=":")
    bottom.text(REFERENCE["head_up"] + .01, bottom.get_ylim()[1] * .5, "reference head over belt\nring + 0.30 s", fontsize=8)
    bottom.set_ylabel("head minus feet (m)")
    bottom.set_xlabel("seconds from release")
    bottom.legend(loc="lower right")
    fig.tight_layout()
    fig.savefig(args.output, dpi=110)
    for name, ev in summary:
        print(name, {k: (None if v is None else round(v / 60, 2)) for k, v in ev.items()})


if __name__ == "__main__":
    main()
