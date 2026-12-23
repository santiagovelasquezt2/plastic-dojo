#!/usr/bin/env python3
"""Run feel_getup_probe.gd for scenarios and print the reference-derived timing metrics.
Reference anchors (research/motion/getup_supine, rACwTMDssIE 3828-3852, qDTqTf1FLE8 13990-14040):
  flat->ring 3-4 ticks, ring->upright (trunk ~0 deg) ~20 ticks, pelvis crest leads peak forward
  lean by ~7 ticks, peak forward lean ~+12 deg, trunk rises monotonically out of the flat pose."""
import re, subprocess, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
ROW = re.compile(r"^\s*([\d.]+) (\S+)\s+([\d.-]+) kd=(\d) hs=(\d) g=(\d) y=([\d.-]+) pitch=\s*([\d.-]+) kneeL=\s*([\d.-]+) kneeR=\s*([\d.-]+)")
def run(scn, hz=60):
    out = subprocess.run([str(ROOT/"play.sh"), "--headless", "--fixed-fps", str(hz), "--script",
                          "res://tools/feel_getup_probe.gd", "--", scn], capture_output=True, text=True).stdout
    rows = []
    for ln in out.splitlines():
        m = ROW.match(ln)
        if m:
            t, clip, ct, kd, hs, g, y, pitch, kl, kr = m.groups()
            rows.append(dict(t=float(t), clip=clip, ct=float(ct), kd=int(kd), hs=int(hs), y=float(y), pitch=float(pitch), kl=float(kl), kr=float(kr)))
    rm = re.search(r"rings=\[([^\]]*)\] control=([\d.-]+)", out)
    ring = float(rm.group(1).split(",")[0]) if rm and rm.group(1).strip() else -1
    return rows, ring, float(rm.group(2)) if rm else -1
def metrics(scn, hz=60):
    rows, ring, control = run(scn, hz)
    rise = [r for r in rows if r["clip"] in ("getup_supine", "getup_prone")]
    start = rise[0]["t"] if rise else -1
    flat = min((r for r in rows if r["kd"] == 1 or r["t"] <= start), key=lambda r: -abs(r["pitch"]))["t"] if rows else -1
    after = [r for r in rows if r["t"] >= max(ring, 0)]
    upright = next((r["t"] for r in after if abs(r["pitch"]) < 10 and r["y"] > 0.55), -1)
    crest = max(rise, key=lambda r: r["y"])["t"] if rise else -1
    lean = max((r for r in rise), key=lambda r: r["pitch"]) if rise else None
    # monotonic trunk rise: largest back-dip (deg) during the first 12 rise ticks
    dip = 0.0; best = -999
    for r in rise[:14]:
        best = max(best, r["pitch"]); dip = max(dip, best - r["pitch"])
    print(f"{scn:12s} {hz}Hz flat={flat:5.1f} ring={ring:5.1f} start={start:5.1f} upright={upright:5.1f} control={control:5.1f} | "
          f"flat->ring={ring-flat:4.1f} ring->upright={upright-ring:4.1f} crest={crest:5.1f} lean={lean['pitch'] if lean else 0:5.1f}@{lean['t'] if lean else 0:5.1f} "
          f"crest->lean={(lean['t']-crest) if lean else 0:4.1f} backdip={dip:4.1f}")
if __name__ == "__main__":
    hz = 60
    names = [a for a in sys.argv[1:] if not a.startswith("--hz=")] or ["plain", "ceramic", "sweep_prone", "staff", "hazard_back"]
    for a in sys.argv[1:]:
        if a.startswith("--hz="): hz = int(a[5:])
    for n in names: metrics(n, hz)
