#!/usr/bin/env python3
"""Reference-vs-ours camera side-by-side, with event-aligned zoom/pan traces.

For each shot this renders
  <out>/<name>_sbs.mp4     reference | ours (live ArenaCamera), aligned on the event
  <out>/<name>_sheet.png   contact sheet, reference row over ours row
  <out>/<name>_trace.png   ln(zoom), horizontal and vertical pan vs time

Reference traces come from feel_camera_measure.py (--reference-json); ours from the
`[CAM]` lines of record_camera_sbs.gd (--ours-log). Zoom is S = 1/z relative to
the event, pan is in view widths / heights so both sources share units.
Usage: feel_camera_sbs.py NAME --reference VIDEO --reference-event SEC
         --reference-json J --reference-seg N --ours-avi A --ours-log L
         [--ours-hz 120] [--pre 1.0] [--post 2.5] [--out DIR]
"""
import argparse
import json
import math
import subprocess
import tempfile
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

APERTURE = 2 * math.tan(math.radians(17.5))
ASPECT = 16 / 9
FPS = 60


def retail_trace(path, seg, event):
    d = json.load(open(path))
    rows = [r for r in d["rows"] if r["seg"] == seg]
    ref = min(rows, key=lambda r: abs(r["pts"] - event))
    out = []
    for r in rows:
        out.append((r["pts"] - event, math.log(r["S"] / ref["S"]),
                    (r["cx"] - ref["cx"]) * r["S"] / d["work_width"],
                    -(r["cy"] - ref["cy"]) * r["S"] / (d["work_width"] * 9 / 16)))
    return out


def ours_trace(log, hz):
    rows = []
    kd = None
    for line in Path(log).read_text().splitlines():
        if not line.startswith("[CAM]"):
            continue
        p = line.split()
        tick = int(p[1])
        cam = tuple(float(v) for v in p[2:5])
        fighters = [tuple(float(x) for x in f.split(",")) for f in p[6:]]
        if kd is None and any(f[3] for f in fighters):
            kd = tick
        rows.append((tick, cam, fighters))
    return rows, kd


def ours_series(rows, event_tick, hz):
    ref = next(r for r in rows if r[0] == event_tick)
    out = []
    for tick, cam, _ in rows:
        z = cam[2]
        out.append(((tick - event_tick) / hz, math.log(ref[1][2] / z),
                    (cam[0] - ref[1][0]) / (z * APERTURE * ASPECT),
                    (cam[1] - ref[1][1]) / (z * APERTURE)))
    return out


def _escape_drawtext(text: str) -> str:
    return (text.replace("\\", r"\\")
            .replace(":", r"\:")
            .replace("'", r"\'")
            .replace("%", r"\%")
            .replace(";", r"\;")
            .replace("[", r"\[")
            .replace("]", r"\]"))


