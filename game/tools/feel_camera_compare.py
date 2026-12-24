#!/usr/bin/env python3
"""Tabulate reference vs ours event-aligned camera zoom / pan at fixed offsets.

Usage: feel_camera_compare.py --reference-json J --reference-seg N --reference-event SEC
         --ours-log L [--ours-hz 120] [--ours-event-tick T]
Prints ln zoom (+ = push in), horizontal pan (view widths), vertical pan (view
heights) every 0.1 s from -0.3 to +3.0 s. Reuses feel_camera_sbs.py helpers.
"""
import argparse
import bisect
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import feel_camera_sbs as sbs  # noqa: E402


def sample(series, t):
    ts = [r[0] for r in series]
    i = bisect.bisect_left(ts, t)
    i = min(max(i, 0), len(series) - 1)
    return series[i]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reference-json", required=True)
    ap.add_argument("--reference-seg", type=int, required=True)
    ap.add_argument("--reference-event", type=float, required=True)
    ap.add_argument("--ours-log", required=True)
    ap.add_argument("--ours-hz", type=int, default=120)
    ap.add_argument("--ours-event-tick", type=int, default=0)
    a = ap.parse_args()
    rt = sbs.retail_trace(a.retail_json, a.retail_seg, a.retail_event)
    rows, kd = sbs.ours_trace(a.ours_log, a.ours_hz)
    tick = a.ours_event_tick or kd
    ot = sbs.ours_series(rows, tick, a.ours_hz)
    print(f"ours event tick {tick} ({tick / a.ours_hz:.3f}s)")
    print("  t    | reference lnz  hx    vy   | ours lnz   hx    vy")
    for k in range(-3, 31):
        t = k / 10
        r, o = sample(rt, t), sample(ot, t)
        print(f"{t:+5.1f}  | {r[1]:+6.3f} {r[2]:+6.3f} {r[3]:+6.3f} | {o[1]:+6.3f} {o[2]:+6.3f} {o[3]:+6.3f}")


if __name__ == "__main__":
    main()
