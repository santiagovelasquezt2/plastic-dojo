#!/usr/bin/env python3
"""Summarise zoom and pan kinematics from feel_camera_measure.py (console) and
feel_camera_probe.gd (ours) so both are reported in the same units.

Zoom rate  z' = d ln S / dt  (1/s, + = pushing in, - = pulling out).
Pan rate   p' = camera-centre speed in viewport widths per second.
Episodes are maximal runs where the 5-tick smoothed zoom rate keeps one
sign above 0.03/s. For each we report duration, total ln change and the
normalised time of peak rate (0 = start, 1 = end). A critically damped
spring step peaks early (~0.2-0.3), a symmetric ease near 0.5.

Usage: feel_camera_stats.py console A.json [B.json ...]
       feel_camera_stats.py ours PROBE.json
"""
import json
import math
import sys

import numpy as np

APERTURE = 2 * math.tan(math.radians(17.5))
ASPECT = 16 / 9


def smooth(x, n=5):
    if len(x) < n:
        return np.asarray(x)
    k = np.ones(n) / n
    return np.convolve(x, k, mode="same")


def ps3_series(path):
    d = json.load(open(path))
    fps = d["fps"]
    w = d["work_width"]
    rows = d["rows"]
    out = []
    seg = []
    for r in rows:
        if seg and r["seg"] != seg[-1]["seg"]:
            out.append(seg)
            seg = []
        seg.append(r)
    out.append(seg)
    series = []
    for s in out:
        if len(s) < 45:
            continue
        lnS = np.log([r["S"] for r in s])
        cx = np.array([r["cx"] for r in s])
        S = np.array([r["S"] for r in s])
        # Segment-start pixels -> viewport widths of the current picture.
        pan = np.diff(cx) * S[1:] / w * fps
        series.append(dict(fps=fps, lnS=lnS, pan=pan,
                           fg=[r["fg"] for r in s]))
    return series


def ours_series(path, key=None):
    d = json.load(open(path))
    series = {}
    for name, trace in d.items():
        if key and key not in name:
            continue
        z = np.array([t["c"][2] for t in trace])
        x = np.array([t["c"][0] for t in trace])
        lnS = -np.log(z)
        pan = np.diff(x) / (z[1:] * APERTURE * ASPECT) * 60
        series[name] = [dict(fps=60, lnS=lnS, pan=pan, fg=[t["box"] for t in trace],
                             depth=z)]
    return series


def episodes(lnS, fps):
    rate = smooth(np.diff(lnS) * fps, 5)
    eps = []
    i = 0
    while i < len(rate):
        sign = np.sign(rate[i]) if abs(rate[i]) > 0.03 else 0
        if sign == 0:
            i += 1
            continue
        j = i
        while j < len(rate) and np.sign(rate[j]) == sign and abs(rate[j]) > 0.03:
            j += 1
        seg = rate[i:j]
        if j - i >= 4:
            peak = int(np.argmax(np.abs(seg)))
            eps.append(dict(sign=int(sign), dur=(j - i) / fps, change=float(np.sum(seg) / fps),
                            peak=float(np.max(np.abs(seg))), at=peak / max(1, j - i - 1)))
        i = j
    return eps, rate


def report(label, series):
    rates = []
    pans = []
    eps = []
    for s in series:
        e, r = episodes(s["lnS"], s["fps"])
        eps += e
        rates.append(r)
        pans.append(np.abs(smooth(s["pan"], 5)))
    r = np.concatenate(rates)
    p = np.concatenate(pans)
    out = {}
    def pct(a, q):
        return float(np.percentile(a, q)) if len(a) else float("nan")
    zin = r[r > 0.03]
    zout = -r[r < -0.03]
    still = float(np.mean(np.abs(r) <= 0.03))
    print(f"== {label}: {len(r)} samples, {len(series)} segments")
    print(f"  zoom still (|rate|<=.03/s): {still:.2f}   in: {len(zin)/len(r):.2f}   out: {len(zout)/len(r):.2f}")
    print(f"  push-in rate  p50 {pct(zin,50):.3f} p90 {pct(zin,90):.3f} p99 {pct(zin,99):.3f} /s")
    print(f"  pull-out rate p50 {pct(zout,50):.3f} p90 {pct(zout,90):.3f} p99 {pct(zout,99):.3f} /s")
    print(f"  pan speed (view widths/s) p50 {pct(p,50):.3f} p90 {pct(p,90):.3f} p99 {pct(p,99):.3f}")
    for sign, name in [(1, "push-in"), (-1, "pull-out")]:
        big = [e for e in eps if e["sign"] == sign and abs(e["change"]) > 0.08]
        if big:
            print(f"  {name} episodes >8%: n={len(big)} dur p50 {np.median([e['dur'] for e in big]):.2f}s "
                  f"change p50 {np.median([abs(e['change']) for e in big]):.3f} "
                  f"peak p50 {np.median([e['peak'] for e in big]):.3f}/s "
                  f"peak-at p50 {np.median([e['at'] for e in big]):.2f}")
    out.update(still=still, zin=[pct(zin, q) for q in (50, 90, 99)], zout=[pct(zout, q) for q in (50, 90, 99)],
               pan=[pct(p, q) for q in (50, 90, 99)])
    lnS = np.concatenate([s["lnS"] - np.median(s["lnS"]) for s in series])
    print(f"  ln S spread about segment median: p5 {pct(lnS,5):.3f} p95 {pct(lnS,95):.3f} "
          f"(zoom range x{math.exp(pct(lnS,95)-pct(lnS,5)):.2f})")
    fg = [b for s in series for b in s["fg"] if b]
    if fg:
        fg = np.array(fg)
        print("  outer moving box margins L/R/T/B p50 " + " ".join(f"{np.median(fg[:, k]):.2f}" for k in range(4))
              + "   p10 " + " ".join(f"{np.percentile(fg[:, k], 10):.2f}" for k in range(4)))
    if "depth" in series[0]:
        z = np.concatenate([s["depth"] for s in series])
        h = 1.7 / (z * APERTURE)
        print(f"  fighter height / view height p10 {pct(h,10):.3f} p50 {pct(h,50):.3f} p90 {pct(h,90):.3f}")
    return out


def main():
    kind = sys.argv[1]
    if kind == "console":
        allseries = []
        for path in sys.argv[2:]:
            s = ps3_series(path)
            report(path.split("/")[-1], s)
            allseries += s
        if len(sys.argv) > 3:
            report("ALL console", allseries)
    else:
        for name, s in ours_series(sys.argv[2]).items():
            report(name, s)


if __name__ == "__main__":
    main()