def panel(idx, title, frames, name):
    safe = _escape_drawtext(title)
    label = (f"drawtext=font='DejaVu Sans Bold':text='{safe}':fontsize=14:fontcolor=white:"
             "box=1:boxcolor=black@0.78:boxborderw=6:x=14:y=h-40")
    return (f"[{idx}:v:0]fps={FPS},trim=end_frame={frames},setpts=PTS-STARTPTS,"
            "scale=640:360:force_original_aspect_ratio=decrease,pad=640:360:(ow-iw)/2:(oh-ih)/2,"
            f"setsar=1,format=yuv420p,{label}[{name}]")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("name")
    ap.add_argument("--reference", required=True)
    ap.add_argument("--reference-event", type=float, required=True)
    ap.add_argument("--reference-json", required=True)
    ap.add_argument("--reference-seg", type=int, required=True)
    ap.add_argument("--ours-avi", required=True)
    ap.add_argument("--ours-log", required=True)
    ap.add_argument("--ours-hz", type=int, default=120)
    ap.add_argument("--ours-event-tick", type=int, default=0, help="0 = first knockdown")
    ap.add_argument("--pre", type=float, default=1.0)
    ap.add_argument("--post", type=float, default=2.5)
    ap.add_argument("--title", default="")
    ap.add_argument("--out", default="compare/feel_camera_sonnet")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)

    rows, kd = ours_trace(a.ours_log, a.ours_hz)
    tick = a.ours_event_tick or kd
    ours_t = tick / a.ours_hz
    frames = int((a.pre + a.post) * FPS)
    title = a.title or a.name
    cmd = ["ffmpeg", "-nostdin", "-v", "error", "-y",
           "-ss", f"{a.retail_event - a.pre:.4f}", "-i", a.reference,
           "-ss", f"{max(0.0, ours_t - a.pre):.4f}", "-i", a.ours_avi,
           "-filter_complex",
           panel(0, "Original console - " + title, frames, "l") + ";" +
           panel(1, "Our Rebuild - live ArenaCamera", frames, "r") + ";"
           f"[l][r]hstack=inputs=2,drawtext=font='DejaVu Sans Mono':text='event %{{eif\\:t-{a.pre}\\:d\\:2}} s':"
           "fontsize=16:fontcolor=yellow:x=(w-tw)/2:y=10:box=1:boxcolor=black@0.6[o]",
           "-map", "[o]", "-an", "-c:v", "libx264", "-crf", "23", "-pix_fmt", "yuv420p",
           "-frames:v", str(frames), str(out / f"{a.name}_sbs.mp4")]
    subprocess.run(cmd, check=True)

    # Contact sheet: 8 event-relative stills, reference over ours.
    offsets = [-0.8, -0.2, 0.2, 0.6, 1.0, 1.5, 2.0, 2.5]
    with tempfile.TemporaryDirectory(prefix="feel-camera-sbs-") as scratch:
        scratch_dir = Path(scratch)
        still = []
        for who, src, base in (("reference", a.reference, a.retail_event), ("ours", a.ours_avi, ours_t)):
            for i, off in enumerate(offsets):
                f = scratch_dir / f"{who}_{i}.png"
                subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-ss", f"{base + off:.4f}", "-i", src,
                                "-frames:v", "1", "-vf", "scale=400:225:force_original_aspect_ratio=decrease,"
                                f"pad=400:225:(ow-iw)/2:(oh-ih)/2,drawtext=font='DejaVu Sans Mono':text='{off:+.1f}s':"
                                "fontsize=16:fontcolor=yellow:x=6:y=6:box=1:boxcolor=black@0.6", str(f)], check=True)
                still.append(f)
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y"] +
                       sum([["-i", str(f)] for f in still], []) +
                       ["-filter_complex", "xstack=inputs=16:layout=" + "|".join(
                           f"{(i % 8) * 400}_{(i // 8) * 225}" for i in range(16)),
                        "-frames:v", "1", str(out / f"{a.name}_sheet.png")], check=True)

    # Traces.
    rt = retail_trace(a.retail_json, a.retail_seg, a.retail_event)
    ot = ours_series(rows, tick, a.ours_hz)
    fig, ax = plt.subplots(3, 1, figsize=(9, 8), sharex=True)
    names = ["ln zoom (+ = push in)", "horizontal pan (view widths)", "vertical pan (view heights)"]
    for i in range(3):
        ax[i].plot([r[0] for r in rt], [r[i + 1] for r in rt], label="reference (optical flow)", color="#d55e00")
        ax[i].plot([r[0] for r in ot], [r[i + 1] for r in ot], label="ours (live ArenaCamera)", color="#0072b2")
        ax[i].axvline(0, color="k", lw=0.6, ls="--")
        ax[i].set_ylabel(names[i])
        ax[i].grid(alpha=0.3)
    ax[0].set_xlim(-a.pre, a.post)
    ax[0].legend(loc="best")
    ax[2].set_xlabel("seconds from event")
    fig.suptitle(f"{title}: event-aligned camera trace")
    fig.tight_layout()
    fig.savefig(out / f"{a.name}_trace.png", dpi=110)
    print("wrote", out)


if __name__ == "__main__":
    main()
